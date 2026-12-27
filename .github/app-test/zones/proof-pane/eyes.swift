import AppKit
import ApplicationServices
import Vision
// Temporary: reads what VoiceOver gets from Perch, types with the times, and watches the taps and a line at once.
setvbuf(stdout, nil, _IOLBF, 0)
alarm(110)
let args = Array(CommandLine.arguments.dropFirst())
func nap(_ s: Double) { usleep(useconds_t(max(s, 0) * 1_000_000)) }
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func text(_ e: AXUIElement, _ n: String) -> String {
    guard let v = attr(e, n) else { return "" }
    if let s = v as? String { return s.replacingOccurrences(of: "\n", with: "/") }
    if let n = v as? NSNumber { return n.stringValue }
    return ""
}
func kids(_ e: AXUIElement) -> [AXUIElement] { attr(e, "AXChildren") as? [AXUIElement] ?? [] }
func actions(_ e: AXUIElement) -> [String] { var a: CFArray?; AXUIElementCopyActionNames(e, &a); return a as? [String] ?? [] }
func frame(_ e: AXUIElement) -> CGRect {
    var p = CGPoint.zero, s = CGSize.zero
    if let v = attr(e, "AXPosition") { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
    if let v = attr(e, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &s) }
    return CGRect(origin: p, size: s)
}
func perch() -> NSRunningApplication? { NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == "dev.perch.Perch" } }
func windows() -> [AXUIElement] {
    guard let app = perch() else { return [] }
    let root = AXUIElementCreateApplication(app.processIdentifier); AXUIElementSetMessagingTimeout(root, 12)
    return attr(root, "AXWindows") as? [AXUIElement] ?? []
}
/// The name VoiceOver has for it, and where it comes from.
func name(_ e: AXUIElement) -> (String, String) {
    for (n, from) in [("AXTitle", "title"), ("AXDescription", "desc")] { let t = text(e, n); if !t.isEmpty { return (t, from) } }
    if let l = attr(e, "AXTitleUIElement") {
        let label = l as! AXUIElement
        for n in ["AXValue", "AXTitle", "AXDescription"] { let t = text(label, n); if !t.isEmpty { return (t, "label") } }
    }
    return ("", "none")
}
func isSwitch(_ e: AXUIElement) -> Bool {
    let role = text(e, "AXRole"), sub = text(e, "AXSubrole")
    return ["AXCheckBox", "AXSwitch", "AXToggle"].contains(role) || ["AXSwitch", "AXToggle"].contains(sub)
}
func line(_ e: AXUIElement) -> String {
    let f = frame(e), n = name(e), sub = text(e, "AXSubrole")
    var s = text(e, "AXRole") + (sub.isEmpty ? "" : "/" + sub)
    s += " name=\"" + String(n.0.prefix(110)) + "\" from " + n.1
    s += " value=\"" + String(text(e, "AXValue").prefix(110)) + "\""
    let said = text(e, "AXValueDescription"); if !said.isEmpty { s += " says=\"" + said + "\"" }
    if let on = attr(e, "AXEnabled") as? Bool, !on { s += " DISABLED" }
    s += " [" + [f.minX, f.minY, f.width, f.height].map { String(Int($0)) }.joined(separator: " ") + "]"
    let a = actions(e).filter { $0 != "AXScrollToVisible" && $0 != "AXShowMenu" }.map { $0.hasPrefix("AX") ? $0 : "own" }
    return s + " {" + a.joined(separator: ",") + "}"
}
func walk(_ roots: [AXUIElement], _ visit: (AXUIElement, Int) -> Bool) {
    var n = 0
    func go(_ e: AXUIElement, _ depth: Int) -> Bool {
        n += 1
        if n > 9000 || depth > 60 || !visit(e, depth) { return n <= 9000 }
        for k in kids(e) { if !go(k, depth + 1) { return false } }
        return true
    }
    for r in roots { if !go(r, 0) { return } }
}
func switches(_ word: String) -> [AXUIElement] {
    var out: [AXUIElement] = []
    walk(windows()) { e, _ in if isSwitch(e), word.isEmpty || name(e).0.contains(word) { out.append(e) }; return true }
    return out
}
func found(_ word: String) -> Bool {
    var hit = false
    walk(windows()) { e, _ in
        if hit { return false }
        if ["AXValue", "AXDescription", "AXTitle"].contains(where: { text(e, $0).contains(word) }) { hit = true }
        return !hit
    }
    return hit
}
func taps() -> Int {
    guard let pid = perch()?.processIdentifier else { return -1 }
    var n: UInt32 = 0; CGGetEventTapList(0, nil, &n)
    var l = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(n)); CGGetEventTapList(n, &l, &n)
    return l.prefix(Int(n)).filter { $0.tappingProcess == pid && $0.enabled }.count
}
let source = CGEventSource(stateID: .hidSystemState)
let codes: [Character: CGKeyCode] = ["a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46, " ": 49]
/// What the looks at the line saw. Two threads use it.
final class Seen: @unchecked Sendable {
    private let lock = NSLock()
    private var there = true
    private var count = 0
    func note(_ now: Bool) -> String? {
        lock.lock(); defer { lock.unlock() }
        count += 1
        if now == there, count > 1 { return nil }
        there = now
        return now ? "there" : "gone"
    }
    var gone: Bool { lock.lock(); defer { lock.unlock() }; return !there && count > 1 }
    var looks: Int { lock.lock(); defer { lock.unlock() }; return count }
}

switch args.first ?? "" {
case "tree": walk(windows()) { e, d in print(String(repeating: " ", count: d) + line(e)); return true }
case "switches": for e in switches(args.count > 1 ? args[1] : "") { print(line(e)) }
case "flip": // flip NAME : presses the switch of that name, its value before and after
    guard let e = switches(args[1]).first else { print("no switch " + args[1]); exit(1) }
    let was = text(e, "AXValue"), answer = AXUIElementPerformAction(e, "AXPress" as CFString).rawValue
    nap(0.7)
    let now = switches(args[1]).first.map { text($0, "AXValue") } ?? "gone"
    print("answer \(answer) was \(was) is \(now)")
    exit(was != now && now != "gone" ? 0 : 1)
case "found": exit(found(args[1]) ? 0 : 1)
case "rows": // the hits in view in the list of results: x y name
    guard let w = windows().first(where: { name($0).0.contains("Settings") || frame($0).width >= 800 }) else { print("no window"); exit(1) }
    let box = frame(w)
    // The first look at a window that nobody has looked at yet may find it empty.
    for _ in 0..<20 {
        var lines: [String] = []
        walk([w]) { e, _ in
            let f = frame(e)
            if text(e, "AXRole") == "AXButton", f.width > 150, f.width < 240, f.maxX < box.minX + 245, f.minY > box.minY + 80, f.maxY < box.maxY { lines.append("\(Int(f.midX)) \(Int(f.midY)) \(name(e).0)") }
            return true
        }
        if !lines.isEmpty { print(lines.joined(separator: "\n")); exit(0) }
        nap(0.4)
    }
case "type": // type WORD GAP : one key each GAP seconds, and when it was sent, in seconds since the Mac started
    for letter in args[1] {
        let sent = ProcessInfo.processInfo.systemUptime
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: codes[letter] ?? 0, keyDown: down), u = Array(String(letter).utf16)
            e?.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u); e?.flags = []; e?.post(tap: .cghidEventTap)
        }
        print(String(format: "sent %.4f %@", sent, String(letter)))
        nap(Double(args[2])! - (ProcessInfo.processInfo.systemUptime - sent))
    }
case "uptime": print(String(format: "%.4f", ProcessInfo.processInfo.systemUptime))
case "watch": // watch SECONDS T0 WORD : how many taps Perch has, and whether WORD is on its window, each change with the seconds since T0
    let until = Date().timeIntervalSince1970 + Double(args[1])!, zero = Double(args[2])!, word = args[3]
    let seen = Seen()
    DispatchQueue.global().async {
        while true {
            let now = found(word)
            if let changed = seen.note(now) { print(String(format: "line %.2f %@", Date().timeIntervalSince1970 - zero, changed)) }
            nap(now ? 0.1 : 0.5)
        }
    }
    var last = -2, calm = 0
    while Date().timeIntervalSince1970 < until {
        let n = taps()
        if n != last { print(String(format: "taps %.2f %d", Date().timeIntervalSince1970 - zero, n)); last = n; calm = 0 } else { calm += 1 }
        if seen.gone, n > 0, calm > 40 { break }
        nap(0.05)
    }
    print("end taps \(last) line \(seen.gone ? "gone" : "there") looks \(seen.looks)")
case "read": // read FILE.png : the words in a picture
    let request = VNRecognizeTextRequest(); request.recognitionLevel = .accurate; request.usesLanguageCorrection = false
    try? VNImageRequestHandler(url: URL(fileURLWithPath: args[1]), options: [:]).perform([request])
    print((request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " "))
default: print("? \(args)"); exit(2)
}
