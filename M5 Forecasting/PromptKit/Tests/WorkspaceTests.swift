import AppKit

@main struct WorkspaceTests {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let id = "local.promptkit.test." + UUID().uuidString
        let prefs = UserDefaults(suiteName: id)!
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        defer {
            prefs.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: root)
        }
        let library = Library(folder: root, prefs: prefs)
        let keys = Shortcuts(defaults: prefs)
        if CommandLine.arguments.contains("--check-registration") {
            if let error = keys.start() { print("Global registration issue: " + error) }
            else { print("All three global shortcuts registered with macOS") }
        }
        let ui = Workspace(library, keys)
        let window = ui.window
        func snapshot(_ name: String) throws {
            window.contentView?.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            let view = ui.root
            let data = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: data)
            try data.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/" + name + ".png"))
        }
        ui.onRun = { request in
            ui.busy(true)
            ui.finish(Outcome(prompt: request.instant, engine: "Instant", first: 0, total: 0.00035))
        }
        window.orderFrontRegardless()
        ui.update()
        try snapshot("empty")
        ui.load("Explain this proof to me. I don't understand how they got from the second line to the third.")
        library.select("theory")
        ui.act(.optimize)
        precondition(ui.output.edit.string.contains("independently"))
        let first = ui.output.edit.string
        try snapshot("example")
        ui.setComparison(true)
        precondition(ui.comparison.edit.string == first)
        precondition(ui.removed.edit.string == ui.input.edit.string)
        try snapshot("diff")
        ui.setComparison(false)
        ui.act(.refine)
        ui.refinement.stringValue = "more concise"
        ui.applyRefinement()
        precondition(ui.output.edit.string.count < first.count)
        ui.act(.revert)
        precondition(ui.output.edit.string == first)
        ui.context.stringValue = "Assume I know calculus."
        ui.act(.optimize)
        precondition(ui.context.stringValue.isEmpty && ui.output.edit.string.contains("Assume I know calculus."))
        let example = "scores = -cross_val_score(model, X_train, y_train, scoring=\"neg_root_mean_squared_error\")"
        library.select("learning")
        ui.load(example + "\nand this expects a trained model")
        ui.act(.optimize)
        precondition(ui.output.edit.string == example + "\nDoes `cross_val_score` expect `model` to be trained before I pass it in?")
        library.select("theory")
        ui.settingsPage("Profiles")
        try snapshot("profiles")
        ui.settingsPage("General")
        try snapshot("general")
        ui.settingsPage("Shortcuts")
        try snapshot("shortcuts")
        ui.historyPage()
        try snapshot("history")
        ui.showEditor()
        window.orderOut(nil)
        let item = Entry(date: Date(), profile: "Test", draft: "Raw", prompt: "Result")
        library.record(item)
        precondition(library.entries.isEmpty)
        library.remember = true
        library.record(item)
        library.flush()
        let next = Library(folder: root, prefs: prefs)
        precondition(next.entries.first?.matches("esult") == true && next.entries.first?.matches("RAW") == true)
        precondition(next.active.id == "theory")
        try next.clearHistory()
        let custom = Profile(id: "sample", name: "Custom", instructions: "# Hello\n\nBe direct.")
        try next.save(custom)
        let final = Library(folder: root, prefs: prefs)
        precondition(final.active == custom && final.entries.isEmpty)
        try final.remove("sample")
        precondition(final.profiles.count == 8)
        var snapshot = Profile.defaults[2]
        snapshot.instructions = "Build transferable engineering skills through independent implementation. Ask for my attempt, diagnose the gap, and use one question at a time. Leave the implementation and debugging decisions to me. Never add a hint, algorithm, code solution or diagnosis to the rewrite."
        try final.save(snapshot)
        precondition(Library(folder: root, prefs: prefs).active == Profile.defaults[2])
        snapshot.instructions = "Use concise prompts in German."
        try final.save(snapshot)
        precondition(Library(folder: root, prefs: prefs).active == snapshot)
        final.mode = .cloud
        precondition(final.mode != .cloud)
        final.prefs.set(true, forKey: "openai-permission-v1")
        precondition(final.mode == .cloud)
        final.mode = .instant
        precondition(!final.authorized)
        print("Passed workspace, comparison, refinement, revert, context, history, profiles and consent checks")
    }
}
