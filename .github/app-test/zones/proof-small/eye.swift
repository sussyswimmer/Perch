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
func launcher() -> AXUIElement? {
    for w in windows() {
        let f: CGRect = frame(w)
        if Int(f.width) == 870 && Int(f.height) == 610 { return w }
    }
    return nil
}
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
        let value: String = (role == "AXStaticText" || role == "AXHeading") ? text(e, "AXValue") : ""
        let parts: [String] = [text(e, "AXTitle"), text(e, "AXDescription"), value]
        let label: String = parts.filter { !$0.isEmpty }.joined(separator: " | ")
        let shell: Bool = role == "AXGroup" && !kids(e).isEmpty
        // The fixed parts of the window: printed in short or not at all, and not counted.
        if ["Ask Claude", "⇥", "Launcher Settings", "Actions, ⌘ K"].contains(label) { return false }
        if role == "AXButton" && label.hasSuffix(", ↩") { print("  ↩ " + label.dropLast(3)); return false }
        if !label.isEmpty && !shell {
            let on: Bool = (attr(e, "AXSelected") as? Bool) == true
            let flat: String = String(label.replacingOccurrences(of: "\n", with: "⏎").prefix(170))
            var line: String = on ? "  * " : "  - "
            if role != "AXButton" { line += "(" + String(role.dropFirst(2)) + ") " }
            print(line + flat)
            n += 1
            return role != "AXButton"
        }
        return true
    }
case "keys": // keys TEXT TAIL: types 24 ms a key and stays alive TAIL seconds after the last one
    let made = CGEventSource(stateID: .hidSystemState)
    for ch in args[1] {
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: made, virtualKey: 0, keyDown: down)
            let u: [UInt16] = Array(String(ch).utf16)
            e?.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u)
            e?.flags = []
            e?.post(tap: .cghidEventTap)
            usleep(12000)
        }
    }
    usleep(UInt32((Double(args[2]) ?? 1) * 1_000_000))
case "field": // what is typed in the launcher
    guard let w = launcher() else { print("(closed)"); exit(1) }
    var typed = "(no field)", got = false
    walk(w) { e, _ in
        if got { return false }
        if text(e, "AXRole") == "AXTextField" { typed = text(e, "AXValue"); got = true }
        return !got
    }
    print(typed)
case "doc": // the text of the document in front in TextEdit
    guard let a = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == "com.apple.TextEdit" }) else { print("(TextEdit is closed)"); exit(1) }
    let app = AXUIElementCreateApplication(a.processIdentifier)
    var front: AXUIElement? = nil
    if let m = attr(app, "AXMainWindow") { front = (m as! AXUIElement) } else if let all = attr(app, "AXWindows") as? [AXUIElement] { front = all.first }
    guard let page = front else { print("(no window)"); exit(1) }
    var words = "(no text)", hit = false
    walk(page) { e, _ in
        if hit { return false }
        if text(e, "AXRole") == "AXTextArea" { words = text(e, "AXValue"); hit = true }
        return !hit
    }
    FileHandle.standardOutput.write(words.data(using: .utf8)!)
case "apps": // the open apps, the hidden ones in brackets
    let open = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
    var names: [String] = []
    for a in open { let n: String = a.localizedName ?? "?"; names.append(a.isHidden ? "(" + n + ")" : n) }
    print(names.joined(separator: ", "))
case "wins": // wins APP: its windows, a minimized one marked
    guard let a = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == args[1] }) else { print("(closed)"); exit(1) }
    let list = attr(AXUIElementCreateApplication(a.processIdentifier), "AXWindows") as? [AXUIElement] ?? []
    for w in list {
        let f: CGRect = frame(w)
        let small: Bool = (attr(w, "AXMinimized") as? Bool) == true
        let place: String = " \(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))x\(Int(f.height))"
        print("  " + text(w, "AXTitle") + place + (small ? " minimized" : ""))
    }
    if list.isEmpty { print("  no windows") }
case "subs": // subs APP: what kind each window says it is
    guard let a = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == args[1] }) else { print("(closed)"); exit(1) }
    let found = attr(AXUIElementCreateApplication(a.processIdentifier), "AXWindows") as? [AXUIElement] ?? []
    var kinds: [String] = []
    for w in found { kinds.append(text(w, "AXTitle") + "=" + text(w, "AXSubrole")) }
    print("  kinds: " + kinds.joined(separator: " "))
case "said": // every text in the windows of Perch above the ordinary level: the notices
    var out: [String] = []
    for w in windows() {
        let f: CGRect = frame(w)
        if text(w, "AXSubrole") == "AXStandardWindow" || Int(f.height) == 610 || f.minY >= 5 { continue }
        walk(w) { e, _ in
            let all: [String] = [text(e, "AXDescription"), text(e, "AXValue"), text(e, "AXTitle")]
            let s: String = all.filter { !$0.isEmpty }.joined(separator: " | ")
            if !s.isEmpty { out.append(s.replacingOccurrences(of: "\n", with: "⏎")) }
            return true
        }
    }
    print("  said: " + out.prefix(14).joined(separator: " ; "))
case "get": // the text on the clipboard, byte for byte
    FileHandle.standardOutput.write((NSPasteboard.general.string(forType: .string) ?? "(nil)").data(using: .utf8)!)
case "types": print("  types:", (NSPasteboard.general.types ?? []).map(\.rawValue).joined(separator: ", "))
case "put": // put FILE [extra type]: a text on the clipboard, as an app copies it
    let bytes: Data = (try? Data(contentsOf: URL(fileURLWithPath: args[1]))) ?? Data()
    let s: String = String(decoding: bytes, as: UTF8.self)
    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string)
    if args.count > 2 { NSPasteboard.general.setData(Data(), forType: .init(args[2])) }
case "say": NSPasteboard.general.clearContents(); NSPasteboard.general.setString(args.dropFirst().joined(separator: " "), forType: .string)
default: print("?"); exit(2)
}
