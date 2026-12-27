import AppKit
import ApplicationServices
import Carbon.HIToolbox
// Temporary: what puppet does not have. Right-hand modifiers, the cards of the switcher, exact
// frames, the state of the keys, the taps there are, and how long an event takes to arrive.
setvbuf(stdout, nil, _IOLBF, 0)
alarm(75) // nothing here takes longer; a hand that stands still is let go
let args = Array(CommandLine.arguments.dropFirst())
func nap(_ s: Double) { usleep(useconds_t(max(s, 0) * 1_000_000)) }
@_silgen_name("_AXUIElementGetWindow") func AXGetWindow(_ e: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError
@_silgen_name("CGSMainConnectionID") func CGSMain() -> Int32
@_silgen_name("CGSCopyManagedDisplaySpaces") func CGSSpaces(_ c: Int32) -> CFArray?
let src = CGEventSource(stateID: .hidSystemState)
let codes: [String: CGKeyCode] = ["a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "=": 24, "-": 27, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "return": 36, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46, "tab": 48, "space": 49, "`": 50, "delete": 51, "esc": 53, "left": 123, "right": 124, "down": 125, "up": 126, "f13": 105]
let arrows: UInt64 = CGEventFlags.maskSecondaryFn.rawValue | CGEventFlags.maskNumericPad.rawValue
func kc(_ k: String) -> CGKeyCode { k.hasPrefix("#") ? CGKeyCode(k.dropFirst())! : codes[k]! }
func post(_ code: CGKeyCode, _ down: Bool, _ flags: UInt64) {
    let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down)
    e?.flags = CGEventFlags(rawValue: flags | ((123...126).contains(code) ? arrows : 0)); e?.post(tap: .cghidEventTap)
}
func tap(_ code: CGKeyCode, _ flags: UInt64) { post(code, true, flags); nap(0.03); post(code, false, flags); nap(0.03) }
let cmd = CGEventFlags.maskCommand.rawValue | 8, shift = CGEventFlags.maskShift.rawValue | 2, ropt = CGEventFlags.maskAlternate.rawValue | 0x40, ctrl = CGEventFlags.maskControl.rawValue | 1
func mouse(_ t: CGEventType, _ p: CGPoint, _ f: UInt64 = 0) { let e = CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: p, mouseButton: t == .rightMouseDown || t == .rightMouseUp ? .right : .left); if t != .mouseMoved { e?.setIntegerValueField(.mouseEventClickState, value: 1) }; e?.flags = CGEventFlags(rawValue: f); e?.post(tap: .cghidEventTap) }
func glide(_ to: CGPoint, _ f: UInt64 = 0, steps: Int = 12) { let from = CGEvent(source: nil)?.location ?? to; for i in 1...steps { let k = CGFloat(i) / CGFloat(steps); mouse(.mouseMoved, CGPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k), f); nap(0.012) } }
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func text(_ e: AXUIElement, _ n: String) -> String { attr(e, n) as? String ?? "" }
func rect(_ e: AXUIElement) -> CGRect { var p = CGPoint.zero, s = CGSize.zero; if let v = attr(e, "AXPosition") { AXValueGetValue(v as! AXValue, .cgPoint, &p) }; if let v = attr(e, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &s) }; return CGRect(origin: p, size: s) }
func kids(_ e: AXUIElement) -> [AXUIElement] { attr(e, "AXChildren") as? [AXUIElement] ?? [] }
func running(_ name: String) -> NSRunningApplication? { NSWorkspace.shared.runningApplications.first { $0.localizedName == name || $0.bundleIdentifier == name } }
func windows(_ name: String) -> [AXUIElement] { running(name).map { attr(AXUIElementCreateApplication($0.processIdentifier), "AXWindows") as? [AXUIElement] ?? [] } ?? [] }
func window(_ app: String, _ title: String) -> AXUIElement? { windows(app).first { text($0, "AXTitle") == title } ?? (title == "*" ? windows(app).first : nil) }
func number(_ e: AXUIElement) -> CGWindowID { var id = CGWindowID(0); _ = AXGetWindow(e, &id); return id }
func whole(_ r: CGRect) -> String { [r.minX, r.minY, r.width, r.height].map { $0 == $0.rounded() ? String(Int($0)) : String(Double($0)) }.joined(separator: " ") }
struct Win { var id: Int; var pid: Int; var app: String; var title: String; var frame: CGRect; var layer: Int }
func list(_ all: Bool = false) -> [Win] {
    (CGWindowListCopyWindowInfo(all ? [.optionAll, .excludeDesktopElements] : [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []).map { w in
        let b = CGRect(dictionaryRepresentation: w["kCGWindowBounds"] as! CFDictionary) ?? .zero
        return Win(id: w["kCGWindowNumber"] as? Int ?? 0, pid: w["kCGWindowOwnerPID"] as? Int ?? 0, app: w["kCGWindowOwnerName"] as? String ?? "?", title: w["kCGWindowName"] as? String ?? "", frame: b, layer: w["kCGWindowLayer"] as? Int ?? 0)
    }
}
/// The app in front, its window with the keys, and the window on top of all.
func front() -> (app: String, title: String, id: Int, top: Int, topApp: String) {
    let app = NSWorkspace.shared.frontmostApplication
    var title = "-", id = 0
    if let app { let e = AXUIElementCreateApplication(app.processIdentifier); if let w = attr(e, "AXFocusedWindow") { title = text(w as! AXUIElement, "AXTitle"); id = Int(number(w as! AXUIElement)) } }
    let top = list().first { $0.layer == 0 && $0.app != "Perch" && $0.frame.width >= 120 && $0.frame.height >= 80 }
    return (app?.localizedName ?? "none", title, id, top?.id ?? 0, top?.app ?? "none")
}
func again(_ words: [String]) -> String { let p = Process(); p.executableURL = Bundle.main.executableURL!; p.arguments = words; let pipe = Pipe(); p.standardOutput = pipe; try? p.run(); let d = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); return String(data: d, encoding: .utf8)!.trimmingCharacters(in: .newlines) }
/// The cards of the switcher as Accessibility tells them: the words, the place, marked or not.
func cards() -> [(label: String, frame: CGRect, marked: Bool)] {
    guard let perch = running("dev.perch.Perch") else { return [] }
    let app = AXUIElementCreateApplication(perch.processIdentifier); AXUIElementSetMessagingTimeout(app, 2)
    var found: [(String, CGRect, Bool)] = []
    var roots = attr(app, "AXWindows") as? [AXUIElement] ?? []; for k in kids(app) where !roots.contains(where: { CFEqual($0, k) }) { roots.append(k) }
    for w in roots {
        let f = rect(w); guard text(w, "AXRole") == "AXWindow", f.width > 500, f.minY > 40, f.maxY < 1000 else { continue }
        var q = [w], here: [(String, CGRect, Bool)] = [], n = 0
        while !q.isEmpty, n < 600 { let e = q.removeFirst(); n += 1; if text(e, "AXRole") == "AXButton", rect(e).height > 60 { here.append((text(e, "AXDescription").isEmpty ? text(e, "AXTitle") : text(e, "AXDescription"), rect(e), (attr(e, "AXSelected") as? Bool) ?? ((attr(e, "AXValue") as? Bool) ?? false))) }; q += kids(e) }
        if here.count > found.count { found = here }
    }
    return found
}
func shotNow(_ name: String) { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", (ProcessInfo.processInfo.environment["OUT"] ?? "/tmp") + "/" + name + ".png"]; try? p.run(); p.waitUntilExit() }
/// Listens at the end of the line for what was posted at its start.
func arrivals(_ n: Int, _ what: String) {
    final class Box { var got: [Int64: Double] = [:] }
    let box = Box()
    let mask: CGEventMask = what == "key" ? 1 << CGEventType.keyDown.rawValue : what == "move" ? 1 << CGEventType.mouseMoved.rawValue : 1 << CGEventType.leftMouseDown.rawValue
    guard let port = CGEvent.tapCreate(tap: .cgAnnotatedSessionEventTap, place: .tailAppendEventTap, options: .listenOnly, eventsOfInterest: mask, callback: { _, _, e, info in
        let mark = e.getIntegerValueField(.eventSourceUserData)
        if mark >= 7000 { Unmanaged<Box>.fromOpaque(info!).takeUnretainedValue().got[mark] = CFAbsoluteTimeGetCurrent() }
        return Unmanaged.passUnretained(e)
    }, userInfo: Unmanaged.passUnretained(box).toOpaque()) else { print("no tap"); return }
    CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes); CGEvent.tapEnable(tap: port, enable: true)
    var sent: [Int64: Double] = [:]
    let at = CGEvent(source: nil)?.location ?? .zero
    for k in 0..<n {
        let mark = Int64(7000 + k)
        let e = what == "key" ? CGEvent(keyboardEventSource: src, virtualKey: 105, keyDown: true) : CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: at.x + CGFloat(k % 3), y: at.y), mouseButton: .left)
        e?.flags = []; e?.setIntegerValueField(.eventSourceUserData, value: mark); sent[mark] = CFAbsoluteTimeGetCurrent(); e?.post(tap: .cghidEventTap)
        if what == "key" { let u = CGEvent(keyboardEventSource: src, virtualKey: 105, keyDown: false); u?.flags = []; u?.post(tap: .cghidEventTap) }
        CFRunLoopRunInMode(.defaultMode, 0.04, false)
    }
    let end = CFAbsoluteTimeGetCurrent() + 3; while box.got.count < n, CFAbsoluteTimeGetCurrent() < end { CFRunLoopRunInMode(.defaultMode, 0.05, false) }
    let ms = box.got.map { ($0.value - sent[$0.key]!) * 1000 }.sorted()
    print(what + " sent \(n) arrived \(ms.count) middle \(ms.isEmpty ? "-" : String(format: "%.1f", ms[ms.count / 2])) ms worst \(ms.isEmpty ? "-" : String(format: "%.1f", ms.last!)) ms")
}
switch args.first ?? "" {
case "front": let f = front(); print("\(f.app)|\(f.title)|\(f.id)|\(f.top)|\(f.topApp)")
case "list": for w in list(args.contains("all")) where w.layer == 0 { print("\(w.id) \(w.app) \"\(w.title)\" [\(whole(w.frame))]") }
case "frame": if let w = window(args[1], args[2]) { print(whole(rect(w))) } else { print("none"); exit(1) }
case "id": if let w = window(args[1], args[2]) { print(number(w)) } else { print("none"); exit(1) }
case "isset": if let w = window(args[1], args[2]) { print(attr(w, args[3]) as? Bool ?? false) } else { print("none") }
case "attr": if let w = window(args[1], args[2]) { print(args.dropFirst(3).map { n in "\(n)=\(attr(w, n).map { "\($0)" } ?? "-")" }.joined(separator: " ")) } else { print("none") }
case "set": // set APP TITLE x y w h
    guard let w = window(args[1], args[2]) else { print("none"); exit(1) }
    var p = CGPoint(x: Double(args[3])!, y: Double(args[4])!), s = CGSize(width: Double(args[5])!, height: Double(args[6])!)
    for _ in 0..<2 { AXUIElementSetAttributeValue(w, "AXSize" as CFString, AXValueCreate(.cgSize, &s)!); AXUIElementSetAttributeValue(w, "AXPosition" as CFString, AXValueCreate(.cgPoint, &p)!) }
case "put": // put APP TITLE ATTRIBUTE true|false
    guard let w = window(args[1], args[2]) else { print("none"); exit(1) }
    print(AXUIElementSetAttributeValue(w, args[3] as CFString, args[4] == "true" ? kCFBooleanTrue : kCFBooleanFalse).rawValue)
case "raise": // raise APP TITLE
    guard let w = window(args[1], args[2]), let a = running(args[1]) else { print("none"); exit(1) }
    AXUIElementPerformAction(w, "AXRaise" as CFString); AXUIElementSetAttributeValue(w, "AXMain" as CFString, kCFBooleanTrue); AXUIElementSetAttributeValue(AXUIElementCreateApplication(a.processIdentifier), "AXFrontmost" as CFString, kCFBooleanTrue); nap(0.3)
case "menu": // menu APP TITLE : chooses an entry of the app's menus by its name
    guard let a = running(args[1]), let bar = attr(AXUIElementCreateApplication(a.processIdentifier), "AXMenuBar") else { print("none"); exit(1) }
    func entry(_ e: AXUIElement, _ depth: Int) -> AXUIElement? {
        for c in attr(e, "AXChildren") as? [AXUIElement] ?? [] {
            if attr(c, "AXRole") as? String == "AXMenuItem", attr(c, "AXTitle") as? String == args[2] { return c }
            if depth < 4, let found = entry(c, depth + 1) { return found }
        }
        return nil
    }
    guard let item = entry(bar as! AXUIElement, 0) else { print("no entry \(args[2])"); exit(1) }
    print("entry pressed", AXUIElementPerformAction(item, "AXPress" as CFString).rawValue)
case "button": // button APP TITLE AXCloseButton : the middle of a window button
    guard let w = window(args[1], args[2]), let b = attr(w, args[3]) else { print("none"); exit(1) }
    let f = rect(b as! AXUIElement); print(Int(f.midX), Int(f.midY))
case "spaces":
    for s in CGSSpaces(CGSMain()) as? [[String: Any]] ?? [] { let now = (s["Current Space"] as? [String: Any])?["ManagedSpaceID"] as? Int ?? 0; let l = (s["Spaces"] as? [[String: Any]] ?? []).map { "\($0["ManagedSpaceID"] as? Int ?? 0)" + (($0["type"] as? Int) == 4 ? "(full)" : "") }; print("spaces \(l.joined(separator: " ")) now \(now)") }
case "space": post(59, true, ctrl); nap(0.05); tap(codes[args[1]]!, ctrl); post(59, false, 0); nap(1.2)
case "hot": // hot CODE : a key with all four modifiers
    let all = cmd | shift | ctrl | CGEventFlags.maskAlternate.rawValue | 0x20
    post(59, true, ctrl); post(58, true, ctrl | CGEventFlags.maskAlternate.rawValue | 0x20); post(56, true, all & ~cmd); post(55, true, all); nap(0.03); tap(CGKeyCode(args[1])!, all); post(55, false, all & ~cmd); post(56, false, ctrl | CGEventFlags.maskAlternate.rawValue | 0x20); post(58, false, ctrl); post(59, false, 0)
case "cmdtab": // cmdtab [quiet] tab stab left right up down return esc w q x LETTER sleep:0.3 hover:N click:N shot:NAME cards
    let onscreen = list().filter { w in w.layer == 0 && w.frame.width >= 120 && w.frame.height >= 80 && w.app != "Perch" && NSRunningApplication(processIdentifier: pid_t(w.pid))?.activationPolicy == .regular }
    let quick = args.contains("quick")
    post(55, true, cmd); nap(0.03); var ended = false
    var last = "", lastID = 0
    func look(_ show: Bool = false) {
        let c = cards(); if show { for (i, x) in c.enumerated() { print("  card \(i)\(x.marked ? " MARKED" : "") \(x.label) [\(whole(x.frame))]") } }
        if let i = c.firstIndex(where: \.marked) { last = c[i].label; lastID = i < onscreen.count ? onscreen[i].id : 0; print("  marked \(i) of \(c.count): \(last)" + (lastID > 0 ? " (window \(lastID))" : "")) } else { print("  no card is marked, \(c.count) cards") }
    }
    for a in args.dropFirst() where a != "quick" {
        let p = a.split(separator: ":", maxSplits: 1).map(String.init)
        switch p[0] {
        case "tab": tap(48, cmd); if !quick { nap(0.25) }
        case "stab": post(56, true, cmd | shift); tap(48, cmd | shift); post(56, false, cmd); if !quick { nap(0.25) }
        case "sleep": nap(Double(p[1])!)
        case "cards": look(true)
        case "shot": shotNow(p[1])
        case "hover", "click":
            let c = cards(); let i = Int(p[1])!; guard c.indices.contains(i) else { print("  no card \(i)"); break }
            glide(CGPoint(x: c[i].frame.midX, y: c[i].frame.midY - 10), cmd); nap(0.25); look()
            if p[0] == "click" { let q = CGPoint(x: c[i].frame.midX, y: c[i].frame.midY - 10); mouse(.leftMouseDown, q, cmd); nap(0.05); mouse(.leftMouseUp, q, cmd); nap(0.4) }
        case "return", "esc": look(); tap(codes[p[0]]!, cmd); ended = true; nap(0.3)
        case "key": tap(CGKeyCode(p[1])!, cmd); nap(0.25)
        case "long": // long:CODE,SECONDS : held down, with the repeats a keyboard sends (first after 0.5 s, then every 0.09 s)
            let v = p[1].split(separator: ",").map(String.init), code = CGKeyCode(v[0])!, end = CFAbsoluteTimeGetCurrent() + Double(v[1])!
            post(code, true, cmd); nap(0.5)
            while CFAbsoluteTimeGetCurrent() < end { let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: true); e?.flags = CGEventFlags(rawValue: cmd); e?.setIntegerValueField(.keyboardEventAutorepeat, value: 1); e?.post(tap: .cghidEventTap); nap(0.09) }
            post(code, false, cmd); nap(0.3)
        default: if let c = codes[p[0]] { tap(c, cmd); if !quick { nap(0.25) } } else { print("  ? \(a)") }
        }
    }
    if !quick, !ended { look() }
    post(55, false, 0); nap(1.0)
    let f = again(["front"]); print("  now \(f)")
    if !last.isEmpty { let g = f.components(separatedBy: "|"); let ok = lastID > 0 ? (Int(g[2]) == lastID && Int(g[3]) == lastID) : last == g[0] || last == g[0] + ", " + g[1]; print(ok ? "  RIGHT" : "  WRONG") }
case "ring": // ring [KEY | shift+KEY | two:K,K | sleep:S | aim:DX,DY | click | sclick | rclick | shot:NAME | esc] ... with Right Option held
    var extra: UInt64 = 0
    post(61, true, ropt); nap(0.28)
    for a in args.dropFirst() {
        let p = a.split(separator: ":", maxSplits: 1).map(String.init)
        switch p[0] {
        case "sleep": nap(Double(p[1])!)
        case "aim": let v = p[1].split(separator: ",").map { CGFloat(Double($0)!) }; let o = CGEvent(source: nil)!.location; glide(CGPoint(x: o.x + v[0], y: o.y + v[1]), ropt); nap(0.15)
        case "click", "sclick": let o = CGEvent(source: nil)!.location; extra = a == "sclick" ? shift : 0; mouse(.leftMouseDown, o, ropt | extra); nap(0.04); mouse(.leftMouseUp, o, ropt | extra); nap(0.15)
        case "rclick": let o = CGEvent(source: nil)!.location; mouse(.rightMouseDown, o, ropt); nap(0.04); mouse(.rightMouseUp, o, ropt); nap(0.15)
        case "two": let k = p[1].split(separator: ",").map { codes[String($0)]! }; for c in k { post(c, true, ropt); nap(0.05) }; for c in k { post(c, false, ropt); nap(0.03) }; nap(0.12)
        case "shot": shotNow(p[1])
        default:
            if a.hasPrefix("shift+") { post(56, true, ropt | shift); tap(codes[String(a.dropFirst(6))]!, ropt | shift); post(56, false, ropt) } else if let c = codes[a] { tap(c, ropt) } else { print("? \(a)") }
            nap(0.12)
        }
    }
    post(61, false, 0); nap(0.9)
case "opt": // opt SECONDS KEY : Right Option held that long, then a key, as when a sign is typed
    post(61, true, ropt); nap(Double(args[1])!); for k in args.dropFirst(2) { tap(kc(k), ropt) }; nap(0.05); post(61, false, 0); nap(0.9)
case "chord": // chord cmd|cmd+shift #CODE [hold:S] [times:N] [gap:S] : a key with command, held with the repeats a keyboard sends
    var f = cmd, hold = 0.03, times = 1, gap = 0.2
    if args[1].contains("shift") { f |= shift }
    for a in args.dropFirst(3) { let p = a.split(separator: ":").map(String.init); switch p[0] { case "hold": hold = Double(p[1])!; case "times": times = Int(p[1])!; default: gap = Double(p[1])! } }
    let code = kc(args[2])
    if args[1].contains("shift") { post(56, true, shift); nap(0.02) }
    post(55, true, f); nap(0.03)
    for n in 0..<times {
        if n > 0 { nap(gap) }
        post(code, true, f); let end = CFAbsoluteTimeGetCurrent() + hold
        if hold > 0.5 { nap(0.5) } else { nap(hold) }
        while CFAbsoluteTimeGetCurrent() < end { let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: true); e?.flags = CGEventFlags(rawValue: f); e?.setIntegerValueField(.keyboardEventAutorepeat, value: 1); e?.post(tap: .cghidEventTap); nap(0.09) }
        post(code, false, f)
    }
    nap(0.03); post(55, false, f & ~cmd); if args[1].contains("shift") { nap(0.02); post(56, false, 0) }; nap(0.2)
case "super": // super #CODE : the key Caps Lock becomes, held, and another key
    post(79, true, 0); nap(0.08); for k in args.dropFirst() { tap(kc(k), 0) }; nap(0.05); post(79, false, 0); nap(0.2)
case "soak": // soak SECONDS FILE : letters, one after the other, about 35 in a second; the codes sent go to FILE
    alarm(UInt32(Double(args[1])!) + 40)
    let letters = "thequickbrownfoxjumpsoverlazydg".map { codes[String($0)]! }; var sent: [CGKeyCode] = [], last: CGKeyCode = 200
    let end = CFAbsoluteTimeGetCurrent() + Double(args[1])!
    while CFAbsoluteTimeGetCurrent() < end { var c = letters.randomElement()!; while c == last || (sent.count > 1 && c == sent[sent.count - 2]) { c = letters.randomElement()! }; last = c; sent.append(c); post(c, true, 0); nap(0.012); post(c, false, 0); nap(0.014) }
    try? sent.map { String($0) }.joined(separator: "\n").write(toFile: args[2], atomically: true, encoding: .utf8); print("sent \(sent.count)")
case "mods": // mods ctrl+opt x1 y1 x2 y2 [shift] : the pointer moves with keys held, no button
    let f: UInt64 = ctrl | CGEventFlags.maskAlternate.rawValue | 0x20 | (args.contains("shift") ? shift : 0)
    let a = CGPoint(x: Double(args[1])!, y: Double(args[2])!), b = CGPoint(x: Double(args[3])!, y: Double(args[4])!)
    glide(a); nap(0.1); post(59, true, ctrl); post(58, true, ctrl | CGEventFlags.maskAlternate.rawValue | 0x20); if args.contains("shift") { post(56, true, f) }
    mouse(.mouseMoved, a, f); nap(0.2); glide(b, f, steps: 40); nap(0.3); if args.contains("shift") { post(56, false, f & ~shift) }; post(58, false, ctrl); post(59, false, 0); nap(0.4)
case "taps":
    var n: UInt32 = 0; CGGetEventTapList(0, nil, &n); var l = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(n)); CGGetEventTapList(n, &l, &n)
    for t in l.prefix(Int(n)) { let who = NSRunningApplication(processIdentifier: t.tappingProcess)?.localizedName ?? "pid \(t.tappingProcess)"; if args.count > 1, who != args[1] { continue }; print("tap \(t.eventTapID) \(who) \(t.options == .defaultTap ? "ACTIVE" : "listens") \(t.enabled ? "on" : "off") events \(String(t.eventsOfInterest, radix: 16)) latency \(Int(t.minUsecLatency))/\(Int(t.avgUsecLatency))/\(Int(t.maxUsecLatency)) us") }
case "focus": // focus APP : what has the keyboard in an app, its text and what is selected in it
    guard let a = running(args[1]) else { print("none"); exit(1) }
    let e = AXUIElementCreateApplication(a.processIdentifier); AXUIElementSetMessagingTimeout(e, 3); let t0 = CFAbsoluteTimeGetCurrent()
    guard let f = attr(e, "AXFocusedUIElement") else { print("focus: nothing, answered in \(Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)) ms"); exit(0) }
    let u = f as! AXUIElement
    print("focus: \(text(u, "AXRole")) \(text(u, "AXSubrole")) \"\(text(u, "AXDescription"))\" value \"\(text(u, "AXValue").prefix(40))\" selected \"\(text(u, "AXSelectedText").prefix(40))\", answered in \(Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)) ms")
case "edit": // edit LETTER... [sleep:S] : command and each letter; after c and x it says when the clipboard changed
    let board = NSPasteboard.general
    for l in args.dropFirst() {
        if l.hasPrefix("sleep:") { nap(Double(l.dropFirst(6))!); continue }
        let was = board.changeCount, t0 = CFAbsoluteTimeGetCurrent()
        post(55, true, cmd); nap(0.02); tap(codes[l]!, cmd); post(55, false, 0)
        guard l == "c" || l == "x" else { nap(0.3); continue }
        while board.changeCount == was, CFAbsoluteTimeGetCurrent() - t0 < 4 { nap(0.005) }
        let ms = Int((CFAbsoluteTimeGetCurrent() - t0) * 1000), changed = board.changeCount != was; nap(0.05)
        print("command \(l): " + (changed ? "the clipboard changed after \(ms) ms" : "the clipboard did not change in 4 s") + ", it holds \"\((board.string(forType: .string) ?? "nothing").prefix(40))\"")
    }
case "state":
    var down: [String] = []; for s in [CGEventSourceStateID.combinedSessionState, .hidSystemState] { for k in 0..<128 where CGEventSource.keyState(s, key: CGKeyCode(k)) { down.append("\(s == .hidSystemState ? "hid" : "session"):\(k)") } }
    let buttons = CGEventSource.buttonState(.combinedSessionState, button: .left)
    print("keys down \(down) flags \(String(CGEventSource.flagsState(.combinedSessionState).rawValue & 0xFFFF0000, radix: 16)) button \(buttons) secure \(IsSecureEventInputEnabled())")
case "arrive": arrivals(Int(args[2])!, args[1])
case "secure": EnableSecureEventInput(); print("secure on \(IsSecureEventInputEnabled())"); nap(Double(args[1])!); DisableSecureEventInput(); print("secure off")
case "input":
    let l = TISCreateInputSourceList(nil, true).takeRetainedValue() as! [TISInputSource]
    guard let s = l.first(where: { Unmanaged<CFString>.fromOpaque(TISGetInputSourceProperty($0, kTISPropertyInputSourceID)).takeUnretainedValue() as String == args[1] }) else { print("no \(args[1])"); exit(1) }
    print("input \(args[1])", TISEnableInputSource(s), TISSelectInputSource(s)); nap(0.6)
case "type": for k in args.dropFirst() { tap(codes[k]!, 0); nap(0.03) }
case "code": for k in args.dropFirst() { tap(CGKeyCode(k)!, 0) }
default: print("? \(args)"); exit(2)
}
