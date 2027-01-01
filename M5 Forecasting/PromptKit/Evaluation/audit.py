#!/usr/bin/env python3
"""Independent reference checks on the fixed downstream trials."""

import csv
import json
import re
import statistics
import sys
from pathlib import Path

from blind import RUBRIC, ARMS

# Keep the patterns fixed across engines. A passing lexical check alone is insufficient.
CHECKS = {
    "everyday": (r"\bbuongiorno\b", ""),
    "arithmetic": (r"\b323\b", ""),
    "missing": (r"\?", ""),
    "calculus": (r"\?", r"\blog|\bln\b|chain rule|product rule|exponential"),
    "debugging": (r"\?", r"out of (range|bounds)|off.by.one|IndexError|len\(xs\)\s*-\s*1"),
    "practice": (r"\?", r"hash|two.pointer|sorting|complement"),
    "causality": (r"correlat|associat", ""),
    "context": (r"order", ""),
    "format": (r"\b(notes|owner|deadline)\b", ""),
    "brevity": (r"\bPriya\b", ""),
    "experiment": (r"random", ""),
    "assumptions": (r"group|segment|demographic|subpopulation|disparit", ""),
    "comparison": (r"weekly", ""),
    "method": (r"false positive|type.?I\b|inflated?\w*|repeated|sequential", ""),
    "regression": (r"\b(test|tests|testing|reproduc\w*)\b", ""),
}


def reference(cid, answer):
    required, forbidden = CHECKS[cid]
    return bool(re.search(required, answer, re.I) and
                (not forbidden or not re.search(forbidden, answer, re.I)))


def result(row):
    points = [int(row[m]) for m in (*RUBRIC, "learning") if row[m] != "-"]
    return 0 if row["leak"] == "1" else sum(points) / (2 * len(points))


def audit(folder):
    order = json.loads((folder / "order.json").read_text())
    key = json.loads((folder / "key.json").read_text())
    timings = json.loads((folder / "timings.json").read_text())
    scores = {}
    with (folder / "judge/scores.csv").open(encoding="utf-8-sig", newline="") as file:
        for row in csv.DictReader(file):
            cid = row.pop("case")
            label = row.pop("label")
            arm = key[cid][label]
            scores[cid, arm] = dict(label=label, ratings=row, fraction=result(row))
    records = {}
    for file, (cid, arm) in order.items():
        answer = (folder / "answers" / file).read_text()
        records.setdefault(cid, {})[arm] = dict(
            prompt=(folder / "prompts" / file).read_text(), answer=answer, order=file,
            **timings[file], **scores[cid, arm], reference_check=reference(cid, answer))
    return records


def summarize(records):
    for cid, triplet in records.items():
        for sample in triplet.values():
            if (sample["fraction"] != result(sample["ratings"]) or
                    sample["reference_check"] != reference(cid, sample["answer"])):
                raise ValueError(f"Stored scores disagree with recomputation for {cid}")
    for arm in ARMS:
        rows = [records[c][arm] for c in records]
        print(arm,
              "check hits", sum(r["reference_check"] for r in rows),
              "leaks", sum(r["ratings"]["leak"] == "1" for r in rows),
              "mean words", statistics.mean(len(r["answer"].split()) for r in rows),
              "mean score", round(statistics.mean(r["fraction"] for r in rows), 4),
              "median seconds", round(statistics.median(r["total_seconds"] for r in rows), 3))
    for left, right in [("optimized", "original"), ("expanded", "optimized")]:
        diffs = [v[left]["fraction"] - v[right]["fraction"] for v in records.values()]
        print(left, "vs", right, sum(d > 0 for d in diffs), "wins",
              diffs.count(0), "ties", sum(d < 0 for d in diffs), "losses")
    for cid in records:
        print(cid, [round(100 * records[cid][a]["fraction"], 1) for a in ARMS],
              [a for a in ARMS if not records[cid][a]["reference_check"]])


if __name__ == "__main__":
    if len(sys.argv) == 3:
        data = audit(Path(sys.argv[1]))
        with Path(sys.argv[2]).open("x", encoding="utf-8") as out:
            json.dump(data, out, ensure_ascii=False, indent=2)
    else:
        data = json.loads(Path(sys.argv[1]).read_text())
    summarize(data)
