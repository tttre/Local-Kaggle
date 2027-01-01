#!/usr/bin/env python3
"""Build a release-mode local rewrite benchmark. No network or application access."""

import json
import math
import os
import platform
import re
import statistics
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
CASES = json.loads((ROOT / "Cases.json").read_text(encoding="utf-8"))
# A length control for testing whether generic elaboration helps. Never added by the app.
EXTRA = ("Check assumptions and alternatives. Discuss limitations and edge cases. "
         "Give examples and conclude with a concise summary.")
# These tests look for surface cues, not semantic correctness. Keep them fixed across variants.
CUES = {
    "clarify": r"clarif|specify|missing|provide|ask|\[.+?\]|\bwhat\b",
    "prerequisite": r"prerequisite|background|prior knowledge|foundation",
    "independence": r"independent|my own|myself|my (attempt|approach|reasoning)|let me|for me to|"
                    r"hold back|withhold|without (giving|solving|revealing|providing)|"
                    r"before (giving|showing|offering)|don['’]t (give|solve|reveal)",
    "verify": r"\btest(s|ing)?\b|verif|check|benchmark|measur|validate",
    "boundary": r"boundary|edge case|corner case|failure mode|invalid input",
    "diagnose": r"reproduc|diagnos|isolate|root cause|trace|debug|investigate",
    "evidence": r"primary|original (stud|paper)|peer.reviewed|cite|citation",
    "limits": r"uncertain|limitation|confound|bias|validity|weakness|caveat",
    "design": r"control|outcome|metric|randomi[sz]|sample size|measure|endpoint",
    "inference": r"hypothes|interpret|inference|assumption|speculation|observations?",
    "challenge": r"challenge|assumption|flaw|weakness|weakest|error|gap|counterexample",
    "alternatives": r"counter.?argument|counterexample|alternative|opposing|objection|rebuttal",
    "communication": r"articulate|think aloud|explain (my|the)|communicat(e |ion)|feedback|"
                     r"talk (through|me)|justify|reasoning|trade.off",
}


def run():
    with tempfile.TemporaryDirectory(prefix="promptkit-eval-") as folder:
        exe = Path(folder) / "measure"
        subprocess.run(["swiftc", "-O", "-module-cache-path", os.getenv("SWIFT_MODULE_CACHE_PATH", str(Path(folder) / "cache")),
                        str(ROOT.parent / "Sources/LocalEngine.swift"), str(ROOT / "Measure.swift"),
                        "-o", str(exe)], check=True)
        return json.loads(subprocess.check_output([str(exe), str(ROOT / "Cases.json")]))


def variants(case, output):
    # Information supplied by a human is also available to the original arm.
    original = case["input"] + ("\n\n" + case["context"] if case.get("context") else "")
    return {"original": original, "optimized": output, "expanded": output + "\n\n" + EXTRA}


def missing(case, text):
    absent = [s for s in case.get("retain", []) if s.casefold() not in text.casefold()]
    absent += [s for s in case.get("exact", []) if s not in text]
    unseen = [s for s in case.get("signals", []) if not re.search(CUES[s], text, re.I)]
    leaked = [s for s in case.get("avoid", []) if s.casefold() in text.casefold()]
    return absent, unseen, leaked


def ms(ns):
    return f"{ns / 1e6:.4f}"


def timing(label, values):
    p95 = sorted(values)[math.ceil(.95 * len(values)) - 1]
    return f"| {label} | {len(values):,} | {ms(statistics.median(values))} | {ms(p95)} |"


def summarize(name, texts):
    anchors = signals = leaks = budgets = 0
    count = []
    for case, text in zip(CASES, texts):
        absent, unseen, leaked = missing(case, text)
        anchors += not absent
        signals += bool(case.get("signals")) and not unseen
        leaks += bool(leaked)
        words = len(text.split())
        count.append(words)
        budgets += words <= len(variants(case, "")["original"].split()) + case["extra"]
    return (f"| {name} | {anchors} | {signals} | {leaks} | {budgets} | "
            f"{statistics.median(count):g} | {sum(count)} |")


def details(case, output):
    original = variants(case, output)["original"]
    absent, unseen, leaked = missing(case, output)
    issues = []
    for title, values in [("Missing anchors", absent), ("Unmatched signals", unseen),
                          ("Forbidden strings", leaked)]:
        if values:
            issues.append(title + " — " + ", ".join(values))
    delta = len(output.split()) - len(original.split())
    if delta > case["extra"]:
        issues.append(f"Over word allowance by {delta - case['extra']}")
    return [
        f"### {case['id']} · {case['profile']} · {delta:+d} words", "",
        case["goal"], "", "Original including context", "", "~~~~", original, "~~~~", "",
        "Local rewrite", "", "~~~~", output, "~~~~", "", *(issues or ["All defined checks passed."]), ""
    ]


def main():
    measured = run()
    samples = measured["samples"]
    assert len(CASES) == len(samples) and all(s["output"].strip() for s in samples)
    ordinary = [n for sample in samples for n in sample["nanoseconds"]]
    swift = subprocess.check_output(["swiftc", "--version"], text=True).splitlines()[0]
    contexts = [variants(c, s["output"]) for c, s in zip(CASES, samples)]
    n_signals = sum(bool(c.get("signals")) for c in CASES)
    n_avoid = sum(bool(c.get("avoid")) for c in CASES)
    changed = sum(v["original"] != v["optimized"] for v in contexts)
    lines = [
        "# Offline rewrite benchmark", "",
        f"macOS {platform.mac_ver()[0]} · {platform.machine()} · {swift} · `-O`", "",
        "## Elapsed time", "",
        "| Input | Rewrites | Median (ms) | p95 (ms) |", "|---|---:|---:|---:|",
        timing(f"{len(samples)} requests across eight profiles", ordinary),
        timing(f"{measured['longInputBytes']:,}-byte Swift review", measured["longTimings"]),
        "", f"The first call on the translation request took {ms(measured['firstCall'])} ms. "
        "This one sample excludes launch and profile loading. Each case then had a warm-up and "
        "100 measured calls in rotating order. The timer surrounds one synchronous rewrite. "
        "The median uses the middle two values and p95 uses nearest rank. All repetitions agreed. "
        "The long probe also preserved its entire fenced code block.", "",
        "The local engine returns a complete string in one step, with no token stream. It makes "
        "no API calls and costs $0 in inference fees. Timings exclude input capture, shortcuts, "
        "UI updates, storage, replacement and any model backend.", "",
        "## Comparison", "",
        f"{changed} of {len(samples)} requests changed. Each count below is a number of cases. "
        "Higher is better for anchors, cue coverage and budget adherence. Fewer forbidden hits are better.", "",
        f"| Variant | All anchors / {len(samples)} | All cues / {n_signals} | Forbidden hits / {n_avoid} "
        f"| Within budget / {len(samples)} | Median words | Total words |",
        "|---|---:|---:|---:|---:|---:|---:|",
        *[summarize(key.title(), [v[key] for v in contexts]) for key in contexts[0]], "",
        "The original includes any one-time context. Expanded appends this fixed checklist to the rewrite.", "",
        "> " + EXTRA, "",
        "Anchors are case-insensitive substrings and exact protected text. Cues are task-specific "
        "patterns for an explicit instruction or clarification. Forbidden hits flag selected known answers "
        "or techniques. The budget counts whitespace-delimited words relative to the original with "
        "a per-case allowance in `Cases.json`. See `benchmark.py` for the patterns.", "",
        "These are surface checks on synthetic requests. They can miss errors or reject good paraphrases. "
        "They cannot establish downstream accuracy, improved learning, or absence of other leaks. "
        "The blind trial in `README.md` tests these separately.", "",
        "## Paired requests", "",
    ]
    for case, sample in zip(CASES, samples):
        lines += details(case, sample["output"])
    (ROOT / "Results.md").write_text("\n".join(lines), encoding="utf-8")
    print("\n".join(lines[:22]))


if __name__ == "__main__":
    main()
