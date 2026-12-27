import AppKit
import ApplicationServices
// A small app for the checks: one window at the lower left, or none at all when its Info.plist says that it shows no Dock icon.
// As a tool: --quit PID ; --frame ID ; --put ID x y w h : the first window of the app with that identifier
let args = CommandLine.arguments
func window(_ id: String) -> AXUIElement? {
    guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first else { return nil }
    var list: CFTypeRef?; AXUIElementCopyAttributeValue(AXUIElementCreateApplication(app.processIdentifier), "AXWindows" as CFString, &list)
    return (list as? [AXUIElement])?.first
}
if args.count > 2, args[1] == "--quit" { exit(NSRunningApplication(processIdentifier: Int32(args[2]) ?? 0)?.terminate() == true ? 0 : 1) }
if args.count > 6, args[1] == "--put", let w = window(args[2]) {
    var p = CGPoint(x: Double(args[3])!, y: Double(args[4])!), s = CGSize(width: Double(args[5])!, height: Double(args[6])!)
    for _ in 0..<2 {
        AXUIElementSetAttributeValue(w, "AXSize" as CFString, AXValueCreate(.cgSize, &s)!); AXUIElementSetAttributeValue(w, "AXPosition" as CFString, AXValueCreate(.cgPoint, &p)!)
    }
    AXUIElementPerformAction(w, "AXRaise" as CFString); exit(0)
}
if args.count > 2, args[1] == "--frame" {
    guard let w = window(args[2]) else { print("none"); exit(1) }
    var p = CGPoint.zero, s = CGSize.zero, v: CFTypeRef?
    if AXUIElementCopyAttributeValue(w, "AXPosition" as CFString, &v) == .success { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
    if AXUIElementCopyAttributeValue(w, "AXSize" as CFString, &v) == .success { AXValueGetValue(v as! AXValue, .cgSize, &s) }
    print(Int(p.x), Int(p.y), Int(s.width), Int(s.height)); exit(0)
}
final class Delegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    func applicationDidFinishLaunching(_ note: Notification) {
        guard Bundle.main.object(forInfoDictionaryKey: "LSUIElement") as? Bool != true else { return }
        window = NSWindow(contentRect: NSRect(x: 10, y: 120, width: 240, height: 90), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Probe"
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()
    }
}
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
if Bundle.main.object(forInfoDictionaryKey: "LSUIElement") as? Bool != true { app.setActivationPolicy(.regular) }
let bar = NSMenu(), top = NSMenuItem(), sub = NSMenu(title: "Probe")
sub.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")); top.submenu = sub; bar.addItem(top)
app.mainMenu = bar
app.run()
