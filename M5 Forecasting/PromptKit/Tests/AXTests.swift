import AppKit
import ApplicationServices

// This suite does not request permissions or read UI elements on the user's Mac.
private final class TestEditor: DraftEditor {
    var value: String
    var selection: NSRange
    var focused = true
    var writes = 0
    var timeoutAfterWrite = false
    var changed: (() -> Void)?

    init(_ value: String, selection: NSRange = NSRange(location: 0, length: 0)) {
        self.value = value
        self.selection = selection
    }

    func sameField(as other: DraftEditor) -> Bool { self === other }

    func read() throws -> DraftState {
        guard focused else { throw DraftError.changed }
        return try DraftState(value, selection)
    }

    func anchor(for selection: NSRange) -> NSPoint? { nil }

    func watch(_ onChange: @escaping () -> Void) -> AnyObject? {
        changed = onChange
        return nil
    }

    func write(_ text: String, in range: NSRange, expecting state: DraftState, result: String) throws {
        guard state.matches(try read()) else { throw DraftError.changed }
        guard let indices = Range(range, in: value) else { fatalError("Invalid range") }
        value.replaceSubrange(indices, with: text)
        precondition(value.utf16.elementsEqual(result.utf16))
        writes += 1
        selection = NSRange(location: range.location + text.utf16.count, length: 0)
        if timeoutAfterWrite { throw DraftError.unconfirmed }
    }
}

@main
private enum AXTests {
    static func rejects(_ expected: DraftError, line: UInt = #line, _ action: () throws -> Void) {
        do {
            try action()
            fatalError("Expected \(expected) at \(line)")
        } catch let error as DraftError where error == expected {
        } catch { fatalError("Expected \(expected), received \(error)") }
    }

    static func main() throws {
        let allowed: [String: CFTypeRef] = [kAXRoleAttribute: kAXTextAreaRole as CFString,
            kAXFocusedAttribute: kCFBooleanTrue, kAXEnabledAttribute: kCFBooleanTrue]
        try DraftState.checkMetadata(allowed)
        for (key, value, error) in [
            (kAXSubroleAttribute, kAXSecureTextFieldSubrole as CFTypeRef, DraftError.protected),
            (kAXSubroleAttribute, "AXPassword" as CFTypeRef, .protected),
            ("AXProtectedContent", kCFBooleanTrue as CFTypeRef, .protected),
            ("AXProtectedContent", "unknown" as CFTypeRef, .protected),
            ("AXEditable", kCFBooleanFalse as CFTypeRef, .unsupported),
            (kAXRoleAttribute, "AXWebArea" as CFTypeRef, .unsupported),
            (kAXRoleAttribute, "AXStaticText" as CFTypeRef, .unsupported),
            (kAXEnabledAttribute, kCFBooleanFalse as CFTypeRef, .unsupported),
            (kAXFocusedAttribute, kCFBooleanFalse as CFTypeRef, .unsupported)
        ] {
            var metadata = allowed
            metadata[key] = value
            rejects(error) { try DraftState.checkMetadata(metadata) }
        }

        for range in [NSRange(location: 1, length: 1), NSRange(location: 0, length: -1),
                      NSRange(location: NSNotFound, length: 1), NSRange(location: 1, length: Int.max)] {
            rejects(.unsupported) { _ = try DraftState("🌊", range) }
        }
        rejects(.unsupported) { _ = try DraftState("attachment \u{fffc}", NSRange(location: 0, length: 0)) }

        let prefix = "👩🏽‍🔬 e\u{301}\n```swift\nlet a = 1\n```\n"
        let suffix = "\n$$x² + y² = z²$$\n"
        let original = prefix + "input" + suffix
        let editor = TestEditor(original, selection: (original as NSString).range(of: "input"))
        var front = editor
        let bridge = DraftBridge { front }
        let initial = try bridge.capture()
        precondition(initial.text == "input" && !initial.repeated)
        try bridge.replace(initial, with: "first\nΔ")
        precondition(editor.value.utf16.elementsEqual((prefix + "first\nΔ" + suffix).utf16))
        let repeatSelection = try bridge.capture()
        precondition(repeatSelection.text == "first\nΔ" && repeatSelection.repeated)
        try bridge.replace(repeatSelection, with: "second ✨")
        precondition(editor.value == prefix + "second ✨" + suffix && bridge.recoveryText == "input")
        try bridge.undo()
        precondition(editor.value.utf16.elementsEqual(original.utf16))
        rejects(.noUndo) { try bridge.undo() }

        let whole = try bridge.capture()
        precondition(whole.text == original && !whole.repeated)
        try bridge.replace(whole, with: "whole")
        let repeatedWhole = try bridge.capture()
        precondition(repeatedWhole.repeated && repeatedWhole.text == "whole")
        try bridge.replace(repeatedWhole, with: "new")
        editor.focused = false
        rejects(.changed) { try bridge.undo() }
        let other = TestEditor("new")
        front = other
        let distinct = try bridge.capture()
        precondition(!distinct.repeated)
        front = editor
        editor.focused = true
        editor.value = "manually edited"
        rejects(.changed) { try bridge.undo() }
        precondition(editor.value == "manually edited" && other.writes == 0)
        editor.value = "new"
        try bridge.undo()
        precondition(editor.value.utf16.elementsEqual(original.utf16))

        let before = editor.writes
        let lostFocus = try bridge.capture()
        editor.focused = false
        rejects(.changed) { try bridge.replace(lostFocus, with: "x") }
        editor.focused = true
        let refocused = try bridge.capture()
        editor.changed?() // AX notification even though the final value matches.
        rejects(.changed) { try bridge.replace(refocused, with: "x") }
        let moved = try bridge.capture()
        editor.selection = NSRange(location: 0, length: 0)
        rejects(.changed) { try bridge.replace(moved, with: "x") }
        let normalized = try bridge.capture()
        editor.value = original.precomposedStringWithCanonicalMapping
        rejects(.changed) { try bridge.replace(normalized, with: "x") }
        let superseded = try bridge.capture()
        let canceled = try bridge.capture()
        rejects(.changed) { try bridge.replace(superseded, with: "x") }
        bridge.cancel()
        rejects(.changed) { try bridge.replace(canceled, with: "x") }
        let blank = try bridge.capture()
        rejects(.invalidResult) { try bridge.replace(blank, with: " \n ") }
        precondition(editor.writes == before)

        let same = try bridge.capture()
        try bridge.replace(same, with: same.text)
        let repeatedUnchanged = try bridge.capture()
        precondition(repeatedUnchanged.repeated && editor.writes == before)
        editor.timeoutAfterWrite = true
        rejects(.unconfirmed) { try bridge.replace(repeatedUnchanged, with: "uncertain") }
        precondition(editor.writes == before + 1 && bridge.recoveryText == original)
        editor.timeoutAfterWrite = false
        try bridge.undo()
        precondition(editor.value == original)
        print("AX tests passed · metadata, Unicode ranges, scope, repeats, undo, stale results and uncertain writes")
    }
}
