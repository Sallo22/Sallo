"""Five independently trained checkpoints sharing the same numeric implementation."""

import argparse
import json
import threading
from collections import OrderedDict
from time import perf_counter

from core.model import Model, ROOT, features, starter_lessons, train, words

HERE = ROOT / "app"
NAMES = {"text": "Текст", "materials": "Материалы", "code": "Код",
         "executor": "Исполнитель", "architect": "Архитектор"}
TARGET = dict(zip(NAMES, (0, 85000, 140000, 210000, 310000)))


def dataset(name):
    own = json.loads((HERE / "corpus" / f"{name}.json").read_text())
    return starter_lessons() + own if name == "text" else own


def fit(name, examples=(), previous=None, extra=()):
    lessons = dataset(name)
    by_id = {lesson["id"]: lesson for lesson in lessons}
    for label, phrase in extra:
        by_id[label]["questions"].append(phrase)
    vocabulary = {key for lesson in lessons for question in lesson["questions"] for key in features(question)}
    width = 26 if name == "text" else max(16, TARGET[name] // (len(vocabulary) + len(lessons) + 1))
    return train(examples, previous, lessons=lessons, width=width, seed=1711 + list(NAMES).index(name))


def prediction(name, model, prompt, skill="qa"):
    return model.predict(prompt, skill, anchor_fraction=0 if name in {"code", "materials", "architect", "executor"} else 0.2)


def checks(name, model):
    inputs = json.loads((HERE / "corpus/holdout.json").read_text())[name]
    if name == "text":
        for filename in ("holdout", "blind"):
            inputs += json.loads((ROOT / f"data/{filename}.json").read_text())
    results = []
    seen = set()
    for skill, prompt, expected in inputs:
        key = skill, tuple(words(prompt))
        if key in seen:
            continue
        seen.add(key)
        label = prediction(name, model, prompt, skill).label
        actual = model.responses[label]["topic"] if label else None
        results.append((prompt, expected, actual))
    return results


class Pool:
    def __init__(self, db, budget_mb):
        self.db = db
        self.cap = budget_mb * 1024 * 1024
        self.lock = threading.Lock()
        self.cache = OrderedDict()
        self.loaded = []
        self.peak = 0

    @staticmethod
    def size(model):
        return sum(a.nbytes for a in (*model.parameters, model.support, model.support_labels))

    def model(self, project, name):
        version = self.db.version(project, name)
        key = project if version else None, name, version
        with self.lock:
            if key not in self.cache:
                start = perf_counter()
                payload = self.db.checkpoint(version) if version else (HERE / f"models/{name}.npz").read_bytes()
                model = Model.load(payload)
                size = self.size(model)
                if size > self.cap:
                    raise ValueError(f"Для модели «{NAMES[name]}» недостаточно выделенной памяти.")
                while self.cache and sum(self.size(m) for m in self.cache.values()) + size > self.cap:
                    self.cache.popitem(last=False)
                self.cache[key] = model
                self.loaded.append((name, round((perf_counter() - start) * 1000, 2)))
                self.peak = max(self.peak, sum(self.size(m) for m in self.cache.values()))
            self.cache.move_to_end(key)
            return self.cache[key]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    for name in NAMES:
        path = HERE / f"models/{name}.npz"
        if args.check:
            model = Model.load(path.read_bytes())
        else:
            model, _ = fit(name)
            path.write_bytes(model.dump())
        outcomes = checks(name, model)
        misses = [row for row in outcomes if row[1] != row[2]]
        print(name, sum(a.size for a in model.parameters), model.fingerprint()[:12],
              f"{len(outcomes) - len(misses)}/{len(outcomes)}", misses)


if __name__ == "__main__":
    main()
