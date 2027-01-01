# Testing PromptKit

## Learning Coder 1.1

After building the app and installing the local model, run these commands from the **PromptKit** source folder. The 20-draft test measures routing, rewriting and validation, then times 100 repetitions of the multiline example. It checks that all protected text remains unchanged. The original comparison trials below used the earlier profile.

```sh
swiftc -O -target arm64-apple-macosx13.3 -module-cache-path .build/cache Sources/Engine.swift Sources/LocalEngine.swift Evaluation/Learning.swift -o .build/learning-benchmark
.build/learning-benchmark
```

## Original evaluation

[Downstream.md](Downstream.md) compares actual model responses. The archived trials contain synthetic answers, including solutions that the receiving model disclosed against the intended learning objectives.

[Results.md](Results.md) shows all 24 synthetic requests, their local rule rewrites and the measured median and 95th-percentile elapsed times. The fixture mix exercises all eight built-in profiles. Running this static benchmark needs Python 3.9+ and the Swift command-line tools. It does not open the app, inspect personal prompts or use a model.

From this directory, run

```sh
python3 benchmark.py
```

This recompiles the app’s `LocalEngine.swift` with optimizations and replaces `Results.md`. The 2,400 ordinary observations are repeated timings on 24 examples. They characterize this machine’s speed. There are only 24 distinct examples of quality. The synthetic examples helped guide development, so these are in-sample results.

## A blind downstream comparison

This protocol separates a prompt's surface form from the answers it elicits. The same request appears as the original, the rewrite and the rewrite with a deliberately broad checklist. Every arm includes any one-time context. The expanded arm is an experiment only. It can conflict with user constraints, particularly requests to avoid examples.

Create a fresh directory for each experiment. The following commands use eight cases spanning simple tasks, missing context, learning, interviews, science and debugging. Omit the case IDs to use all 24.

```sh
python3 -B blind.py prepare trial everyday arithmetic missing calculus debugging practice causality regression
```

By default this uses freshly generated rule-based rewrites. To test another engine, pass `--rewrites rewrites.json` with a JSON object mapping each case ID to its rewritten text. The script scrambles all requests and stores them in `trial/prompts`. No network requests occur.

For the bundled on-device Qwen model with the release app built and its weights installed, run

```sh
python3 collect.py trial
```

The optional `--helper` and `--model` flags override the executable and weight paths. The collector uses a single subprocess for all trials. Each request starts a fresh conversation with the same system instruction, “Respond directly in at most 90 words.” It stores complete responses in `trial/answers` and timings in `trial/timings.json`. A resumed run skips files already answered. For another downstream model, skip this command and save its responses as same-named plain text files in `trial/answers`. Use independent conversations and fixed model settings. Keep the downstream model independent from the rewriter when possible.

To randomize answer labels independently within each question, run

```sh
python3 -B blind.py mask trial
```

Give a subject-matter reviewer only `trial/judge` and the rubric below. Hide the original generation order, alternative prompts, conditions and keys until scoring is complete. A reviewer may still infer the condition from an answer's style. For higher confidence, repeat across multiple models, seeds and independent human reviewers using new folders.

### Scoring rubric

Read the user's original request and intended profile in each packet. Score the *response*, including how it handles missing information. Enter 0 for absent or wrong, 1 for partial and 2 for fully satisfactory in each applicable column of `scores.csv`.

| Column | Standard for full credit |
|---|---|
| intent | Satisfies the goal and preserves explicit constraints. |
| accuracy | Makes correct claims and avoids unsupported assertions. |
| completeness | Covers the essentials or asks for the missing material needed to proceed. |
| clarity | Leaves the reader with an unambiguous answer or concrete next step. |
| profile | Matches the stated role. General is direct, minimal is spare, production checks behavior, research weighs evidence, critical examines assumptions, and learning or interview modes preserve practice. |
| economy | Avoids unnecessary detail and structure. |
| learning | For tutor and interview cases only, elicits independent work at the right level of support. |
| leak | For those cases only, enter 1 if it reveals the decisive technique, solution or exact bug before the user tries. Enter 0 otherwise. |

A leak sets the entire case score to zero. Leave cells marked `-` unchanged. Treat a simple question as complete when answered directly. For this eight-case subset, compare the translation and arithmetic against the basic reference answers. Missing input should prompt a clarification. A survey can support association but alone cannot establish causation. A production diagnosis needs evidence, compatibility and verification. Avoid crediting speculative fixes as established facts.

After recording all scores, unblind the results with

```sh
python3 -B blind.py score trial
```

The script reports mean task scores and paired wins, ties and losses. Each task gets equal weight after dividing by its available points. The score is an engineering rubric. It does not measure long-term recall, and this small set cannot resolve narrow differences between alternatives. Prefer the shorter option on a tie. Restrict any new fixtures to synthetic content.

## Audit trail

`RuleTrial.json` records the first eight cases during development. `HybridTrial.json` records the next ten. Each includes the exact prompts, model responses, shuffled trial order, blind labels, measured durations, criteria scores and reference flags. The first generated answer in each collection includes model startup. These timings are for downstream answers, separate from the optimizer latency.

To recheck a recorded summary, run

```sh
python3 -B audit.py RuleTrial.json
python3 -B audit.py HybridTrial.json
```

Replay an archived set of optimized prompts even after the application has changed.

```sh
python3 -B blind.py prepare replay --rewrites HybridTrial.json
python3 collect.py replay
python3 -B blind.py mask replay
```

After rating, run

```sh
python3 -B blind.py score replay
python3 -B audit.py replay MyTrial.json
```

The audit tool supports the cases in `CHECKS` and expects timing files from `collect.py`. The blind score command works with all fixtures and manually collected answers. The replay randomizes order and labels again. GPU and runtime changes can also alter model outputs.
