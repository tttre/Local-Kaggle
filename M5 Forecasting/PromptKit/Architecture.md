# How PromptKit handles a draft

**On device** is the default. Both local modes work without a subscription or per-request API fees. The app never switches to hosted inference automatically.

## In-place editing

A native Swift/AppKit menu-bar process registers global shortcuts. It can leave the original editor focused while showing progress. Login startup is reversible through Apple’s [SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice).

On invocation, [the Accessibility bridge](Sources/Accessibility.swift) checks the focused control’s role, security flags and [writable attributes](https://developer.apple.com/documentation/applicationservices/1459972-axuielementisattributesettable). It reads the full field locally to verify the edit. Only the selected fragment goes to the optimizer when a selection exists. Otherwise it uses the draft. It never walks the conversation tree, simulates submission or uses the clipboard for in-place edits.

The bridge watches for changes during generation, then rechecks the app, window, field, selection and exact UTF-16 text before writing. It verifies the result and retains one undo in memory. Accessibility checks and [writes](https://developer.apple.com/documentation/applicationservices/1460434-axuielementsetattributevalue) are separate calls. A last-instant edit can race the write. Security and change detection also depend on accurate host metadata and notifications.

Browser and Electron editors vary. PromptKit leaves [Electron’s manual accessibility switch](https://www.electronjs.org/docs/latest/tutorial/accessibility) alone. Clipboard automation risks pasting into the wrong field, and browser extensions add site permissions and editor-specific maintenance. Unsupported controls fall back to manual editing in the floating workspace.

## Choosing an engine

- **Instant** applies predictable English-language rules for common objectives and refinements. Clear drafts may stay unchanged. Imported profiles can exceed what these rules recognize.
- **On device** uses [routing rules](Sources/Engine.swift) to keep many simple requests, theory and interview exercises, and selected debugging tasks on Instant. Custom instructions, added context and second passes can use [Qwen3-4B-Instruct-2507](https://huggingface.co/Qwen/Qwen3-4B-Instruct-2507). This gives more flexible rewriting at the cost of model startup, memory and compute.
- **Learning Coder** uses [CodingDraft](Sources/LocalEngine.swift) to separate the last prose section from Markdown blocks and recognizable bare code. It keeps surrounding slices intact and passes only the editable section and a call name, when unambiguous, to the rewrite model. Profile, one-time context and refinement still accompany it. Simple assumptions get an immediate, open question. More flexible requests go through model validation, with local fallback if the edit is rejected. Unfenced code detection is heuristic. Complex programs are safest in fences. The validator cannot guarantee semantic equivalence.
- **OpenAI API** offers a hosted alternative for complex instructions. To minimize delay, PromptKit streams GPT-5.4 mini responses with reasoning effort set to `none`. Network and provider latency vary. No live hosted benchmark was run.

The Apple Silicon helper uses [Unsloth’s quantized GGUF](https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF) of about 2.5 GB and [llama.cpp b13885](https://github.com/ggml-org/llama.cpp/releases/tag/b13885) with Metal. The libraries target macOS 13.3 or later. Apple’s [Foundation Models](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel) would avoid a separate model download, but the on-device API requires macOS 26 and Apple Intelligence availability. The build machine’s macOS 13.3 SDK lacks that framework.

Opening the workspace with a model-eligible profile starts loading the local weights while you type. This preparation reads no draft and a silent login launch skips it. The [worker](Tools/LocalModel.c) streams over anonymous pipes, reuses matching token prefixes in memory and exits after two idle minutes. Its 8,192-token context includes examples, profile and draft. Output is capped at 2,048 tokens or the remaining space. Streaming feeds progress. The app checks a complete rewrite before insertion. These checks catch some answers and damaged literals, but can miss changed meaning or leaked hints. Review before sending. See [evaluation methods and results](Evaluation/README.md).

## Privacy and operating cost

Profiles and up to 150 optional history entries are plain JSON in a user-only directory. History starts off. The API key lives separately in macOS Keychain.

Choosing **Settings → Engine → Allow & enable** authorizes [the client](Sources/Cloud.swift) to send the draft or selection, editing instructions, active profile text, context and refinement to OpenAI’s Responses API on each rewrite. It disables tools, redirects and response storage. Switching to a local mode clears authorization. Even with `store: false`, standard [abuse-monitoring logs](https://developers.openai.com/api/docs/guides/your-data/) may retain content for up to 30 days, with exceptions.

Use a project key from the [API quickstart](https://developers.openai.com/api/docs/quickstart/). [ChatGPT and API billing](https://help.openai.com/en/articles/9039756-managing-billing-for-chatgpt-and-the-api-platform) are separate. Eligible Pro and Business subscribers can claim [API credits](https://help.openai.com/en/articles/20001626-api-credits-benefit-for-eligible-chatgpt-subscriptions) for a linked organization. Verify the grant and project access before use.

The [Codex SDK](https://developers.openai.com/codex/sdk/) and [`codex exec`](https://developers.openai.com/codex/noninteractive/) support agent automation. Launching a coding agent with workspace context introduces unnecessary access and overhead for a tool-free rewrite. PromptKit never borrows session credentials.

[GPT-5.4 mini standard rates](https://developers.openai.com/api/docs/models/gpt-5.4-mini/) per million tokens are $0.75 for input, $0.075 for cached input and $4.50 for output. With 600 uncached input tokens including instructions and 150 output tokens, the estimate is **$0.001125 per rewrite** or **$1.125 per 1,000** before credits. [Hosted prefix caching](https://developers.openai.com/api/docs/guides/prompt-caching/) depends on eligibility and an exact match. The estimate assumes no discount.
