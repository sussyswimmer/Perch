import AppKit
import ApplicationServices
import Vision
// Temporary: reads the box of Swoop, reads a picture with the eyes of macOS, moves a window.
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
func now() -> Double { (Date().timeIntervalSince1970 * 1000).rounded() / 1000 }
func out(_ d: [String: Any]) { if let j = try? JSONSerialization.data(withJSONObject: d, options: [.withoutEscapingSlashes]) { print(String(decoding: j, as: UTF8.self)) } }
switch a.first ?? "" {
case "box": // what the box says now
    guard let s = swoop() else { print("(no box)"); exit(1) }
    let words = s.words.joined(separator: " | "), names = s.buttons.keys.sorted().joined(separator: ", ")
    print("\(words) [\(names)]\(s.field ? " (a line to write in)" : "")")
case "read": // read FILE : the words Vision finds in a picture, and where
    guard let image = NSImage(contentsOfFile: a[1])?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print("no picture \(a[1])"); exit(1) }
    let ask = VNRecognizeTextRequest(); ask.recognitionLevel = .accurate; ask.usesLanguageCorrection = false; ask.recognitionLanguages = ["en-US"]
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
