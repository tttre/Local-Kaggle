"""Print median and nearest-rank p95 for the raw on-device benchmark data."""
from pathlib import Path
import json
import math
from statistics import median

folder = Path(__file__).resolve().parent
def cases(name):
    return json.loads((folder/name).read_text())

for source in ('Inference.json', 'AdditionalResults.json', 'Combined', 'BusyInference.json', 'BusyAdditional.json'):
    groups = [cases('Inference.json'), cases('AdditionalResults.json')] if source == 'Combined' else [cases(source)]
    rows = sum(groups, [])
    model_groups = [[row for row in group if row["engine"] != "Instant"] for group in groups]
    neural = sum(model_groups, [])
    warm = sum([g[1:] for g in model_groups], [])
    local = [row for row in rows if row["engine"] == "Instant"]
    print(source, len(rows), "requests,", sum(r["engine"] == "Rejected" for r in rows), "conservative fallbacks")
    for label, sample in (("All", rows), ("Instant route", local), ("Model", neural), ("Warm model", warm)):
        if not sample:
            continue
        print(f"{label:<15} n={len(sample):2}", end="")
        for column in ("first_ms","total_ms"):
            times = sorted(row[column] for row in sample)
            print(f"  {column}: {median(times):.3f} / {times[math.ceil(len(sample)*.95)-1]:.3f}", end="")
        print()
    if neural:
        print("First model call (ms):", round(neural[0]["first_ms"]), round(neural[0]["total_ms"]))
