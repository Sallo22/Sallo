"""A small supervised neural network with its own Russian text vocabulary."""

import hashlib
import io
import json
import re
from dataclasses import dataclass
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
UNKNOWN = "Я пока этого не знаю."
STOP_WORDS = set(
    "а без бы в во где да для до если же за и из или как какой какая какие когда кто ли "
    "мне можно можешь мой на надо не но о об от по под при про с со то у что чтобы чем "
    "чему почему зачем отчего это объясни объяснить рассказать расскажи пожалуйста просто словами "
    "называют называется такое значит означает работает работать нужно нужны нужен найти сделать "
    "посчитать можно сколько находится правильно мой моя мои напиши сочини придумай составь сделай".split()
)


def words(text):
    return re.findall(r"[^\W_]+", text.casefold().replace("ё", "е"))


def terms(text):
    return {word for word in words(text) if word not in STOP_WORDS}


def features(text):
    result = {}
    for word in terms(text):
        result[f"word:{word}"] = 1.6
        if len(word) >= 4:
            result[f"prefix:{word[:4]}"] = 1.4
        marked = f"^{word}$"
        for size in (3, 4):
            for start in range(len(marked) - size + 1):
                result[f"char:{marked[start:start + size]}"] = 1.0
    return result


def vectorize(texts, vocabulary):
    matrix = np.zeros((len(texts), len(vocabulary)), dtype=np.float32)
    for row, text in enumerate(texts):
        for feature, value in features(text).items():
            index = vocabulary.get(feature)
            if index is not None:
                matrix[row, index] = value
    norms = np.linalg.norm(matrix, axis=1, keepdims=True)
    return matrix / np.maximum(norms, 1e-8)


def starter_lessons():
    return json.loads((ROOT / "data/lessons.json").read_text(encoding="utf-8"))


def softmax(logits):
    exp = np.exp(logits - logits.max(axis=-1, keepdims=True))
    return exp / exp.sum(axis=-1, keepdims=True)


@dataclass
class Prediction:
    label: str | None
    confidence: float
    similarity: float


@dataclass
class Model:
    vocabulary: dict
    labels: list
    responses: dict
    support: np.ndarray
    support_labels: np.ndarray
    input_weights: np.ndarray
    hidden_bias: np.ndarray
    output_weights: np.ndarray
    output_bias: np.ndarray

    def predict(self, text, skill, *, anchor_fraction=0.2):
        vector = vectorize([text], self.vocabulary)[0]
        if not np.any(vector):
            return Prediction(None, 0.0, 0.0)
        hidden = np.tanh(vector @ self.input_weights + self.hidden_bias)
        logits = hidden @ self.output_weights + self.output_bias
        candidates = [i for i, label in enumerate(self.labels) if self.responses[label]["skill"] == skill]
        if not candidates:
            return Prediction(None, 0.0, 0.0)
        probabilities = softmax(logits[candidates])
        winner = int(probabilities.argmax())
        index = candidates[winner]
        confidence = float(probabilities[winner])
        similarity = float(np.max(self.support[self.support_labels == index] @ vector))
        anchors = self.responses[self.labels[index]]["anchors"]
        query = terms(text)
        matched = {word for word in query if word in anchors or (
            len(word) >= 4 and f"^{word[:4]}" in anchors
        )}
        enough_evidence = len(matched) / len(query) >= anchor_fraction and bool(matched)
        label = self.labels[index] if confidence >= 0.58 and similarity >= 0.24 and enough_evidence else None
        return Prediction(label, confidence, similarity)

    @property
    def parameters(self):
        return self.input_weights, self.hidden_bias, self.output_weights, self.output_bias

    def fingerprint(self):
        digest = hashlib.sha256()
        for array in self.parameters:
            digest.update(array.tobytes())
        return digest.hexdigest()

    def dump(self):
        metadata = json.dumps(
            {"schema": 1, "vocabulary": self.vocabulary, "labels": self.labels, "responses": self.responses},
            ensure_ascii=False,
        )
        buf = io.BytesIO()
        np.savez_compressed(
            buf, metadata=metadata, support=self.support, support_labels=self.support_labels,
            **dict(zip(("input_weights", "hidden_bias", "output_weights", "output_bias"), self.parameters)),
        )
        return buf.getvalue()

    @classmethod
    def load(cls, payload):
        with np.load(io.BytesIO(payload), allow_pickle=False) as file:
            metadata = json.loads(str(file["metadata"]))
            if metadata.pop("schema") != 1:
                raise ValueError("Неизвестный формат весов.")
            return cls(**metadata, **{key: file[key] for key in file.files if key != "metadata"})


def training_plan(examples, lessons=None):
    responses = {}
    rows = []
    for lesson in (starter_lessons() if lessons is None else lessons):
        label = lesson["id"]
        response = {key: value for key, value in lesson.items() if key != "questions"}
        response["topic"] = label
        response["skill"] = lesson.get("skill", "qa")
        responses[label] = response
        rows.extend((question, label) for question in lesson["questions"])

    active_labels = {label: label for label in responses}
    user_topics = {}
    checks = []
    for example in sorted(examples, key=lambda entry: entry.id):
        result = example.correction or example.desired_result
        label = f"lesson_{example.id}"
        key = (example.skill, tuple(words(example.model_input)))
        target = example.target or user_topics.setdefault(key, label)
        previous_label = active_labels.get(target)
        previous = responses.get(previous_label)
        if previous and example.variant != "full":
            previous.setdefault("variants", {})[example.variant] = result
            continue
        response = dict(previous or {"topic": target, "skill": example.skill})
        response["learned_text"] = result
        responses[label] = response
        active_labels[target] = label
        if previous:
            rows = [(text, label if old_label == previous_label else old_label) for text, old_label in rows]
            del responses[previous_label]
            checks = [(skill, text, label if old_label == previous_label else old_label)
                      for skill, text, old_label in checks]
        if (example.model_input, label) not in rows:
            rows.append((example.model_input, label))
        checks.append((example.skill, example.model_input, label))

    for text, label in rows:
        response = responses[label]
        anchors = response.setdefault("anchors", set())
        query = response.get("focus") or terms(text)
        anchors.update(query)
        anchors.update(f"^{word[:4]}" for word in query if len(word) >= 4)
    for response in responses.values():
        response["anchors"] = sorted(response["anchors"])
    return responses, rows, checks


def train(examples=(), previous=None, *, lessons=None, width=48, seed=2718):
    responses, rows, checks = training_plan(examples, lessons)
    texts, row_labels = zip(*rows)
    vocabulary = dict(previous.vocabulary) if previous else {}
    for feature in sorted({key for text in texts for key in features(text)} - vocabulary.keys()):
        vocabulary[feature] = len(vocabulary)
    labels = list(responses)
    identifiers = {label: i for i, label in enumerate(labels)}
    x = vectorize(texts, vocabulary)
    y = np.array([identifiers[label] for label in row_labels])
    rng = np.random.default_rng(seed)
    width = previous.input_weights.shape[1] if previous else width

    def random(shape, scale):
        return rng.normal(0, scale, shape).astype(np.float32)

    w1 = random((len(vocabulary), width), 0.09)
    b1 = random(width, 0.02)
    w2 = random((width, len(labels)), 0.12)
    b2 = random(len(labels), 0.02)
    if previous:
        w1[:len(previous.vocabulary)] = previous.input_weights
        b1[:] = previous.hidden_bias
        old_labels = {label: i for i, label in enumerate(previous.labels)}
        for i, label in enumerate(labels):
            if label in old_labels:
                column = old_labels[label]
                w2[:, i] = previous.output_weights[:, column]
                b2[i] = previous.output_bias[column]

    parameters = w1, b1, w2, b2
    moments = [np.zeros_like(param) for param in parameters]
    squares = [np.zeros_like(param) for param in parameters]
    steps = np.arange(len(y))
    for epoch in range(1, (101 if previous else 141)):
        hidden = np.tanh(x @ w1 + b1)
        delta = softmax(hidden @ w2 + b2)
        delta[steps, y] -= 1
        delta /= len(y)
        hidden_delta = (delta @ w2.T) * (1 - hidden**2)
        gradients = x.T @ hidden_delta, hidden_delta.sum(axis=0), hidden.T @ delta, delta.sum(axis=0)
        rate = (0.012 if previous else 0.019) * (0.35 + 0.65 * (1 - epoch / 141))
        for parameter, gradient, moment, square in zip(parameters, gradients, moments, squares):
            moment[:] = 0.9 * moment + 0.1 * gradient
            square[:] = 0.999 * square + 0.001 * gradient**2
            adjusted = (moment / (1 - 0.9**epoch)) / (np.sqrt(square / (1 - 0.999**epoch)) + 1e-8)
            parameter -= rate * adjusted
    return Model(vocabulary, labels, responses, x, y, *parameters), checks


def evaluate(model, dataset="holdout"):
    holdout = json.loads((ROOT / "data" / f"{dataset}.json").read_text(encoding="utf-8"))
    results = []
    for skill, text, expected in holdout:
        prediction = model.predict(text, skill)
        predicted = model.responses[prediction.label]["topic"] if prediction.label else None
        results.append({
            "skill": skill, "query": text, "expected": expected, "predicted": predicted,
            "confidence": round(prediction.confidence, 3), "similarity": round(prediction.similarity, 3),
            "ok": predicted == expected,
        })
    return results
