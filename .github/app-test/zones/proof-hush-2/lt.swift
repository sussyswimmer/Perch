import AppKit
import ApplicationServices
// Temporary: types words into the launcher (or into TextEdit), watches on the way where each letter is, and reads the field afterwards.
// lt words WHERE HAND GAP WHEN COUNT OFFSET FILE
//   WHERE launcher|textedit   HAND alive (this program types and stays), gone (a program types and ends with the last letter), puppet (the hand of the older runs)
//   GAP milliseconds from one letter to the next   WHEN now (as soon as the window is on the screen) or later (1 s after)
// lt post WORD GAP MARK : the hand that ends
setvbuf(stdout, nil, _IOLBF, 0)
let args = Array(CommandLine.arguments.dropFirst())
func nap(_ s: Double) { if s > 0 { usleep(useconds_t(s * 1_000_000)) } }
func now() -> Double { Date().timeIntervalSince1970 }
let codes: [Character: CGKeyCode] = [
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
    "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46,
]
let source = CGEventSource(stateID: .hidSystemState)
func typeOut(_ word: String, _ gap: Double, _ mark: Int64) {
    var n = mark
    for ch in word {
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: codes[ch] ?? 0, keyDown: down)
            e?.flags = []
            e?.setIntegerValueField(.eventSourceUserData, value: n)
            e?.post(tap: .cghidEventTap)
            nap(gap / 2)
        }
        n += 1
    }
}
if args.first == "post", args.count > 3 { typeOut(args[1], (Double(args[2]) ?? 24) / 1000, Int64(args[3]) ?? 0); exit(0) }

// MARK: the letters on their way
struct Seen { let stage: Int; let at: Double; let mark: Int64; let text: String; let pid: Int64; let plain: Bool }
final class Watch: @unchecked Sendable {
    private let lock = NSLock()
    private var all: [Seen] = []
    func add(_ s: Seen) { lock.lock(); all.append(s); lock.unlock() }
    func take() -> [Seen] { lock.lock(); defer { lock.unlock() }; let out = all; all = []; return out }
}
let watch = Watch()
/// Stage 1: where macOS hands a key to the session, before any program that takes keys. Stage 2: behind all of those, with the program it goes to.
func listen(_ stage: Int, _ place: CGEventTapLocation, _ end: CGEventTapPlacement) -> CFMachPort? {
    CGEvent.tapCreate(tap: place, place: end, options: .listenOnly, eventsOfInterest: CGEventMask(1) << CGEventType.keyDown.rawValue, callback: { _, kind, e, info in
        let stage = Int(bitPattern: info)
        if kind == .tapDisabledByTimeout || kind == .tapDisabledByUserInput { watch.add(Seen(stage: 9, at: now(), mark: 0, text: "off", pid: 0, plain: true)); return Unmanaged.passUnretained(e) }
        var n = 0, u = [UniChar](repeating: 0, count: 4)
        e.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &n, unicodeString: &u)
        let plain = e.flags.intersection([.maskAlternate, .maskCommand, .maskControl]).isEmpty
        watch.add(Seen(stage: stage, at: now(), mark: e.getIntegerValueField(.eventSourceUserData), text: String(decoding: u.prefix(n), as: UTF16.self), pid: e.getIntegerValueField(.eventTargetUnixProcessID), plain: plain))
        return Unmanaged.passUnretained(e)
    }, userInfo: UnsafeMutableRawPointer(bitPattern: stage))
}
var stages = [false, false]
let ready = DispatchSemaphore(value: 0)
let thread = Thread {
    let one = listen(1, .cgSessionEventTap, .headInsertEventTap), two = listen(2, .cgAnnotatedSessionEventTap, .tailAppendEventTap)
    for port in [one, two] { if let port { CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes); CGEvent.tapEnable(tap: port, enable: true) } }
    stages = [one != nil, two != nil]; ready.signal()
    CFRunLoopRun()
}
thread.qualityOfService = .userInteractive; thread.start(); ready.wait()

// MARK: the field
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func running(_ id: String) -> pid_t? { NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.processIdentifier }
let perch: pid_t = running("dev.perch.Perch") ?? 0
let edit: pid_t = running("com.apple.TextEdit") ?? 0
func shown() -> Bool {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.contains { w in
        guard let owner = w["kCGWindowOwnerPID"] as? Int, owner == Int(perch), let b = w["kCGWindowBounds"] as? [String: Double] else { return false }
        return Int(b["Width"] ?? 0) == 870 && Int(b["Height"] ?? 0) == 610
    }
}
func find(_ e: AXUIElement, _ role: String, _ depth: Int = 0) -> AXUIElement? {
    if (attr(e, "AXRole") as? String) == role { return e }
    if depth > 14 { return nil }
    for k in attr(e, "AXChildren") as? [AXUIElement] ?? [] { if let hit = find(k, role, depth + 1) { return hit } }
    return nil
}
func launcherField() -> AXUIElement? {
    for w in attr(AXUIElementCreateApplication(perch), "AXWindows") as? [AXUIElement] ?? [] {
        var s = CGSize.zero
        if let v = attr(w, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &s) }
        if Int(s.width) == 870, Int(s.height) == 610 { return find(w, "AXTextField") }
    }
    return nil
}
func page() -> AXUIElement? {
    let app = AXUIElementCreateApplication(edit)
    guard let w = (attr(app, "AXWindows") as? [AXUIElement])?.first else { return nil }
    return find(w, "AXTextArea")
}
func value(_ e: AXUIElement?) -> String { guard let e else { return "(no field)" }; return attr(e, "AXValue") as? String ?? "(no value)" }

// MARK: opening and closing
func press(_ code: CGKeyCode, _ down: Bool, _ f: CGEventFlags) { let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down); e?.flags = f; e?.post(tap: .cghidEventTap) }
func optionSpace() { press(58, true, .maskAlternate); nap(0.02); press(49, true, .maskAlternate); nap(0.03); press(49, false, .maskAlternate); nap(0.03); press(58, false, []); nap(0.02) }
func until(_ s: Double, _ what: () -> Bool) -> Bool { let end = now() + s; while now() < end { if what() { return true }; nap(0.008) }; return what() }
func closeIt() -> Bool { for _ in 0..<3 { if !shown() { return true }; optionSpace(); if until(1.2, { !shown() }) { return true } }; return !shown() }
func run(_ path: String, _ a: [String]) { let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = a; p.standardOutput = FileHandle.nullDevice; try? p.run(); p.waitUntilExit() }

if ProcessInfo.processInfo.environment["EARLY"] != nil {
    // Perch has only just started: one press, and only once its main thread answers three times in a row. A press that waits in the queue would close the launcher later.
    let app = AXUIElementCreateApplication(perch); var quick = 0
    _ = until(20) { let t = now(); quick = attr(app, "AXRole") != nil && now() - t < 0.03 ? quick + 1 : 0; return quick >= 3 }
}
var samples = 0
let born = NSRunningApplication.runningApplications(withBundleIdentifier: "dev.perch.Perch").first?.launchDate?.timeIntervalSince1970
let words = """
textedit emoji safari calendar settings calculator volume wallpaper battery keyboard bluetooth displays clipboard terminal reminders messages preview photos podcasts weather
stocks finder shortcuts facetime contacts dictionary automator console stickies screenshot notes maps music books freeform passwords translate clock chess journal
elephant piano garden coffee mountain bicycle camera umbrella jacket guitar rocket candle sugar island parrot hammer basil dolphin kitchen winter
orange pencil window tiger helmet ticket blanket carpet engine basket button rabbit quarterly report invoice meeting budget contract holiday picture
lantern harbor velvet thunder saddle mirror compass feather cotton marble tunnel bridge canyon meadow glacier desert forest valley lagoon prairie
""".split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init)
guard args.first == "words", args.count > 7, let count = Int(args[5]), let offset = Int(args[6]) else { print("?"); exit(2) }
let place = args[1], hand = args[2], gap = (Double(args[3]) ?? 15) / 1000, later = args[4] == "later", out = args[7]
if !stages[0] || !stages[1] { print("the letters cannot be watched on their way: \(stages)") }
let me = Bundle.main.executableURL?.path ?? CommandLine.arguments[0]
let file = FileHandle(forWritingAtPath: out) ?? { FileManager.default.createFile(atPath: out, contents: nil); return FileHandle(forWritingAtPath: out)! }()
file.seekToEndOfFile()
var pictures = 0
for i in 0..<count {
    let word = words[(offset + i) % words.count]; var line: [String: Any] = ["where": place, "hand": hand, "gap": args[3], "when": args[4], "word": word, "stages": stages]
    func done() { if let d = try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys]) { file.write(d); file.write(Data("\n".utf8)) } }
    var box: AXUIElement?
    if place == "launcher" {
        guard closeIt() else { line["void"] = "it does not close"; done(); continue }
        nap(0.15); _ = watch.take(); let asked = now(); optionSpace()
        let there = until(2.5, shown)
        guard there else { line["void"] = "it does not open"; done(); continue }
        line["opened"] = Int((now() - asked) * 1000); if later { nap(1) }
    } else {
        guard let area = page() else { line["void"] = "no page"; done(); continue }
        box = area; AXUIElementSetAttributeValue(area, "AXValue" as CFString, "" as CFString); nap(0.15); _ = watch.take()
        guard value(box) == "" else { line["void"] = "the page is not empty"; done(); continue }
    }
    func read() -> String { place == "launcher" ? value(launcherField()) : value(box) }
    let mark = Int64(100_000 + i * 100), from = now()
    switch hand {
    case "gone": run(me, ["post", word, args[3], String(mark)])
    case "puppet": run(FileManager.default.currentDirectoryPath + "/bin/puppet", ["type", word])
    default: typeOut(word, gap, mark)
    }
    let end = now(); line["from"] = from; line["end"] = end; if let born { line["age"] = ((from - born) * 10).rounded() / 10 }
    _ = until(0.2) { now() - end >= 0.199 }
    var got = read(); line["at02"] = got; var whole: Double? = got == word ? now() - end : nil
    if whole != nil { nap(0.22); got = read(); if got != word { whole = nil; line["changed"] = got } }
    if whole == nil {
        var one: String?
        while now() - end < 5 { got = read(); if got == word { whole = now() - end; break }; if one == nil, now() - end >= 1 {
                one = got
                // What the main thread does while the word is still not there.
                if samples < 3 { samples += 1; let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/sample"); p.arguments = [String(perch), "1", "-mayDie", "-file", (ProcessInfo.processInfo.environment["OUT"] ?? "/tmp") + "/slow-\(word)-\(Int(now())).txt"]; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; try? p.run(); line["sampled"] = true }
            }; nap(0.03) }
        line["at1"] = one ?? got; line["at5"] = got
        if whole == nil, pictures < 4 { pictures += 1; run("/usr/sbin/screencapture", ["-x", (ProcessInfo.processInfo.environment["OUT"] ?? "/tmp") + "/lost-\(place)-\(hand)-\(word)-\(pictures).png"]) }
    }
    if let whole { line["whole"] = (whole * 1000).rounded() / 1000 }
    let seen = watch.take()
    for s in [1, 2] {
        let mine = seen.filter { $0.stage == s && $0.plain && !$0.text.isEmpty && $0.text != " " }
        line["s\(s)"] = mine.map(\.text).joined()
        if let last = mine.last { line["s\(s)last"] = Int((last.at - end) * 1000) }
        let names: [String] = Set(mine.map(\.pid)).map { (p: Int64) -> String in if p == Int64(perch) { return "Perch" }; return p == Int64(edit) ? "TextEdit" : String(p) }
        line["s\(s)pids"] = names.sorted()
    }
    line["off"] = seen.filter { $0.stage == 9 }.count
    if place == "launcher" { line["open"] = shown() }
    done()
}
if place == "launcher" { _ = closeIt() }
exit(0)
