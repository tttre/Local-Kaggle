import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// Only this fragment reaches the optimizer, including when the selection is in a longer draft.
struct Draft {
    let text: String
    let repeated: Bool
    let anchor: NSPoint?
    fileprivate let id = UUID()
}

enum DraftError: LocalizedError {
    case permission, protected, unsupported, changed, empty, invalidResult, unconfirmed, noUndo

    var errorDescription: String? {
        switch self {
        case .permission: return "Enable Accessibility for in-place editing, or paste your draft here."
        case .protected: return "Secure input is protected."
        case .unsupported: return "This field doesn’t support safe editing. Paste your draft here."
        case .changed: return "The field, selection or draft changed. No rewrite applied."
        case .empty: return "Type or select a draft first."
        case .invalidResult: return "The rewrite was empty or unsupported. Your draft is unchanged."
        case .unconfirmed: return "Couldn’t confirm the edit. Check the field before trying again."
        case .noUndo: return "No in-place edit to undo."
        }
    }
}

// Accessibility ranges count UTF-16 code units. Swift == treats different Unicode
// normalizations as equal, which would miss some edits and invalidate offsets.
struct DraftState {
    let value: String
    let selection: NSRange
    var fullRange: NSRange { NSRange(location: 0, length: value.utf16.count) }

    init(_ value: String, _ selection: NSRange) throws {
        guard !value.contains("\u{fffc}") else { throw DraftError.unsupported }
        _ = try Self.indices(selection, in: value)
        self.value = value
        self.selection = selection
    }

    static func indices(_ range: NSRange, in value: String) throws -> Range<String.Index> {
        let n = value.utf16.count
        guard range.location >= 0, range.location <= n, range.length >= 0,
              range.length <= n - range.location, let indices = Range(range, in: value),
              indices.lowerBound.samePosition(in: value) != nil,
              indices.upperBound.samePosition(in: value) != nil else { throw DraftError.unsupported }
        return indices
    }

    func matches(_ other: DraftState) -> Bool {
        selection == other.selection && value.utf16.elementsEqual(other.value.utf16)
    }

    static func checkMetadata(_ info: [String: CFTypeRef]) throws {
        let subrole = (info[kAXSubroleAttribute] as? String ?? "").lowercased()
        guard info[kAXSubroleAttribute] == nil || info[kAXSubroleAttribute] is String,
              !subrole.contains("secure"), !subrole.contains("password"),
              info["AXProtectedContent"] == nil || info["AXProtectedContent"] as? Bool == false
        else { throw DraftError.protected }
        guard let role = info[kAXRoleAttribute] as? String, [kAXTextAreaRole, kAXTextFieldRole].contains(role),
              info[kAXEnabledAttribute] == nil || info[kAXEnabledAttribute] as? Bool == true,
              info[kAXFocusedAttribute] as? Bool == true,
              info["AXEditable"] == nil || info["AXEditable"] as? Bool == true else { throw DraftError.unsupported }
    }
}

protocol DraftEditor: AnyObject {
    func sameField(as other: DraftEditor) -> Bool
    func read() throws -> DraftState
    func anchor(for selection: NSRange) -> NSPoint?
    func watch(_ onChange: @escaping () -> Void) -> AnyObject?
    func write(_ text: String, in range: NSRange, expecting state: DraftState, result: String) throws
}

/// Main thread only. A new capture or cancellation invalidates any outstanding result.
/// No UI element is polled while idle. Undo keeps just one operation in memory.
final class DraftBridge {
    private struct Recovery {
        let editor: DraftEditor
        let original: String
        let result: String
        let inserted: NSRange
        var cursor: NSRange?
    }

    private struct Pending {
        let draft: Draft
        let editor: DraftEditor
        let state: DraftState
        let range: NSRange
        var watch: AnyObject?
        var changed = false
    }

    private let focusedEditor: () throws -> DraftEditor
    private var pending: Pending?
    private var recovery: Recovery?
    var recoveryText: String? { recovery?.original }

    init(focusedEditor: @escaping () throws -> DraftEditor = { try AXEditor() }) {
        self.focusedEditor = focusedEditor
    }

    func cancel() { pending = nil }

    func capture() throws -> Draft {
        cancel()
        let editor = try focusedEditor()
        let state = try editor.read()
        var range = state.selection.length == 0 ? state.fullRange : state.selection
        var repeated = false
        if let previous = recovery, editor.sameField(as: previous.editor),
           state.value.utf16.elementsEqual(previous.result.utf16) {
            // Some editors collapse a selection when text is inserted. Repeating
            // immediately should refine only the inserted fragment in those editors.
            if state.selection.length == 0, previous.cursor == state.selection {
                range = previous.inserted
            }
            repeated = range == previous.inserted
        }
        let indices = try DraftState.indices(range, in: state.value)
        let text = String(state.value[indices])
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw DraftError.empty }
        let draft = Draft(text: text, repeated: repeated, anchor: editor.anchor(for: state.selection))
        let watch = editor.watch { [weak self, id = draft.id] in
            if self?.pending?.draft.id == id { self?.pending?.changed = true }
        }
        pending = Pending(draft: draft, editor: editor, state: state, range: range, watch: watch)
        return draft
    }

    func replace(_ draft: Draft, with text: String) throws {
        guard pending?.draft.id == draft.id else { throw DraftError.changed }
        pending?.watch = nil
        guard let edit = pending else { throw DraftError.changed }
        cancel()
        guard !edit.changed else { throw DraftError.changed }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !text.contains("\0"), !text.contains("\u{fffc}") else { throw DraftError.invalidResult }
        let result = (edit.state.value as NSString).replacingCharacters(in: edit.range, with: text)
        let inserted = NSRange(location: edit.range.location, length: text.utf16.count)
        _ = try DraftState.indices(inserted, in: result)
        let original = draft.repeated ? recovery?.original ?? draft.text : draft.text
        let next = Recovery(editor: edit.editor, original: original, result: result, inserted: inserted)
        if text.utf16.elementsEqual(draft.text.utf16) {
            guard edit.state.matches(try edit.editor.read()) else { throw DraftError.changed }
            recovery = next
            recovery?.cursor = edit.state.selection
            return
        }
        do {
            try edit.editor.write(text, in: edit.range, expecting: edit.state, result: result)
        } catch DraftError.unconfirmed {
            // A timeout can mean the host applied the edit without replying.
            recovery = next
            throw DraftError.unconfirmed
        }
        recovery = next
        guard let after = try? edit.editor.read(), after.value.utf16.elementsEqual(result.utf16) else {
            throw DraftError.unconfirmed
        }
        recovery?.cursor = after.selection
    }

    func undo() throws {
        cancel()
        guard let edit = recovery else { throw DraftError.noUndo }
        let current = try edit.editor.read()
        guard current.value.utf16.elementsEqual(edit.result.utf16) else { throw DraftError.changed }
        let restored = (current.value as NSString).replacingCharacters(in: edit.inserted, with: edit.original)
        if restored.utf16.elementsEqual(edit.result.utf16) { recovery = nil; return }
        try edit.editor.write(edit.original, in: edit.inserted, expecting: current, result: restored)
        guard let after = try? edit.editor.read(), after.value.utf16.elementsEqual(restored.utf16) else {
            throw DraftError.unconfirmed
        }
        recovery = nil
    }
}

private final class AXEditor: DraftEditor {
    let pid: pid_t
    let application: AXUIElement
    let window: AXUIElement
    let field: AXUIElement

    init() throws {
        #if PROMPTKIT_NATIVE_AX_TEST
        // The optional live test is confined to its own scratch window.
        let pid = getpid()
        #else
        guard AXIsProcessTrusted() else { throw DraftError.permission }
        guard !IsSecureEventInputEnabled() else { throw DraftError.protected }
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              pid != getpid() else { throw DraftError.unsupported }
        #endif
        self.pid = pid
        application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 0.3)
        let focus = try Self.focus(application)
        window = focus.window
        field = focus.field
        AXUIElementSetMessagingTimeout(field, 0.3)
        var owner: pid_t = 0
        guard AXUIElementGetPid(field, &owner) == .success, owner == pid else { throw DraftError.unsupported }
    }

    private static func focus(_ application: AXUIElement) throws -> (window: AXUIElement, field: AXUIElement) {
        let info = try attributes(application, [kAXFrontmostAttribute, kAXFocusedWindowAttribute, kAXFocusedUIElementAttribute])
        guard info[kAXFrontmostAttribute] as? Bool == true,
              let window = info[kAXFocusedWindowAttribute], let field = info[kAXFocusedUIElementAttribute],
              CFGetTypeID(window) == AXUIElementGetTypeID(), CFGetTypeID(field) == AXUIElementGetTypeID()
        else { throw DraftError.unsupported }
        return (window as! AXUIElement, field as! AXUIElement)
    }

    func sameField(as other: DraftEditor) -> Bool {
        guard let other = other as? AXEditor else { return false }
        return other.pid == pid && CFEqual(other.window, window) && CFEqual(other.field, field)
    }

    private func checkFocus() throws {
        #if PROMPTKIT_NATIVE_AX_TEST
        guard pid == getpid() else { throw DraftError.changed }
        #else
        guard !IsSecureEventInputEnabled() else { throw DraftError.protected }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { throw DraftError.changed }
        #endif
        guard let current = try? Self.focus(application), CFEqual(current.window, window),
              CFEqual(current.field, field) else { throw DraftError.changed }
    }

    // AX returns errors inline for attributes unsupported by an individual editor.
    // Transport and permission errors must never be treated as absent metadata.
    private static func attributes(_ element: AXUIElement, _ names: [String]) throws -> [String: CFTypeRef] {
        var result: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, names as CFArray, [], &result) == .success,
              let values = result as? [AnyObject], values.count == names.count else { throw DraftError.unsupported }
        var info: [String: CFTypeRef] = [:]
        for (name, raw) in zip(names, values) {
            if raw is NSNull { continue }
            if CFGetTypeID(raw) == AXValueGetTypeID(), AXValueGetType(raw as! AXValue) == .axError {
                var error = AXError.failure
                guard AXValueGetValue(raw as! AXValue, .axError, &error),
                      error == .attributeUnsupported || error == .noValue else { throw DraftError.unsupported }
                continue
            }
            info[name] = raw
        }
        return info
    }

    private func writable(_ key: String) -> Bool {
        var mutable: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(field, key as CFString, &mutable) == .success && mutable.boolValue
    }

    private static func range(_ raw: CFTypeRef?) throws -> NSRange {
        var range = CFRange()
        guard let raw = raw, CFGetTypeID(raw) == AXValueGetTypeID(),
              AXValueGetValue(raw as! AXValue, .cfRange, &range) else { throw DraftError.unsupported }
        return NSRange(location: range.location, length: range.length)
    }

    func read() throws -> DraftState {
        try checkFocus()
        // Check metadata in a separate call before requesting *any* text. Never
        // walk parents, siblings, history, web areas, or other windows.
        let info = try Self.attributes(field, [kAXRoleAttribute, kAXSubroleAttribute,
            kAXFocusedAttribute, kAXEnabledAttribute, "AXProtectedContent", "AXEditable"])
        try DraftState.checkMetadata(info)
        guard writable(kAXValueAttribute) || writable(kAXSelectedTextAttribute) else { throw DraftError.unsupported }
        let contents = try Self.attributes(field, [kAXValueAttribute, kAXSelectedTextRangeAttribute,
            kAXSelectedTextRangesAttribute, kAXSelectedTextAttribute, kAXNumberOfCharactersAttribute])
        guard let value = contents[kAXValueAttribute] as? String else { throw DraftError.unsupported }
        let selection = try Self.range(contents[kAXSelectedTextRangeAttribute])
        let state = try DraftState(value, selection)
        if let count = contents[kAXNumberOfCharactersAttribute] as? Int, count != value.utf16.count {
            throw DraftError.unsupported
        }
        if let raw = contents[kAXSelectedTextRangesAttribute] {
            guard let ranges = raw as? [AnyObject], ranges.count <= 1 else { throw DraftError.unsupported }
            if let range = ranges.first, try Self.range(range) != selection { throw DraftError.unsupported }
        }
        if let selected = contents[kAXSelectedTextAttribute] as? String,
           !selected.utf16.elementsEqual((value as NSString).substring(with: selection).utf16) {
            throw DraftError.unsupported
        }
        try checkFocus()
        return state
    }

    func write(_ text: String, in range: NSRange, expecting state: DraftState, result: String) throws {
        let direct = writable(kAXSelectedTextAttribute)
        let useSelection = direct && (range == state.selection || !writable(kAXValueAttribute))
        var expected = state
        if useSelection && range != state.selection {
            guard writable(kAXSelectedTextRangeAttribute), state.matches(try read()) else { throw DraftError.changed }
            var selection = CFRange(location: range.location, length: range.length)
            guard let boxed = AXValueCreate(.cfRange, &selection),
                  AXUIElementSetAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, boxed) == .success
            else { throw DraftError.unsupported }
            expected = try DraftState(state.value, range)
        }
        // AX has no atomic conditional write. Revalidate immediately before a
        // single targeted write and never retry an uncertain edit or send keys.
        let attribute = useSelection ? kAXSelectedTextAttribute : kAXValueAttribute
        let replacement = useSelection ? text : result
        guard writable(attribute), expected.matches(try read()) else { throw DraftError.changed }
        guard AXUIElementSetAttributeValue(field, attribute as CFString, replacement as CFString) == .success
        else { throw DraftError.unconfirmed }
    }

    func anchor(for selection: NSRange) -> NSPoint? {
        var caret = CFRange(location: selection.location + selection.length, length: 0)
        var bounds: CFTypeRef?
        var rect = CGRect.zero
        guard let param = AXValueCreate(.cfRange, &caret),
              AXUIElementCopyParameterizedAttributeValue(field, kAXBoundsForRangeParameterizedAttribute as CFString,
                                                        param, &bounds) == .success,
              let raw = bounds, CFGetTypeID(raw) == AXValueGetTypeID(),
              AXValueGetValue(raw as! AXValue, .cgRect, &rect), rect.height > 0,
              let top = NSScreen.screens.first?.frame.maxY else { return nil }
        return NSPoint(x: rect.minX, y: top - rect.minY)
    }

    func watch(_ onChange: @escaping () -> Void) -> AnyObject? {
        AXDraftWatch(self, onChange)
    }
}

/// Watches notifications during one rewrite only. Some hosts implement only
/// part of AXObserver, so every write also checks the complete snapshot.
private final class AXDraftWatch {
    private let onChange: () -> Void
    private var observer: AXObserver?
    private var activation: NSObjectProtocol?

    init(_ editor: AXEditor, _ onChange: @escaping () -> Void) {
        self.onChange = onChange
        #if !PROMPTKIT_NATIVE_AX_TEST
        activation = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didDeactivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notice in
            if (notice.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier == editor.pid {
                self?.onChange()
            }
        }
        #endif
        let status = AXObserverCreate(editor.pid, { _, _, _, ref in
            guard let ref = ref else { return }
            Unmanaged<AXDraftWatch>.fromOpaque(ref).takeUnretainedValue().onChange()
        }, &observer)
        guard status == .success, let observer = observer else { return }
        for (target, name) in [(editor.application, kAXFocusedUIElementChangedNotification),
                               (editor.application, kAXFocusedWindowChangedNotification),
                               (editor.field, kAXValueChangedNotification),
                               (editor.field, kAXSelectedTextChangedNotification)] {
            AXObserverAddNotification(observer, target, name as CFString, Unmanaged.passUnretained(self).toOpaque())
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }

    deinit {
        if let activation = activation { NSWorkspace.shared.notificationCenter.removeObserver(activation) }
        if let observer = observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
    }
}
