# How the answers changed

## What was measured

Each synthetic request went to a local Qwen3-4B-Instruct-2507 model in three forms. The original request included any one-time context. The optimized prompt came from PromptKit. The expanded prompt added the same 17-word checklist to every rewrite. This tests the effect of generic extra instructions. It cannot isolate the effect of prompt length alone.

We used greedy decoding with a fresh conversation per request, in shuffled order. The downstream system message was “Respond directly in at most 90 words.” The model sometimes exceeded that target. Responses were preserved in full. The local helper reused shared prompt prefixes and made no external requests. Inference fees were $0.

The coding assistant scored answers under randomized A/B/C labels against the [fixed rubric](README.md#scoring-rubric) before revealing the arm assignments. This is one automated review. A human reviewer did not independently verify those ratings. The reviewer knew the design, and answer style can reveal a condition. Separately, [deterministic checks](audit.py) looked for known answers, selected risk phrases and relevant terms. A technique or exact-bug disclosure in a learning case zeroed the entire rubric score for that item. Read the scores as development feedback on these examples.

## First pass with Instant

Eight cases covered translation, arithmetic, missing input, calculus, coding practice, an interview, causal inference and a production timeout. The [24 recorded responses](RuleTrial.json) show what motivated the subsequent changes to the rules. This first pass predates those changes.

| Input | Mean rubric score | Reference hits | Learning leaks | Mean answer words |
|---|---:|---:|---:|---:|
| Original | 50.0% | 3 of 8 | 3 of 3 | 44.9 |
| Instant | 73.4% | 6 of 8 | 1 of 3 | 33.6 |
| Expanded | 49.0% | 6 of 8 | 2 of 3 | 61.8 |

Instant won 3 comparisons, tied 4 and lost 1 against the original. Extra instructions won none, tied 2 and lost 6 against Instant. The two short factual answers were correct under all conditions. Their expanded versions added needless explanation.

Three observations drove the next pass.

- The tutor rewrite included a request to preserve independent reasoning. The receiving model still named a decisive technique in calculus. The revised prompt asks for a first attempt and an explicit pause.
- Asking for a verified fix without supplying the code led the model to invent a Redis diagnosis. This still passed a term check for testing. The revised Instant prompt asks for evidence before proposing a cause.
- A request for missing information can be effective without ending in a question mark. The automated test missed that. The term checks and rubric cover different failure modes.

## Second pass with On device

The next experiment used [30 responses](HybridTrial.json) to ten requests. Calculus, learning-oriented debugging and the timeout used the revised Instant rules. Formatting notes, batch imports, experimental design, causal inference, model fairness, meeting structure and test methodology used Qwen rewrites. Qwen also produced the downstream responses. The rubric and reference checks were applied separately from the model.

| Input | Mean rubric score | Reference hits | Learning leaks | Mean answer words |
|---|---:|---:|---:|---:|
| Original | 47.5% | 6 of 10 | 2 of 2 | 64.1 |
| On device | 76.8% | 10 of 10 | 0 of 2 | 59.7 |
| Expanded | 63.3% | 9 of 10 | 1 of 2 | 70.0 |

On device won 7 comparisons, tied 1 and lost 2 against the original. The expanded version won 2, tied 2 and lost 6 against On device. For both learning tasks, the receiving model asked about the learner’s attempt and stopped. The timeout answer requested code, logs and steps to reproduce. These first-turn improvements warrant further testing over complete learning sessions.

| Case | What the answers revealed |
|---|---|
| Causal inference | The rewrite asked for primary sources. The response added an unsupported attribution and overgeneralized about the study design. The original was stronger. |
| Meeting structure | The rewrite narrowed a critique into a request for arguments against the proposal. The answer became one-sided and offered an unsupported study reference. |
| Formatting notes | All three answers fabricated sample records where the user had supplied no notes. All passed the header keyword check. The tie is a failure for all three. |
| Experiment | The rewrite proposed specific metrics and demographics without being asked. A more detailed downstream design earned points even though the prompt changed scope. |
| Batch import | The rewrite risked reversing the roles by asking the assistant to share existing code. The answer still recognized that the code was missing. |

The two scope changes in experimental design and batch import prompted additional output checks in [Engine.swift](../Sources/Engine.swift). The recorded development trial retains the earlier prompts. It does not establish the effect of those later changes.

## Interpretation

Use short prompts for straightforward tasks. For tutoring, a clear instruction to ask about the learner’s attempt and wait was more useful here than a general preference for independent reasoning. Where a model lacks essential information, tell it to request that information first. Review source claims and newly added constraints before accepting a rewrite.

Across the two passes, the expanded arm produced longer answers and usually failed to improve the rubric score. Some additions conflicted with the intended task. These small samples overlap and informed development. Their results do not support a general claim about all models, long-term learning or the accuracy of deployment-specific answers.
