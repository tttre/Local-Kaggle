import AppKit
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 180), styleMask: [.closable,.titled], backing: .buffered, defer: false)
w.title = "PromptKit • Disposable draft"
w.center()
let edit = NSTextView(frame: w.contentView!.bounds)
edit.isRichText = false
edit.font = .systemFont(ofSize: 16)
edit.textContainerInset = NSSize(width: 16, height: 16)
edit.string = "can you please translate good morning into Italian"
w.contentView = edit
w.makeKeyAndOrderFront(nil)
w.makeFirstResponder(edit)
let menu = NSMenu()
let sub = NSMenu()
menu.addItem(withTitle: "Test", action: nil, keyEquivalent: "").submenu = sub
sub.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
app.mainMenu = menu
app.activate(ignoringOtherApps: true)
app.run()
