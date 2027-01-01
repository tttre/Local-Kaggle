import AppKit
import ServiceManagement
import UniformTypeIdentifiers

extension Workspace {
    private func newPage(_ title: String) -> Canvas {
        page?.removeFromSuperview()
        editor.isHidden = true
        recording = nil
        screen = title
        let p = root.put(Canvas(), 1, 1, 646, 530)
        page = p
        p.button("", 14, 13, 34, 32, icon: "chevron.left", tip: "Back to editor") { [unowned self] in self.showEditor() }
        p.label(title, 57, 18, 230, 24, font: type(17,.semibold))
        p.button("Done", 550, 13, 72, 32, kind: .outline) { [unowned self] in self.showEditor() }
        p.rule(58)
        settingsMessage = p.label("", 24, 494, 598, 32, font: type(12), color: muted)
        return p
    }
    func message(_ text: String, error: Bool = false) {
        settingsMessage.stringValue = text
        settingsMessage.textColor = error ? accent : muted
    }
    func settingsPage(_ tab: String = "General") {
        guard !running else { return }
        let p = newPage("Settings")
        screen = tab
        for (i, name) in ["General","Profiles","Shortcuts","Engine"].enumerated() {
            let x = CGFloat(16 + i*107)
            p.button(name, x, 67, 100, 32, kind: name == tab ? .bare : .quiet) { [unowned self] in self.settingsPage(name) }
            if name == tab { p.put(Canvas(), x+10, 105, 80, 2).paint(ink) }
        }
        p.rule(107)
        switch tab {
        case "General":
            p.caption("IN-PLACE EDITING", 25, 134)
            let allowed = AXIsProcessTrusted()
            p.label(allowed ? "Accessibility enabled" : "Enable Accessibility to edit focused text", 25, 163, 431, 23, font: type(15,.medium))
            p.button("Open Settings ↗", 477, 155, 144, 34, kind: .outline) { [unowned self] in self.onAccess?() }
            p.label("Press \(keys.label(.optimizeInPlace)) to rewrite the selected text or full draft. Press \(keys.label(.undoInPlace)) to undo.\nPromptKit never submits your draft. Review it before you send.", 25, 199, 596, 50, color: muted)
            p.rule(254, x: 24)
            let bring = library.prefs.bool(forKey: "bringDraft")
            toggle(p, "Bring the focused draft into the workspace with \(keys.label(.workspace))", 269, bring) { [unowned self] in
                self.library.prefs.set(!bring, forKey: "bringDraft")
            }
            toggle(p, "Keep the last 150 rewrites on this Mac", 319, library.remember) { [unowned self] in
                self.library.remember.toggle()
            }
            p.label("History includes inputs and outputs in a local file. Clear it in History.", 25, 362, 593, color: muted)
            let enabled = SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval
            toggle(p, "Open at login", 402, enabled) {
                if enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
            }
            if SMAppService.mainApp.status == .requiresApproval { message("Allow PromptKit under System Settings → General → Login Items.") }
            else { message("PromptKit stays in the menu bar when you close the workspace.") }
        case "Shortcuts":
            p.caption("GLOBAL", 25, 133)
            p.caption("WORKSPACE", 334, 133)
            let all = ActionKey.allCases
            for (index, key) in all.enumerated() {
                let x: CGFloat = key.global ? 25 : 334
                let y = CGFloat(162 + (key.global ? index : index-3)*49)
                p.label(key.title, x, y+7, 160)
                p.button(keys.label(key), x+159, y, 122, 32, kind: .outline) { [unowned self] in
                    self.recording = key
                    self.message("Press a new shortcut for “\(key.title)”. Press Esc to cancel.")
                }
            }
            p.rule(469, x: 24)
            p.button("Restore defaults", 24, 331, 146, 33, kind: .outline) { [unowned self] in self.shortcutResult(self.keys.reset()) }
            message("Click a shortcut to change it. Use ⌘ or ⌃ with a letter.")
        case "Engine": engineSettings(p)
        default: profileSettings(p)
        }
    }
    private func toggle(_ p: Canvas, _ title: String, _ y: CGFloat, _ enabled: Bool, _ change: @escaping () throws -> Void) {
        p.label(title, 25, y+9, 508, font: type(14))
        p.button(enabled ? "On" : "Off", 551, y, 70, 33, kind: enabled ? .solid : .outline, tip: title) { [unowned self] in
            do { try change(); self.settingsPage() }
            catch { self.message(error.localizedDescription, error: true) }
        }.setAccessibilityLabel(title + (enabled ? ", on" : ", off"))
    }
    func shortcutResult(_ issue: String?) {
        settingsPage("Shortcuts")
        if let issue = issue { message(issue, error: true) }
        else { message("Shortcuts saved."); onChange?() }
    }
    private func engineSettings(_ p: Canvas) {
        let local = LocalWorker.installed ? "Qwen3 4B and fast local rules. The model unloads after two idle minutes." : "Model missing. Run Install Model.command or use Instant."
        for (i, tuple) in [(Engine.hybrid, local), (.instant, "Offline rules for common English requests. Custom profiles may be partial.")].enumerated() {
            let y = CGFloat(132 + i*81)
            p.label(tuple.0.rawValue, 25, y, 200, font: type(15,.medium))
            p.label(tuple.1, 25, y+24, 444, 43, color: muted)
            let selected = library.mode == tuple.0
            p.button(selected ? "Selected" : "Use", 506, y+5, 115, 32, kind: selected ? .solid : .outline) { [unowned self] in
                self.library.mode = tuple.0
                self.onChange?()
                self.settingsPage("Engine")
            }
        }
        p.rule(289, x: 24)
        p.label("OpenAI API    ·    GPT-5.4 mini", 25, 309, 440, font: type(15, .medium))
        let active = library.mode == .cloud
        p.label(active ? "Enabled" : "Optional", 505, 311, 113, font: mono(), color: active ? accent : muted, align: .right)
        p.label("When enabled, each rewrite sends the draft or selection, profile instructions, context and refinement to OpenAI. API billing applies. Switch to a local engine to revoke access.", 25, 341, 595, 54, color: muted)
        let key = NSSecureTextField()
        let saved = Cloud.hasKey
        p.lineField(key, saved ? "Key saved in Keychain • paste to update" : "API key • saved in macOS Keychain", 24, 397, 417)
        p.button(active ? "Update key" : "Allow & enable", 458, 397, 163, 34, kind: .outline) { [unowned self] in
            do {
                if !key.stringValue.isEmpty { try Cloud.saveKey(key.stringValue); key.stringValue = "" }
                guard Cloud.hasKey else { throw RewriteError("Enter an OpenAI API key first.") }
                self.library.prefs.set(true, forKey: "openai-permission-v1")
                self.library.mode = .cloud
                self.onChange?()
                self.settingsPage("Engine")
            } catch { self.message(error.localizedDescription, error: true) }
        }
        if saved {
            p.button("Remove key", 16, 444, 107, kind: .danger) { [unowned self] in
                do {
                    if active { self.library.mode = .hybrid }
                    try Cloud.removeKey()
                    self.onChange?()
                    self.settingsPage("Engine")
                } catch { self.message(error.localizedDescription, error: true) }
            }
        }
        message(active ? "External processing is enabled for both shortcuts and workspace rewrites." : "Local engines never send drafts to an external service.")
    }

    private func profileSettings(_ p: Canvas) {
        let profile = editingProfile ?? library.active
        editingProfile = nil
        let list = p.put(NSScrollView(), 17, 126, 196, 305)
        list.drawsBackground = false
        list.hasVerticalScroller = true
        list.autohidesScrollers = true
        let names = Canvas(frame: NSRect(x: 0, y: 0, width: 180, height: 36 * library.profiles.count))
        for (i, existing) in library.profiles.enumerated() {
            let button = names.button(existing.name, 0, CGFloat(36*i), 178, 32, kind: existing.id == profile.id ? .outline : .quiet) { [unowned self] in
                self.editingProfile = existing
                self.settingsPage("Profiles")
            }
            button.leftAlign = true
            button.toolTip = existing.name
        }
        list.documentView = names
        if let index = library.profiles.firstIndex(where: { $0.id == profile.id }) {
            names.scrollToVisible(NSRect(x: 0, y: CGFloat(36*index), width: 170, height: 32))
        }
        p.button("New", 20, 444, 83, 34, icon: "plus", kind: .outline) { [unowned self] in
            self.editingProfile = Profile(id: UUID().uuidString, name: "", instructions: "")
            self.settingsPage("Profiles")
            self.window.makeFirstResponder(self.profileName)
        }
        p.button("Import", 111, 444, 88, 34, kind: .outline) { [unowned self] in self.importMarkdown() }
        p.put(Canvas(), 220, 128, 1, 350).paint(edge)
        profileName = NSTextField()
        p.lineField(profileName, "Profile name", 240, 126, 382)
        profileName.stringValue = profile.name
        p.caption("OPTIMIZATION INSTRUCTIONS", 241, 183, 350)
        instructions = TextArea("Tell PromptKit how to optimize your drafts…", size: 14)
        p.put(instructions, 241, 209, 378, 213)
        instructions.edit.set(profile.instructions)
        p.rule(431, x: 240, width: 382)
        let draft: () -> Profile = { [unowned self] in Profile(id: profile.id, name: self.profileName.stringValue.trimmingCharacters(in: .whitespacesAndNewlines), instructions: self.instructions.edit.string) }
        p.button("Export", 232, 444, 76, 34, kind: .quiet) { [unowned self] in self.exportMarkdown(draft()) }
        if let original = Profile.defaults.first(where: { $0.id == profile.id }) {
            p.button("Reset", 315, 444, 68, 34, kind: .quiet) { [unowned self] in
                self.profileName.stringValue = original.name
                self.instructions.edit.set(original.instructions)
                self.message("Default instructions restored in the editor. Save to apply.")
            }
        } else if library.profiles.contains(where: { $0.id == profile.id }) {
            p.button("Delete", 315, 444, 68, 34, kind: .danger) { [unowned self] in
                guard self.confirm("Delete “\(profile.name)”?", action: "Delete") else { return }
                do { try self.library.remove(profile.id); self.onChange?(); self.settingsPage("Profiles") }
                catch { self.message(error.localizedDescription, error: true) }
            }
        }
        p.button("Save & use", 492, 444, 130, 34, kind: .solid) { [unowned self] in
            do {
                try self.library.save(draft())
                self.onChange?()
                self.settingsPage("Profiles")
                self.message("Saved and selected “\(self.library.active.name)”.")
            } catch { self.message(error.localizedDescription, error: true) }
        }
        message("Use Save & use before switching profiles. Import and export support Markdown.")
    }
    private func importMarkdown() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText, .plainText]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        do {
            for url in panel.urls {
                let text = try String(contentsOf: url, encoding: .utf8)
                let base = url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ")
                var name = base, suffix = 1
                while library.profiles.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                    suffix += 1
                    name = base + " \(suffix)"
                }
                try library.save(Profile(id: UUID().uuidString, name: name, instructions: text))
            }
            onChange?()
            settingsPage("Profiles")
            message("Imported \(panel.urls.count) Markdown profile(s). Review the instructions before using them.")
        } catch { message(error.localizedDescription, error: true) }
    }
    private func exportMarkdown(_ profile: Profile) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = profile.name.replacingOccurrences(of: "/", with: "-") + ".md"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try profile.instructions.write(to: url, atomically: true, encoding: .utf8); message("Exported Markdown.") }
        catch { message(error.localizedDescription, error: true) }
    }
    private func confirm(_ question: String, action: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = question
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: action)
        return alert.runModal() == .alertSecondButtonReturn
    }
    func historyPage() {
        guard !running else { return }
        let p = newPage("History")
        search = NSTextField()
        search.delegate = self
        p.lineField(search, "Search drafts, prompts or profiles", 24, 79, 470)
        p.button("Clear all", 510, 79, 111, 34, kind: .outline) { [unowned self] in
            guard !self.library.entries.isEmpty, self.confirm("Erase all saved prompts on this Mac?", action: "Clear history") else { return }
            do { try self.library.clearHistory(); self.historyPage() } catch { self.message(error.localizedDescription, error: true) }
        }
        historyList = p.put(NSScrollView(), 20, 132, 605, 338)
        historyList.drawsBackground = false
        historyList.hasVerticalScroller = true
        historyList.autohidesScrollers = true
        p.rule(480)
        message(library.remember ? "Select a rewrite to reopen it. Up to 150 entries are kept on this Mac." : "History is off. Enable it in General settings to keep future rewrites.")
        renderHistory()
        window.makeFirstResponder(search)
    }
    func controlTextDidChange(_ obj: Notification) { if obj.object as? NSTextField === search { renderHistory() } }
    func renderHistory() {
        let entries = library.entries.filter { $0.matches(search.stringValue) }
        let list = Canvas(frame: NSRect(x: 0, y: 0, width: 585, height: max(330, 79*entries.count)))
        if entries.isEmpty {
            list.label(search.stringValue.isEmpty ? "No saved rewrites" : "No matching rewrites", 30, 126, 535, font: type(16,.medium), align: .center)
            if !library.remember {
                list.button("Enable history", 220, 165, 145, 33, kind: .outline) { [unowned self] in
                    self.library.remember = true
                    self.historyPage()
                }
            }
        }
        for (i, entry) in entries.enumerated() {
            let y = CGFloat(79*i)
            let date = DateFormatter.localizedString(from: entry.date, dateStyle: .short, timeStyle: .short)
            list.label(entry.profile + "   ·   " + date, 7, y+9, 560, font: mono(), color: muted)
            let row = list.button(entry.draft.replacingOccurrences(of: "\n", with: " "), 0, y+30, 578, 35, tip: String(entry.prompt.prefix(450))) { [unowned self] in self.load(entry.draft, result: entry.prompt) }
            row.leftAlign = true
            row.pointSize = 14
            list.rule(y+77)
        }
        historyList.documentView = list
    }
}
