#!/usr/bin/env python3
"""Prepare, blind and score user-supplied downstream answers. No model calls."""

import argparse
import csv
import json
import random
from pathlib import Path

from benchmark import CASES, run, variants

RNG = random.SystemRandom()
ARMS = ("original", "optimized", "expanded")
RUBRIC = ("intent", "accuracy", "completeness", "clarity", "profile", "economy")
LEARNING = ("learning", "theory", "interview")


def prepare(folder, selected, rewrites=None):
    if rewrites:
        generated = json.loads(rewrites.read_text(encoding="utf-8"))
        selected = selected or list(generated)
    else:
        generated = {c["id"]: s["output"] for c, s in zip(CASES, run()["samples"])}
    tasks = [case for case in CASES if not selected or case["id"] in selected]
    if selected and set(selected) != {c["id"] for c in tasks}:
        raise SystemExit("Choose case IDs from Cases.json.")
    queue = []
    for case in tasks:
        output = generated.get(case["id"])
        if isinstance(output, dict):
            output = output["optimized"]["prompt"]
        if not isinstance(output, str) or not output.strip():
            raise SystemExit("Missing rewrite for " + case["id"])
        for arm, prompt in variants(case, output).items():
            queue.append((case["id"], arm, prompt))
    RNG.shuffle(queue)
    folder.mkdir(mode=0o700, parents=True, exist_ok=False)
    (folder / "prompts").mkdir()
    (folder / "answers").mkdir()
    key = {}
    for number, (case_id, arm, prompt) in enumerate(queue, 1):
        filename = f"{number:03d}.txt"
        key[filename] = [case_id, arm]
        (folder / "prompts" / filename).write_text(prompt, encoding="utf-8")
    (folder / "order.json").write_text(json.dumps(key), encoding="utf-8")
    print(f"Ready for {len(queue)} separate answers. Preserve filenames in answers/.")


def mask(folder):
    key = json.loads((folder / "order.json").read_text(encoding="utf-8"))
    answers = {}
    for filename, (case_id, arm) in key.items():
        path = folder / "answers" / filename
        if not path.exists() or not path.read_text(encoding="utf-8").strip():
            raise SystemExit(f"Missing or empty answer in {path}")
        answers.setdefault(case_id, []).append((arm, path.read_text(encoding="utf-8")))

    judge = folder / "judge"
    judge.mkdir(exist_ok=False)
    mapping = {}
    with (judge / "scores.csv").open("w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(["case", "label", *RUBRIC, "learning", "leak"])
        for case in CASES:
            cid = case["id"]
            if cid not in answers:
                continue
            RNG.shuffle(answers[cid])
            original = variants(case, "")["original"]
            entries = [cid, "Profile — " + case["profile"], "Original request", original]
            mapping[cid] = {}
            for label, (arm, response) in zip("ABC", answers[cid]):
                mapping[cid][label] = arm
                entries += ["=" * 40 + " " + label, response]
                extra = ["", ""] if case["profile"] in LEARNING else ["-", "-"]
                writer.writerow([cid, label, *([""] * len(RUBRIC)), *extra])
            (judge / (cid + ".txt")).write_text("\n\n".join(entries), encoding="utf-8")
    (folder / "key.json").write_text(json.dumps(mapping), encoding="utf-8")
    print("Give the judge only judge/ and the rubric. Keep both keys private.")


def score(folder):
    key = json.loads((folder / "key.json").read_text(encoding="utf-8"))
    profiles = {case["id"]: case["profile"] for case in CASES}
    ratings = {cid: {} for cid in key}
    leaks = {arm: 0 for arm in ARMS}
    with (folder / "judge/scores.csv").open(newline="", encoding="utf-8-sig") as f:
        for row in csv.DictReader(f):
            cid = row["case"]
            arm = key[cid][row["label"]]
            learning = profiles[cid] in LEARNING
            metrics = RUBRIC + (("learning",) if learning else ())
            if arm in ratings[cid] or any(row[m] not in ("0", "1", "2") for m in metrics):
                raise SystemExit(f"Check duplicate or incomplete scores for {cid} {row['label']}.")
            if learning and row["leak"] not in ("0", "1"):
                raise SystemExit(f"Missing leak flag on {cid} {row['label']}.")
            leak = learning and row["leak"] == "1"
            leaks[arm] += leak
            ratings[cid][arm] = 0 if leak else sum(int(row[m]) for m in metrics) / (2 * len(metrics))
    if any(set(values) != set(ARMS) for values in ratings.values()):
        raise SystemExit("Missing answer ratings.")
    for arm in ARMS:
        mean = sum(v[arm] for v in ratings.values()) / len(ratings)
        print(f"{arm:10}  mean {mean:.1%}  learning leaks {leaks[arm]}")
    for left, right in [("optimized", "original"), ("expanded", "optimized")]:
        delta = [v[left] - v[right] for v in ratings.values()]
        print(f"{left} vs {right} — {sum(d > 0 for d in delta)} wins, "
              f"{delta.count(0)} ties, {sum(d < 0 for d in delta)} losses")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["prepare", "mask", "score"])
    parser.add_argument("folder", type=Path)
    parser.add_argument("cases", nargs="*", help="Optional IDs for the prepare phase")
    parser.add_argument("--rewrites", type=Path, help="Optional saved trial or JSON map from IDs to rewrites")
    args = parser.parse_args()
    if args.action == "prepare":
        prepare(args.folder, args.cases, args.rewrites)
    elif args.action == "mask":
        mask(args.folder)
    else:
        score(args.folder)
