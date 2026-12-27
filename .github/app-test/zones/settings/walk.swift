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


// ---- the settings walk ----
// Goes through the panes of the Settings window as a person does: with the mouse, reading the result from the accessibility tree.
struct Pane { let title: String; let first: String }
let out = ProcessInfo.processInfo.environment["OUT"] ?? "."
let me = app(target)
var pidNow: pid_t { NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == target }?.processIdentifier ?? 0 }
let startPid = pidNow
func windowsAX() -> [AXUIElement] { attr(me, "AXWindows") as? [AXUIElement] ?? [] }
func settingsWindow() -> AXUIElement? { windowsAX().first { text($0, "AXTitle") == "Perch Settings" } }
func label(_ e: AXUIElement) -> String {
    let t = text(e, "AXTitle"); if !t.isEmpty { return t }
    let d = text(e, "AXDescription"); if !d.isEmpty { return d }
    if let u = attr(e, "AXTitleUIElement") { let v = text(u as! AXUIElement, "AXValue"); if !v.isEmpty { return v } }
    return ""
}
func all(_ root: AXUIElement, _ limit: Int = 6000) -> [AXUIElement] {
    var out: [AXUIElement] = [], stack = [root]
    while let e = stack.popLast(), out.count < limit { out.append(e); stack += kids(e).reversed() }
    return out
}
@discardableResult func sh(_ cmd: String) -> String {
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/bash"); p.arguments = ["-c", cmd]
    let pipe = Pipe(); p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
    try? p.run(); let d = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); return String(decoding: d, as: UTF8.self)
}
var pics = 0
func snap(_ name: String, _ r: CGRect? = nil) {
    pics += 1
    let clean = name.map { $0.isLetter || $0.isNumber || $0 == "-" ? String($0) : "_" }.joined().prefix(70)
    let region = r.map { "-R\(Int($0.minX)),\(Int($0.minY)),\(Int($0.width)),\(Int($0.height))" } ?? ""
    sh("perl -e 'alarm shift; exec @ARGV' 12 screencapture -x \(region) '\(out)/w\(String(format: "%03d", pics))-\(clean).png'")
}
func panePart(_ w: AXUIElement) -> [AXUIElement] {
    let edge = frame(w).minX + 239
    return all(w).filter { let f = frame($0); return f.minX >= edge && f.width > 0 }
}
let panes = ["General", "Features", "Cleaner", "Behavior", "Appearance", "Apps", "Icons", "Widgets", "Spaces", "Panel", "Notices", "Clipboard", "Now Playing", "Focus", "Daylight", "Windows", "Launcher", "Dictation", "Swoop", "Screenshots", "Finder", "Shortcuts", "Mouse & Keyboard", "Sound", "Apps & System", "Menu Bar", "Tools", "Calculator", "Wheel", "Carrier", "Portal", "Permissions"]
func bring() {
    if settingsWindow() == nil || NSWorkspace.shared.frontmostApplication?.bundleIdentifier != target { sh("open -a /Applications/Perch.app"); nap(0.9) }
}
@discardableResult func open(_ pane: String) -> AXUIElement? {
    bring()
    guard let w = settingsWindow() else { print("NO SETTINGS WINDOW"); return nil }
    let edge = frame(w).minX + 240
    guard let b = all(w).first(where: { text($0, "AXRole") == "AXButton" && label($0) == pane && frame($0).minX < edge }) else { print("NO SIDEBAR ROW \(pane)"); return w }
    AXUIElementPerformAction(b, "AXPress" as CFString); nap(0.7)
    return w
}
func shape(_ w: AXUIElement, _ r: CGRect) {
    var p = r.origin, s = r.size
    AXUIElementSetAttributeValue(w, "AXPosition" as CFString, AXValueCreate(.cgPoint, &p)!)
    AXUIElementSetAttributeValue(w, "AXSize" as CFString, AXValueCreate(.cgSize, &s)!); nap(0.4)
    AXUIElementSetAttributeValue(w, "AXPosition" as CFString, AXValueCreate(.cgPoint, &p)!); nap(0.2)
}
func words(_ e: AXUIElement) -> String { all(e, 400).flatMap { [text($0, "AXTitle"), text($0, "AXValue"), text($0, "AXDescription")] }.filter { !$0.isEmpty && $0.count < 400 }.reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } }.joined(separator: " | ") }
let quietApps: Set<String> = ["com.apple.finder", target, "com.apple.dock", "com.apple.Terminal"]
/// What came up besides the settings window: said once, photographed once, and put away.
var told: Set<String> = []
@discardableResult func clear(_ why: String, picture: Bool = true) -> String {
    var found: [String] = []
    for _ in 0..<4 {
        var did = false
        for w in windowsAX() {
            let title = text(w, "AXTitle"), sub = text(w, "AXSubrole")
            let sheet = all(w, 60).first { text($0, "AXRole") == "AXSheet" }
            if title == "Perch Settings", sheet == nil { continue }
            let box = title == "Perch Settings" ? sheet! : w
            if sub == "AXSystemDialog" && title.isEmpty && frame(w).width > 1500 { continue }
            let buttons = all(box, 500).filter { text($0, "AXRole") == "AXButton" }
            // Perch's own borderless panels (dock, notch) carry no close button and no alert buttons.
            let modal = sheet != nil || sub == "AXDialog" || ["Not Now", "Later", "Cancel"].contains(where: { n in buttons.contains { label($0) == n } })
            let closer = attr(w, "AXCloseButton")
            if !modal && closer == nil { continue }
            let what = "\(sheet != nil ? "sheet" : sub) \"\(title)\": \(words(box).prefix(420))"
            found.append(what)
            if picture, told.insert(String(what.prefix(90))).inserted { snap("popup-" + why) }
            if let b = ["Not Now", "Later", "Cancel", "Skip", "Close", "Done", "OK", "Got It"].lazy.compactMap({ n in buttons.first { label($0) == n } }).first { AXUIElementPerformAction(b, "AXPress" as CFString) }
            else if let closer { AXUIElementPerformAction(closer as! AXUIElement, "AXPress" as CFString) }
            else { chord("esc") }
            did = true; nap(0.45); break
        }
        if !did { break }
    }
    if let f = NSWorkspace.shared.frontmostApplication, f.bundleIdentifier != target {
        found.append("front: \(f.localizedName ?? "?")")
        if picture, told.insert("front " + why).inserted, !["Finder", "loginwindow"].contains(f.localizedName ?? "") { snap("front-" + why) }
        if let id = f.bundleIdentifier, !quietApps.contains(id) { f.forceTerminate(); nap(0.5) }
    }
    for a in NSWorkspace.shared.runningApplications where ["com.apple.UserNotificationCenter", "com.apple.accessibility.universalAccessAuthWarn", "com.apple.CoreServices.CoreServicesUIAgent"].contains(a.bundleIdentifier ?? "") {
        let on = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []).contains { ($0["kCGWindowOwnerPID"] as? pid_t) == a.processIdentifier }
        if on { found.append("prompt by \(a.localizedName ?? "?")"); if told.insert("prompt " + why).inserted { snap("prompt-" + why) }; kill(a.processIdentifier, SIGKILL); nap(0.4) }
    }
    return found.joined(separator: " || ")
}
let domains = [target, "com.apple.dock", "com.apple.WindowManager", "com.apple.symbolichotkeys", "com.apple.screencapture", "com.apple.finder", "com.apple.TextEdit", "NSGlobalDomain", "com.apple.universalaccess", "com.apple.coreservices.useractivityd", "com.apple.controlcenter", "com.apple.HIToolbox", "com.apple.Music", "com.apple.sound.beep"]
func prefs() -> [String: String] {
    var out: [String: String] = [:]
    for d in domains {
        let id = (d == "NSGlobalDomain" ? kCFPreferencesAnyApplication : d as CFString)
        for host in [kCFPreferencesAnyHost, kCFPreferencesCurrentHost] {
            CFPreferencesSynchronize(id, kCFPreferencesCurrentUser, host)
            guard let all = CFPreferencesCopyMultiple(nil, id, kCFPreferencesCurrentUser, host) as? [String: Any] else { continue }
            for (k, v) in all { out[(host == kCFPreferencesCurrentHost ? "@" : "") + d + " " + k] = String(String(describing: v).replacingOccurrences(of: "\n", with: " ").prefix(200)) }
        }
    }
    return out
}
let noise = ["NSWindow Frame", "updates.checkedAt", "NSStatusItem", "whatsNew.seen", "screenTime", "recent", "NSNavLast", "NSOSP", "lastUsed", "com.apple.dock mod-count", "com.apple.dock last-", "nativeDock."]
func changed(_ a: [String: String], _ b: [String: String]) -> [String] {
    Set(a.keys).union(b.keys).filter { k in a[k] != b[k] && !noise.contains { k.contains($0) } }.sorted().map { "\($0): \(a[$0]?.prefix(60) ?? "(none)") -> \(b[$0]?.prefix(60) ?? "(none)")" }
}
func isSwitch(_ e: AXUIElement) -> Bool { let r = text(e, "AXRole"); return r == "AXCheckBox" || r == "AXSwitch" || text(e, "AXSubrole") == "AXSwitch" || text(e, "AXSubrole") == "AXToggle" }
struct Found { let key: String; let e: AXUIElement; let value: String; let on: Bool }
func switches(_ w: AXUIElement) -> [Found] {
    var seen: [String: Int] = [:]
    return panePart(w).filter(isSwitch).map { e in
        let l = label(e).components(separatedBy: "\n")[0]; let n = seen[l, default: 0]; seen[l] = n + 1
        return Found(key: n == 0 ? l : l + " #\(n + 1)", e: e, value: text(e, "AXValue"), on: (attr(e, "AXEnabled") as? Bool) ?? true)
    }
}
func dead() -> Bool { let p = pidNow; if p != startPid { print("CRASHED OR GONE: pid \(startPid) -> \(p)"); return true }; return false }
/// Scrolls the pane with the wheel, the pointer in its left margin, until e is in view. False when it cannot.
@discardableResult func reveal(_ e: AXUIElement) -> Bool {
    guard let w = settingsWindow() else { return false }
    let b = frame(w), top = b.minY + 140, low = min(b.maxY, 940) - 30
    var still = 0
    for _ in 0..<60 {
        let y = frame(e).midY
        if y > top && y < low { nap(0.05); return true }
        let want = y < top ? min(top + 120 - y, 600) : -min(y - (low - 220), 600)
        mouse(.mouseMoved, CGPoint(x: b.minX + 256, y: b.midY)); nap(0.03)
        for _ in 0..<6 { CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 1, wheel1: Int32(want / 6), wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap); nap(0.012) }
        nap(0.15)
        if abs(frame(e).midY - y) < 1 { still += 1; if still > 3 { return false } } else { still = 0 }
    }
    return false
}
/// A real click on the knob. The knob stands at the right end of the row.
func flip(_ e: AXUIElement) {
    guard reveal(e) else { print("    OUT OF REACH \(label(e)) \(frame(e))"); return }
    let f = frame(e); click(CGPoint(x: f.maxX - 17, y: f.midY)); nap(0.35)
}
func visible(_ e: AXUIElement, _ w: AXUIElement) -> Bool { let f = frame(e), b = frame(w); return f.midY > b.minY + 118 && f.midY < b.maxY - 4 }
var flips = 0, stuck: [String] = [], stays: [String] = []
let skip = Set((ProcessInfo.processInfo.environment["SKIP"] ?? "").components(separatedBy: "|"))
func walkSwitches(_ pane: String, keepOn: Bool = false) {
    guard let w = open(pane) else { return }
    var done: Set<String> = []
    func handle(_ s: Found, depth: Int) {
        guard done.insert(s.key).inserted, !dead() else { return }
        if skip.contains(s.key) { print("  skip \(s.key)"); return }
        if !s.on { done.remove(s.key); return }
        let before = keepOn ? [:] : prefs(), t0 = Date()
        flip(switches(w).first { $0.key == s.key }?.e ?? s.e); flips += 1 // the row may have been made anew since the list was read
        let took = Date().timeIntervalSince(t0)
        let pop = clear(pane + "-" + s.key)
        if !pop.isEmpty { bring() }
        guard let mid = switches(w).first(where: { $0.key == s.key }) else { print("  \(pane) / \(s.key): \(s.value) -> GONE \(pop)"); return }
        var line = "  \(String(repeating: "  ", count: depth))\(pane) / \(s.key): \(s.value) -> \(mid.value)"
        if mid.value == s.value {
            // Look again: a slow answer is not a stuck switch.
            nap(1.2)
            let again = switches(w).first { $0.key == s.key }?.value ?? "gone"
            line += again == s.value ? " STUCK" : " (late: \(again))"
            if again == s.value { stuck.append("\(pane) / \(s.key)"); snap("stuck-\(pane)-\(s.key)", frame(w)) }
        }
        if took > 1.6 { line += String(format: " SLOW %.1fs", took) }
        if !pop.isEmpty { line += "  POPUP \(pop)" }
        print(line)
        if keepOn { return }
        // Rows that only show, or only work, while this one is on.
        if depth < 3 { for child in switches(w) where !done.contains(child.key) && child.on { let known = s; if known.key != child.key, !firstSeen.contains(child.key) { handle(child, depth: depth + 1) } } }
        guard let now = switches(w).first(where: { $0.key == s.key }) else { print("    lost \(s.key)"); return }
        flip(now.e); flips += 1
        let pop2 = clear(pane + "-" + s.key + "-back")
        if !pop2.isEmpty { bring(); print("    on the way back: \(pop2)") }
        let last = switches(w).first { $0.key == s.key }?.value ?? "gone"
        if last != s.value { nap(1.0); let later = switches(w).first { $0.key == s.key }?.value ?? "gone"; if later != s.value { print("    NOT BACK \(s.key): \(s.value) -> \(later)"); snap("notback-\(pane)-\(s.key)", frame(w)) } }
        let left = changed(before, prefs())
        if !left.isEmpty { stays.append("\(pane) / \(s.key): \(left.joined(separator: "; "))"); print("    left behind: \(left.joined(separator: "; "))") }
    }
    let start = switches(w)
    var firstSeen: Set<String> = Set(start.filter(\.on).map(\.key))
    print("\(pane): \(start.count) switches, off limits now: \(start.filter { !$0.on }.map(\.key))")
    for s in start { handle(s, depth: 0) }
    let after = switches(w); firstSeen = []
    for s in after where !done.contains(s.key) { print("  never enabled: \(pane) / \(s.key) = \(s.value)") }
}
func walkValues(_ pane: String) {
    guard let w = open(pane) else { return }
    func sliders() -> [AXUIElement] { panePart(w).filter { text($0, "AXRole") == "AXSlider" } }
    let n = sliders().count
    for i in 0..<n where sliders().indices.contains(i) && !dead() {
        let s = sliders()[i], name = label(s), was = attr(s, "AXValue") as? Double ?? 0, spoken = text(s, "AXValueDescription")
        guard (attr(s, "AXEnabled") as? Bool) ?? true else { print("  \(pane) slider \(name) disabled"); continue }
        reveal(s)
        let f = frame(s); let lo = attr(s, "AXMinValue") as? Double ?? 0, hi = attr(s, "AXMaxValue") as? Double ?? 1
        let target = (was - lo) / max(hi - lo, 0.0001) < 0.5 ? 0.8 : 0.2
        click(CGPoint(x: f.minX + f.width * target, y: f.midY)); nap(0.4)
        let now = attr(s, "AXValue") as? Double ?? -1
        AXUIElementSetAttributeValue(s, "AXValue" as CFString, was as CFNumber); nap(0.25)
        let back = attr(s, "AXValue") as? Double ?? -1
        print("  \(pane) slider \(name.isEmpty ? "(NO NAME)" : name) [\(lo)...\(hi)] \(was) (\(spoken)) -> \(now) -> \(back)\(abs(now - was) < 0.0001 ? " STUCK" : "")")
        clear(pane + "-slider")
    }
    func popups() -> [AXUIElement] { panePart(w).filter { ["AXPopUpButton", "AXMenuButton"].contains(text($0, "AXRole")) } }
    func say(_ e: AXUIElement) -> String { let v = text(e, "AXValue"); return v.isEmpty ? text(e, "AXTitle") : v }
    let m = popups().count
    for i in 0..<m where popups().indices.contains(i) && !dead() {
        let p = popups()[i], name = label(p), was = say(p)
        reveal(p)
        let f = frame(p), at = CGPoint(x: f.midX, y: f.midY)
        click(at); nap(0.5); chord("down"); nap(0.1); chord("return"); nap(0.5)
        var now = popups().indices.contains(i) ? say(popups()[i]) : "gone"; var way = "up"
        if now == was { click(at); nap(0.5); chord("up"); nap(0.1); chord("return"); nap(0.5); now = popups().indices.contains(i) ? say(popups()[i]) : "gone"; way = "down" }
        let pop = clear(pane + "-menu")
        if now != was, popups().indices.contains(i) { let f2 = frame(popups()[i]); click(CGPoint(x: f2.midX, y: f2.midY)); nap(0.5); chord(way); nap(0.1); chord("return"); nap(0.4) }
        let back = popups().indices.contains(i) ? say(popups()[i]) : "gone"
        print("  \(pane) menu \(name.isEmpty ? "(NO NAME)" : name): \(was) -> \(now) -> \(back)\(now == was ? " UNCHANGED" : "") \(pop)")
    }
}
let hands = ["Restart Perch", "Deactivate on This Mac…", "Quit", "Replace Apps", "Empty Trash"]
func walkButtons(_ pane: String) {
    guard let w = open(pane) else { return }
    func buttons() -> [AXUIElement] { panePart(w).filter { text($0, "AXRole") == "AXButton" && frame($0).minY > frame(w).minY + 60 && !isSwitch($0) } }
    let names = buttons().map(label)
    var used: [String: Int] = [:]
    for name in names where !dead() {
        let n = used[name, default: 0]; used[name] = n + 1
        if n > 1 || hands.contains(name) || name.hasPrefix("Remove ") || name.hasSuffix("from the dock") || (name.hasPrefix("Add ") && name.hasSuffix("to the dock") && n + used.count > 8) { continue }
        if settingsWindow() == nil || NSWorkspace.shared.frontmostApplication?.bundleIdentifier != target { open(pane) }
        guard let b = buttons().filter({ label($0) == name }).dropFirst(n).first else { print("  \(pane) button \(name) #\(n + 1): gone by now"); continue }
        let on = (attr(b, "AXEnabled") as? Bool) ?? true
        if !on { print("  \(pane) button \"\(name)\" disabled"); continue }
        reveal(b)
        let was = words(w), f = frame(b)
        click(CGPoint(x: f.midX, y: f.midY)); nap(0.9)
        let cg = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []).filter { ($0["kCGWindowOwnerPID"] as? pid_t) == startPid }.map { "\($0["kCGWindowName"] as? String ?? "")" }.filter { !$0.isEmpty && $0 != "Perch Settings" }
        let pop = clear("\(pane)-\(name)")
        let same = settingsWindow().map { words($0) == was } ?? false
        chord("esc"); nap(0.2)
        print("  \(pane) button \(name.isEmpty ? "(NO NAME) at \(f)" : "\"\(name)\""): \(same ? "pane same" : "pane changed") windows \(cg) \(pop)\(same && pop.isEmpty && cg.isEmpty ? " NOTHING SEEN" : "")")
        if let now = settingsWindow(), let head = all(now).first(where: { text($0, "AXRole") == "AXHeading" && frame($0).minX > frame(now).minX + 240 }) { let t = label(head) + text(head, "AXValue"); if !t.contains(pane) { print("    went to pane: \(t)"); open(pane) } }
    }
}
switch opt(0) ?? "" {
case "pictures":
    guard let w = open("General") else { exit(1) }
    shape(w, CGRect(x: 60, y: 40, width: 840, height: 880))
    for p in (args.count > 1 ? Array(args.dropFirst()) : panes) {
        guard let w = open(p) else { continue }
        let b = frame(w), list = panePart(w)
        try? list.map { line($0) }.joined(separator: "\n").write(toFile: "\(out)/pane-\(p.replacingOccurrences(of: " ", with: "_")).txt", atomically: true, encoding: .utf8)
        let bottom = list.filter { ["AXStaticText", "AXButton", "AXCheckBox", "AXSlider", "AXPopUpButton", "AXTextField"].contains(text($0, "AXRole")) }.map { frame($0).maxY }.max() ?? 0
        snap("pane-\(p)-1", b)
        var page = 1, at = b.maxY
        while bottom > at + 4, page < 9 {
            mouse(.mouseMoved, CGPoint(x: b.minX + 300, y: b.midY)); nap(0.05)
            let step = 780
            for _ in 0..<20 { CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 1, wheel1: Int32(-step / 20), wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap); nap(0.012) }
            nap(0.6); page += 1; at += CGFloat(step); snap("pane-\(p)-\(page)", b)
        }
        // What VoiceOver would have no words for.
        for e in list where ["AXButton", "AXSlider", "AXPopUpButton", "AXTextField", "AXTextArea", "AXCheckBox", "AXMenuButton"].contains(text(e, "AXRole")) && label(e).isEmpty { print("NO LABEL \(p): \(line(e))") }
        print("\(p): \(list.count) elements, content to \(Int(bottom)), \(page) pictures")
        if dead() { exit(2) }
    }
case "flip":
    if let w = open("General") { shape(w, CGRect(x: 60, y: 40, width: 840, height: 880)) }
    for p in args.dropFirst() { walkSwitches(p); if dead() { break } }
    print("FLIPS \(flips)\nSTUCK \(stuck)\nLEFT BEHIND \(stays.count)"); stays.forEach { print("  " + $0) }
case "turn": // one flip each, left that way
    if let w = open("General") { shape(w, CGRect(x: 60, y: 40, width: 840, height: 880)) }
    for p in args.dropFirst() { walkSwitches(p, keepOn: true); if dead() { break } }
case "values": for p in args.dropFirst() { walkValues(p); if dead() { break } }
case "buttons":
    if let w = open("General") { shape(w, CGRect(x: 60, y: 40, width: 840, height: 880)) }
    for p in args.dropFirst() { print("\(p) buttons"); walkButtons(p); if dead() { break } }
case "state": // every switch, slider and menu of the panes, one on a line
    for p in args.dropFirst() {
        guard let w = open(p) else { continue }
        for s in switches(w) { print("\(p) | switch | \(s.key) | \(s.value)\(s.on ? "" : " (disabled)")") }
        for e in panePart(w) where ["AXSlider", "AXPopUpButton"].contains(text(e, "AXRole")) { print("\(p) | \(text(e, "AXRole")) | \(label(e)) | \(text(e, "AXValue"))") }
    }
case "one": // one PANE NAME [BUTTON]: a click on one switch, what comes up, and the button that answers it
    guard args.count > 2, let w = open(args[1]) else { exit(1) }
    guard let s = switches(w).first(where: { $0.key == args[2] }) else { print("[\(args[1]) / \(args[2])] NO SUCH SWITCH; there are: \(switches(w).map(\.key))"); exit(1) }
    flip(s.e); nap(0.9)
    let box = windowsAX().compactMap { w -> AXUIElement? in text(w, "AXTitle") == "Perch Settings" ? all(w, 60).first { text($0, "AXRole") == "AXSheet" } : (text(w, "AXSubrole") == "AXDialog" ? w : nil) }.first
    let mid = settingsWindow().flatMap { w in switches(w).first { $0.key == args[2] }?.value } ?? "?"
    print("[\(args[1]) / \(args[2])] \(s.value) -> \(mid)  asks: \(box.map { words($0) } ?? "nothing")")
    snap("one-\(args[2])")
    if let box, let b = all(box, 300).first(where: { text($0, "AXRole") == "AXButton" && label($0) == (args.count > 3 ? args[3] : "Not Now") }) { AXUIElementPerformAction(b, "AXPress" as CFString); nap(1.2) }
    if args.count > 3 { snap("one-\(args[2])-after") }
    if let w = settingsWindow(), let e = switches(w).first(where: { $0.key == args[2] }) {
        print("   then \(e.value)\(e.on ? "" : " disabled"); near it: \(panePart(w).filter { text($0, "AXRole") == "AXStaticText" && frame($0).minY > frame(e.e).minY - 6 && frame($0).minY < frame(e.e).maxY + 90 }.map { text($0, "AXValue") }.joined(separator: " | "))")
    }
case "search": // every name of a control on every pane, typed into the search field
    guard let w0 = open("General") else { exit(1) }
    shape(w0, CGRect(x: 60, y: 40, width: 840, height: 880))
    var names: [(String, String)] = []
    for p in panes { guard let w = open(p) else { continue }
        names += switches(w).map { (p, $0.key.components(separatedBy: " #")[0]) }
        names += panePart(w).filter { ["AXSlider", "AXPopUpButton"].contains(text($0, "AXRole")) }.map { (p, label($0)) } }
    var seenName: Set<String> = [], none: [String] = [], wrong: [String] = [], good = 0
    func field(_ w: AXUIElement) -> AXUIElement? { all(w).first { text($0, "AXSubrole") == "AXSearchField" } }
    func put(_ t: String) { chord("cmd+f"); nap(0.05); chord("cmd+a"); nap(0.05); chord("delete")
        for piece in stride(from: 0, to: t.count, by: 18).map({ Array(Array(t)[$0..<min($0 + 18, t.count)]) }) { var u = Array(String(piece).utf16); for down in [true, false] { let e = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down); e?.keyboardSetUnicodeString(stringLength: u.count, unicodeString: &u); e?.post(tap: .cghidEventTap) }; nap(0.04) }; nap(0.35) }
    func hits() -> [String] { guard let w = settingsWindow() else { return [] }; let edge = frame(w).minX + 239; return all(w).filter { frame($0).maxX <= edge && frame($0).minY > frame(w).minY + 90 && ["AXButton", "AXStaticText"].contains(text($0, "AXRole")) }.map { label($0).isEmpty ? text($0, "AXValue") : label($0) }.filter { !$0.isEmpty } }
    for (p, n) in names where !n.isEmpty && seenName.insert(p + n).inserted {
        put(n); let h = hits()
        if h.contains(where: { $0.contains("No results") }) || h.isEmpty { none.append("\(p): \(n)") }
        else if !h.contains(where: { $0.contains(p) }) { wrong.append("\(p): \(n) => \(h.prefix(4))") } else { good += 1 }
        if none.count == 1, h.isEmpty == false { snap("search-none", frame(settingsWindow()!)) }
    }
    print("NAMES \(seenName.count) found in their pane \(good)\nNO RESULTS \(none.count)"); none.forEach { print("  " + $0) }
    print("ONLY ELSEWHERE \(wrong.count)"); wrong.forEach { print("  " + $0) }
    for q in args.dropFirst() { put(q); print("[\(q)] \(hits().prefix(14))") }
    put("Text from the screen"); snap("search-hit", frame(settingsWindow()!)); chord("return"); nap(0.6); snap("search-hit-open", frame(settingsWindow()!))
    put("")
case "tabs": // which element has the keyboard after each Tab
    for i in 0..<(Int(opt(1) ?? "20") ?? 20) {
        chord(opt(2) ?? "tab"); nap(0.15)
        if let f = attr(me, "AXFocusedUIElement") { print("\(i + 1) \(line(f as! AXUIElement).prefix(200))") } else { print("\(i + 1) nothing") }
    }
case "clear": print(clear(opt(1) ?? "x"))
case "words": for w in windowsAX() { print(text(w, "AXTitle"), "::", words(w).prefix(3000)) }
default: die("walk what?")
}
