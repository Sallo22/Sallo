import json
from hashlib import sha256
from pathlib import Path

import numpy as np

from app.models import NAMES, checks, fit

out = Path(__file__).resolve().parents[1] / "App/Client/models"
out.mkdir(parents=True, exist_ok=True)
manifest = {}
for name in NAMES:
    model, _ = fit(name)
    outcomes = checks(name, model)
    arrays = [np.asarray(item, dtype="<f4") for item in model.parameters]
    weights = b"".join(item.tobytes() for item in arrays)
    support = []
    for vector, label in zip(model.support, model.support_labels):
        active = vector.nonzero()[0]
        support.append([int(label), active.tolist(), vector[active].tolist()])
    meta = {
        "schema": 1, "width": model.hidden_bias.size, "labels": model.labels, "vocabulary": model.vocabulary,
        "responses": model.responses, "support": support, "checks": [[query, expected] for query, expected, _ in outcomes],
        "validation": [[query, expected, actual] for query, expected, actual in outcomes],
    }
    binary = out / (name + ".f32")
    metadata = out / (name + ".json")
    binary.write_bytes(weights)
    metadata.write_text(json.dumps(meta, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    manifest[name] = {"parameters": len(weights) // 4, "sha256": sha256(weights).hexdigest(),
                      "checks": [sum(expected == actual for _, expected, actual in outcomes), len(outcomes)]}
(out / "manifest.json").write_text(json.dumps({"schema": 1, "models": manifest}, indent=2) + "\n")
print(json.dumps(manifest, indent=2))
