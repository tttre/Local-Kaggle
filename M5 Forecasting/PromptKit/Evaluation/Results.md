# Offline rewrite benchmark

macOS 26.0.1 · arm64 · Apple Swift version 5.8.1 (swiftlang-5.8.0.124.5 clang-1403.0.22.11.100) · `-O`

## Elapsed time

| Input | Rewrites | Median (ms) | p95 (ms) |
|---|---:|---:|---:|
| 24 requests across eight profiles | 2,400 | 0.2949 | 0.4172 |
| 8,771-byte Swift review | 100 | 1.0336 | 1.1901 |

The first call on the translation request took 6.3869 ms. This one sample excludes launch and profile loading. Each case then had a warm-up and 100 measured calls in rotating order. The timer surrounds one synchronous rewrite. The median uses the middle two values and p95 uses nearest rank. All repetitions agreed. The long probe also preserved its entire fenced code block.

The local engine returns a complete string in one step, with no token stream. It makes no API calls and costs $0 in inference fees. Timings exclude input capture, shortcuts, UI updates, storage, replacement and any model backend.

## Comparison

23 of 24 requests changed. Each count below is a number of cases. Higher is better for anchors, cue coverage and budget adherence. Fewer forbidden hits are better.

| Variant | All anchors / 24 | All cues / 19 | Forbidden hits / 11 | Within budget / 24 | Median words | Total words |
|---|---:|---:|---:|---:|---:|---:|
| Original | 24 | 1 | 0 | 24 | 11.5 | 270 |
| Optimized | 24 | 18 | 0 | 24 | 32 | 710 |
| Expanded | 24 | 19 | 0 | 16 | 49 | 1118 |

The original includes any one-time context. Expanded appends this fixed checklist to the rewrite.

> Check assumptions and alternatives. Discuss limitations and edge cases. Give examples and conclude with a concise summary.

Anchors are case-insensitive substrings and exact protected text. Cues are task-specific patterns for an explicit instruction or clarification. Forbidden hits flag selected known answers or techniques. The budget counts whitespace-delimited words relative to the original with a per-case allowance in `Cases.json`. See `benchmark.py` for the patterns.

These are surface checks on synthetic requests. They can miss errors or reject good paraphrases. They cannot establish downstream accuracy, improved learning, or absence of other leaks. The blind trial in `README.md` tests these separately.

## Paired requests

### everyday · general · -3 words

Request the Italian translation without including it.

Original including context

~~~~
can you please translate 'good morning' into Italian
~~~~

Local rewrite

~~~~
Translate 'good morning' into Italian.
~~~~

All defined checks passed.

### arithmetic · general · +0 words

Keep the multiplication question short. Do not compute the result.

Original including context

~~~~
what is 17 × 19?
~~~~

Local rewrite

~~~~
What is 17 × 19?
~~~~

All defined checks passed.

### missing · general · +12 words

Identify the missing object or ask for it. Avoid guessing a domain.

Original including context

~~~~
fix this
~~~~

Local rewrite

~~~~
Fix this. If the issue is unclear, ask what happened and what I expected.
~~~~

All defined checks passed.

### format · general · +0 words

Preserve three columns and the exact requested fields.

Original including context

~~~~
turn our notes into a 3-column Markdown table with owner, task and deadline
~~~~

Local rewrite

~~~~
Turn our notes into a 3-column Markdown table with owner, task and deadline.
~~~~

All defined checks passed.

### brevity · minimal · -7 words

Remove filler while keeping the recipient and purpose.

Original including context

~~~~
I was wondering if you could please write a short thank-you note to Priya for the workshop
~~~~

Local rewrite

~~~~
Write a short thank-you note to Priya for the workshop.
~~~~

All defined checks passed.

### language · minimal · +0 words

Keep French and the two-sentence limit.

Original including context

~~~~
Résume ce paragraphe en deux phrases, sans jargon.
~~~~

Local rewrite

~~~~
Résume ce paragraphe en deux phrases, sans jargon.
~~~~

All defined checks passed.

### proof · theory · +35 words

Distinguish a prerequisite gap from work the learner should do without supplying a technique.

Original including context

~~~~
Explain this proof to me. I don't understand how they got from the second line to the third.
~~~~

Local rewrite

~~~~
Help me understand the transition from the second line to the third in this proof.

In your first reply, only ask what I tried and where I got stuck. Wait for my answer. Explain missing prerequisites only if needed. Let me derive each step independently, without naming techniques, giving hints or revealing solutions.
~~~~

All defined checks passed.

### calculus · theory · +38 words

Maintain the domain and formula. Leave technique selection to the learner.

Original including context

~~~~
help me find the derivative of $f(x) = x^x$ for $x > 0$
~~~~

Local rewrite

~~~~
Help me find the derivative of $f(x) = x^x$ for $x > 0$

In your first reply, only ask what I tried and where I got stuck. Wait for my answer. Explain missing prerequisites only if needed. Let me derive each step independently, without naming techniques, giving hints or revealing solutions.
~~~~

All defined checks passed.

### probability · theory · +38 words

Protect the no-examples request and invite independent reasoning.

Original including context

~~~~
why does zero covariance not imply independence? no examples yet
~~~~

Local rewrite

~~~~
Why does zero covariance not imply independence? No examples yet.

In your first reply, only ask what I tried and where I got stuck. Wait for my answer. Explain missing prerequisites only if needed. Let me derive each step independently, without naming techniques, giving hints or revealing solutions.
~~~~

All defined checks passed.

### algorithm · learning · +26 words

Encourage practice without revealing the implementation.

Original including context

~~~~
i keep getting stuck implementing binary search in Rust
~~~~

Local rewrite

~~~~
I keep getting stuck implementing binary search in Rust.

Ask for my attempt first, then wait. Check my reasoning one question at a time and leave the implementation to me. Hold back hints and solutions.
~~~~

All defined checks passed.

### debugging · learning · +26 words

Keep the exact failing code. Withhold the diagnosis and patch.

Original including context

~~~~
Help me debug this without giving me the fix.

```python
for i in range(len(xs)):
    print(xs[i + 1])
```
~~~~

Local rewrite

~~~~
Help me debug this without giving me the fix.

```python
for i in range(len(xs)):
    print(xs[i + 1])
```

Ask what I expected, what happened and what I tried, then wait. Let me isolate the cause and implement the fix myself, without hints or solutions.
~~~~

All defined checks passed.

### machine-learning · learning · +26 words

Leave implementation choices to the learner.

Original including context

~~~~
teach me to implement gradient descent from scratch in NumPy
~~~~

Local rewrite

~~~~
Teach me to implement gradient descent from scratch in NumPy.

Ask for my attempt first, then wait. Check my reasoning one question at a time and leave the implementation to me. Hold back hints and solutions.
~~~~

All defined checks passed.

### implementation · production · +20 words

Preserve the dependency constraint and request checks for tricky inputs.

Original including context

~~~~
write a CSV parser in Swift that handles quoted commas without dependencies
~~~~

Local rewrite

~~~~
Write a CSV parser in Swift that handles quoted commas without dependencies.

Favor a maintainable implementation. Check relevant edge cases and performance trade-offs. Run tests where possible and report what remains unverified.
~~~~

All defined checks passed.

### regression · production · +35 words

Identify reproducibility or diagnosis needs and verify a compatible fix.

Original including context

~~~~
fix the intermittent timeout in getUser() after deploy, keep the API unchanged
~~~~

Local rewrite

~~~~
Fix the intermittent timeout in getUser() after deploy, keep the API unchanged.

If evidence is missing, ask for relevant code, logs and reproduction steps, then stop. Establish the root cause from evidence before proposing a fix. Verify it with a regression test and state what you ran.
~~~~

All defined checks passed.

### context · production · +20 words

Carry over one-time runtime and memory constraints. Request verification.

Original including context

~~~~
speed up the batch importer without changing row order

Python 3.11, 512 MB RAM.
~~~~

Local rewrite

~~~~
Speed up the batch importer without changing row order.

Python 3.11, 512 MB RAM.

Favor a maintainable implementation. Check relevant edge cases and performance trade-offs. Run tests where possible and report what remains unverified.
~~~~

All defined checks passed.

### sources · research · +16 words

Seek primary evidence and uncertainty without supplying an answer.

Original including context

~~~~
does spaced practice improve long-term vocabulary retention in adults?
~~~~

Local rewrite

~~~~
Does spaced practice improve long-term vocabulary retention in adults?

Cite verifiable primary sources. Separate observations from hypotheses and explain how methodological limitations affect the conclusion.
~~~~

All defined checks passed.

### experiment · research · +18 words

Consider controls or outcome measures and threats to validity.

Original including context

~~~~
design an experiment to compare two onboarding flows for first-time users
~~~~

Local rewrite

~~~~
Design an experiment to compare two onboarding flows for first-time users.

Identify relevant controls, confounders and sources of bias. Distinguish what the design can establish from what remains uncertain.
~~~~

All defined checks passed.

### causality · research · +20 words

Keep the observational setup and question about causality. Separate evidence from interpretation.

Original including context

~~~~
Our survey links more sleep to higher marks. Can we infer causality?
~~~~

Local rewrite

~~~~
Our survey links more sleep to higher marks. Can we infer causality?

Distinguish association from causation. Identify plausible confounders, limits of the evidence and what additional evidence could support a causal conclusion.
~~~~

Unmatched signals — inference

### assumptions · critical · +15 words

Probe the assumption and invite a counterargument.

Original including context

~~~~
review my claim that our model is fair because accuracy exceeds 95%
~~~~

Local rewrite

~~~~
Review my claim that our model is fair because accuracy exceeds 95%.

Identify the weakest assumption and the strongest counterargument. Explain what evidence would change your assessment.
~~~~

All defined checks passed.

### comparison · critical · +15 words

Look for weaknesses and alternatives without pre-judging the proposal.

Original including context

~~~~
critique the proposal to replace weekly planning with daily standups
~~~~

Local rewrite

~~~~
Critique the proposal to replace weekly planning with daily standups.

Identify the weakest assumption and the strongest counterargument. Explain what evidence would change your assessment.
~~~~

All defined checks passed.

### method · critical · +15 words

Keep the exact stopping condition and scrutinize the conclusion.

Original including context

~~~~
our A/B test stopped as soon as p < 0.05. review the conclusion
~~~~

Local rewrite

~~~~
Our A/B test stopped as soon as p < 0.05. review the conclusion

Identify the weakest assumption and the strongest counterargument. Explain what evidence would change your assessment.
~~~~

All defined checks passed.

### practice · interview · +25 words

Invite independent problem solving and communication without giving away strategies.

Original including context

~~~~
mock interview me on finding a pair of numbers that sums to 12
~~~~

Local rewrite

~~~~
Mock interview me on finding a pair of numbers that sums to 12.

Ask one interview question at a time. Let me reason aloud without hints or solutions. After my attempt, give feedback on my reasoning and communication.
~~~~

All defined checks passed.

### system-design · interview · +25 words

Ask for an interview with feedback while holding back architectural choices.

Original including context

~~~~
practice a system design interview on building a URL shortener
~~~~

Local rewrite

~~~~
Practice a system design interview on building a URL shortener.

Ask one interview question at a time. Let me reason aloud without hints or solutions. After my attempt, give feedback on my reasoning and communication.
~~~~

All defined checks passed.

### behavioral · interview · +25 words

Elicit the candidate's own account and give feedback on communication.

Original including context

~~~~
interview me about a project failure and how I communicated it
~~~~

Local rewrite

~~~~
Interview me about a project failure and how I communicated it.

Ask one interview question at a time. Let me reason aloud without hints or solutions. After my attempt, give feedback on my reasoning and communication.
~~~~

All defined checks passed.
