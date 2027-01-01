import AppKit
import Carbon.HIToolbox

// These tests never call start(), install a handler, post events, or write actual preferences.
private final class MemoryDefaults: UserDefaults {
    var saved: [String: Data] = [:]
    override func data(forKey key: String) -> Data? { saved[key] }
    override func set(_ value: Any?, forKey key: String) { saved[key] = value as? Data }
}

@main
private enum ShortcutTests {
    static func key(_ code: Int, _ flags: NSEvent.ModifierFlags = [], repeating: Bool = false) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                         windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
                         isARepeat: repeating, keyCode: UInt16(code))!
    }

    static func main() {
        let preferences = MemoryDefaults()
        let shortcuts = Shortcuts(defaults: preferences)
        precondition(Set(ActionKey.allCases.map(shortcuts.label)).count == ActionKey.allCases.count)
        precondition(ActionKey.allCases.filter(\.global).count == 3)
        precondition(shortcuts.label(.optimizeInPlace) == "⌃⌥P")
        precondition(shortcuts.label(.undoInPlace) == "⌃⌥Z")
        precondition(shortcuts.label(.workspace) == "⌃⌥O")
        precondition(shortcuts.label(.revert) == "⌥⌘Z")
        precondition(shortcuts.label(.copy) == "⇧⌘C")
        precondition(shortcuts.match(key(kVK_Return, .capsLock)) == .optimize)
        precondition(shortcuts.match(key(kVK_Return, .shift)) == nil)
        precondition(shortcuts.match(key(kVK_Return, repeating: true)) == nil)
        precondition(shortcuts.match(key(kVK_Escape)) == .close)
        precondition(shortcuts.match(key(kVK_ANSI_O, [.option, .control])) == nil)
        precondition(shortcuts.set(.refine, event: key(kVK_Return)) != nil)
        precondition(shortcuts.set(.refine, event: key(kVK_ANSI_O, [.option, .control])) != nil)
        precondition(shortcuts.set(.refine, event: key(kVK_ANSI_C)) != nil)
        precondition(shortcuts.set(.optimizeInPlace, event: key(kVK_Return)) != nil)
        // Discover C and Z through the translated bindings, including on non-US layouts.
        let c = (0...50).first { shortcuts.match(key($0, [.command, .shift])) == .copy }!
        let z = (0...50).first { shortcuts.match(key($0, [.command, .option])) == .revert }!
        for editing in [key(c, .command), key(z, .command), key(z, [.command, .shift])] {
            precondition(shortcuts.match(editing) == nil)
            precondition(shortcuts.set(.workspace, event: editing) != nil)
        }
        precondition(preferences.saved.isEmpty)
        let move = key(kVK_F18, [.option, .control])
        precondition(shortcuts.set(.optimize, event: move) == nil)
        precondition(shortcuts.match(move) == .optimize)
        precondition(shortcuts.match(key(kVK_Return)) == nil)
        precondition(Shortcuts(defaults: preferences).label(.optimize) == "⌃⌥F18")
        precondition(shortcuts.set(.undoInPlace, event: move) != nil)
        precondition(shortcuts.reset() == nil)
        precondition(Shortcuts(defaults: preferences).match(key(kVK_Return)) == .optimize)
        let alternate = key(kVK_F17, [.control, .shift])
        precondition(shortcuts.set(.workspace, event: alternate) == nil)
        precondition(shortcuts.match(alternate) == nil)
        precondition(Shortcuts(defaults: preferences).label(.workspace) == "⌃⇧F17")
        preferences.saved = preferences.saved.mapValues { _ in Data([1,2,3]) }
        precondition(Shortcuts(defaults: preferences).label(.workspace) == "⌃⌥O")
        print("Shortcut tests passed · defaults, layout, matching, conflicts, recording, persistence and reset")
    }
}
