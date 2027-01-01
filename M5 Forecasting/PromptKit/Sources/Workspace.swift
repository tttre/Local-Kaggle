import AppKit

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class Indicator {
    private let window = NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
    private var expiration: DispatchWorkItem?
    init() {
        window.isOpaque = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true
        window.level = .popUpMenu
        window.isFloatingPanel = true
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.animationBehavior = .none
    }
    func show(_ message: String, at point: NSPoint? = nil, lasting: Bool = false) {
        expiration?.cancel()
        let position = point ?? NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(position) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return }
        let width = min(500, ceil((message as NSString).size(withAttributes: [.font: type(12,.medium)]).width)+44)
        let x = max(frame.minX+6, min(position.x+5, frame.maxX-width-6))
        let y = position.y+54 > frame.maxY ? position.y-52 : position.y+14
        let surface = Canvas(frame: NSRect(x: 0, y: 0, width: width, height: 34))
        surface.paint(.black, border: edge, radius: 8)
        surface.put(Canvas(), 13, 14, 6, 6).paint(accent)
        surface.label(message, 27, 9, width-33, font: type(12,.medium))
        window.setFrame(NSRect(x: x, y: max(frame.minY+5, y), width: width, height: 34), display: false)
        window.contentView = surface
        window.orderFrontRegardless()
        if !lasting {
            let hide = DispatchWorkItem { [weak self] in self?.window.orderOut(nil) }
            expiration = hide
            DispatchQueue.main.asyncAfter(deadline: .now() + (message.count < 36 ? 1.5 : 3.5), execute: hide)
        }
    }
    func hide() { expiration?.cancel(); window.orderOut(nil) }
}

final class Workspace: NSObject, NSTextFieldDelegate {
    let window = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: 648, height: 532),
                               styleMask: [.borderless], backing: .buffered, defer: false)
    let library: Library
    let keys: Shortcuts
    let root = Canvas()
    let editor = Canvas()
    let input = TextArea("What would you like to ask?", size: 17)
    let output = TextArea("Your optimized prompt will appear here.")
    let comparison = TextArea("")
    let removed = TextArea("", size: 17)
    let context = NSTextField()
    let refinement = NSTextField()
    var profileButton = Tile(), copyButton = Tile(), runButton = Tile(), compareButton = Tile()
    var contextButton = Tile(), refineButton = Tile(), regenerateButton = Tile(), revertButton = Tile()
    var status = NSTextField(), wordCount = NSTextField(), ready = NSTextField(), setup = Tile()
    var recording: ActionKey?
    var search = NSTextField()
    var historyList = NSScrollView()
    var settingsMessage = NSTextField()
    var page: Canvas?
    var screen = ""
    var editingProfile: Profile?
    var profileName = NSTextField()
    var instructions = TextArea("")
    var onRun: ((Rewrite) -> Void)?
    var onCopy: ((String) -> Void)?
    var onCancel: (() -> Void)?
    var onDismiss: (() -> Void)?
    var onChange: (() -> Void)?
    var onAccess: (() -> Void)?
    var variants = [String]()
    var running = false
    var isComparing = false
    var previous: NSRunningApplication?
    var originalContext = ""

    init(_ library: Library, _ keys: Shortcuts) {
        self.library = library
        self.keys = keys
        super.init()
        window.isFloatingPanel = true
        window.level = .floating
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.title = "PromptKit"
        window.isMovableByWindowBackground = true
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.animationBehavior = .none
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = root
        root.frame = NSRect(x: 0, y: 0, width: 648, height: 532)
        root.paint(.black, border: NSColor(white: 0.24, alpha: 1), radius: 14)
        root.layer?.masksToBounds = true
        root.put(editor, 1, 1, 646, 530)
        buildEditor()
        window.center()
    }
    func show() {
        if !window.isKeyWindow, let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid() {
            previous = app
        }
        if !window.isVisible, let frame = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })?.visibleFrame {
            window.setFrameOrigin(NSPoint(x: floor(frame.midX-324), y: floor(frame.midY-266+max(0, (frame.height-544)*0.09))))
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        if page == nil { window.makeFirstResponder(input.edit) }
        update()
    }
    func hide() {
        if running { onCancel?() }
        recording = nil
        window.orderOut(nil)
        if NSApp.isActive { previous?.activate(options: []) }
    }
    func showEditor() {
        page?.removeFromSuperview()
        page = nil
        screen = ""
        recording = nil
        editor.isHidden = false
        update()
        window.makeFirstResponder(input.edit)
    }
    func load(_ text: String, result: String = "") {
        showEditor()
        setComparison(false)
        input.edit.set(text)
        output.edit.set(result)
        variants = []
        originalContext = ""
        context.stringValue = ""
        refinement.stringValue = ""
        setExtra(nil)
        status.stringValue = ""
        update()
    }

    private func buildEditor() {
        let c = editor
        c.put(Canvas(), 24, 26, 7, 7).paint(accent)
        c.label("PromptKit", 40, 18, 102, 23, font: type(17,.semibold))
        c.put(Canvas(), 140, 20, 1, 19).paint(edge)
        profileButton = c.button("", 152, 13, 246, 32, tip: "Switch profile  ⌘P") { [unowned self] in self.profilesMenu() }
        profileButton.leftAlign = true
        c.button("", 501, 13, 32, 32, icon: "clock.arrow.circlepath", kind: .quiet, tip: "History  ⌘Y") { [unowned self] in self.historyPage() }
        c.button("", 542, 13, 32, 32, icon: "gearshape", kind: .quiet, tip: "Settings  ⌘,") { [unowned self] in self.settingsPage() }
        c.put(Canvas(), 585, 20, 1, 19).paint(edge)
        c.button("", 596, 13, 32, 32, icon: "xmark", kind: .quiet, tip: "Close workspace") { [unowned self] in self.onDismiss?() }
        c.rule(58)
        c.caption("DRAFT", 25, 80)
        contextButton = c.button("Context", 518, 70, 108, 31, icon: "plus", kind: .quiet, tip: "Add one-time context  ⌘K") { [unowned self] in self.toggleContext() }
        c.put(input, 25, 108, 596, 70)
        c.put(removed, 25, 108, 596, 70)
        removed.edit.isEditable = false
        removed.isHidden = true
        c.lineField(context, "One-time context for this request", 24, 144, 598)
        wordCount = c.label("", 25, 202, 380, font: type(12), color: muted)
        runButton = c.button("", 485, 191, 137, 36, kind: .solid) { [unowned self] in self.act(.optimize) }
        c.rule(245)
        c.caption("OPTIMIZED PROMPT", 25, 267)
        compareButton = c.button("Compare", 508, 257, 115, 31, icon: "rectangle.split.2x1", kind: .quiet, tip: "Compare changes  ⌘D") { [unowned self] in self.setComparison(!self.isComparing) }
        c.put(output, 25, 296, 596, 118)
        c.put(comparison, 25, 296, 596, 118)
        comparison.edit.isEditable = false
        comparison.isHidden = true
        c.lineField(refinement, "How should it change? Try “more concise”", 24, 383, 598)
        refinement.target = self
        refinement.action = #selector(applyRefinement)
        regenerateButton = c.button("Regenerate", 16, 431, 119, 34, icon: "arrow.clockwise", kind: .quiet) { [unowned self] in self.act(.regenerate) }
        refineButton = c.button("Refine", 145, 431, 87, 34, icon: "slider.horizontal.3", kind: .quiet) { [unowned self] in self.act(.refine) }
        revertButton = c.button("Revert", 243, 431, 86, 34, icon: "arrow.uturn.backward", kind: .quiet) { [unowned self] in self.act(.revert) }
        copyButton = c.button("Copy", 485, 430, 137, 36, kind: .outline) { [unowned self] in self.act(.copy) }
        c.rule(483)
        ready = c.label("", 25, 500, 162, font: mono(11), color: muted)
        status = c.label("", 183, 499, 437, font: type(12), color: muted, align: .right)
        setup = c.button("", 290, 492, 339, 30, kind: .quiet) { [unowned self] in self.onAccess?() }
        setup.pointSize = 12
        input.edit.changed = { [weak self] in
            guard let self = self else { return }
            self.originalContext = ""
            self.status.stringValue = ""
            self.status.textColor = muted
            self.setComparison(false)
            self.update()
        }
        output.edit.changed = { [weak self] in self?.update() }
        setExtra(nil)
        update()
    }

    func update() {
        let hasOutput = !output.edit.string.isEmpty
        let hasInput = !input.edit.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let name = library.active.name
        profileButton.title = (name.count > 29 ? String(name.prefix(28))+"…" : name) + "   ﹀"
        profileButton.setAccessibilityLabel("Profile, " + name)
        let count = input.edit.string.split(whereSeparator: { $0.isWhitespace }).count
        wordCount.stringValue = "\(count) " + (count == 1 ? "word" : "words") + "    ·    ⇧↩  New line"
        runButton.title = running ? "Cancel" : "Optimize    " + keys.label(.optimize)
        runButton.kind = !hasOutput || running ? .solid : .outline
        copyButton.title = "Copy    " + keys.label(.copy)
        copyButton.kind = hasOutput ? .solid : .outline
        copyButton.toolTip = "Copy and return  " + keys.label(.copy)
        copyButton.isEnabled = hasOutput && !running
        runButton.isEnabled = running || hasInput
        regenerateButton.isEnabled = hasInput && hasOutput && !running
        refineButton.isEnabled = hasOutput && !running
        revertButton.isEnabled = hasOutput && !running && (!variants.isEmpty || input.edit.string != output.edit.string)
        compareButton.isEnabled = hasOutput && !running
        regenerateButton.toolTip = "Regenerate  " + keys.label(.regenerate)
        refineButton.toolTip = "Refine  " + keys.label(.refine)
        revertButton.toolTip = "Revert  " + keys.label(.revert)
        ready.stringValue = library.mode.rawValue
        ready.textColor = library.mode == .cloud ? accent : muted
        setup.isHidden = AXIsProcessTrusted() || !status.stringValue.isEmpty
        setup.title = "Enable in-place editing    " + keys.label(.optimizeInPlace) + "   ↗"
        if status.stringValue.isEmpty && setup.isHidden {
            status.stringValue = keys.label(.optimizeInPlace) + "   Optimize in place"
        }
        for button in [contextButton, profileButton] { button.isEnabled = !running }
        input.edit.isEditable = !running
        output.edit.isEditable = !running
        context.isEditable = !running
        refinement.isEditable = !running
    }
    func notify(_ text: String = "", error: Bool = false) {
        status.stringValue = text
        status.textColor = error ? accent : muted
        status.toolTip = text
        update()
    }
    func busy(_ state: Bool, message: String = "") {
        running = state
        notify(message)
    }
    func finish(_ result: Outcome) {
        running = false
        let old = output.edit.string
        if !old.isEmpty && old != result.prompt {
            variants.append(old)
            if variants.count > 20 { variants.removeFirst() }
        }
        output.edit.set(result.prompt)
        context.stringValue = ""
        refinement.stringValue = ""
        setExtra(nil)
        let elapsed = result.total < 0.1 ? String(format: "%.1f ms",result.total*1000) : String(format: "%.2f s",result.total)
        notify(result.note.isEmpty ? result.engine + "   ·   " + elapsed : result.note)
        window.makeFirstResponder(output.edit)
    }
    func setExtra(_ field: NSTextField?) {
        context.superview?.isHidden = field !== context
        refinement.superview?.isHidden = field !== refinement
        contextButton.title = field === context ? "Hide" : context.stringValue.isEmpty ? "Context" : "Context •"
        contextButton.symbol = field === context ? "minus" : "plus"
        refineButton.title = field === refinement ? "Apply" : "Refine"
        input.frame.size.height = field === context ? 31 : 70
        output.frame.size.height = field === refinement ? 79 : 118
        if let field = field { window.makeFirstResponder(field) }
    }
    func toggleContext() {
        guard !running else { return }
        setComparison(false)
        setExtra(context.superview?.isHidden == true ? context : nil)
    }
    func setComparison(_ state: Bool) {
        isComparing = state && !output.edit.string.isEmpty
        if isComparing {
            setExtra(nil)
            let (before, after) = Comparison.diff(input.edit.string, output.edit.string)
            removed.edit.textStorage?.setAttributedString(before)
            removed.edit.scrollToBeginningOfDocument(nil)
            comparison.edit.textStorage?.setAttributedString(after)
            comparison.edit.scrollToBeginningOfDocument(nil)
        }
        compareButton.title = isComparing ? "Edit" : "Compare"
        compareButton.symbol = isComparing ? "pencil" : "rectangle.split.2x1"
        removed.isHidden = !isComparing
        input.isHidden = isComparing
        comparison.isHidden = !isComparing
        output.isHidden = isComparing
    }
    @objc func applyRefinement() {
        guard !running, !output.edit.string.isEmpty else { return }
        let direction = refinement.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !direction.isEmpty else { window.makeFirstResponder(refinement); return }
        onRun?(Rewrite(text: output.edit.string, profile: library.active, refinement: direction))
    }
    func act(_ action: ActionKey) {
        if action == .close {
            if running { onCancel?() }
            else if page != nil { showEditor() }
            else if isComparing { setComparison(false) }
            else if refinement.superview?.isHidden == false || context.superview?.isHidden == false { setExtra(nil); window.makeFirstResponder(input.edit) }
            else { onDismiss?() }
            return
        }
        guard page == nil else { return }
        if running { if action == .optimize { onCancel?() }; return }
        switch action {
        case .copy:
            if !output.edit.string.isEmpty { onCopy?(output.edit.string) }
        case .refine:
            guard !output.edit.string.isEmpty else { return }
            setComparison(false)
            if refinement.superview?.isHidden == false { applyRefinement() } else { setExtra(refinement) }
        case .optimize, .regenerate:
            guard !input.edit.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            setComparison(false)
            if action == .optimize || !context.stringValue.isEmpty { originalContext = context.stringValue }
            let again = action == .regenerate
            onRun?(Rewrite(text: input.edit.string, profile: library.active, context: originalContext, regenerate: again))
        case .revert:
            guard !output.edit.string.isEmpty else { return }
            setComparison(false)
            output.edit.set(variants.popLast() ?? input.edit.string)
            notify("Previous version restored")
        default: break
        }
    }
    func profilesMenu() {
        guard !running else { return }
        let menu = NSMenu()
        for profile in library.profiles {
            let item = menu.addItem(withTitle: profile.name, action: #selector(selectProfile(_:)), keyEquivalent: "")
            item.representedObject = profile.id
            item.target = self
            item.state = profile.id == library.active.id ? .on : .off
        }
        menu.addItem(.separator())
        let item = menu.addItem(withTitle: "Manage profiles…", action: #selector(manage), keyEquivalent: "")
        item.target = self
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: profileButton.bounds.height+2), in: profileButton)
    }
    @objc func manage() { settingsPage("Profiles") }
    @objc func selectProfile(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String {
            library.select(id)
            onChange?()
            notify()
        }
    }
}
