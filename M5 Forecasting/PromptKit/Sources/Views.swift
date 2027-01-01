import AppKit

let ink = NSColor(srgbRed: 0.95, green: 0.95, blue: 0.935, alpha: 1)
let muted = NSColor(white: 0.65, alpha: 1)
let edge = NSColor(white: 0.19, alpha: 1)
let accent = NSColor(srgbRed: 1, green: 0.333, blue: 0.30, alpha: 1)
func mono(_ size: CGFloat = 11) -> NSFont { .monospacedSystemFont(ofSize: size, weight: .medium) }
func type(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont { .systemFont(ofSize: size, weight: weight) }

class Canvas: NSView {
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }

    @discardableResult func put<T: NSView>(_ view: T, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> T {
        view.frame = NSRect(x: x, y: y, width: w, height: h)
        addSubview(view)
        return view
    }
    func paint(_ fill: NSColor = .black, border: NSColor? = nil, radius: CGFloat = 0) {
        wantsLayer = true
        layer?.backgroundColor = fill.cgColor
        layer?.cornerRadius = radius
        if let border = border {
            layer?.borderWidth = 1
            layer?.borderColor = border.cgColor
        }
    }
    @discardableResult func rule(_ y: CGFloat, x: CGFloat = 0, width: CGFloat? = nil) -> Canvas {
        let line = put(Canvas(), x, y, width ?? (bounds.width - 2*x), 1)
        line.paint(edge)
        return line
    }
    @discardableResult func label(_ text: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat = 20,
                                  font: NSFont = type(13), color: NSColor = ink, align: NSTextAlignment = .left) -> NSTextField {
        let view = put(NSTextField(labelWithString: text), x, y, w, h)
        view.textColor = color
        view.font = font
        view.alignment = align
        view.lineBreakMode = h > 22 ? .byWordWrapping : .byTruncatingTail
        view.maximumNumberOfLines = h > 22 ? 0 : 1
        return view
    }
    @discardableResult func caption(_ text: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat = 240) -> NSTextField {
        let view = label(text, x, y, w, font: mono(), color: muted)
        view.attributedStringValue = NSAttributedString(string: text, attributes: [.kern: 1.05, .font: mono(), .foregroundColor: muted])
        return view
    }
    @discardableResult func button(_ title: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat = 30,
                                   icon: String = "", kind: Tile.Kind = .bare, tip: String = "",
                                   _ perform: @escaping () -> Void) -> Tile {
        let button = put(Tile(), x, y, w, h)
        button.configure(title, icon: icon, kind: kind, tip: tip, perform)
        return button
    }
    @discardableResult func lineField(_ view: NSTextField, _ hint: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat) -> NSTextField {
        let holder = put(Canvas(), x, y, w, 34)
        holder.paint(NSColor(white: 0.045, alpha: 1), border: edge, radius: 5)
        holder.put(view, 10, 8, w-20, 20)
        view.font = type(14)
        view.isBordered = false
        view.focusRingType = .none
        view.drawsBackground = false
        view.textColor = ink
        view.placeholderAttributedString = NSAttributedString(string: hint, attributes: [.foregroundColor: muted])
        view.setAccessibilityLabel(hint)
        view.cell?.isScrollable = true
        view.cell?.wraps = false
        return view
    }
}

final class Tile: NSButton {
    enum Kind { case bare, solid, outline, danger, quiet }
    var call: (() -> Void)?
    var symbol = "" { didSet { needsDisplay = true } }
    var kind = Kind.bare { didSet { needsDisplay = true } }
    var pointSize: CGFloat = 13
    var leftAlign = false
    var hover = false
    private var area: NSTrackingArea?
    func configure(_ title: String, icon: String = "", kind: Kind = .bare, tip: String = "", _ callback: @escaping () -> Void) {
        isBordered = false
        self.title = title
        self.kind = kind
        self.symbol = icon
        self.call = callback
        target = self
        action = #selector(invoke)
        if !tip.isEmpty { toolTip = tip }
        setAccessibilityLabel(title.isEmpty ? tip : title)
    }
    @objc private func invoke() { call?() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area = area { removeTrackingArea(area) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        self.area = area
    }
    override func mouseEntered(with event: NSEvent) { hover = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hover = false; needsDisplay = true }
    override func resetCursorRects() { if isEnabled { addCursorRect(bounds, cursor: .pointingHand) } }
    override func draw(_ rect: NSRect) {
        let solid = kind == .solid
        let hot = isEnabled && hover
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 5, yRadius: 5)
        let fg = !isEnabled ? NSColor(white: 0.39, alpha: 1) :
            solid ? .black : kind == .danger ? accent : hot ? .white : kind == .quiet ? muted : ink
        if solid && isEnabled || hot || isHighlighted {
            let fill: NSColor = solid ? (isHighlighted ? muted : hot ? .white : ink) : NSColor(white: isHighlighted ? 0.17 : 0.09, alpha: 1)
            fill.setFill()
            shape.fill()
        }
        if kind == .outline || solid && !isEnabled {
            (hot ? muted : NSColor(white: 0.28, alpha: 1)).setStroke()
            shape.stroke()
        }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let title = NSAttributedString(string: self.title, attributes: [.font: type(pointSize, solid ? .semibold : .medium), .foregroundColor: fg, .paragraphStyle: style])
        let iconWidth: CGFloat = symbol.isEmpty ? 0 : self.title.isEmpty ? 16 : 22
        let textWidth = min(ceil(title.size().width), bounds.width - iconWidth - 6)
        let start: CGFloat = leftAlign ? 8 : floor((bounds.width - textWidth - iconWidth)/2)
        if !symbol.isEmpty, let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: self.title.isEmpty ? 15 : 13, weight: .regular)) {
            let tinted = NSImage(size: image.size, flipped: false) { imageRect in
                image.draw(in: imageRect)
                fg.setFill()
                imageRect.fill(using: .sourceIn)
                return true
            }
            let width = min(18, tinted.size.width), height = width * tinted.size.height/tinted.size.width
            tinted.draw(in: NSRect(x: start+(16-width)/2, y: (bounds.height-height)/2, width: width, height: height))
        }
        if !self.title.isEmpty {
            title.draw(in: NSRect(x: start+iconWidth, y: floor((bounds.height - title.size().height)/2),
                                  width: textWidth, height: ceil(title.size().height)+1))
        }
    }
}

final class Editor: NSTextView {
    var hint = ""
    var changed: (() -> Void)?
    var entered: (() -> Void)?
    override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder()
        if result { entered?() }
        return result
    }
    override func didChangeText() {
        super.didChangeText()
        needsDisplay = true
        changed?()
    }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if string.isEmpty {
            (hint as NSString).draw(at: NSPoint(x: 0, y: 0),
                                    withAttributes: [.font: font ?? type(16), .foregroundColor: NSColor(white: 0.53, alpha: 1)])
        }
    }
    func set(_ text: String) {
        undoManager?.removeAllActions(withTarget: self)
        string = text
        setSelectedRange(NSRange(location: 0, length: 0))
        scrollToBeginningOfDocument(nil)
        needsDisplay = true
    }
}

final class TextArea: NSScrollView {
    let edit = Editor()
    init(_ hint: String, size: CGFloat = 16) {
        super.init(frame: NSRect(x: 0, y: 0, width: 480, height: 90))
        drawsBackground = false
        hasVerticalScroller = true
        autohidesScrollers = true
        scrollerStyle = .overlay
        borderType = .noBorder
        edit.frame = contentView.bounds
        edit.isRichText = false
        edit.importsGraphics = false
        edit.isAutomaticQuoteSubstitutionEnabled = false
        edit.isAutomaticDashSubstitutionEnabled = false
        edit.isAutomaticTextReplacementEnabled = false
        edit.isAutomaticSpellingCorrectionEnabled = false
        edit.isContinuousSpellCheckingEnabled = false
        edit.isAutomaticLinkDetectionEnabled = false
        edit.usesFindBar = false
        edit.hint = hint
        edit.setAccessibilityLabel(hint)
        edit.font = type(size)
        edit.drawsBackground = false
        edit.textColor = ink
        edit.insertionPointColor = ink
        edit.selectedTextAttributes = [.foregroundColor: NSColor.black, .backgroundColor: ink]
        edit.isVerticallyResizable = true
        edit.isHorizontallyResizable = false
        edit.autoresizingMask = [.width]
        edit.textContainerInset = .zero
        edit.textContainer?.widthTracksTextView = true
        edit.textContainer?.lineFragmentPadding = 0
        edit.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4
        edit.defaultParagraphStyle = paragraph
        edit.typingAttributes = [.paragraphStyle: paragraph, .foregroundColor: ink, .font: type(size)]
        edit.allowsUndo = true
        documentView = edit
    }
    required init?(coder: NSCoder) { fatalError() }
}

enum Comparison {
    // Mark changes in the two original panes, so neither version contains
    // spliced or duplicated words from the other side of the comparison.
    static func diff(_ before: String, _ after: String) -> (NSAttributedString, NSAttributedString) {
        let pattern = before.utf8.count + after.utf8.count > 12000 ? #"[^\n]+\n?|\n"# : #"\S+\s*|\s+"#
        let re = try! NSRegularExpression(pattern: pattern)
        func parts(_ s: String) -> [String] {
            let value = s as NSString
            let tokens = re.matches(in: s, range: NSRange(location: 0, length: value.length)).map { value.substring(with: $0.range) }
            return tokens.count > 1800 ? [s] : tokens
        }
        let a = parts(before), b = parts(after)
        let key: (String) -> String = { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        let changes = b.map(key).difference(from: a.map(key))
        let added = Set(changes.insertions.compactMap { if case .insert(let i, _, _) = $0 { return i }; return nil })
        let removed = Set(changes.removals.compactMap { if case .remove(let i, _, _) = $0 { return i }; return nil })
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 4
        func mark(_ tokens: [String], changes: Set<Int>, new: Bool) -> NSAttributedString {
            let value = NSMutableAttributedString()
            for (i, text) in tokens.enumerated() {
                var attrs: [NSAttributedString.Key: Any] = [.font: type(new ? 16 : 17), .foregroundColor: muted, .paragraphStyle: style]
                if changes.contains(i) {
                    attrs[.foregroundColor] = new ? ink : accent
                    attrs[new ? .underlineStyle : .strikethroughStyle] = NSUnderlineStyle.single.rawValue
                }
                value.append(NSAttributedString(string: text, attributes: attrs))
            }
            return value
        }
        return (mark(a, changes: removed, new: false), mark(b, changes: added, new: true))
    }
}
