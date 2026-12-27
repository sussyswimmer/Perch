import AppKit
import ApplicationServices

// Temporary: a hand and an eye for the app test. Posts real mouse and key events, reads the
// accessibility tree and the window list. Coordinates are global, from the TOP left, in points.

setvbuf(stdout, nil, _IOLBF, 0)
var args = Array(CommandLine.arguments.dropFirst())
func die(_ s: String) -> Never { FileHandle.standardError.write((s + "\n").data(using: .utf8)!); exit(1) }
func num(_ i: Int) -> CGFloat { guard args.indices.contains(i), let d = Double(args[i]) else { die("number expected at \(i): \(args)") }; return CGFloat(d) }
func opt(_ i: Int) -> String? { args.indices.contains(i) ? args[i] : nil }
func nap(_ s: Double) { usleep(useconds_t(s * 1_000_000)) }

let names: [String: CGKeyCode] = [
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15,
    "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29,
    "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "return": 36, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42,
    ",": 43, "/": 44, "n": 45, "m": 46, ".": 47, "tab": 48, "space": 49, "`": 50, "delete": 51, "esc": 53, "escape": 53,
    "cmd": 55, "shift": 56, "capslock": 57, "opt": 58, "alt": 58, "ctrl": 59, "rshift": 60, "ropt": 61, "rctrl": 62, "fn": 63,
    "home": 115, "pageup": 116, "fwddelete": 117, "end": 119, "pagedown": 121, "left": 123, "right": 124, "down": 125, "up": 126,
    "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111, "enter": 76,
]
let masks: [String: CGEventFlags] = ["cmd": .maskCommand, "shift": .maskShift, "rshift": .maskShift, "opt": .maskAlternate, "alt": .maskAlternate, "ropt": .maskAlternate, "ctrl": .maskControl, "rctrl": .maskControl, "fn": .maskSecondaryFn]
let source = CGEventSource(stateID: .hidSystemState)

func mouse(_ type: CGEventType, _ p: CGPoint, _ button: CGMouseButton = .left, clicks: Int = 1, flags: CGEventFlags = []) {
    guard let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: p, mouseButton: button) else { return }
    if type != .mouseMoved { e.setIntegerValueField(.mouseEventClickState, value: Int64(clicks)) }
    e.flags = flags
    e.post(tap: .cghidEventTap)
}
func glide(to p: CGPoint, steps: Int = 8) {
    let from = CGEvent(source: nil)?.location ?? p
    for i in 1...steps {
        let k = CGFloat(i) / CGFloat(steps)
        mouse(.mouseMoved, CGPoint(x: from.x + (p.x - from.x) * k, y: from.y + (p.y - from.y) * k)); nap(0.012)
    }
}
func click(_ p: CGPoint, times: Int = 1, button: CGMouseButton = .left, flags: CGEventFlags = []) {
    glide(to: p); nap(0.06)
    let (down, up): (CGEventType, CGEventType) = button == .left ? (.leftMouseDown, .leftMouseUp) : button == .right ? (.rightMouseDown, .rightMouseUp) : (.otherMouseDown, .otherMouseUp)
    for n in 1...max(times, 1) {
        mouse(down, p, button, clicks: n, flags: flags); nap(0.04); mouse(up, p, button, clicks: n, flags: flags); nap(0.08)
    }
}
func flags(_ parts: [String]) -> CGEventFlags { parts.reduce(into: CGEventFlags()) { if let m = masks[$1] { $0.insert(m) } } }
func key(_ code: CGKeyCode, _ down: Bool, _ f: CGEventFlags) {
    let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down); e?.flags = f; e?.post(tap: .cghidEventTap)
}
/// "cmd+shift+4": the modifiers go down one by one, as on a keyboard, then the key, then all come up.
func chord(_ text: String) {
    var parts = text.lowercased().components(separatedBy: "+")
    if text.hasSuffix("++") || text == "+" { parts = parts.filter { !$0.isEmpty } + ["shift", "="] }
    let mods = parts.filter { masks[$0] != nil }, keys = parts.filter { masks[$0] == nil }
    var held = CGEventFlags()
    for m in mods { held.insert(masks[m]!); key(names[m]!, true, held); nap(0.02) }
    for k in keys { guard let c = names[k] else { die("no key \(k)") }; key(c, true, held); nap(0.03); key(c, false, held); nap(0.03) }
    for m in mods.reversed() { held.remove(masks[m]!); key(names[m]!, false, held); nap(0.02) }
}

// MARK: accessibility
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
func actions(_ e: AXUIElement) -> [String] { var a: CFArray?; AXUIElementCopyActionNames(e, &a); return a as? [String] ?? [] }
func app(_ name: String) -> AXUIElement {
    if let pid = Int32(name) { return AXUIElementCreateApplication(pid) }
    let all = NSWorkspace.shared.runningApplications
    guard let r = all.first(where: { $0.bundleIdentifier == name }) ?? all.first(where: { $0.localizedName == name }) else { die("no running app \(name)") }
    return AXUIElementCreateApplication(r.processIdentifier)
}
let target = ProcessInfo.processInfo.environment["AXAPP"] ?? "dev.perch.Perch"
func roots(_ a: AXUIElement) -> [AXUIElement] {
    var list = attr(a, "AXWindows") as? [AXUIElement] ?? []
    for k in kids(a) where !list.contains(where: { CFEqual($0, k) }) { list.append(k) }
    if let extras = attr(a, "AXExtrasMenuBar") { list.append(extras as! AXUIElement) }
    return list
}
func line(_ e: AXUIElement) -> String {
    let f = frame(e)
    var s = text(e, "AXRole")
    let sub = text(e, "AXSubrole"); if !sub.isEmpty { s += "/" + sub }
    for (label, name) in [("", "AXTitle"), ("desc", "AXDescription"), ("value", "AXValue"), ("help", "AXHelp"), ("id", "AXIdentifier")] {
        let t = text(e, name).replacingOccurrences(of: "\n", with: "⏎")
        if !t.isEmpty { s += (label.isEmpty ? " " : " \(label)=") + "\"" + t.prefix(140) + "\"" }
    }
    if let on = attr(e, "AXEnabled") as? Bool, !on { s += " DISABLED" }
    s += " [\(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))x\(Int(f.height))]"
    let a = actions(e).filter { $0 != "AXScrollToVisible" && $0 != "AXShowMenu" }
    if !a.isEmpty { s += " {" + a.map { $0.hasPrefix("AX") ? $0 : String($0.prefix(60)).replacingOccurrences(of: "\n", with: " ") }.joined(separator: ",") + "}" }
    return s
}
var seen = 0
func dump(_ e: AXUIElement, _ depth: Int, _ limit: Int) {
    seen += 1; if seen > 4000 { return }
    print(String(repeating: "  ", count: depth) + line(e))
    if depth < limit { for k in kids(e) { dump(k, depth + 1, limit) } }
}
func matches(_ needle: String, role: String?, exact: Bool) -> [AXUIElement] {
    var out: [AXUIElement] = [], queue = roots(app(target)), n = 0
    let want = needle.lowercased()
    while !queue.isEmpty, n < 12000 {
        let e = queue.removeFirst(); n += 1
        if role == nil || text(e, "AXRole") == role {
            let texts = ["AXTitle", "AXDescription", "AXValue", "AXHelp", "AXIdentifier"].map { text(e, $0).lowercased() }
            if texts.contains(where: { exact ? $0 == want : $0.contains(want) }) { out.append(e) }
        }
        queue += kids(e)
    }
    return out
}
/// find-like commands: TEXT [--role AXButton] [--exact] [--n INDEX]
func pick() -> (list: [AXUIElement], index: Int) {
    var role: String?, exact = false, index = 0, needle = ""
    var i = 1
    while i < args.count {
        switch args[i] {
        case "--role": role = opt(i + 1); i += 2
        case "--exact": exact = true; i += 1
        case "--n": index = Int(opt(i + 1) ?? "0") ?? 0; i += 2
        default: needle = args[i]; i += 1
        }
    }
    return (matches(needle, role: role, exact: exact), index)
}

switch opt(0) ?? "" {
case "move": glide(to: CGPoint(x: num(1), y: num(2)), steps: Int(opt(3) ?? "12") ?? 12)
case "click": click(CGPoint(x: num(1), y: num(2)), times: Int(opt(3) ?? "1") ?? 1, flags: flags((opt(4) ?? "").components(separatedBy: "+")))
case "rclick": click(CGPoint(x: num(1), y: num(2)), button: .right)
case "mclick": click(CGPoint(x: num(1), y: num(2)), button: .center)
case "press": click(CGPoint(x: num(1), y: num(2)), times: 1) // alias
case "drag":
    // drag x1 y1 x2 y2 [seconds] [hold before release]
    let a = CGPoint(x: num(1), y: num(2)), b = CGPoint(x: num(3), y: num(4)); let secs = Double(opt(5) ?? "1") ?? 1
    glide(to: a); nap(0.15); mouse(.leftMouseDown, a); nap(0.25)
    let steps = max(Int(secs / 0.02), 10)
    for i in 1...steps { let k = CGFloat(i) / CGFloat(steps); mouse(.leftMouseDragged, CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k)); nap(0.02) }
    nap(Double(opt(6) ?? "0.4") ?? 0.4); mouse(.leftMouseUp, b)
case "mousedown": glide(to: CGPoint(x: num(1), y: num(2))); mouse(.leftMouseDown, CGPoint(x: num(1), y: num(2)))
case "mousedrag": mouse(.leftMouseDragged, CGPoint(x: num(1), y: num(2)))
case "mouseup": mouse(.leftMouseUp, CGPoint(x: num(1), y: num(2)))
case "scroll":
    // scroll x y dy [dx]: pixels, positive is up
    glide(to: CGPoint(x: num(1), y: num(2))); nap(0.05)
    let dy = Int(num(3)), dx = Int(Double(opt(4) ?? "0") ?? 0)
    for _ in 0..<10 { CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2, wheel1: Int32(dy / 10), wheel2: Int32(dx / 10), wheel3: 0)?.post(tap: .cghidEventTap); nap(0.015) }
case "key": for k in args.dropFirst() { chord(k); nap(0.08) }
case "down": key(names[args[1]] ?? 0, true, flags(Array(args[1...])))
case "up": key(names[args[1]] ?? 0, false, flags(Array(args.dropFirst(2))))
case "hold": // hold cmd+shift -- tab tab : keeps the modifiers down while pressing keys, 0.3 s apart, then releases
    let mods = args[1].components(separatedBy: "+"); var f = CGEventFlags()
    for m in mods { f.insert(masks[m]!); key(names[m]!, true, f); nap(0.03) }
    for k in args.dropFirst(2) where k != "--" { if let s = Double(k), k.contains(".") { nap(s) } else { key(names[k]!, true, f); nap(0.03); key(names[k]!, false, f); nap(0.3) } }
    for m in mods.reversed() { f.remove(masks[m]!); key(names[m]!, false, f); nap(0.03) }
case "type":
    for ch in args.dropFirst().joined(separator: " ") {
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: ch == "\n" ? 36 : 0, keyDown: down)
            if ch != "\n" { let u = Array(String(ch).utf16); e?.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u) }
            e?.flags = []; e?.post(tap: .cghidEventTap); nap(0.012)
        }
    }
case "ax": // ax [app] [depth]
    let a = app(opt(1) ?? target)
    for r in roots(a) { dump(r, 0, Int(opt(2) ?? "40") ?? 40) }
case "at": // what is under a point
    var e: AXUIElement?
    AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(num(1)), Float(num(2)), &e)
    if let e { var pid: pid_t = 0; AXUIElementGetPid(e, &pid); print(NSRunningApplication(processIdentifier: pid)?.localizedName ?? "?", line(e)) } else { print("nothing") }
case "find": let (l, _) = pick(); for e in l { print(line(e)) }; if l.isEmpty { exit(1) }
case "count": print(pick().list.count)
case "value": let (l, i) = pick(); guard l.indices.contains(i) else { die("not found: \(args)") }; print(text(l[i], "AXValue"))
case "center": let (l, i) = pick(); guard l.indices.contains(i) else { die("not found: \(args)") }; let f = frame(l[i]); print(Int(f.midX), Int(f.midY))
case "clickon", "hoveron", "rclickon", "dclickon":
    let (l, i) = pick(); guard l.indices.contains(i) else { die("not found: \(args)") }
    AXUIElementPerformAction(l[i], "AXScrollToVisible" as CFString); nap(0.25)
    let f = frame(l[i]), p = CGPoint(x: f.midX, y: f.midY)
    if args[0] == "clickon" { click(p) } else if args[0] == "dclickon" { click(p, times: 2) } else if args[0] == "rclickon" { click(p, button: .right) } else { glide(to: p, steps: 20) }
    print(args[0], line(l[i]))
case "axpress", "axaction": // axpress TEXT ; axaction ACTION TEXT
    var action = "AXPress"; if args[0] == "axaction" { action = args.remove(at: 1) }
    let (l, i) = pick(); guard l.indices.contains(i) else { die("not found: \(args)") }
    print(line(l[i]), "->", AXUIElementPerformAction(l[i], action as CFString).rawValue)
case "windows": // every window on the screen, front to back; with an app name only its own
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    for w in list {
        let owner = w["kCGWindowOwnerName"] as? String ?? "?"
        if let only = opt(1), owner != only { continue }
        let b = w["kCGWindowBounds"] as? [String: CGFloat] ?? [:]
        print("\(owner) #\(w["kCGWindowNumber"] ?? 0) \"\(w["kCGWindowName"] as? String ?? "")\" layer \(w["kCGWindowLayer"] ?? 0) alpha \(w["kCGWindowAlpha"] ?? 1) [\(Int(b["X"] ?? 0)),\(Int(b["Y"] ?? 0)) \(Int(b["Width"] ?? 0))x\(Int(b["Height"] ?? 0))]")
    }
case "front": print(NSWorkspace.shared.frontmostApplication?.localizedName ?? "none")
case "screens":
    for s in NSScreen.screens { print(s.localizedName, s.frame, "visible", s.visibleFrame, "scale", s.backingScaleFactor, "safe top", s.safeAreaInsets.top) }
case "mode": // mode 1920 1080
    let id = CGMainDisplayID(), modes = CGDisplayCopyAllDisplayModes(id, [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary) as? [CGDisplayMode] ?? []
    guard args.count > 2 else { for m in modes { print("\(m.width)x\(m.height) pixels \(m.pixelWidth)x\(m.pixelHeight)") }; break }
    guard let m = modes.filter({ $0.width == Int(num(1)) && $0.height == Int(num(2)) }).max(by: { $0.pixelWidth < $1.pixelWidth }) else { die("no such mode") }
    // For the whole session: CGDisplaySetDisplayMode would go back when this program ends.
    var config: CGDisplayConfigRef?
    CGBeginDisplayConfiguration(&config); CGConfigureDisplayWithDisplayMode(config, id, m, nil)
    print("mode", m.width, m.height, m.pixelWidth, CGCompleteDisplayConfiguration(config, .permanently).rawValue)
case "color": // the color of one pixel of a png: color file x y
    guard let r = NSBitmapImageRep(data: (try? Data(contentsOf: URL(fileURLWithPath: args[1]))) ?? Data()), let c = r.colorAt(x: Int(num(2)), y: Int(num(3))) else { die("no pixel") }
    print(String(format: "%.3f %.3f %.3f %.3f", c.redComponent, c.greenComponent, c.blueComponent, c.alphaComponent))
case "pasteboard":
    let p = NSPasteboard.general; print("types", p.types?.map(\.rawValue) ?? []); print("string", p.string(forType: .string) ?? "(none)")
default: die("unknown command \(args)")
}
