import AppKit
// --read FOLDER: lists that folder and says how it went, as any app could.
if CommandLine.arguments.count > 2, CommandLine.arguments[1] == "--read" {
    let n = try? FileManager.default.contentsOfDirectory(atPath: CommandLine.arguments[2]).count
    try? "read \(n.map(String.init) ?? "nothing")\n".write(toFile: NSHomeDirectory() + "/probe-tools/read.txt", atomically: true, encoding: .utf8)
    exit(0)
}
// A small app for the checks: one window with text, and a menu with Quit, Close, Undo and Select All.
final class Delegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Probe"
    func applicationDidFinishLaunching(_ note: Notification) {
        window = NSWindow(contentRect: NSRect(x: 40, y: 560, width: 320, height: 160), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = name
        window.isReleasedWhenClosed = false
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 320, height: 160))
        text.string = "text of " + name
        text.allowsUndo = true
        window.contentView = text
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(text)
        NSApp.activate(ignoringOtherApps: true)
    }
}
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
let bar = NSMenu()
func menu(_ title: String, _ items: [(String, Selector, String)]) {
    let top = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    let sub = NSMenu(title: title)
    for (name, action, key) in items { sub.addItem(NSMenuItem(title: name, action: action, keyEquivalent: key)) }
    top.submenu = sub
    bar.addItem(top)
}
menu("Probe", [("Quit", #selector(NSApplication.terminate(_:)), "q")])
menu("File", [("Close", #selector(NSWindow.performClose(_:)), "w")])
menu("Edit", [("Undo", Selector(("undo:")), "z"), ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")])
app.mainMenu = bar
app.run()
