# PromptKit validation and limits

## Learning Coder 1.1

The old profile always used rules and could treat an error metric as a reported failure. It added debugging directions while leaving the learner’s actual question untouched. The revised profile extracts the question before or after recognizable code. It can turn a tentative statement into a question about the named call and keep the code in its original position. Freer questions can use the local model.

The [regression suite](Tests/LearningTests.swift) passed 59 checks. A separate [20-draft local run](Evaluation/Learning.swift) took **0.99 s median and 2.48 s p95** including a cold model start. Six drafts used the direct route. Four of the 14 model rewrites fell back to local rules. Detected code survived verbatim in every case. The multiline call with the training assumption took 12 ms on the first pass and **0.61 ms median, 1.24 ms p95** over 100 warm repetitions. These figures exclude the receiving editor and shortcut. The workspace and isolated text-field tests passed. No downstream quality score was measured for this revision.

This small set includes development examples. The model can still add an unintended interpretation. For example, one edit described an empty `[]` as an empty slice without knowing the programming language. Check the wording before sending. Use Markdown fences around complex code.

### Installed 1.1 verification

The Desktop app matched the packaged executable and passed macOS code-signature verification. Learning Coder stayed selected. The installed workspace preserved the multiline snippet, including blank lines, and replaced the trailing assumption with “Does `cross_val_score` expect `model` to be trained before I pass it in?” in 8.9 ms. A second draft used Qwen and produced “Will this operation modify the original list?” in 2.09 seconds.

With the installed helper, the 20-draft suite measured **1.13 s median and 2.74 s p95**. One cold start took 18.99 seconds. Four model candidates triggered the fallback. The direct multiline rewrite took 0.53 ms median and 0.71 ms p95 over 100 warm repetitions. These are local engine times. Both macOS and the app confirmed Accessibility after the permission was renewed for the new build.

The user pressed **⌃⌥P** in a second app containing a disposable, compact version of the example. I verified in the same field that the code was unchanged, the final line matched the question above, and no debugging instructions were appended. The separate app had no submission action. This test covers a native macOS text view. Individual web editors may behave differently.

## Original 1.0 evaluation

The measurements and in-place permission check below predate the Learning Coder change. First use can take longer while the helper loads the model and initializes Metal. The app gives immediate progress feedback and holds candidate text until validation finishes.

### Latency on this Mac

Apple M2, arm64, macOS 26.0.1, Swift 5.8.1 release builds. Timings use a monotonic clock around routing, local work and result checks, including helper startup on its first request. Each suite started a separate helper. The timer excludes activation, Accessibility calls, rendering, history and the target app. Medians average the middle pair for even samples. The 95th percentile uses nearest rank, so it is the maximum for small groups.

| Request set | n | Median completion | p95 completion |
|---|---:|---:|---:|
| [Eight profiles](Evaluation/Inference.json) with 15 direct rule passes and 9 model calls | 24 | 1.15 ms | 6.01 s |
| [Rough requests, refinements and stress cases](Evaluation/AdditionalResults.json) | 10 | 1.78 s | 6.69 s |
| All rewrites pooled | 34 | 0.86 s | 6.12 s |
| Model calls only, including two cold starts | 19 | 3.32 s | 6.69 s |
| Model calls with the worker already loaded | 17 | 3.04 s | 6.12 s |
| [Warm rule engine alone](Evaluation/Results.md) | 2,400 | 0.295 ms | 0.417 ms |

For all 19 model calls, the first token arrived in a median **0.47 s**, p95 **4.65 s**. Thirteen arrived within a second. Warm first-token times were 0.46 s median and 2.20 s p95. The two cold rewrites took 6.01 and 6.69 seconds to finish. A separate run overlapping compilation had a **25.32 s** cold outlier. Both [busy run](Evaluation/BusyInference.json) and [additional run](Evaluation/BusyAdditional.json) are retained. The same 34 final prompts were produced in both runs. An installed-app smoke test took 18.56 seconds for a first Qwen rewrite and 8.5 ms for a subsequent simple translation request using the rules. To overlap loading with typing, the app now starts loading Qwen on opening a model-eligible workspace. The same class-notes draft took 2.49 seconds in the final installed app with preloading and contained only the revised request. Those two individual observations do not isolate the effect of preloading. The worker unloads after two idle minutes. Instant is available when predictable speed matters more than flexible rewriting.

Reproduce with `./Tools/measure.sh` followed by `python3 Evaluation/timings.py` in the source folder. The raw records label a rejected candidate “Rejected” and store the actual fallback prompt. Six of nineteen model candidates fell back, including an instruction override that made Qwen return a numerical answer. None of that candidate reached the draft. Unseen requests can still defeat the checks. No live hosted request was authorized, timed or billed. These engine measurements precede a final filter for trailing assistant replies and the workspace preload. All 34 recorded final prompts passed the updated checks. The timing script starts the helper on demand, as in a cold in-place invocation.

### Effectiveness

The development benchmark covered mathematics, coding, debugging, evidence review, experiment design, interview practice and simple tasks. The final hybrid run preserved every required literal or keyword in 23 of 24 cases. The mismatch replaced “marks” with “grades”. The 11 cases with listed answer or technique traps had no matches in their final prompts. These checks cannot establish full semantic equivalence.

The [label-blinded development trials](Evaluation/Downstream.md) generated 54 downstream answers. In the ten-case hybrid trial, rewrites scored higher than the original seven times, tied once and scored lower twice. Adding the generic checklist beat the short rewrite twice, tied twice and lost six times. Both updated learning prompts held back solutions in the first reply. This evidence favored short instructions and a clear pause for the learner.

The trial exposed fabricated records, unsupported citations and new assumptions. Later guards request missing source material and reject some scope changes. The recorded trial precedes those guards. Qwen served as both a rewriter and a receiving model. A separate coding assistant scored randomized answers, with deterministic reference checks. There was no independent human panel or long-term retention study. The samples are small, overlap development examples and do not establish gains on other models.

### Desktop checks

- All three default global shortcuts registered on this keyboard layout. A temporary workspace verified editing, comparison, context, refinement, reversion, storage, consent and profile selection. The hosted stream parser and failure paths were tested offline.
- A real AppKit scratch field passed full-draft replacement, Unicode selection handling, repeated replacement, original recovery and refusal after typing or focus loss. Mock tests also cover secure metadata, stale callbacks and uncertain writes.
- The scratch test was deliberately confined to its own process. macOS initially displayed an enabled permission for a build that PromptKit could not use. After removing and re-adding the installed app, PromptKit confirmed Accessibility access. The automation channel delivered test keystrokes directly to the scratch field, bypassing global shortcuts. The user then pressed the physical **⌃⌥P** in a separate disposable AppKit process. I verified that “can you please translate good morning into Italian” became “Translate good morning into Italian.” in the same focused field. The separate-process test covered full-draft replacement. Selection, undo and stale-edit protections were verified in the single-process native harness and mock tests. Real chat editors and login startup remain untested. ChatGPT, Codex, Claude, Gemini, Perplexity, Cursor and VS Code can expose different Accessibility behavior across versions. Rich web editors, multi-selection and fields without reliable text and range information can require manual use. No browser extension is installed.
- macOS has no atomic conditional Accessibility write. A tiny race remains between the last reread and the write. Do not edit the target while waiting. If a field rejects an edit or switches focus, check it and use the menu-bar recovery options. A current in-memory recovery is lost on quit. See [architecture and operating costs](Architecture.md).
