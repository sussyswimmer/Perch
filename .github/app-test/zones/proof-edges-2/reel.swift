import AppKit
import ScreenCaptureKit
import CoreMedia
// Temporary: presses a tile of the dock again and again and says when the open folder is on the display. The display itself is recorded, each
// frame with its time. A small light at the top left, which goes on and off by itself, shows that the display and the recording are alive.
//   reel ok                                 can this Mac record at all, and does the pointer go where it is sent
//   reel run DIR PID PLAN stream|still      PLAN: lines of  VARIANT light|dark LABEL X Y ROWS COLUMNS
// The variant goes to /tmp/edges/variant. What Perch says about each opening is in /tmp/edges/log, when it is the version made for this measurement.
setvbuf(stdout, nil, _IOLBF, 0)
let a = Array(CommandLine.arguments.dropFirst())
let W = 480, H = 270
func now() -> Double { CACurrentMediaTime() }
func nap(_ s: Double) { if s > 0 { usleep(useconds_t(s * 1_000_000)) } }
var base = mach_timebase_info_data_t(); mach_timebase_info(&base)
let perTick = Double(base.numer) / Double(base.denom) / 1e9
struct Frame { let at: Double; let px: [UInt8] }
/// The mean brightness of a part of the display, given in points.
func mean(_ f: Frame, _ r: CGRect) -> Double {
    let x0 = max(0, Int(r.minX / 4)), x1 = min(W, Int(r.maxX / 4)), y0 = max(0, Int(r.minY / 4)), y1 = min(H, Int(r.maxY / 4))
    guard x1 > x0, y1 > y0 else { return -1 }
    var sum = 0, n = 0
    for y in y0..<y1 { for x in x0..<x1 { let i = (y * W + x) * 4; sum += Int(f.px[i]) + Int(f.px[i + 1]) + Int(f.px[i + 2]); n += 3 } }
    return Double(sum) / Double(n)
}
/// How far two frames are apart, without the corner of the light.
func apart(_ f: Frame, _ g: Frame) -> Double {
    var sum = 0, n = 0
    for y in 0..<H { for x in stride(from: 0, to: W, by: 2) where !(x < 24 && y < 32) { let i = (y * W + x) * 4 + 1; sum += abs(Int(f.px[i]) - Int(g.px[i])); n += 1 } }
    return Double(sum) / Double(n)
}
final class Eye: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let lock = NSLock(), line = DispatchQueue(label: "frames", qos: .userInteractive)
    var frames: [Frame] = [], stream: SCStream?, said = ""
    func stream(_ s: SCStream, didStopWithError e: Error) { print("THE RECORDING STOPPED: \(e)") }
    func stream(_ s: SCStream, didOutputSampleBuffer b: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, b.isValid, let list = CMSampleBufferGetSampleAttachmentsArray(b, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]], let info = list.first,
              let raw = info[.status] as? Int, raw == SCFrameStatus.complete.rawValue, let image = CMSampleBufferGetImageBuffer(b) else { return }
        let ticks = (info[.displayTime] as? NSNumber)?.uint64Value ?? mach_absolute_time()
        CVPixelBufferLockBaseAddress(image, .readOnly); defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let from = CVPixelBufferGetBaseAddress(image) else { return }
        let row = CVPixelBufferGetBytesPerRow(image), w = min(W, CVPixelBufferGetWidth(image)), h = min(H, CVPixelBufferGetHeight(image))
        var px = [UInt8](repeating: 0, count: W * H * 4)
        px.withUnsafeMutableBytes { to in for y in 0..<h { memcpy(to.baseAddress! + y * W * 4, from + y * row, w * 4) } }
        lock.lock(); frames.append(Frame(at: Double(ticks) * perTick, px: px)); if frames.count > 400 { frames.removeFirst(100) }; lock.unlock()
    }
    func start() -> String {
        let done = DispatchSemaphore(value: 0); said = ""
        Task { [self] in
            do {
                let c = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
                guard let d = c.displays.first(where: { $0.displayID == CGMainDisplayID() }) ?? c.displays.first else { said = "no display"; done.signal(); return }
                let set = SCStreamConfiguration(); set.width = W; set.height = H; set.minimumFrameInterval = CMTime(value: 1, timescale: 60)
                set.queueDepth = 8; set.pixelFormat = kCVPixelFormatType_32BGRA; set.showsCursor = true
                let s = SCStream(filter: SCContentFilter(display: d, excludingWindows: []), configuration: set, delegate: self)
                try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: line)
                try await s.startCapture(); stream = s; said = "ok"
            } catch { said = "refused: \(error)" }
            done.signal()
        }
        if done.wait(timeout: .now() + 12) == .timedOut { return "no answer in 12 s" }
        return said
    }
    func all() -> [Frame] { lock.lock(); defer { lock.unlock() }; return frames }
    /// Forgets what was, but the last frame, which is what the display shows until the next one comes.
    func fresh() { lock.lock(); if let l = frames.last { frames = [l] }; lock.unlock() }
}
let eye = Eye()
// MARK: hands
let source = CGEventSource(stateID: .hidSystemState)
func mouse(_ t: CGEventType, _ p: CGPoint) { let e = CGEvent(mouseEventSource: source, mouseType: t, mouseCursorPosition: p, mouseButton: .left); e?.setIntegerValueField(.mouseEventClickState, value: 1); e?.post(tap: .cghidEventTap) }
func move(_ p: CGPoint, _ steps: Int = 8) { let f = CGEvent(source: nil)?.location ?? p; for i in 1...steps { let k = Double(i) / Double(steps); mouse(.mouseMoved, CGPoint(x: f.x + (p.x - f.x) * k, y: f.y + (p.y - f.y) * k)); nap(0.012) } }
func escape() { for down in [true, false] { let e = CGEvent(keyboardEventSource: source, virtualKey: 53, keyDown: down); e?.flags = []; e?.post(tap: .cghidEventTap); nap(0.02) } }
/// The open folder in the list of windows: below the dock, as large as the display.
func overlay(_ pid: Int) -> [String: Any]? {
    let l = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
    return l.first { ($0["kCGWindowOwnerPID"] as? Int) == pid && ($0["kCGWindowLayer"] as? Int) == 19 && (($0["kCGWindowBounds"] as? [String: Any])?["Width"] as? Double ?? 0) > 1800 }
}
func close(_ pid: Int) -> Bool {
    for k in 0..<3 {
        guard overlay(pid) != nil else { return true }
        if k < 2 { escape() } else { mouse(.leftMouseDown, CGPoint(x: 90, y: 560)); nap(0.03); mouse(.leftMouseUp, CGPoint(x: 90, y: 560)) }
        for _ in 0..<12 { nap(0.1); if overlay(pid) == nil { return true } }
    }
    return false
}
// MARK: the light
final class Light { var window: NSWindow?; var on = false; var state = false; var flips: [Double] = [] }
let light = Light()
func put(_ on: Bool) { DispatchQueue.main.sync { MainActor.assumeIsolated { light.on = on; if on { light.window?.orderFrontRegardless() } else { light.window?.orderOut(nil) } } } }
// MARK: pictures
func picture(_ frames: [(String, Frame)], _ file: String) {
    let across = 4, rows = (frames.count + across - 1) / across
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W * across, pixelsHigh: H * rows, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0), let c = NSGraphicsContext(bitmapImageRep: rep) else { return }
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = c
    for (i, (name, f)) in frames.enumerated() {
        let at = CGRect(x: (i % across) * W, y: (rows - 1 - i / across) * H, width: W, height: H)
        if let p = CGDataProvider(data: Data(f.px) as CFData), let im = CGImage(width: W, height: H, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), provider: p, decode: nil, shouldInterpolate: false, intent: .defaultIntent) { c.cgContext.draw(im, in: at) }
        (name as NSString).draw(at: NSPoint(x: at.minX + 70, y: at.maxY - 22), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 15), .foregroundColor: NSColor.red])
    }
    NSGraphicsContext.restoreGraphicsState()
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file))
}
func still(_ file: String) -> Frame? {
    guard let im = NSBitmapImageRep(data: (try? Data(contentsOf: URL(fileURLWithPath: file))) ?? Data())?.cgImage else { return nil }
    var px = [UInt8](repeating: 0, count: W * H * 4)
    let ok = px.withUnsafeMutableBytes { b -> Bool in
        guard let c = CGContext(data: b.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return false }
        c.draw(im, in: CGRect(x: 0, y: 0, width: W, height: H)); return true
    }
    return ok ? Frame(at: now(), px: px) : nil
}
func capture(_ file: String) { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-D" + (ProcessInfo.processInfo.environment["SHOWN"] ?? "1"), file]; try? p.run(); p.waitUntilExit() }
func opened() -> [String] { ((try? String(contentsOfFile: "/tmp/edges/log", encoding: .utf8)) ?? "").components(separatedBy: "\n").filter { $0.hasPrefix("OPEN ") } }
func sec(_ t: Double?) -> String { t.map { String(format: "%.3f", $0) } ?? "never" }
func ms(_ t: Double?) -> String { t.map { String(format: "%.0f", $0 * 1000) } ?? "NEVER" }
// Free white of the window behind, far from the pane, the light and the dock.
let clear = CGRect(x: 60, y: 200, width: 360, height: 300)

func run() {
    let dir = a[1], pid = Int(a[2])!, plan = ((try? String(contentsOfFile: a[3], encoding: .utf8)) ?? "").components(separatedBy: "\n").map { $0.split(separator: " ").map(String.init) }.filter { $0.count == 7 }
    let films = a[4] == "stream", until = a.count > 5 ? now() + Double(a[5])! : .infinity
    try? FileManager.default.createDirectory(atPath: "/tmp/edges", withIntermediateDirectories: true)
    if films { let r = eye.start(); print("the recording: \(r)"); guard r == "ok" else { exit(3) }; nap(1) }
    let file = dir + "/reel.txt"; if !FileManager.default.fileExists(atPath: file) { FileManager.default.createFile(atPath: file, contents: nil) }
    let out = FileHandle(forWritingAtPath: file); out?.seekToEndOfFile()
    var kept: [String: Int] = [:], number = opened().count
    for (n, s) in plan.enumerated() {
        if now() > until { print("NO TIME LEFT for \(plan.count - n) of \(plan.count) openings"); break }
        autoreleasepool {
            let v = s[0], lit = s[1] == "light", label = s[2], tile = CGPoint(x: Double(s[3])!, y: Double(s[4])!), rows = Double(s[5])!, columns = Double(s[6])!
            try? v.write(toFile: "/tmp/edges/variant", atomically: true, encoding: .utf8)
            put(lit && films); guard close(pid) else { print("VOID \(n) \(label): an open folder did not close"); return }
            move(CGPoint(x: tile.x + 20, y: 700)); nap(0.1); move(tile, 6); nap(0.45)
            var before: Frame?
            if films { eye.fresh(); before = eye.all().last } else { capture("/tmp/edges/a.png"); before = still("/tmp/edges/a.png") }
            let l0 = before.map { mean($0, clear) } ?? -1
            guard l0 > 150 else { print("VOID \(n) \(label): no white behind the folder before the press, \(Int(l0))"); return }
            mouse(.leftMouseDown, tile); nap(0.03); mouse(.leftMouseUp, tile); let up = now()
            var early: [String: Any]?, shot: Frame?
            if films { nap(up + 0.3 - now()); early = overlay(pid); nap(up + 2.1 - now()) }
            else { nap(up + 0.5 - now()); capture("/tmp/edges/b.png"); shot = still("/tmp/edges/b.png"); early = overlay(pid) }
            let after = overlay(pid), log = opened(), told = log.count > number ? log.last! : ""; number = log.count
            let mine = told.contains("variant \(v) "), app = told.components(separatedBy: " at ").last.flatMap { Double($0.split(separator: " ").first ?? "") }
            guard early != nil || after != nil else { print("VOID \(n) variant \(v) \(label): the press opened nothing"); return }
            if FileManager.default.fileExists(atPath: "/tmp/edges/log"), !mine { print("VOID \(n) variant \(v) \(label): Perch opened another way: \(told)"); return }
            // How far the veil has come: 0 is the white behind, 1 is what the open folder makes of it.
            let end = l0 * 0.15 + 0.11 * 255 * 0.85, veil = { (f: Frame) in (l0 - mean(f, clear)) / (l0 - end) }
            let high: Double = 74 + rows * 104, wide: Double = columns * 104 + 44
            let left: Double = Double(tile.x) - wide / 2 + 10, top: Double = Double(tile.y) - 8 - high
            let pane = CGRect(x: left, y: top, width: wide - 20, height: high - 60)
            let w = (after ?? early)!, info = "alpha \(w["kCGWindowAlpha"] ?? "?") layer \(w["kCGWindowLayer"] ?? "?") on screen \(w["kCGWindowIsOnscreen"] ?? "?"), at 0.3 s \(early == nil ? "not listed" : "listed")"
            var verdict = "", line = ""
            if films {
                let f = eye.all(), later = f.filter { $0.at > up }
                func first(_ p: Double) -> Double? { f.first { $0.at > up - 0.05 && veil($0) >= p }.map { $0.at - up } }
                func at(_ t: Double) -> Frame { f.last { $0.at <= up + t } ?? f[0] }
                let t5 = first(0.05), t50 = first(0.5), t95 = first(0.95), last = f.last!, there = veil(last) > 0.9
                var settled: Double?
                if there, let k = f.lastIndex(where: { apart($0, last) > 1.2 }), k + 1 < f.count { settled = f[k + 1].at - up }
                let corner = CGRect(x: 24, y: 44, width: 36, height: 36), marks = later.filter { $0.at < up + 1 }.map { mean($0, corner) > 128 }, flips = zip(marks, marks.dropFirst()).filter { $0 != $1 }.count
                verdict = t95 == nil ? "never" : t95! > 0.45 ? "late" : "ok"
                let v3 = Int(veil(at(0.3)) * 100), p3 = Int(mean(at(0.3), pane)), v9 = Int(veil(last) * 100), p9 = Int(mean(last, pane)), many = later.filter { $0.at < up + 1 }.count
                line = "veil 5% \(ms(t5)) 50% \(ms(t50)) 95% \(ms(t95)) settled \(ms(settled)) ms"
                line += " | at 0.3 s \(v3) % pane \(p3) | at the end \(v9) % pane \(p9) | frames \(many) light \(lit ? String(flips) : "-")"
                let soon = String(format: "%.2f", veil(at(0.3)))
                out?.write("\(v) \(label) \(s[1]) \(sec(t95)) \(sec(settled)) \(sec(t5)) \(soon) \(flips)\n".data(using: .utf8)!)
                let k = "\(v)-\(label)-\(verdict)"; kept[k, default: 0] += 1
                if kept[k]! <= (verdict == "ok" ? 1 : 2) { picture([0, 0.06, 0.12, 0.2, 0.3, 0.45, 0.9, 2.1].map { (String(format: "%.2f s", $0), at($0)) }, "\(dir)/film-\(k)-\(kept[k]!).png") }
            } else {
                let p = shot.map(veil) ?? -1; verdict = p > 0.95 ? "ok" : p < 0.05 ? "never" : "part"
                line = "the only picture, 0.5 s after the press: \(Int(p * 100)) % pane \(Int(shot.map { mean($0, pane) } ?? -1))"
                let soon = String(format: "%.2f", p), came = p > 0.95 ? "0.500" : "never"
                out?.write("\(v) \(label) single \(came) - - \(soon) -\n".data(using: .utf8)!)
                let k = "\(v)-\(label)-single-\(verdict)"; kept[k, default: 0] += 1
                if let shot, let before, kept[k]! <= 1 { picture([("before", before), ("0.5 s", shot)], "\(dir)/\(k).png") }
            }
            let told2 = app == nil ? "?" : ms(app! - up)
            print("\(verdict.uppercased()) \(n) variant \(v) \(label) \(s[1]) | Perch opened \(told2) ms after the press | \(line) | \(info)")
        }
    }
    _ = close(pid); move(CGPoint(x: 1500, y: 500)); exit(0)
}

func press(_ p: CGPoint) { mouse(.leftMouseDown, p); nap(0.02); mouse(.leftMouseUp, p) }
/// Opens the folder at a tile and waits until it is on the display. Gives the white there was before.
func ready(_ pid: Int, _ tile: CGPoint) -> Double? {
    guard close(pid) else { print("VOID an open folder did not close"); return nil }
    move(CGPoint(x: tile.x + 20, y: 700)); nap(0.1); move(tile, 6); nap(0.45); eye.fresh(); guard let l0 = eye.all().last.map({ mean($0, clear) }), l0 > 150 else { print("VOID no white behind"); return nil }
    press(tile); nap(2.1); let end = l0 * 0.15 + 0.11 * 255 * 0.85
    guard overlay(pid) != nil, let f = eye.all().last, (l0 - mean(f, clear)) / (l0 - end) > 0.9 else { print("VOID the folder is not on the display"); return nil }
    return l0
}
/// ends DIR PID X Y TIMES : films a folder while Escape closes it. How large is the last step before nothing of it is left, and how long did it stay before that?
func ends() {
    let pid = Int(a[2])!, tile = CGPoint(x: Double(a[3])!, y: Double(a[4])!); let r = eye.start(); print("the recording: \(r)"); guard r == "ok" else { exit(3) }; nap(1)
    for n in 0..<Int(a[5])! {
        guard let l0 = ready(pid, tile) else { continue }
        let end = l0 * 0.15 + 0.11 * 255 * 0.85; eye.fresh(); let at = now(); escape(); var gone: Double?
        while now() < at + 1.2 { if gone == nil, overlay(pid) == nil { gone = now() - at }; nap(0.005) }
        let v = eye.all().filter { $0.at > at }.map { (t: $0.at - at, k: (l0 - mean($0, clear)) / (l0 - end)) }; guard let last = v.last, let gone, last.k < 0.01, v.count > 5 else { print("VOID \(n) it did not close, \(v.count) frames"); continue }
        guard let k = v.lastIndex(where: { $0.k - last.k > 0.004 }), k + 1 < v.count else { print("VOID \(n) no closing seen"); continue }
        var j = k; while j > 0, abs(v[j - 1].k - v[k].k) < 0.004 { j -= 1 }
        print("CLOSED \(n) laststep \(String(format: "%.1f", (v[k].k - last.k) * 100)) stayed \(Int((v[k + 1].t - v[j].t) * 1000)) gone \(Int(gone * 1000)) | " + v.filter { $0.t > 0.12 }.map { String(format: "%.2f:%.1f", $0.t, $0.k * 100) }.joined(separator: " "))
    }
    exit(0)
}
/// clicks PID X Y T1,T2,… : opens the folder and clicks beside it at these times. When is its window gone?
func clicks() {
    let pid = Int(a[1])!, tile = CGPoint(x: Double(a[2])!, y: Double(a[3])!), times = a[4].split(separator: ",").map { Double($0)! }; let r = eye.start(); guard r == "ok" else { print("the recording: \(r)"); exit(3) }; nap(0.7)
    guard ready(pid, tile) != nil else { exit(1) }
    move(CGPoint(x: 90, y: 560), 6); nap(0.3); let at = now(), box = Light2()
    Thread.detachNewThread { while now() < at + 2.5 { if overlay(pid) == nil { box.gone = now() - at; return }; nap(0.004) } }
    for t in times { nap(at + t - now()); press(CGPoint(x: 90, y: 560)) }
    nap(at + 2.6 - now()); print("CLICKS \(times.count) gone \(box.gone.map { String(Int($0 * 1000)) } ?? "never")"); exit(0)
}
final class Light2: @unchecked Sendable { var gone: Double? }

let app = NSApplication.shared; app.setActivationPolicy(.accessory)
let worker = Thread {
    nap(0.5)
    switch a.first ?? "" {
    case "ok":
        print("allowed to record: \(CGPreflightScreenCaptureAccess()), trusted \(AXIsProcessTrusted())")
        let r = eye.start(); print("the recording: \(r)"); put(true); nap(1.5)
        let f = eye.all(), marks = f.map { mean($0, CGRect(x: 24, y: 44, width: 36, height: 36)) > 128 }, flips = zip(marks, marks.dropFirst()).filter { $0 != $1 }.count
        move(CGPoint(x: 611, y: 433), 3); nap(0.2); let p = CGEvent(source: nil)?.location ?? .zero
        print("\(f.count) frames, the light went on or off \(flips) times in them, the pointer went to \(Int(p.x)) \(Int(p.y))")
        if let l = f.last { picture([("ok", l)], (a.count > 1 ? a[1] : "/tmp") + "/reel-ok.png") }
        exit(r == "ok" && flips >= 5 && abs(p.x - 611) < 2 ? 0 : 3)
    case "run": run()
    case "ends": ends()
    case "clicks": clicks()
    default: print("?"); exit(2)
    }
}
DispatchQueue.main.async { MainActor.assumeIsolated {
    let high = NSScreen.screens[0].frame.height
    let w = NSWindow(contentRect: NSRect(x: 20, y: high - 40 - 44, width: 44, height: 44), styleMask: .borderless, backing: .buffered, defer: false)
    w.level = .screenSaver; w.ignoresMouseEvents = true; w.isReleasedWhenClosed = false; w.backgroundColor = .black; w.collectionBehavior = [.canJoinAllSpaces, .stationary]; light.window = w
    Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in MainActor.assumeIsolated { if light.on { light.state.toggle(); w.backgroundColor = light.state ? .white : .black } } }
    worker.stackSize = 8 << 20; worker.start()
} }
app.run()
