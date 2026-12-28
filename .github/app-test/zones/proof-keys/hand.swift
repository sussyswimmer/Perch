import AppKit
import ApplicationServices
import Vision
// Temporary: reads and answers the box of Swoop, opens a window at the last moment, says what lies at a point.
setvbuf(stdout, nil, _IOLBF, 0)
let a = Array(CommandLine.arguments.dropFirst())
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func text(_ e: AXUIElement, _ n: String) -> String { attr(e, n) as? String ?? "" }
func kids(_ e: AXUIElement) -> [AXUIElement] { attr(e, "AXChildren") as? [AXUIElement] ?? [] }
func perch() -> AXUIElement? {
    guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "dev.perch.Perch").first else { return nil }
    let e = AXUIElementCreateApplication(app.processIdentifier); AXUIElementSetMessagingTimeout(e, 1.5); return e
}
func list() -> [[String: Any]] { CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? [] }
func box(_ w: [String: Any]) -> CGRect { (w["kCGWindowBounds"] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0 as CFDictionary) } ?? .zero }
/// The parts of Swoop's box: its words, its buttons.
func swoop() -> (words: [String], buttons: [String: AXUIElement], field: Bool)? {
    guard let app = perch() else { return nil }
    var roots = attr(app, "AXWindows") as? [AXUIElement] ?? []
    for k in kids(app) where !roots.contains(where: { CFEqual($0, k) }) { roots.append(k) }
    for w in roots where text(w, "AXTitle") == "Swoop" || text(w, "AXDescription") == "Swoop" {
        var words: [String] = [], buttons: [String: AXUIElement] = [:], field = false, queue = [w], n = 0
        while !queue.isEmpty, n < 80 {
            let e = queue.removeFirst(); n += 1
            switch text(e, "AXRole") {
            case "AXStaticText": let s = text(e, "AXValue"); if !s.isEmpty { words.append(s) }
            case "AXButton": let s = text(e, "AXDescription").isEmpty ? text(e, "AXTitle") : text(e, "AXDescription"); buttons[s] = e
            case "AXTextField", "AXTextArea": field = true
            default: break
            }
            queue += kids(e)
        }
        if words.isEmpty, buttons.isEmpty, !field { continue }
        return (words, buttons, field)
    }
    return nil
}
func rect(_ e: AXUIElement) -> CGRect {
    var p = CGPoint.zero, s = CGSize.zero
    if let v = attr(e, "AXPosition") { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
    if let v = attr(e, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &s) }
    return CGRect(origin: p, size: s)
}
/// The launcher: the buttons and words of its bar from left to right, the field, and the words above.
func launcher() -> (bar: [String], name: [String], field: String, hint: String, words: [String])? {
    guard let app = perch() else { return nil }
    for w in attr(app, "AXWindows") as? [AXUIElement] ?? [] {
        let f = rect(w); guard Int(f.width) == 870, Int(f.height) == 610 else { continue }
        var bar: [(CGFloat, String)] = [], name: [String] = [], words: [String] = [], field = "", hint = "", got = false, queue = [w], n = 0
        while !queue.isEmpty, n < 700 {
            let e = queue.removeFirst(); n += 1
            let role = text(e, "AXRole"), at = rect(e)
            let label = [text(e, "AXTitle"), text(e, "AXDescription")].filter { !$0.isEmpty }.joined(separator: " ")
            if role == "AXTextField", !got { got = true; field = text(e, "AXValue"); hint = text(e, "AXPlaceholderValue") }
            if role == "AXButton" {
                let s = label.isEmpty ? kids(e).map { text($0, "AXValue") }.joined(separator: " ") : label
                if ["Stop", "Ask", "Paste Answer", "Copy", "Copied", "Continue in Chat", "In Chat"].contains(where: { s == $0 || s.hasPrefix($0 + ",") }) { bar.append((at.minX, s)) }
                continue
            }
            if role == "AXStaticText" { let s = text(e, "AXValue"); if !s.isEmpty { if s.contains(" · ") { name.append(s) } else { words.append(s) } } }
            queue += kids(e)
        }
        return (bar.sorted { $0.0 < $1.0 }.map { $0.1 }, name, field, hint, words)
    }
    return nil
}
func now() -> Double { (Date().timeIntervalSince1970 * 1000).rounded() / 1000 }
func out(_ d: [String: Any]) { if let j = try? JSONSerialization.data(withJSONObject: d, options: [.withoutEscapingSlashes]) { print(String(decoding: j, as: UTF8.self)) } }
switch a.first ?? "" {
case "box": // what the box says now
    guard let s = swoop() else { print("(no box)"); exit(1) }
    let words = s.words.joined(separator: " | "), names = s.buttons.keys.sorted().joined(separator: ", ")
    print("\(words) [\(names)]\(s.field ? " (a line to write in)" : "")")
case "press": // press NAME : a button of the box
    guard let b = swoop()?.buttons[a[1]] else { print("no button \(a[1])"); exit(1) }
    print("pressed \(a[1]):", AXUIElementPerformAction(b, "AXPress" as CFString).rawValue)
case "asker": // answers every question of the box, no unless the file /tmp/answer says yes, and writes all down
    var last = "", since = 0.0, asked = "", kinds: Set<String> = []
    while true {
        let s = swoop(), said = s?.words.joined(separator: " | ") ?? ""
        if said != last { last = said; since = now(); out(["t": now(), "kind": "box", "text": said]) }
        let mode = (try? String(contentsOfFile: "/tmp/answer", encoding: .utf8)) ?? ""
        if let s, let no = s.buttons["Don’t"], let yes = s.buttons["Allow"] {
            if asked != said + "\(since)" { asked = said + "\(since)"; out(["t": now(), "kind": "question", "text": said]) }
            // One picture of each kind of question, names and texts left out of what makes a kind.
            let first: String = said.replacingOccurrences(of: "“[^”]*”", with: "X", options: .regularExpression).components(separatedBy: "\n")[0]
            var kind = ""
            for c in first.prefix(70) { kind.append(c.isLetter || c.isNumber ? c : "-") }
            if a.count > 1, now() - since > 0.4, kinds.count < 24, kinds.insert(kind).inserted {
                let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", a[1] + String(format: "%02d-", kinds.count) + kind + ".png"]; try? p.run(); p.waitUntilExit()
            }
            // slow: Allow as well, after the time a person needs to read it.
            if mode != "wait", now() - since > (mode == "slow" ? 2.8 : 0.45) {
                let agrees = mode == "yes" || mode == "slow", rc = AXUIElementPerformAction(agrees ? yes : no, "AXPress" as CFString).rawValue
                out(["t": now(), "kind": "reply", "text": agrees ? "Allow" : "Don’t", "rc": Int(rc)])
                usleep(300_000)
            }
        }
        usleep(90_000)
    }
case "at": // at X Y : the windows that lie there, from the front
    let p = CGPoint(x: Double(a[1])!, y: Double(a[2])!)
    print(list().filter { box($0).contains(p) }.map { "\($0["kCGWindowOwnerName"] as? String ?? "?") “\($0["kCGWindowName"] as? String ?? "")” layer \($0["kCGWindowLayer"] as? Int ?? 0)" }.joined(separator: " > "))
case "looks": // looks MX MY X Y : what macOS says of a place at the first look and a moment later, after a look at the middle
    let n = a.dropFirst().compactMap { Float($0) }; guard n.count == 4 else { exit(2) }
    let all = AXUIElementCreateSystemWide()
    func look(_ x: Float, _ y: Float) -> String { var h: AXUIElement?; return AXUIElementCopyElementAtPosition(all, x, y, &h) == .success && h != nil ? "\(text(h!, "AXRole")) “\(text(h!, "AXTitle"))\(text(h!, "AXDescription"))”" : "nothing" }
    _ = look(n[0], n[1]); usleep(400_000); let middle = look(n[0], n[1]), one = look(n[2], n[3]); usleep(120_000)
    print("the middle is \(middle); the place is \(one) at the first look and \(look(n[2], n[3])) at the second")
case "late": // late X Y W H : a window of its own opens there as soon as the ring of Swoop shows
    let app = NSApplication.shared; app.setActivationPolicy(.accessory)
    let high = NSScreen.screens[0].frame.height, n = a.dropFirst().map { CGFloat(Double($0)!) }
    let w = NSWindow(contentRect: NSRect(x: n[0], y: high - n[1] - n[3], width: n[2], height: n[3]), styleMask: [.titled], backing: .buffered, defer: false)
    w.title = "Late"; w.level = .floating; w.backgroundColor = .systemRed
    app.finishLaunching(); out(["t": now(), "kind": "late waits"])
    var end = now() + 20, open = false
    while now() < end {
        if !open, list().contains(where: { box($0).width == 54 && box($0).height == 54 && $0["kCGWindowOwnerName"] as? String == "Perch" }) {
            w.orderFrontRegardless(); w.displayIfNeeded(); CATransaction.flush(); open = true; end = now() + 2.5; out(["t": now(), "kind": "late open"])
        }
        if let e = app.nextEvent(matching: .any, until: Date().addingTimeInterval(0.003), inMode: .default, dequeue: true) {
            if e.type == .leftMouseDown { out(["t": now(), "kind": "late clicked"]) }
            app.sendEvent(e)
        }
    }
    if !open { out(["t": now(), "kind": "late never"]) }
case "bar": // the launcher: its bar, its field, its words
    guard let l = launcher() else { print("(launcher is closed)"); exit(1) }
    let most = a.count > 1 ? Int(a[1]) ?? 160 : 160, bar = l.bar.joined(separator: ", "), name = l.name.joined(separator: " "), words = String(l.words.joined(separator: " / ").suffix(most))
    print("bar [\(bar)] name [\(name)] field “\(l.field)” hint “\(l.hint)” words: \(words)")
case "barwatch": // barwatch SECONDS : the bar each time it changes
    let end = now() + Double(a[1])!; var last = ""
    while now() < end {
        let l = launcher(), s = l.map { $0.bar.joined(separator: ", ") } ?? "closed"
        let key = s + (l?.name.joined(separator: " ") ?? "")
        if key != last { last = key; out(["t": now(), "kind": "bar", "text": s, "name": l?.name.joined(separator: " ") ?? "", "hint": l?.hint ?? ""]) }
        usleep(50_000)
    }
case "awake": // awake X Y SECONDS : what macOS says lies there, from the first question on
    let whole = AXUIElementCreateSystemWide(), begin = now(); AXUIElementSetMessagingTimeout(whole, 0.6); var before = ""
    while now() - begin < Double(a[3])! {
        var hit: AXUIElement?; let rc = AXUIElementCopyElementAtPosition(whole, Float(a[1])!, Float(a[2])!, &hit), took = now() - begin
        var s = "nothing (\(rc.rawValue))"
        if let hit { s = text(hit, "AXRole") + " “" + ([text(hit, "AXTitle"), text(hit, "AXDescription")] + kids(hit).prefix(2).map { text($0, "AXValue") }).filter { !$0.isEmpty }.joined(separator: " / ") + "”" }
        if s != before { before = s; print("  after \(Int(took * 1000)) ms: \(s)") }
        usleep(15_000)
    }
case "read": // read FILE [BOTTOM] : the words Vision finds in a picture, and where; with BOTTOM also those of the strips of 32, 60 and 100 lines above it
    guard let image = NSImage(contentsOfFile: a[1])?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print("no picture \(a[1])"); exit(1) }
    let ask = VNRecognizeTextRequest(); ask.recognitionLevel = .accurate; ask.usesLanguageCorrection = false; ask.recognitionLanguages = ["en-US"]
    if a.count > 2, let foot = Double(a[2]) {
        for tall in [32.0, 60, 100] {
            guard let strip = image.cropping(to: CGRect(x: 0, y: foot - tall, width: Double(image.width), height: tall)) else { continue }
            try? VNImageRequestHandler(cgImage: strip).perform([ask]); print("foot: " + (ask.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " / "))
        }
    }
    try? VNImageRequestHandler(cgImage: image).perform([ask])
    let found = (ask.results ?? []).compactMap { o -> String? in
        guard let t = o.topCandidates(1).first else { return nil }
        let b = o.boundingBox; return "“\(t.string)” at \(Int(b.minX * CGFloat(image.width))),\(Int((1 - b.maxY) * CGFloat(image.height))) \(Int(b.width * CGFloat(image.width)))x\(Int(b.height * CGFloat(image.height)))"
    }
    print("\(image.width)x\(image.height): " + (found.isEmpty ? "no words" : found.joined(separator: "; ")))
case "frame": // frame APP x y w h : its first ordinary window goes there
    guard let r = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == a[1] || $0.bundleIdentifier == a[1] }) else { print("no app \(a[1])"); exit(1) }
    let all = attr(AXUIElementCreateApplication(r.processIdentifier), "AXWindows") as? [AXUIElement] ?? []
    guard let w = all.first(where: { text($0, "AXSubrole") == "AXStandardWindow" }) ?? all.first else { print("no window of \(a[1])"); exit(1) }
    if a.count > 5 {
        var p = CGPoint(x: Double(a[2])!, y: Double(a[3])!), s = CGSize(width: Double(a[4])!, height: Double(a[5])!)
        for _ in 0..<2 { AXUIElementSetAttributeValue(w, "AXSize" as CFString, AXValueCreate(.cgSize, &s)!); AXUIElementSetAttributeValue(w, "AXPosition" as CFString, AXValueCreate(.cgPoint, &p)!) }
    }
    let f = rect(w); print("\(a[1]) “\(text(w, "AXTitle"))” \(Int(f.minX)) \(Int(f.minY)) \(Int(f.width)) \(Int(f.height))")
default: print("?"); exit(2)
}
