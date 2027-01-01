import AppKit
import Carbon.HIToolbox

enum ActionKey: Int, CaseIterable, Codable {
    case optimizeInPlace, undoInPlace, workspace, optimize, copy, close, regenerate, refine, revert

    var title: String {
        switch self {
        case .optimizeInPlace: return "Optimize in place"
        case .undoInPlace: return "Undo in place"
        case .workspace: return "Open workspace"
        case .optimize: return "Optimize"
        case .copy: return "Copy prompt"
        case .close: return "Close"
        case .regenerate: return "Regenerate"
        case .refine: return "Refine"
        case .revert: return "Revert"
        }
    }

    var global: Bool { self == .optimizeInPlace || self == .undoInPlace || self == .workspace }
}

private struct ShortcutBinding: Codable, Hashable {
    static let mask: NSEvent.ModifierFlags = [.control, .option, .shift, .command]
    let code: UInt16
    let bits: UInt
    var modifiers: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: bits) }

    init(_ code: Int, _ flags: NSEvent.ModifierFlags = []) {
        self.code = UInt16(code)
        bits = flags.intersection(Self.mask).rawValue
    }

    init(_ event: NSEvent) { self.init(Int(event.keyCode), event.modifierFlags) }

    var carbon: UInt32 {
        var flags: UInt32 = 0
        if modifiers.contains(.control) { flags |= UInt32(controlKey) }
        if modifiers.contains(.option) { flags |= UInt32(optionKey) }
        if modifiers.contains(.shift) { flags |= UInt32(shiftKey) }
        if modifiers.contains(.command) { flags |= UInt32(cmdKey) }
        return flags
    }

    var label: String {
        var prefix = ""
        if modifiers.contains(.control) { prefix += "⌃" }
        if modifiers.contains(.option) { prefix += "⌥" }
        if modifiers.contains(.shift) { prefix += "⇧" }
        if modifiers.contains(.command) { prefix += "⌘" }
        return prefix + (Self.names[Int(code)] ?? "?")
    }

    func issue(for action: ActionKey) -> String? {
        guard modifiers.isSubset(of: Self.mask), let name = Self.names[Int(code)] else {
            return "Choose a letter, number, symbol or function key."
        }
        let editing = ["A", "C", "X", "V", "Z", "Q", "H", "M", "W", "⇥"]
        if (modifiers == .command && editing.contains(name)) ||
           (modifiers == [.command, .shift] && name == "Z") {
            return "Keep \(label) available for standard Mac commands."
        }
        let localControl = !action.global && [kVK_Return, kVK_Escape, kVK_ANSI_KeypadEnter].contains(Int(code))
        if !localControl && !Self.functionKeys.contains(Int(code)) &&
           modifiers.intersection([.command, .control]).isEmpty {
            return "Include ⌘ or ⌃ so typing won’t trigger this shortcut."
        }
        return nil
    }

    static let functionKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9,
        kVK_F10, kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]

    // Carbon registers physical key codes. Translate the current ASCII layout at
    // launch so default Z and the displayed shortcut agree on QWERTZ keyboards.
    static let names: [Int: String] = {
        var result = [kVK_Return: "↩", kVK_ANSI_KeypadEnter: "⌤", kVK_Escape: "Esc", kVK_Tab: "⇥",
            kVK_Space: "Space", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_LeftArrow: "←",
            kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Home: "↖", kVK_End: "↘",
            kVK_PageUp: "⇞", kVK_PageDown: "⇟"]
        for (index, code) in functionKeys.enumerated() { result[code] = "F\(index + 1)" }
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
            return result.merging([kVK_ANSI_O:"O", kVK_ANSI_P:"P", kVK_ANSI_Z:"Z", kVK_ANSI_C:"C", kVK_ANSI_R:"R", kVK_ANSI_E:"E"]) { a, _ in a }
        }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()
        defer { withExtendedLifetime(data) {} }
        guard let bytes = CFDataGetBytePtr(data) else { return result }
        let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
        let keyboard = UInt32(LMGetKbdType())
        for code in 0...50 where result[code] == nil {
            var dead: UInt32 = 0, count = 0
            var chars = [UniChar](repeating: 0, count: 8)
            let status = UCKeyTranslate(layout, UInt16(code), UInt16(kUCKeyActionDisplay), 0,
                                       keyboard, OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 8, &count, &chars)
            if status == noErr, count > 0, chars[0] > 32 {
                result[code] = String(utf16CodeUnits: chars, count: count).uppercased()
            }
        }
        return result
    }()

    static let initial: [ActionKey: ShortcutBinding] = {
        func key(_ letter: String, _ fallback: Int) -> Int {
            names.first(where: { $0.value == letter })?.key ?? fallback
        }
        let z = key("Z", kVK_ANSI_Z)
        return [.optimizeInPlace: .init(key("P", kVK_ANSI_P), [.control, .option]),
                .undoInPlace: .init(z, [.control, .option]),
                .workspace: .init(key("O", kVK_ANSI_O), [.control, .option]),
                .optimize: .init(kVK_Return),
                .copy: .init(key("C", kVK_ANSI_C), [.command, .shift]),
                .close: .init(kVK_Escape),
                .regenerate: .init(key("R", kVK_ANSI_R), .command),
                .refine: .init(key("E", kVK_ANSI_E), .command),
                .revert: .init(z, [.command, .option])]
    }()
}

/// Main thread only. Only the three global chords are registered with Carbon.
/// All workspace actions are matched by the app's local event monitor.
final class Shortcuts {
    private typealias Binding = ShortcutBinding
    private static let storage = "shortcuts.v1"
    private static let signature: UInt32 = 0x50544B59 // PTKY
    private let defaults: UserDefaults
    private var bindings = Binding.initial
    private var handler: EventHandlerRef?
    private var registrations: [Binding: (id: UInt32, ref: EventHotKeyRef)] = [:]
    private var pressed: Set<UInt32> = []
    private var serial: UInt32 = 0
    var onAction: ((ActionKey) -> Void)?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.storage),
           let saved = try? JSONDecoder().decode([ActionKey: Binding].self, from: data),
           Set(saved.values).count == ActionKey.allCases.count,
           saved.allSatisfy({ $0.value.issue(for: $0.key) == nil }) {
            bindings = saved
        }
    }

    deinit {
        registrations.values.forEach { UnregisterEventHotKey($0.ref) }
        if let handler = handler { RemoveEventHandler(handler) }
    }

    func label(_ key: ActionKey) -> String { bindings[key]?.label ?? "" }

    func match(_ event: NSEvent) -> ActionKey? {
        guard event.type == .keyDown, !event.isARepeat else { return nil }
        let binding = Binding(event)
        return bindings.first { !$0.key.global && $0.value == binding }?.key
    }

    func set(_ key: ActionKey, event: NSEvent) -> String? {
        guard event.type == .keyDown, !event.isARepeat else { return "Press a shortcut once." }
        let binding = Binding(event)
        if let issue = binding.issue(for: key) { return issue }
        if let other = bindings.first(where: { $0.key != key && $0.value == binding })?.key {
            return "\(binding.label) already runs “\(other.title)”."
        }
        if key.global, handler != nil, let error = register(binding) { return error }
        bindings[key] = binding
        save()
        return nil
    }

    func reset() -> String? {
        // Stage new registrations before dropping any working shortcuts.
        if handler != nil {
            let previous = Set(registrations.keys)
            for (action, binding) in Binding.initial where action.global {
                if let error = register(binding) {
                    removeAll(except: previous)
                    return error
                }
            }
        }
        bindings = Binding.initial
        save()
        return nil
    }

    private func save() {
        removeAll(except: Set(bindings.filter { $0.key.global }.values))
        if let data = try? JSONEncoder().encode(bindings) { defaults.set(data, forKey: Self.storage) }
    }

    private func removeAll(except keep: Set<Binding>) {
        for binding in Set(registrations.keys).subtracting(keep) {
            if let existing = registrations.removeValue(forKey: binding) {
                pressed.remove(existing.id)
                UnregisterEventHotKey(existing.ref)
            }
        }
    }

    func start() -> String? {
        if handler == nil {
            var types = [kEventHotKeyPressed, kEventHotKeyReleased].map {
                EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
            }
            let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, ref in
                var key = EventHotKeyID()
                guard let event = event, let ref = ref,
                      GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                        nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
                      key.signature == Shortcuts.signature else { return OSStatus(eventNotHandledErr) }
                let shortcuts = Unmanaged<Shortcuts>.fromOpaque(ref).takeUnretainedValue()
                shortcuts.receive(key.id, released: GetEventKind(event) == UInt32(kEventHotKeyReleased))
                return noErr
            }, types.count, &types, Unmanaged.passUnretained(self).toOpaque(), &handler)
            guard status == noErr else { return "Couldn’t start global shortcuts (\(status))." }
        }
        let errors = ActionKey.allCases.filter(\.global).compactMap { bindings[$0].flatMap(register) }
        return errors.isEmpty ? nil : errors.joined(separator: " ")
    }

    private func receive(_ id: UInt32, released: Bool) {
        if released { pressed.remove(id); return }
        guard let binding = registrations.first(where: { $0.value.id == id })?.key,
              let action = bindings.first(where: { $0.key.global && $0.value == binding })?.key,
              pressed.insert(id).inserted else { return }
        onAction?(action)
    }

    private func register(_ binding: Binding) -> String? {
        if registrations[binding] != nil { return nil }
        var symbolic: Unmanaged<CFArray>?
        if CopySymbolicHotKeys(&symbolic) == noErr,
           let list = symbolic?.takeRetainedValue() as? [[String: Any]],
           list.contains(where: {
               $0[kHISymbolicHotKeyEnabled as String] as? Bool == true &&
               $0[kHISymbolicHotKeyCode as String] as? UInt16 == binding.code &&
               $0[kHISymbolicHotKeyModifiers as String] as? UInt32 == binding.carbon
           }) {
            return "\(binding.label) is reserved by macOS."
        }
        serial &+= 1
        let id = EventHotKeyID(signature: Self.signature, id: serial)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(binding.code), binding.carbon, id, GetApplicationEventTarget(),
                                         UInt32(kEventHotKeyExclusive), &ref)
        guard status == noErr, let ref = ref else {
            if status == eventHotKeyExistsErr { return "\(binding.label) is already in use." }
            return "Couldn’t register \(binding.label) (\(status))."
        }
        registrations[binding] = (id.id, ref)
        return nil
    }
}
