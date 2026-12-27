// Temporary: holds the key to speak in several ways, asks macOS whether it is down, and reads what the bubble and the box of Swoop say.
setvbuf(stdout, nil, _IOLBF, 0)
let a = Array(CommandLine.arguments.dropFirst())
func now() -> Double { Date().timeIntervalSince1970 }
func stamp(_ t: Double = now()) -> String { String(format: "%.3f", t) }
func nap(_ s: Double) { usleep(useconds_t(max(0, s) * 1_000_000)) }
struct Mod { let code: CGKeyCode, bits: UInt64, board: Int }
let table: [RingTrigger: [Mod]] = [
    .rightOption: [Mod(code: 61, bits: 0x80040, board: 6)], .rightCommand: [Mod(code: 54, bits: 0x100010, board: 7)],
    .rightControl: [Mod(code: 62, bits: 0x42000, board: 4)], .function: [Mod(code: 63, bits: 0x800000, board: 8)],
    .controlOption: [Mod(code: 59, bits: 0x40001, board: 0), Mod(code: 58, bits: 0x80020, board: 2)],
    .hyper: [Mod(code: 59, bits: 0x40001, board: 0), Mod(code: 58, bits: 0x80020, board: 2), Mod(code: 56, bits: 0x20002, board: 1), Mod(code: 55, bits: 0x100008, board: 3)],
]
let shiftKey = Mod(code: 56, bits: 0x20002, board: 1)
/// How a key goes down: posted where keyboards arrive, posted into the session, the same from a source of its own, through the kernel, on the keyboard of board.c.
enum Way: String, CaseIterable { case hid, session, ownhid, ownsession, kernel, board }
let hidSource = CGEventSource(stateID: .hidSystemState), sesSource = CGEventSource(stateID: .combinedSessionState), ownSource = CGEventSource(stateID: .privateState)
let home = ProcessInfo.processInfo.environment["PWD0"] ?? "."
var boardMods = 0, boardFn = 0, boardFile: FileHandle?
@discardableResult func run(_ tool: String, _ args: [String], wait: Bool = true) -> Process {
    let p = Process(); p.executableURL = URL(fileURLWithPath: home + "/bin/" + tool); p.arguments = args
    do { try p.run() } catch { print("  \(tool) did not start: \(error)"); return p }
    if wait { p.waitUntilExit() }
    return p
}
func send(_ way: Way, _ m: Mod, _ down: Bool, _ flags: UInt64, beyond: Bool = false) {
    switch way {
    case .kernel: run("board", ["post", "12", String(m.code), String(flags | 0x100, radix: 16)])
    case .board:
        if m.board == 8 { boardFn = down ? 1 : 0 } else if down { boardMods |= 1 << m.board } else { boardMods &= ~(1 << m.board) }
        if boardFile == nil { boardFile = FileHandle(forWritingAtPath: "/tmp/board") }
        boardFile?.write("\(String(boardMods, radix: 16)) \(boardFn) 0\n".data(using: .utf8)!)
    default:
        let source = way == .session ? sesSource : way == .hid ? hidSource : ownSource
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: m.code, keyDown: down) else { return }
        e.type = .flagsChanged; e.flags = CGEventFlags(rawValue: flags | 0x100)
        e.post(tap: beyond ? .cgAnnotatedSessionEventTap : way == .session || way == .ownsession ? .cgSessionEventTap : .cghidEventTap)
    }
}
var flags: UInt64 = 0
func press(_ t: RingTrigger, _ way: Way) { for m in table[t]! { flags |= m.bits; send(way, m, true, flags); nap(0.012) } }
func letGo(_ t: RingTrigger, _ way: Way, beyond: Bool = false) { for m in table[t]!.reversed() { flags &= ~m.bits; send(way, m, false, flags, beyond: beyond); nap(0.012) } }
/// What macOS says of the keys: K by the key itself, M by the modifiers, small for the record of the keyboards alone.
func signs(_ t: RingTrigger) -> String {
    let codes = table[t]!.map(\.code)
    func key(_ s: CGEventSourceStateID) -> Bool { codes.allSatisfy { CGEventSource.keyState(s, key: $0) } }
    return (key(.combinedSessionState) ? "K" : "-") + (key(.hidSystemState) ? "k" : "-") + (t.down(CGEventSource.flagsState(.combinedSessionState)) ? "M" : "-") + (t.down(CGEventSource.flagsState(.hidSystemState)) ? "m" : "-")
}
/// A tap that only listens, and one before every other that keeps the let-gos for itself.
final class Ear: @unchecked Sendable {
    static let shared = Ear()
    let lock = NSLock()
    private var heard: [(t: Double, code: Int64, flags: UInt64, says: String)] = []
    var asked: RingTrigger?, eating = false, eaten = 0
    private var last = 0.0, listener: CFMachPort?
    var shown: Double { lock.withLock { last } } // when the listener was last shown a change, by the clock of the app
    func listen(_ on: Bool) { if let listener { CGEvent.tapEnable(tap: listener, enable: on) } }
    static let own: [Int64: UInt64] = [54: 0x10, 55: 0x8, 56: 0x2, 58: 0x20, 59: 0x1, 60: 0x4, 61: 0x40, 62: 0x2000, 63: 0x800000]
    func clear(_ t: RingTrigger) { lock.withLock { heard = []; asked = t; eaten = 0; eating = false } }
    func note(_ code: Int64, _ f: UInt64) { let s = asked.map { signs($0) } ?? ""; lock.withLock { last = ProcessInfo.processInfo.systemUptime; heard.append((now(), code, f, s)) } }
    func downs(_ t: RingTrigger) -> [(t: Double, code: Int64, flags: UInt64, says: String)] { lock.withLock { heard.filter { t.down(CGEventFlags(rawValue: $0.flags)) } } }
    func ups(_ t: RingTrigger, after: Double) -> [(t: Double, code: Int64, flags: UInt64, says: String)] { lock.withLock { heard.filter { $0.t >= after && !t.down(CGEventFlags(rawValue: $0.flags)) } } }
    func open(eats: Bool) -> Bool {
        let done = DispatchSemaphore(value: 0); let ok = Flag()
        let thread = Thread {
            let mask = CGEventMask(1) << CGEventType.flagsChanged.rawValue
            let hear: CGEventTapCallBack = { _, type, e, _ in
                if type == .flagsChanged { Ear.shared.note(e.getIntegerValueField(.keyboardEventKeycode), e.flags.rawValue) }
                return Unmanaged.passUnretained(e)
            }
            let eat: CGEventTapCallBack = { _, type, e, _ in
                let ear = Ear.shared, own = Ear.own[e.getIntegerValueField(.keyboardEventKeycode)] ?? 0
                if type == .flagsChanged, ear.eating, own != 0, e.flags.rawValue & own == 0 { ear.eaten += 1; return nil }
                return Unmanaged.passUnretained(e)
            }
            let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: eats ? .headInsertEventTap : .tailAppendEventTap, options: eats ? .defaultTap : .listenOnly, eventsOfInterest: mask, callback: eats ? eat : hear, userInfo: nil)
            guard let port else { done.signal(); return }
            CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
            CGEvent.tapEnable(tap: port, enable: true); if !eats { Ear.shared.listener = port }; ok.on = true; done.signal(); CFRunLoopRun()
        }
        thread.qualityOfService = .userInteractive; thread.start(); done.wait(); return ok.on
    }
}
final class Flag: @unchecked Sendable { var on = false }
/// Follows one hold with the logic of the app, and keeps what macOS said in each part of it.
final class Follow {
    let t: RingTrigger
    var watch = HeldKey(), looked = 0.0, called: Double?, ago = 0.0, parts: [(String, [(String, Int)])] = []
    init(_ t: RingTrigger) { self.t = t }
    func look(_ name: String, _ seconds: Double, until: (() -> Bool)? = nil) {
        var said: [(String, Int)] = []; let end = now() + seconds; var last = now()
        while now() < end {
            let s = signs(t), n = now(), ms = Int((n - last) * 1000); last = n
            if let i = said.firstIndex(where: { $0.0 == s }) { said[i].1 += ms } else { said.append((s, ms)) }
            if n - looked >= 0.1 { looked = n; if let up = watch.look(t.records, shown: Ear.shared.shown), called == nil { called = n; ago = ProcessInfo.processInfo.systemUptime - up } }
            if let until, until() { break }
            nap(0.008)
        }
        parts.append((name, said))
    }
    var text: String { parts.map { $0.0 + " " + $0.1.map { "\($0.0)(\($0.1))" }.joined(separator: "") }.joined(separator: " | ") }
}
func plain(_ code: CGKeyCode, _ place: CGEventTapLocation) { for down in [true, false] { let e = CGEvent(keyboardEventSource: sesSource, virtualKey: code, keyDown: down); e?.flags = []; e?.post(tap: place); nap(0.01) } }
var passed = 0, failed = 0, void = 0
func judge(_ what: String, _ ready: Bool, _ happened: Bool, _ right: Bool, _ why: String) {
    if !ready { void += 1; print("VOID \(what): not ready. \(why)") } else if !happened { void += 1; print("VOID \(what): the step itself did not take place. \(why)") } else if right { passed += 1; print("PASS \(what). \(why)") } else { failed += 1; print("FAIL \(what). \(why)") }
}
func mouse(_ n: Int, cleared: Bool) {
    let here = CGEvent(source: nil)?.location ?? .zero
    for i in 0..<n { let e = CGEvent(mouseEventSource: cleared ? hidSource : nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: here.x + CGFloat(i % 2) * 6, y: here.y), mouseButton: .left); if cleared { e?.flags = [] }; e?.post(tap: i % 2 == 0 ? .cghidEventTap : .cgSessionEventTap); nap(0.015) }
}
func hidden(_ seconds: Double) -> Process { let p = run("mic", ["secure", String(seconds)], wait: false); let give = now() + 2; while !IsSecureEventInputEnabled(), now() < give { nap(0.005) }; return p }
/// When a modifier last changed in both records, counted from a moment.
func changes(_ t: RingTrigger, since: Double) -> String { let shift = now() - ProcessInfo.processInfo.systemUptime; return t.records.map { let d = $0.changed + shift - since; return abs(d) > 60 ? "long ago" : String(format: "%+.3f", d) }.joined(separator: "/") }
/// One hold, with something in between that must not end it.
func trial(_ t: RingTrigger, _ way: Way, _ what: String) {
    let ear = Ear.shared; ear.clear(t); flags = 0; let idle = signs(t)
    let f = Follow(t); press(t, way); let began = now(); f.look("still", 0.25); let quiet = changes(t, since: began); var guardian: Process?
    func shift() { flags |= shiftKey.bits; send(way, shiftKey, true, flags); f.look("Shift", 0.15); flags &= ~shiftKey.bits; send(way, shiftKey, false, flags) }
    switch what {
    case "Shift": shift()
    case "a mouse without modifiers": mouse(6, cleared: true)
    case "a mouse as tools post it": mouse(6, cleared: false)
    case "a key without modifiers": plain(80, .cgSessionEventTap); plain(80, .cghidEventTap)
    case "Shift, then a mouse without modifiers": shift(); mouse(4, cleared: true)
    case "a password field": guardian = hidden(0.5)
    case "Shift in a password field": guardian = hidden(0.5); shift()
    default: break
    }
    let secret = IsSecureEventInputEnabled(); f.look("then", 0.6); let say = changes(t, since: began); guardian?.waitUntilExit(); f.look("on", 0.15)
    let up = now(); letGo(t, way); let early = f.called; f.look("up", 0.4); let ups = ear.ups(t, after: up - 0.002), last = signs(t), downs = ear.downs(t)
    let why = "\(f.text); changed \(quiet), then \(say), then \(changes(t, since: up)) after the let-go; a listener saw \(downs.count) down, \(ups.count) up" + (guardian == nil ? "" : secret ? "" : ", NO password field") + (f.called.map { "; CALLED UP " + String(format: "%.2f s after the let-go", $0 - up) } ?? "")
    flags = 0; letGo(t, .hid); if way == .board { letGo(t, .board) }; nap(0.08)
    judge("\(t.rawValue) by \(way.rawValue), \(what)", idle == "----" && !downs.isEmpty, last == "----" && !ups.isEmpty && (guardian == nil || secret), early == nil && (f.called == nil || f.called! - up > 0.25), why)
}
/// A let-go that the taps are not shown.
func lost(_ t: RingTrigger, _ way: Way, _ how: String) {
    let ear = Ear.shared; ear.clear(t); flags = 0; let idle = signs(t)
    let f = Follow(t); press(t, way); f.look("held", 0.4); let downs = ear.downs(t).count; var guardian: Process?
    if how.hasSuffix("cleared before") { mouse(4, cleared: true); f.look("cleared", 0.4) }
    let early = f.called
    if how == "in a password field" { guardian = hidden(0.6) }
    if how == "eaten" { ear.eating = true }
    if how.hasPrefix("the tap is off") { ear.listen(false); nap(0.03) }
    let secret = IsSecureEventInputEnabled(), up = now(); letGo(t, way)
    if how.hasPrefix("the tap is off") { nap(0.03); ear.listen(true) }
    f.look("lost", 0.7); let seen = ear.ups(t, after: up).count, says = signs(t); ear.eating = false; guardian?.waitUntilExit()
    let text = "\(f.text); changed \(changes(t, since: up)); a listener saw \(downs) down, \(seen) up, \(ear.eaten) eaten" + (f.called.map { "; called up " + String(format: "%.2f s after, as %.2f s ago", $0 - up, f.ago) } ?? "; never called up")
    flags = 0; letGo(t, .hid); if way == .board { letGo(t, .board) }; nap(0.1); let name = "\(t.rawValue) by \(way.rawValue), let-go \(how)"
    if says != "----" { print("NOTE \(name): macOS itself says it is down. \(text); cleaned \(signs(t))"); return }
    if seen > 0 { print("NOTE \(name): the tap is shown it all the same\(guardian == nil || secret ? "" : ", NO password field"). \(text)"); return }
    judge(name, idle == "----" && downs > 0, guardian == nil || secret, early == nil && f.called != nil && f.called! - up < 0.7, text)
}
// MARK: what is on screen
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func text(_ e: AXUIElement, _ n: String) -> String { attr(e, n) as? String ?? "" }
func kids(_ e: AXUIElement) -> [AXUIElement] { attr(e, "AXChildren") as? [AXUIElement] ?? [] }
func top(_ bundle: String) -> AXUIElement? {
    guard let r = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first else { return nil }
    let e = AXUIElementCreateApplication(r.processIdentifier); AXUIElementSetMessagingTimeout(e, 1); return e
}
func roots(_ e: AXUIElement) -> [AXUIElement] {
    var all = attr(e, "AXWindows") as? [AXUIElement] ?? []
    for k in kids(e) where !all.contains(where: { CFEqual($0, k) }) { all.append(k) }
    return all
}
func words(_ e: AXUIElement, most: Int = 80) -> [String] {
    var out: [String] = [], queue = [e], n = 0
    while !queue.isEmpty, n < most {
        let e = queue.removeFirst(); n += 1
        for name in ["AXDescription", "AXTitle", "AXValue"] { let s = text(e, name); if !s.isEmpty { out.append(s.replacingOccurrences(of: "\n", with: "⏎")) } }
        queue += kids(e)
    }
    return out
}
func taps(of pid: pid_t) -> [Bool] { // on or off, each tap of this program that is shown the modifiers
    var n: UInt32 = 0; CGGetEventTapList(0, nil, &n)
    var list = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(n)); CGGetEventTapList(n, &list, &n)
    return list.prefix(Int(n)).filter { $0.tappingProcess == pid && $0.eventsOfInterest & (1 << 12) != 0 }.map(\.enabled)
}
switch a.first ?? "" {
case "secure": EnableSecureEventInput(); nap(Double(a[1])!); DisableSecureEventInput()
case "let": // one let-go, and the tool ends at once
    letGo(RingTrigger(rawValue: a[1])!, Way(rawValue: a[2])!); _exit(0)
case "signs": for t in RingTrigger.allCases { print("  \(t.rawValue): \(signs(t))") }
case "measure": // measure WAYS : every key to speak, each way
    guard Ear.shared.open(eats: false), Ear.shared.open(eats: true) else { print("no tap, nothing can be measured"); exit(1) }
    let ways = a[1].split(separator: ",").compactMap { Way(rawValue: String($0)) }
    for way in ways { // which keys macOS has down when one is
        for m in [Mod(code: 54, bits: 0x100010, board: 7), Mod(code: 55, bits: 0x100008, board: 3), Mod(code: 61, bits: 0x80040, board: 6), Mod(code: 62, bits: 0x42000, board: 4), Mod(code: 63, bits: 0x800000, board: 8)] {
            func codes(_ s: CGEventSourceStateID) -> String { (50...63).filter { CGEventSource.keyState(s, key: CGKeyCode($0)) }.map(String.init).joined(separator: " ") }
            send(way, m, true, m.bits); nap(0.1); let text = "session [\(codes(.combinedSessionState))] keyboards [\(codes(.hidSystemState))] flags \(String(CGEventSource.flagsState(.combinedSessionState).rawValue, radix: 16)) \(String(CGEventSource.flagsState(.hidSystemState).rawValue, radix: 16))"
            send(way, m, false, 0); nap(0.1); print("  key \(m.code) by \(way.rawValue): \(text)")
        }
    }
    for way in ways { for t in RingTrigger.allCases { for what in ["nothing else", "Shift", "a mouse without modifiers", "a mouse as tools post it", "a key without modifiers", "Shift, then a mouse without modifiers", "a password field", "Shift in a password field"] where t != .hyper || !what.contains("Shift") { trial(t, way, what) } } }
    for way in ways { for t in RingTrigger.allCases { for how in ["the tap is off", "the tap is off, cleared before", "in a password field", "eaten"] { lost(t, way, how) } } }
    print("measured: \(passed) passed, \(failed) failed, \(void) void")
case "once": // once SECONDS : right Command goes down and up, and the tool ends at once
    for down in [true, false] { let e = CGEvent(keyboardEventSource: hidSource, virtualKey: 54, keyDown: down)!; e.type = .flagsChanged; e.flags = CGEventFlags(rawValue: down ? 0x100010 : 0); e.post(tap: .cghidEventTap); if down { nap(Double(a[1])!) } }
case "ends": // ends TIMES : how often the let-go of such a tool gets through
    guard Ear.shared.open(eats: false) else { print("no tap"); exit(1) }
    var got = 0, stuck = 0, ready = 0
    for _ in 0..<Int(a[1])! {
        Ear.shared.clear(.rightCommand); run("mic", ["once", "0.45"]); nap(0.5); if !Ear.shared.downs(.rightCommand).isEmpty { ready += 1 }
        if !Ear.shared.ups(.rightCommand, after: 0).isEmpty { got += 1 }
        if signs(.rightCommand) != "----" { stuck += 1; letGo(.rightCommand, .hid); nap(0.3) }
    }
    print("a tool that ends at once with the let-go: of \(a[1]) holds \(ready) began, \(got) let-gos came, and macOS had the key down afterwards \(stuck) times")
case "hold": // hold KEY WAY FILE [HOW+HOW] [PID] : down until the file is gone. HOW: shifted, wiped (a mouse without modifiers), eaten, password, gone (Perch is not shown the let-go), told (the same, and it hears of it), doze (a gap that it hears of, and the key stays down)
    let t = RingTrigger(rawValue: a[1])!, way = Way(rawValue: a[2])!, how = a.count > 4 ? a[4] : "", pid = pid_t(a.count > 5 ? Int32(a[5]) ?? 0 : 0), end = now() + 60
    if how == "eaten" { guard Ear.shared.open(eats: true) else { print("no tap"); exit(1) } }
    print("before \(signs(t))"); press(t, way); let began = now(); print("down \(stamp(began)) \(signs(t))")
    func wait(_ file: String) { while FileManager.default.fileExists(atPath: file), now() < end { nap(0.008) } }
    func part() -> String { ((try? String(contentsOfFile: "/tmp/gap-\(pid)", encoding: .utf8)) ?? "nothing").trimmingCharacters(in: .whitespacesAndNewlines) }
    func gap(_ tell: Bool, _ during: () -> Void) {
        if tell { FileManager.default.createFile(atPath: "/tmp/gap-tell", contents: nil) } else { try? FileManager.default.removeItem(atPath: "/tmp/gap-tell") }
        let before = part(); if before != "nothing" { kill(pid, SIGUSR1) }
        var give = now() + 1; while part() != "open", now() < give { nap(0.003) }
        let ready = part() == "open"; during(); nap(0.12); if ready { kill(pid, SIGUSR2) }
        give = now() + 1; while !part().hasPrefix("closed"), now() < give { nap(0.003) }
        print("gap \(ready ? part() : "NOT open, " + before), \(tell ? "told" : "silent")")
    }
    func has(_ x: String) -> Bool { how.split(separator: "+").contains { $0 == x } }
    if has("shifted") { nap(0.5); flags |= shiftKey.bits; send(way, shiftKey, true, flags); nap(0.3); print("shift \(signs(t))"); flags &= ~shiftKey.bits; send(way, shiftKey, false, flags) }
    if has("wiped") { nap(1); mouse(8, cleared: true); print("wiped \(signs(t))") }
    if has("doze") { nap(1); gap(true) { nap(0.3) } }
    wait(a[3]); nap(began + 0.12 - now()); print("held \(signs(t))")
    var guardian: Process?
    if has("eaten") { Ear.shared.eating = true }
    if has("password") { guardian = hidden(0.4); print("password \(IsSecureEventInputEnabled() ? "yes" : "no")") }
    var ended = 0.0
    func comesUp() { print("up \(stamp())"); letGo(t, way); let off = now() + 2; while signs(t) != "----", now() < off { nap(0.004) }; ended = now() }
    if has("gone") || has("told") { gap(has("told"), comesUp) } else { comesUp() }
    print(signs(t) == "----" ? "off \(stamp(ended))" : "STILL \(signs(t))"); nap(has("eaten") ? 0.8 : 0.35); print("eaten \(Ear.shared.eaten)"); guardian?.waitUntilExit()
case "watch": // watch FILE : each time the bubble, the box of Swoop or the notices change, one line with the time
    FileManager.default.createFile(atPath: a[1], contents: nil)
    guard let log = FileHandle(forWritingAtPath: a[1]) else { exit(1) }
    var was: [String: String] = [:]
    func put(_ kind: String, _ s: String) { if was[kind] != s { was[kind] = s; log.write((stamp() + " " + kind + " " + s + "\n").data(using: .utf8)!) } }
    while true {
        autoreleasepool {
            var pill = "none", box = "none", said: [String] = []
            if let perch = top("dev.perch.Perch") {
                for w in roots(perch) {
                    let name = text(w, "AXTitle") + text(w, "AXDescription")
                    if name == "Dictation" { pill = words(w).first { $0 != "Dictation" } ?? "none" } else if name == "Swoop" { box = words(w).filter { $0 != "Swoop" }.joined(separator: " / "); if box.isEmpty { box = "none" } } else if text(w, "AXSubrole") != "AXStandardWindow" {
                        var p = CGPoint.zero, s = CGSize.zero
                        if let v = attr(w, "AXPosition") { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
                        if let v = attr(w, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &s) }
                        if p.y < 5, s.height > 100, s.height < 500 { said += words(w, most: 60) }
                    }
                }
            }
            put("pill", pill); put("box", box); put("notch", said.joined(separator: " | "))
        }
        usleep(40_000)
    }
case "doc": // the text in front in TextEdit
    guard let app = top("com.apple.TextEdit") else { print("(TextEdit is closed)"); exit(1) }
    var queue = roots(app), n = 0
    while !queue.isEmpty, n < 400 { let e = queue.removeFirst(); n += 1; if text(e, "AXRole") == "AXTextArea" { print(text(e, "AXValue").replacingOccurrences(of: "\n", with: " ")); exit(0) }; if text(e, "AXRole") != "AXMenuBar" { queue += kids(e) } }
    print("(no text)")
default: print("?"); exit(2)
}
