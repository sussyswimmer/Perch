// Temporary: setframe APP X Y WIDTH HEIGHT [TITLE] puts a window of an app there through Accessibility and prints where it then is.
// It takes the window with that title, or the front one. Unlike AppleScript it needs no leave to control the app.
import AppKit
import ApplicationServices

func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func text(_ e: AXUIElement, _ n: String) -> String { attr(e, n) as? String ?? "" }
func give_up(_ why: String) -> Never { print(why); exit(1) }

let a = CommandLine.arguments
guard a.count >= 6, let x = Double(a[2]), let y = Double(a[3]), let w = Double(a[4]), let h = Double(a[5]) else { give_up("setframe APP X Y WIDTH HEIGHT [TITLE]") }
guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == a[1] || $0.bundleIdentifier == a[1] }) else { give_up("\(a[1]) does not run") }
let all = attr(AXUIElementCreateApplication(app.processIdentifier), "AXWindows") as? [AXUIElement] ?? []
let plain = all.filter { text($0, "AXSubrole") == "AXStandardWindow" }
guard let window = plain.first(where: { a.count > 6 && text($0, "AXTitle") == a[6] }) ?? plain.first ?? all.first else {
    give_up("\(a[1]) has no window for Accessibility, which is \(AXIsProcessTrusted() ? "allowed" : "not allowed")")
}
var p = CGPoint(x: x, y: y), s = CGSize(width: w, height: h)
var moved = AXError.success, sized = AXError.success
// Twice, as the place it comes from may not leave room for the size.
for _ in 0..<2 {
    sized = AXUIElementSetAttributeValue(window, "AXSize" as CFString, AXValueCreate(.cgSize, &s)!)
    moved = AXUIElementSetAttributeValue(window, "AXPosition" as CFString, AXValueCreate(.cgPoint, &p)!)
}
if let v = attr(window, "AXPosition") { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
if let v = attr(window, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &s) }
print("\(a[1]) \"\(text(window, "AXTitle"))\" is at \(Int(p.x)) \(Int(p.y)) \(Int(s.width)) \(Int(s.height)), answers \(moved.rawValue) \(sized.rawValue)")
