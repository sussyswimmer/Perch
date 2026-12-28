// Temporary: holds the key to speak in several ways, and writes down what the bubble and the box of Swoop say and whether the microphone is on.
setvbuf(stdout, nil, _IOLBF, 0)
let a = Array(CommandLine.arguments.dropFirst())
func now() -> Double { Date().timeIntervalSince1970 }
func stamp(_ t: Double = now()) -> String { String(format: "%.3f", t) }
func nap(_ s: Double) { if s > 0 { usleep(useconds_t(s * 1_000_000)) } }
struct Mod { let code: CGKeyCode, bits: UInt64 }
let table: [RingTrigger: [Mod]] = [
    .rightOption: [Mod(code: 61, bits: 0x80040)], .rightCommand: [Mod(code: 54, bits: 0x100010)], .rightControl: [Mod(code: 62, bits: 0x42000)], .function: [Mod(code: 63, bits: 0x800000)],
    .controlOption: [Mod(code: 59, bits: 0x40001), Mod(code: 58, bits: 0x80020)], .hyper: [Mod(code: 59, bits: 0x40001), Mod(code: 58, bits: 0x80020), Mod(code: 56, bits: 0x20002), Mod(code: 55, bits: 0x100008)],
]
let source = CGEventSource(stateID: .hidSystemState)
var flags: UInt64 = 0
func send(_ m: Mod, _ down: Bool) {
    if down { flags |= m.bits } else { flags &= ~m.bits }
    guard let e = CGEvent(keyboardEventSource: source, virtualKey: m.code, keyDown: down) else { return }
    e.type = .flagsChanged; e.flags = CGEventFlags(rawValue: flags | 0x100); e.post(tap: .cghidEventTap); nap(0.012)
}
func press(_ t: RingTrigger) { for m in table[t]! { send(m, true) } }
func letGo(_ t: RingTrigger) { flags = table[t]!.reduce(0) { $0 | $1.bits }; for m in table[t]!.reversed() { send(m, false) } }
/// What macOS says of the keys: M by the modifiers of the session, m by those of the keyboards.
func signs(_ t: RingTrigger) -> String { (t.down(CGEventSource.flagsState(.combinedSessionState)) ? "M" : "-") + (t.down(CGEventSource.flagsState(.hidSystemState)) ? "m" : "-") }
final class Ear: @unchecked Sendable { // a tap that only listens
    static let shared = Ear()
    let lock = NSLock(); private var heard: [UInt64] = []
    func clear() { lock.withLock { heard = [] } }
    func note(_ f: UInt64) { lock.withLock { heard.append(f) } }
    func count(_ t: RingTrigger, down: Bool) -> Int { lock.withLock { heard.filter { t.down(CGEventFlags(rawValue: $0)) == down }.count } }
    func open() -> Bool {
        let done = DispatchSemaphore(value: 0); let ok = Flag()
        let thread = Thread {
            let hear: CGEventTapCallBack = { _, type, e, _ in if type == .flagsChanged { Ear.shared.note(e.flags.rawValue) }; return Unmanaged.passUnretained(e) }
            guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly, eventsOfInterest: CGEventMask(1) << CGEventType.flagsChanged.rawValue, callback: hear, userInfo: nil) else { done.signal(); return }
            CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes); CGEvent.tapEnable(tap: port, enable: true); ok.on = true; done.signal(); CFRunLoopRun()
        }
        thread.qualityOfService = .userInteractive; thread.start(); done.wait(); return ok.on
    }
}
final class Flag: @unchecked Sendable { var on = false }
func read(_ file: String) -> String { ((try? String(contentsOfFile: file, encoding: .utf8)) ?? "nothing").trimmingCharacters(in: .whitespacesAndNewlines) }
func until(_ seconds: Double, _ done: () -> Bool) { let end = now() + seconds; while !done(), now() < end { nap(0.003) } }
/// Asks the test's part inside Perch for something: "busy MS" keeps Perch's main thread for so long, "away" says that another user took over.
func ask(_ pid: pid_t, _ what: String) { try? what.write(toFile: "/tmp/gap-do", atomically: true, encoding: .utf8); kill(pid, SIGWINCH) }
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
func sound(_ object: AudioObjectID, _ what: AudioObjectPropertySelector) -> UInt32? {
    var where_ = AudioObjectPropertyAddress(mSelector: what, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0), n = UInt32(4), value = UInt32(0)
    return AudioObjectGetPropertyData(object, &where_, 0, nil, &n, &value) == noErr ? value : nil
}
var perch: pid_t = 0
/// Whether Perch has a microphone on, as macOS says it of that program.
func listening() -> Bool {
    if perch == 0 || kill(perch, 0) != 0 { perch = NSRunningApplication.runningApplications(withBundleIdentifier: "dev.perch.Perch").first?.processIdentifier ?? 0 }
    guard perch != 0 else { return false }
    var where_ = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0), n = UInt32(4), object = AudioObjectID(0), of = perch
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &where_, UInt32(MemoryLayout<pid_t>.size), &of, &n, &object) == noErr, object != 0 else { return false }
    return sound(object, kAudioProcessPropertyIsRunningInput) ?? 0 != 0
}
/// Whether anything at all has the chosen microphone on.
func used() -> Bool { sound(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultInputDevice).flatMap { sound($0, kAudioDevicePropertyDeviceIsRunningSomewhere) } ?? 0 != 0 }
func log(to file: String) -> (String, String) -> Void {
    FileManager.default.createFile(atPath: file, contents: nil)
    guard let log = FileHandle(forWritingAtPath: file) else { exit(1) }
    var was: [String: String] = [:]
    return { kind, s in if was[kind] != s { was[kind] = s; log.write((stamp() + " " + kind + " " + s + "\n").data(using: .utf8)!) } }
}
switch a.first ?? "" {
case "signs": for t in RingTrigger.allCases { print("  \(t.rawValue): \(signs(t))") }
case "once": // once SECONDS : right Command goes down and up, and the tool ends at once
    for down in [true, false] { let e = CGEvent(keyboardEventSource: source, virtualKey: 54, keyDown: down)!; e.type = .flagsChanged; e.flags = CGEventFlags(rawValue: down ? 0x100010 : 0); e.post(tap: .cghidEventTap); if down { nap(Double(a[1])!) } }
case "ends": // ends TIMES SECONDS : how often the let-go of such a tool gets through
    guard Ear.shared.open() else { print("no tap"); exit(1) }
    var ready = 0, got = 0, stuck = 0
    for _ in 0..<Int(a[1])! {
        Ear.shared.clear(); let p = Process(); p.executableURL = URL(fileURLWithPath: CommandLine.arguments[0].contains("/") ? CommandLine.arguments[0] : FileManager.default.currentDirectoryPath + "/bin/mic"); p.arguments = ["once", a[2]]
        do { try p.run() } catch { print("  the tool did not start: \(error)"); exit(1) }
        p.waitUntilExit(); nap(0.6); if Ear.shared.count(.rightCommand, down: true) > 0 { ready += 1 }; if Ear.shared.count(.rightCommand, down: false) > 0 { got += 1 }
        if signs(.rightCommand) != "--" { stuck += 1; letGo(.rightCommand); nap(0.3) }
    }
    print("a tool that ends at once with the let-go: of \(a[1]) holds \(ready) began, \(got) let-gos came, and macOS had the key down afterwards \(stuck) times")
case "late": // late KEY PID before|after HOLD BUSY : a hold while Perch's main thread is busy. before: already when the key goes down. after: just after that
    let t = RingTrigger(rawValue: a[1])!, pid = pid_t(a[2])!, hold = Double(a[4])!, busy = Double(a[5])!, file = "/tmp/gap-busy-\(pid)"
    try? FileManager.default.removeItem(atPath: file); let said = "busy \(Int(busy * 1000))"
    if a[3] == "before" { ask(pid, said); until(2) { read(file).hasPrefix("busy") }; nap(0.05) }
    let began = now(); press(t); if a[3] == "after" { nap(0.04); ask(pid, said) }
    nap(began + hold - now()); let up = now(); letGo(t); until(4) { read(file).contains("to") }
    print("down \(stamp(began))\nup \(stamp(up))\n\(read(file))")
case "hold": // hold KEY FILE [HOW+HOW] [PID] : down until the file is gone. HOW: gone (Perch is not shown the let-go), again (and the key goes down once more right after), doze (a gap that Perch hears of, and the key stays down), away (another user takes over meanwhile)
    let t = RingTrigger(rawValue: a[1])!, how = a.count > 3 ? a[3] : "", pid = pid_t(a.count > 4 ? Int32(a[4]) ?? 0 : 0), end = now() + 60
    func has(_ x: String) -> Bool { how.split(separator: "+").contains { $0 == x } }
    func part() -> String { read("/tmp/gap-\(pid)") }
    func gap(_ tell: Bool, _ during: () -> Void) {
        if tell { FileManager.default.createFile(atPath: "/tmp/gap-tell", contents: nil) } else { try? FileManager.default.removeItem(atPath: "/tmp/gap-tell") }
        let before = part(); if before != "nothing" { kill(pid, SIGUSR1) }
        until(1) { part() == "open" }; let ready = part() == "open"; during(); nap(0.12); if ready { kill(pid, SIGUSR2) }
        until(1) { part().hasPrefix("closed") }; print("gap \(ready ? part() : "NOT open, " + before), \(tell ? "told" : "silent")")
    }
    print("before \(signs(t))"); press(t); let began = now(); print("down \(stamp(began)) \(signs(t))")
    if has("doze") { nap(1); gap(true) { nap(0.3) } }
    if has("away") { nap(1.5); try? FileManager.default.removeItem(atPath: "/tmp/gap-away-\(pid)"); ask(pid, "away"); until(1) { read("/tmp/gap-away-\(pid)") == "away" }; print("away \(stamp()) \(read("/tmp/gap-away-\(pid)"))") }
    while FileManager.default.fileExists(atPath: a[2]), now() < end { nap(0.008) }
    nap(began + 0.12 - now()); print("held \(signs(t))")
    func comesUp() { print("up \(stamp())"); letGo(t); until(2) { signs(t) == "--" }; print(signs(t) == "--" ? "off \(stamp())" : "STILL \(signs(t))") }
    if has("gone") { gap(false, comesUp) } else { comesUp() }
    if has("again") { print("again \(stamp())"); press(t); nap(1.2); comesUp() }
    nap(0.35)
case "switch": // the login window comes up for another user, as from the user menu
    let f = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_NOW); guard let s = dlsym(f, "SACSwitchToLoginWindow") else { print("no way to switch"); exit(1) }
    print("switch \(stamp()) says \(unsafeBitCast(s, to: (@convention(c) () -> Int32).self)())")
case "live": // live FILE : each time the microphone goes on or off, one line with the time. microphone: for Perch. device: for any program
    let put = log(to: a[1]); while true { put("microphone", listening() ? "on" : "off"); put("device", used() ? "on" : "off"); usleep(5_000) }
case "watch": // watch FILE : each time the bubble, the box of Swoop or the notices change, one line with the time
    let put = log(to: a[1])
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
    guard let app = top(a.count > 1 ? a[1] : "com.apple.TextEdit") else { print("(the app is closed)"); exit(1) }
    var queue = roots(app), n = 0
    while !queue.isEmpty, n < 400 { let e = queue.removeFirst(); n += 1; if text(e, "AXRole") == "AXTextArea" { print(text(e, "AXValue").replacingOccurrences(of: "\n", with: " ")); exit(0) }; if text(e, "AXRole") != "AXMenuBar" { queue += kids(e) } }
    print("(no text)")
default: print("?"); exit(2)
}
