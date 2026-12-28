import AppKit
import ApplicationServices
// Temporary: the app in front, whom macOS names as having the keyboard, and what Finder says of its own front window.
func got(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func name(_ p: pid_t) -> String { NSRunningApplication(processIdentifier: p)?.localizedName ?? "pid \(p)" }
let all = AXUIElementCreateSystemWide(); AXUIElementSetMessagingTimeout(all, 1)
var said = "nobody"
if let v = got(all, "AXFocusedUIElement") {
    let e = v as! AXUIElement; var p: pid_t = 0; AXUIElementGetPid(e, &p)
    var can: DarwinBoolean = false; let ok = AXUIElementIsAttributeSettable(e, "AXSelectedTextRange" as CFString, &can) == .success && can.boolValue
    said = "\(name(p)) \(got(e, "AXRole") as? String ?? "?")\(ok ? " text" : "")"
}
var win = "none"
if let f = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first {
    let a = AXUIElementCreateApplication(f.processIdentifier); AXUIElementSetMessagingTimeout(a, 1)
    if let w = got(a, "AXFocusedWindow") { win = "\(got(w as! AXUIElement, "AXSubrole") as? String ?? "?") \"\(got(w as! AXUIElement, "AXTitle") as? String ?? "")\"" }
}
print("front \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "none"), keyboard at \(said), Finder's window \(win)")
