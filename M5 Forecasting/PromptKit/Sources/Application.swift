import AppKit

final class MenuAction: NSMenuItem {
    let run: () -> Void
    init(_ label: String, _ callback: @escaping () -> Void) {
        run = callback
        super.init(title: label, action: #selector(click), keyEquivalent: "")
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc func click() { run() }
}

@main final class Application: NSObject, NSApplicationDelegate {
    private let keys = Shortcuts()
    private let library = Library()
    private let bridge = DraftBridge()
    private let worker = LocalWorker()
    private let hud = Indicator()
    private lazy var ui = Workspace(library, keys)
    private var status: NSStatusItem!
    private var job: Task<Void, Never>?
    private var generation = 0
    private var last: Entry?
    private var monitor: Any?
    private var external = false
    static func main() {
        signal(SIGPIPE, SIG_IGN)
        let app = NSApplication.shared
        if let id = Bundle.main.bundleIdentifier,
           let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0.processIdentifier != getpid() }) {
            other.activate(options: [.activateIgnoringOtherApps])
            return
        }
        app.setActivationPolicy(.accessory)
        let delegate = Application()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        setupEditMenu()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "text.cursor", accessibilityDescription: "PromptKit")
        if status.button?.image == nil { status.button?.title = "P" }
        ui.onRun = { [unowned self] request in self.run(request, draft: nil) }
        ui.onCopy = { [unowned self] value in
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            if pasteboard.setString(value, forType: .string) {
                self.ui.hide()
                self.hud.show("Prompt copied")
            } else { self.ui.notify("Couldn’t copy to the clipboard.", error: true) }
        }
        ui.onCancel = { [unowned self] in self.cancel() }
        ui.onDismiss = { [unowned self] in self.ui.hide() }
        ui.onChange = { [unowned self] in
            if self.library.mode != .hybrid { self.worker.stop() }
            self.menu()
            self.ui.update()
        }
        ui.onAccess = { [unowned self] in self.requestAccess() }
        keys.onAction = { [weak self] key in self?.global(key) }
        let problem = keys.start()
        menu()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if let self = self, self.intercept(event) { return nil }
            return event
        }
        if !library.prefs.bool(forKey: "launched") || problem != nil || library.warning != nil {
            library.prefs.set(true, forKey: "launched")
            ui.show()
            prepareLocalModel()
            if let error = problem ?? library.warning { ui.notify(error, error: true) }
        }
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        if status != nil && ui.window.isVisible && !ui.running {
            ui.notify()
            if ui.screen == "General" { ui.settingsPage() }
        }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openEditor()
        return true
    }
    func applicationWillTerminate(_ notification: Notification) {
        job?.cancel()
        worker.stop()
        library.flush()
    }

    private func setupEditMenu() {
        let main = NSMenu()
        let root = main.addItem(withTitle: "PromptKit", action: nil, keyEquivalent: "")
        let app = NSMenu()
        root.submenu = app
        app.addItem(withTitle: "Quit PromptKit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu()
        main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        for (label, action, key) in [("Undo","undo:","z"),("Redo","redo:","Z"),("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle: label, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        NSApp.mainMenu = main
    }

    private func menu() {
        let menu = NSMenu()
        let header = NSMenuItem(title: "PromptKit   ·   " + library.mode.rawValue, action: nil, keyEquivalent: "")
        menu.addItem(header)
        menu.addItem(MenuAction("Open workspace      " + keys.label(.workspace)) { [unowned self] in self.openEditor() })
        let profiles = menu.addItem(withTitle: library.active.name, action: nil, keyEquivalent: "")
        profiles.submenu = NSMenu()
        for profile in library.profiles {
            let entry = MenuAction(profile.name) { [unowned self] in
                guard self.job == nil else { return }
                self.library.select(profile.id)
                self.ui.notify()
                self.menu()
            }
            entry.state = profile.id == library.active.id ? .on : .off
            profiles.submenu?.addItem(entry)
        }
        menu.addItem(.separator())
        if job != nil { menu.addItem(MenuAction("Cancel rewrite") { [unowned self] in self.cancel() }) }
        if let latest = last {
            menu.addItem(MenuAction("Review last rewrite") { [unowned self] in
                self.openEditor()
                self.ui.load(latest.draft, result: latest.prompt)
            })
        }
        if let original = bridge.recoveryText {
            menu.addItem(MenuAction("Recover original in workspace") { [unowned self] in
                self.openEditor()
                self.ui.load(original)
            })
        }
        menu.addItem(MenuAction("History…") { [unowned self] in self.openEditor(); self.ui.historyPage() })
        menu.addItem(MenuAction("Settings…") { [unowned self] in self.openEditor(); self.ui.settingsPage() })
        if !AXIsProcessTrusted() {
            menu.addItem(MenuAction("Enable in-place editing…") { [unowned self] in self.requestAccess() })
        }
        menu.addItem(.separator())
        menu.addItem(MenuAction("Quit PromptKit") { NSApp.terminate(nil) })
        status.menu = menu
        status.button?.toolTip = "PromptKit  ·  " + library.active.name + "  ·  " + keys.label(.optimizeInPlace)
    }

    private func requestAccess() {
        if !AXIsProcessTrusted() {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
            _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        ui.hide()
    }
    private func prepareLocalModel() {
        guard library.mode == .hybrid else { return }
        let profile = library.active
        if Profile.defaults.contains(profile) && ["theory","interview","minimal"].contains(profile.id) { return }
        worker.prepare()
    }
    private func openEditor() {
        if job != nil { cancel() }
        ui.showEditor()
        ui.show()
        prepareLocalModel()
    }
    private func intercept(_ event: NSEvent) -> Bool {
        guard event.window === ui.window, NSApp.modalWindow == nil, ui.window.attachedSheet == nil else { return false }
        if let key = ui.recording {
            if event.keyCode == 53 { ui.settingsPage("Shortcuts") }
            else if !event.isARepeat { ui.shortcutResult(keys.set(key, event: event)) }
            return true
        }
        if (ui.window.firstResponder as? NSTextView)?.hasMarkedText() == true { return false }
        if let key = keys.match(event) {
            if key == .close { ui.act(key); return true }
            guard ui.page == nil else { return false }
            if key == .optimize && event.keyCode == 36 {
                if ui.window.firstResponder === ui.output.edit { return false }
                if ui.refinement.currentEditor() != nil { ui.applyRefinement(); return true }
            }
            ui.act(key)
            return true
        }
        if event.modifierFlags.intersection([.command,.shift,.option,.control]) == .command {
            switch event.charactersIgnoringModifiers {
            case "w": ui.hide()
            case ",": ui.settingsPage()
            case "y": ui.historyPage()
            case "p" where ui.page == nil: ui.profilesMenu()
            case "k" where ui.page == nil: ui.toggleContext()
            case "d" where ui.page == nil && !ui.running: ui.setComparison(!ui.isComparing)
            case "n" where ui.page == nil && !ui.running: ui.load("")
            default: return false
            }
            return true
        }
        return false
    }

    private func global(_ key: ActionKey) {
        if ui.recording != nil { ui.shortcutResult("Already assigned to “\(key.title)”."); return }
        guard NSApp.modalWindow == nil, ui.window.attachedSheet == nil else { return }
        if key == .workspace {
            if ui.window.isKeyWindow { ui.hide(); return }
            if job != nil { cancel() }
            var source: String?
            if library.prefs.bool(forKey: "bringDraft") {
                source = try? bridge.capture().text
                bridge.cancel()
            }
            openEditor()
            if let source = source { ui.load(source) }
            return
        }
        if ui.window.isKeyWindow {
            if ui.page == nil { ui.act(key == .undoInPlace ? .revert : .optimize) }
            return
        }
        if job != nil { cancel(); return }
        if key == .undoInPlace {
            do { try bridge.undo(); hud.show("Original restored"); menu() }
            catch { hud.show(error.localizedDescription) }
            return
        }
        do {
            let draft = try bridge.capture()
            run(Rewrite(text: draft.text, profile: library.active, repeated: draft.repeated), draft: draft)
        } catch DraftError.protected { hud.show("Secure input is protected") }
        catch DraftError.empty { hud.show("Type or select a draft first") }
        catch DraftError.changed { hud.show(DraftError.changed.localizedDescription) }
        catch {
            openEditor()
            ui.notify(error.localizedDescription, error: true)
            if !AXIsProcessTrusted() { ui.notify() }
        }
    }

    private func cancel() {
        guard let task = job else { return }
        generation += 1
        job = nil
        task.cancel()
        bridge.cancel()
        if external { hud.show("Rewrite cancelled") } else { ui.busy(false, message: "Cancelled") }
        menu()
    }

    private func run(_ request: Rewrite, draft: Draft?) {
        guard job == nil else { return }
        generation += 1
        let id = generation, mode = library.mode, authorized = library.authorized
        external = draft != nil
        let initial = mode == .cloud ? "Rewriting with OpenAI…" : "Optimizing on device…"
        if let draft = draft { hud.show(initial, at: draft.anchor, lasting: true) }
        else { ui.busy(true, message: initial) }
        let worker = self.worker
        job = Task { @MainActor in
            let result = await Self.process(request, mode: mode, authorized: authorized, worker: worker) { [weak self] count in
                guard count == 1 || count % 10 == 0 else { return }
                DispatchQueue.main.async {
                    guard let self = self, self.generation == id, self.job != nil else { return }
                    let message = initial + "  " + (count == 1 ? "•" : String(count))
                    if let draft = draft { self.hud.show(message, at: draft.anchor, lasting: true) }
                    else { self.ui.status.stringValue = message }
                }
            }
            guard !Task.isCancelled, id == self.generation else { return }
            self.job = nil
            defer { self.menu() }
            switch result {
            case .failure(let error):
                self.bridge.cancel()
                if draft != nil { self.hud.show(error.localizedDescription) }
                else { self.ui.busy(false); self.ui.notify(error.localizedDescription, error: true) }
            case .success(let outcome):
                let entry = Entry(date: Date(), profile: request.profile.name, draft: request.text, prompt: outcome.prompt)
                self.last = entry
                self.library.record(entry)
                if let draft = draft {
                    do {
                        try self.bridge.replace(draft, with: outcome.prompt)
                        let text = draft.text == outcome.prompt ? "No changes needed" : "Optimized   ·   " + self.keys.label(.undoInPlace) + " undo"
                        self.hud.show(outcome.note.isEmpty ? text : outcome.note, at: draft.anchor)
                    } catch {
                        self.hud.show(error.localizedDescription + " Review via menu bar.")
                    }
                } else { self.ui.finish(outcome) }
            }
        }
        menu()
    }

    nonisolated static func process(_ request: Rewrite, mode: Engine, authorized: Bool, worker: LocalWorker,
                                    progress: @escaping (Int) -> Void) async -> Result<Outcome, Error> {
        let start = ProcessInfo.processInfo.systemUptime
        var first = 0.0
        let tick: (Int) -> Void = { count in
            if first == 0 { first = ProcessInfo.processInfo.systemUptime - start }
            progress(count)
        }
        do {
            var result: String
            var engine = "Instant", note = ""
            if mode == .cloud {
                let generated = try await Cloud.generate(request, authorized: authorized, progress: tick)
                guard let checked = request.checked(generated) else { throw RewriteError("Rewrite failed preservation checks. Your draft is unchanged.") }
                result = checked
                engine = "OpenAI"
            } else if mode == .instant || request.simple || !LocalWorker.installed {
                result = request.instant
                if mode == .hybrid && !LocalWorker.installed { note = "Model missing. Used Instant." }
                if !LocalEngine.recognizes(request.profile) { note = "Instant can only apply common profile instructions." }
            } else {
                let generated = try await worker.generate(request.chat, progress: tick)
                if let checked = request.checked(generated) {
                    result = checked
                    engine = "Qwen3 4B"
                } else {
                    result = request.instant
                    note = "Model edit rejected. Used Instant."
                }
            }
            try Task.checkCancellation()
            let time = ProcessInfo.processInfo.systemUptime - start
            return .success(Outcome(prompt: result, engine: engine, first: first == 0 ? time : first, total: time, note: note))
        } catch { return .failure(error) }
    }
}
