import AppKit
import ApplicationServices
// Temporary: the switch of Perch in System Settings, Accessibility.
// flip listen SECONDS : writes down both notices of macOS. flip asks : who asks for a password, and puts the keys into its field.
// flip value : 0 or 1. flip press : presses it and says when. flip tree : what the window holds. flip notice : the notice of System Settings once more.
alarm(40)
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func text(_ e: AXUIElement, _ n: String) -> String { if let s = attr(e, n) as? String { return s }; return (attr(e, n) as? NSNumber)?.stringValue ?? "" }
func kids(_ e: AXUIElement) -> [AXUIElement] { attr(e, "AXChildren") as? [AXUIElement] ?? [] }
let order = CommandLine.arguments.dropFirst().first ?? "value"
let who = ProcessInfo.processInfo.environment["WHO"] ?? "Perch"
if order == "notice" {
    DistributedNotificationCenter.default().postNotificationName(Notification.Name("com.apple.accessibility.api"), object: nil, userInfo: nil, deliverImmediately: true)
    print(String(format: "notice %.4f", Date().timeIntervalSince1970)); exit(0)
}
if order == "listen" {
    let long = Double(CommandLine.arguments[2])!; alarm(UInt32(long) + 5); setvbuf(stdout, nil, _IOLBF, 0)
    func say(_ what: String) { print(String(format: "%.4f ", Date().timeIntervalSince1970) + what) }
    DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: nil) { _ in say("accessibility") }
    typealias Register = @convention(c) (UnsafePointer<CChar>, UnsafeMutablePointer<Int32>, DispatchQueue, @escaping @convention(block) (Int32) -> Void) -> UInt32
    var token: Int32 = 0
    if let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "notify_register_dispatch") {
        _ = unsafeBitCast(symbol, to: Register.self)("com.apple.tcc.access.changed", &token, DispatchQueue.main) { _ in say("any") }
    }
    say("listens"); RunLoop.main.run(until: Date().addingTimeInterval(long)); exit(0)
}
if order == "asks" {
    // The window that asks may belong to a helper without a place in the list of apps.
    let shown = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    var seen = Set<pid_t>(), any = false
    for w in shown {
        guard let pid = w["kCGWindowOwnerPID"] as? pid_t, seen.insert(pid).inserted else { continue }
        let one = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(one, 1)
        var queue = attr(one, "AXWindows") as? [AXUIElement] ?? [], n = 0
        while !queue.isEmpty, n < 1500 {
            let e = queue.removeFirst(); n += 1
            if text(e, "AXSubrole") == "AXSecureTextField" {
                any = true
                print("asks:", w["kCGWindowOwnerName"] as? String ?? "?", "field", AXUIElementSetAttributeValue(e, "AXFocused" as CFString, kCFBooleanTrue).rawValue)
            }
            queue += kids(e)
        }
    }
    if !any { print("nobody asks") }
    exit(any ? 0 : 1)
}
guard let settings = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == "com.apple.systempreferences" }) else { print("closed"); exit(1) }
let root = AXUIElementCreateApplication(settings.processIdentifier); AXUIElementSetMessagingTimeout(root, 3)
var queue = attr(root, "AXWindows") as? [AXUIElement] ?? [], n = 0, found: AXUIElement?, others: [AXUIElement] = []
while !queue.isEmpty, n < 6000 {
    let e = queue.removeFirst(); n += 1
    let role = text(e, "AXRole")
    if order == "tree" { print(role, text(e, "AXSubrole"), "id=" + text(e, "AXIdentifier"), "title=" + text(e, "AXTitle"), "desc=" + text(e, "AXDescription"), "value=" + String(text(e, "AXValue").prefix(60))) }
    if text(e, "AXIdentifier") == who + "_Toggle" { found = e; if order != "tree" { break } }
    if role == "AXCheckBox" || role == "AXSwitch" || text(e, "AXSubrole") == "AXSwitch" { others.append(e) }
    queue += kids(e)
}
if order == "tree" { exit(0) }
/// Whether something in this row is called Perch.
func named(_ e: AXUIElement, _ depth: Int = 0) -> Bool {
    if ["AXTitle", "AXDescription", "AXValue"].contains(where: { text(e, $0) == who }) { return true }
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
