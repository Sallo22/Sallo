"""Measure cold and warm subtitle requests through the packaged JS runtime."""

import json
import subprocess
from pathlib import Path
from statistics import median

root = Path(__file__).resolve().parents[1]
table = {}
modes = ["solo", "serial", "parallel"]
for scene in (2, 3):
    data = {mode: [] for mode in modes}
    for trial in range(15):
        for mode in modes[trial % 3:] + modes[:trial % 3]:
            cmd = ["node", "Tests/LocalRuntime.cjs", "bench", str(scene), mode]
            data[mode].append(json.loads(subprocess.check_output(cmd, cwd=root)))
    table[scene] = {}
    for mode, results in data.items():
        table[scene][mode] = {
            "cold_ms": round(median(row["times"][0] for row in results), 2),
            "warm_ms": round(median(row["times"][1] for row in results), 2),
            "cold_range_ms": [round(func(row["times"][0] for row in results), 2) for func in (min, max)],
            "load_ms": round(median(row["load"] for row in results), 2),
            "peak_rss_mib": round(max(row["maxRSS"] for row in results), 2),
            "peak_model_mib": round(max(row["weights"] for row in results), 2),
            "quality": min(row["quality"] for row in results),
        }
print(json.dumps({"trials_per_mode_and_scene": 15, "scenes": table}, indent=2))
