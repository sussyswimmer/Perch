import AppKit
// Temporary. An app that writes down that it was asked to quit. With PERCHSTAY in its bundle it says no.
final class D: NSObject, NSApplicationDelegate {
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        try? Data().write(to: URL(fileURLWithPath: "/tmp/asked-" + (Bundle.main.bundleIdentifier ?? "")))
        return Bundle.main.object(forInfoDictionaryKey: "PERCHSTAY") == nil ? .terminateNow : .terminateCancel
    }
}
let d = D()
NSApplication.shared.delegate = d
NSApp.setActivationPolicy(Bundle.main.object(forInfoDictionaryKey: "LSUIElement") == nil ? .regular : .accessory)
let w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
w.makeKeyAndOrderFront(nil)
NSApp.activate(ignoringOtherApps: true)
NSApp.run()
