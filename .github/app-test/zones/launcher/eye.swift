import AppKit
import ApplicationServices
// Temporary: reads the launcher window and the clipboard for the launcher zone.
setvbuf(stdout, nil, _IOLBF, 0)
let args = Array(CommandLine.arguments.dropFirst())
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func text(_ e: AXUIElement, _ n: String) -> String {
    guard let v = attr(e, n) else { return "" }
    if let s = v as? String { return s }
    if let n = v as? NSNumber { return n.stringValue }
    return ""
}
func frame(_ e: AXUIElement) -> CGRect {
    var p = CGPoint.zero, s = CGSize.zero
    if let v = attr(e, "AXPosition") { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
    if let v = attr(e, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &s) }
    return CGRect(origin: p, size: s)
}
func kids(_ e: AXUIElement) -> [AXUIElement] { attr(e, "AXChildren") as? [AXUIElement] ?? [] }
func perch() -> AXUIElement? {
    NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == "dev.perch.Perch" }.map { AXUIElementCreateApplication($0.processIdentifier) }
}
func windows() -> [AXUIElement] { perch().flatMap { attr($0, "AXWindows") as? [AXUIElement] } ?? [] }
func launcher() -> AXUIElement? { windows().first { let f = frame($0); return Int(f.width) == 870 && Int(f.height) == 610 } }
func walk(_ e: AXUIElement, _ depth: Int = 0, _ visit: (AXUIElement, Int) -> Bool) { if visit(e, depth) { for k in kids(e) { walk(k, depth + 1, visit) } } }
switch args.first ?? "" {
case "shown": exit(launcher() == nil ? 1 : 0)
case "rows": // rows [max]: the field, then each row. A star marks the chosen one.
    guard let w = launcher() else { print("  (launcher is closed)"); exit(1) }
    let most = args.count > 1 ? Int(args[1]) ?? 60 : 60
    var n = 0
    walk(w) { e, _ in
        if n >= most { return false }
        let role = text(e, "AXRole")
        if role == "AXTextField" || role == "AXTextArea" || role == "AXSecureTextField" { print("  [" + text(e, "AXValue") + "]"); return false }
        let label = [text(e, "AXTitle"), text(e, "AXDescription"), role == "AXStaticText" || role == "AXHeading" ? text(e, "AXValue") : ""].filter { !$0.isEmpty }.joined(separator: " | ")
        if !label.isEmpty, role != "AXGroup" || kids(e).isEmpty {
            let on = (attr(e, "AXSelected") as? Bool) == true
            print("  " + (on ? "* " : "- ") + (role == "AXButton" ? "" : "(" + role.dropFirst(2) + ") ") + label.replacingOccurrences(of: "\n", with: "⏎").prefix(170))
            n += 1
            return role != "AXButton"
        }
        return true
    }
case "said": // every text in the windows of Perch above the ordinary level: the notices
    var out: [String] = []
    for w in windows() where text(w, "AXSubrole") != "AXStandardWindow" && Int(frame(w).height) != 610 && frame(w).minY < 5 {
        walk(w) { e, _ in
            let s = [text(e, "AXDescription"), text(e, "AXValue"), text(e, "AXTitle")].filter { !$0.isEmpty }.joined(separator: " | ")
            if !s.isEmpty { out.append(s.replacingOccurrences(of: "\n", with: "⏎")) }
            return true
        }
    }
    print("  said: " + out.prefix(14).joined(separator: " ; "))
case "get": // the text on the clipboard, byte for byte
    FileHandle.standardOutput.write((NSPasteboard.general.string(forType: .string) ?? "(nil)").data(using: .utf8)!)
case "types": print("  types:", (NSPasteboard.general.types ?? []).map(\.rawValue).joined(separator: ", "))
case "put": // put FILE [extra type]: a text on the clipboard, as an app copies it
    let s = String(decoding: (try? Data(contentsOf: URL(fileURLWithPath: args[1]))) ?? Data(), as: UTF8.self)
    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string)
    if args.count > 2 { NSPasteboard.general.setData(Data(), forType: .init(args[2])) }
case "say": NSPasteboard.general.clearContents(); NSPasteboard.general.setString(args.dropFirst().joined(separator: " "), forType: .string)
default: print("?"); exit(2)
}
