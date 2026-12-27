import AppKit
import ApplicationServices
// Temporary: the switch of Perch in System Settings, Accessibility.
// flip value : 0 or 1. flip press : presses it and says when. flip tree : what the window holds. flip notice : the notice of System Settings once more.
alarm(40)
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func text(_ e: AXUIElement, _ n: String) -> String { if let s = attr(e, n) as? String { return s }; return (attr(e, n) as? NSNumber)?.stringValue ?? "" }
func kids(_ e: AXUIElement) -> [AXUIElement] { attr(e, "AXChildren") as? [AXUIElement] ?? [] }
let order = CommandLine.arguments.dropFirst().first ?? "value"
if order == "notice" {
    DistributedNotificationCenter.default().postNotificationName(Notification.Name("com.apple.accessibility.api"), object: nil, userInfo: nil, deliverImmediately: true)
    print(String(format: "notice %.4f", Date().timeIntervalSince1970)); exit(0)
}
guard let settings = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == "com.apple.systempreferences" }) else { print("closed"); exit(1) }
let root = AXUIElementCreateApplication(settings.processIdentifier); AXUIElementSetMessagingTimeout(root, 3)
var queue = attr(root, "AXWindows") as? [AXUIElement] ?? [], n = 0, found: AXUIElement?, others: [AXUIElement] = []
while !queue.isEmpty, n < 6000 {
    let e = queue.removeFirst(); n += 1
    let role = text(e, "AXRole")
    if order == "tree" { print(role, text(e, "AXSubrole"), "id=" + text(e, "AXIdentifier"), "title=" + text(e, "AXTitle"), "desc=" + text(e, "AXDescription"), "value=" + String(text(e, "AXValue").prefix(60))) }
    if text(e, "AXIdentifier") == "Perch_Toggle" { found = e; if order != "tree" { break } }
    if role == "AXCheckBox" || role == "AXSwitch" || text(e, "AXSubrole") == "AXSwitch" { others.append(e) }
    queue += kids(e)
}
if order == "tree" { exit(0) }
/// Whether something in this row is called Perch.
func named(_ e: AXUIElement, _ depth: Int = 0) -> Bool {
    if ["AXTitle", "AXDescription", "AXValue"].contains(where: { text(e, $0) == "Perch" }) { return true }
    return depth < 3 && kids(e).contains { named($0, depth + 1) }
}
if found == nil {
    found = others.first { named($0) } ?? others.first { e in attr(e, "AXParent").map { named($0 as! AXUIElement) } ?? false }
}
guard let toggle = found else { print("none"); exit(1) }
if order == "press" {
    let before = Date().timeIntervalSince1970, was = text(toggle, "AXValue")
    let answer = AXUIElementPerformAction(toggle, "AXPress" as CFString).rawValue
    print(String(format: "pressed %.4f to %.4f", before, Date().timeIntervalSince1970) + " answer \(answer), it was \(was)")
} else { print(text(toggle, "AXValue")) }
