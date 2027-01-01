# PromptKit

A small native macOS menu-bar editor for drafts. Its primary shortcut rewrites the current text in place. You decide what to send.

## On this Mac

PromptKit 1.1 changes **Learning Coder**. Select the profile once and close the window. The menu-bar app keeps the selection and applies it on ⌃⌥P. Quit the previous version before launching a new build. macOS may ask you to renew Accessibility permission after moving or replacing the app.

For example, with `score = evaluate(model, X)` followed by “and this expects a trained model”, PromptKit keeps the code and rewrites the last line as “Does `evaluate` expect `model` to be trained before I pass it in?” If your draft still contains a previous version’s complete, unedited debugging paragraph, you can run the revised profile on that draft again.

## First use

1. Open your installed copy of **PromptKit**. The menu-bar icon looks like a text cursor. Press **⌃⌥O** to open the floating editor at any time.
2. Click **Enable in-place editing** in the lower right, then enable **PromptKit** in System Settings → Privacy & Security → Accessibility. If macOS asks for a relaunch, quit from the PromptKit menu and reopen the app. The editor is usable without that permission.
3. Try a disposable draft in TextEdit. For example, type “can you please translate good morning into Italian”, leave the insertion point in the text and press **⌃⌥P**. Review the changed draft. Press **⌃⌥Z** to restore it.
4. Select **ML Theory Tutor** from the menu bar or the profile selector before working through a proof. **General** is the initial profile. The last selection persists.

Nothing submits a message, simulates a keypress or automatically pastes a result. Only the explicit Copy action replaces your clipboard. With an unsupported editor, manually copy your draft, open the workspace, paste, optimize, copy and return.

## Shortcuts

| Scope | Default | Action |
|---|---|---|
| Global | ⌃⌥P | Rewrite only the selection, or the full focused draft when nothing is selected. Repeat after completion for another pass. During a rewrite the same shortcut cancels it. |
| Global | ⌃⌥Z | Undo the last in-place rewrite or its consecutive refinements in the same unchanged field. |
| Global | ⌃⌥O | Open or dismiss the workspace. Optionally bring the focused selection or draft into it under General settings. |
| Workspace | Return / ⇧Return | Optimize the draft / insert a new line. Return in the output edits the text normally. |
| Workspace | ⇧⌘C | Copy the complete edited output, close the window and return to the last application. |
| Workspace | ⌘R / ⌘E / ⌥⌘Z | Regenerate from the input / refine the current output / revert one version. |
| Workspace | Esc | Cancel, leave a secondary view or close. |
| Workspace | ⌘P / ⌘K / ⌘D | Choose a profile / open one-time context / compare the versions. |
| Workspace | ⌘Y / ⌘, / ⌘N | Search history / open settings / clear the workspace for a new draft. |

The nine actions in **Settings → Shortcuts** can be rebound. ⌃ means Control, ⌥ Option, ⌘ Command and ⇧ Shift. To change a binding, click it and press the new chord. Conflicts are reported without dropping a working registration.

## Working with drafts

- Keep the caret in the original field until the result arrives. A small indicator shows progress. Switching apps, moving the selection or editing the text can cancel insertion. **Review last rewrite** in the menu bar retrieves the latest result. **Recover original in workspace** opens the previous in-place source even if direct undo would be unsafe. Recovery is in memory and lasts until another in-place operation replaces it or the app quits.
- The workspace keeps the draft and output independently editable. **Compare** marks removed words in red in the draft and underlines additions in the output. It ignores word case and spacing. To apply a short refinement, press ⌘E, enter a direction such as “more concise” and press Return. Regeneration reuses context for the same draft. A new optimization clears one-time context on success.
- **Settings → Profiles** edits the eight defaults, creates profiles and imports UTF-8 Markdown, including `ML_THEORY_TUTOR.md` and `ML_CODING_TUTOR.md`. Import accepts multiple files and keeps their contents as instructions. **Save & use** commits edits and selects a profile. Save before switching. **Export** writes the instructions as Markdown. Reset restores a built-in profile in the editor for review.
- **Settings → General** controls startup at login, bringing focused text into the workspace and history. All three start off. History, when enabled, keeps up to 150 local input/output pairs and is searchable by draft, result or profile name. Turning it off stops new entries. Use **History → Clear all** to erase the saved entries.
- **Settings → Engine** selects On device, Instant or OpenAI API. The default works offline with the installed model. Instant handles common English requests without a model. Its rules can leave a clear request unchanged or apply only some custom instructions. Model results that fail preservation checks can fall back to those rules locally. A failed hosted request leaves the input untouched.
- **Learning Coder** rewrites the question around a snippet, keeping assumptions open. When a draft contains multiple code blocks, put your main question in the last prose section or select just the question. Fenced Markdown blocks are the most reliable way to preserve complex code. Short English assumptions and common calls can use Instant. **On device** also handles freer wording with the local model.
- Hosted processing requires a Keychain-stored API key and **Allow & enable**. It sends the draft or selection, active profile instructions, context, refinement and editing instructions to OpenAI each time you request a rewrite. Selecting either local engine revokes that authorization. Remove the key separately. See [architecture, privacy, billing and model selection](Architecture.md).

## Install or rebuild

The build targets Apple Silicon with macOS 13.3 or newer. This machine already has the verified model in `~/Library/Application Support/PromptKit/Model/Qwen3.gguf`. The app contains the native inference helper and libraries, so there is no server or environment to activate.

To build on another compatible Mac, install Apple’s command-line tools, then run these commands in the PromptKit source directory.

```sh
./build.sh
./Install\ Model.command
mkdir -p "$HOME/Applications"
ditto --norsrc --noextattr .build/PromptKit.app "$HOME/Applications/PromptKit.app"
open "$HOME/Applications/PromptKit.app"
```

Quit an older instance before replacing it. A fresh build fetches the pinned llama.cpp release and verifies its SHA-256. **Install Model.command** downloads and checks about 2.5 GB of [Qwen weights](https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF). These are separate from the source tree. The build uses local ad-hoc signing. It has no Developer ID notarization. Moving or rebuilding it may require re-authorizing Accessibility and Keychain. Use a consistent signing identity for repeated builds if available.

To uninstall, turn off login startup, remove the optional API key in Engine settings, quit, and remove the app and its Accessibility entry. Remove `~/Library/Application Support/PromptKit` only if you also want to erase the model, profiles and saved history. macOS preferences use the domain `local.promptkit.editor`.

## Verification

- `./test.sh` covers the deterministic engine, model validation, consent, simulated hosted streams, accessibility safety and shortcut assignment.
- `./test.sh --gui` adds a temporary workspace and a scratch text field confined to the test process. It does not grant Accessibility or edit another application.
- `./Tools/measure.sh` measures the local model and routing on two suites after building the app. `python3 Evaluation/timings.py` summarizes the raw measurements.
- [Performance, evidence and limitations](Report.md) summarizes the results. [Evaluation instructions](Evaluation/README.md) cover the offline benchmark, blinded response packets and scoring.

### Testing a different process

Use `./Tools/scratch.sh` to open a disposable native text field with no submit action or file storage. Keep PromptKit running and use the physical shortcuts on the scratch field. Test full-draft optimization, undo, selection-only editing and cancellation by typing. Quit the scratchpad with ⌘Q when done.

If **Settings → General** still says “Enable Accessibility” after granting permission, quit PromptKit and relaunch your installed copy. If you replaced an earlier ad-hoc build, remove the old entry in [macOS Accessibility settings](https://support.apple.com/guide/mac-help/mh43185/mac) and add the installed app again. A global shortcut is handled by macOS before text input. A test tool that injects keystrokes directly into a specific app may bypass that registration.
