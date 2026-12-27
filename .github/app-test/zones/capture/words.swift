// Temporary: prints the text in the front window of an app. words BUNDLE-ID
import AppKit
func got(_ e: AXUIElement, _ name: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil }
guard CommandLine.arguments.count > 1, let who = NSRunningApplication.runningApplications(withBundleIdentifier: CommandLine.arguments[1]).first else { print("(the app does not run)"); exit(1) }
let top = AXUIElementCreateApplication(who.processIdentifier)
AXUIElementSetMessagingTimeout(top, 4)
guard let window = got(top, "AXFocusedWindow") ?? got(top, "AXMainWindow") else { print("(no front window)"); exit(1) }
var queue: [AXUIElement] = [window as! AXUIElement], seen = 0
while !queue.isEmpty, seen < 400 {
    let e = queue.removeFirst(); seen += 1
    if let role = got(e, "AXRole") as? String, role == "AXTextArea" {
        let text = got(e, "AXValue") as? String ?? ""
        print(text.replacingOccurrences(of: "\n", with: " / ")); exit(0)
    }
    if let more = got(e, "AXChildren") as? [AXUIElement] { queue += more }
}
print("(no text in the front window)")
