import AppKit
import ApplicationServices

// Optional GUI smoke test. Build separately with
// swiftc -D PROMPTKIT_NATIVE_AX_TEST Sources/Accessibility.swift Tests/NativeAX.swift -o /tmp/native-ax
// This flag confines the bridge to getpid(). No external UI, keystrokes or permission prompts.
#if PROMPTKIT_NATIVE_AX_TEST
private final class Scratch: NSTextView {
    override func keyDown(with event: NSEvent) {}
}

@main
private enum NativeAX {
    static let original = "🧪 Before\ndraft\nAfter $$x²$$"
    static let selection = (original as NSString).range(of: "draft")

    static func expectChanged(_ action: () throws -> Void) throws {
        do {
            try action()
            throw DraftError.unconfirmed
        } catch DraftError.changed {}
    }

    static func exercise(_ field: Scratch, panel: NSPanel) throws {
        let bridge = DraftBridge()
        let selected = try bridge.capture()
        guard selected.text == "draft", !selected.repeated else { throw DraftError.unsupported }
        // Allow observer callbacks to run as they would while awaiting a model.
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.06))
        try bridge.replace(selected, with: "first 🧭")
        guard field.string == "🧪 Before\nfirst 🧭\nAfter $$x²$$" else { throw DraftError.unconfirmed }
        let repeated = try bridge.capture()
        guard repeated.repeated, repeated.text == "first 🧭" else { throw DraftError.unsupported }
        try bridge.replace(repeated, with: "second")
        guard field.string == "🧪 Before\nsecond\nAfter $$x²$$" else { throw DraftError.unconfirmed }
        try bridge.undo()
        guard field.string == original else { throw DraftError.unconfirmed }
        print("Passed selected text, repeated rewrite and original recovery")

        field.setSelectedRange(NSRange(location: 0, length: 0))
        let all = try bridge.capture()
        guard all.text == original, !all.repeated else { throw DraftError.unsupported }
        try bridge.replace(all, with: "New draft\n$$y²$$")
        guard field.string == "New draft\n$$y²$$" else { throw DraftError.unconfirmed }
        try bridge.undo()
        guard field.string == original else { throw DraftError.unconfirmed }
        print("Passed full draft replacement and undo")

        let edited = try bridge.capture()
        field.string = "Manual change"
        try expectChanged { try bridge.replace(edited, with: "obsolete") }
        let unfocused = try bridge.capture()
        panel.makeFirstResponder(nil)
        try expectChanged { try bridge.replace(unfocused, with: "obsolete") }
        guard field.string == "Manual change" else { throw DraftError.unconfirmed }
        print("Passed stale draft and lost focus checks")
    }

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 280, height: 80),
                            styleMask: [.titled, .utilityWindow], backing: .buffered, defer: false)
        panel.title = "PromptKit · Local accessibility test"
        panel.ignoresMouseEvents = true
        let field = Scratch(frame: panel.contentView!.bounds)
        field.isRichText = false
        field.string = original
        panel.contentView = field
        panel.center()
        DispatchQueue.main.async {
            app.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
            panel.makeFirstResponder(field)
            field.setSelectedRange(selection)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                guard app.isActive, panel.firstResponder === field else {
                    print("Skipped. Scratch editor unavailable.")
                    exit(77)
                }
                do {
                    print("Testing", field.accessibilityRole()?.rawValue ?? "unknown role", "in this process")
                    try exercise(field, panel: panel)
                    panel.orderOut(nil)
                    exit(0)
                } catch {
                    panel.orderOut(nil)
                    print("Live AX test failed.", error.localizedDescription)
                    exit(1)
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { print("AX test timed out"); exit(1) }
        app.run()
    }
}
#endif
