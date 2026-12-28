import AppKit
import ApplicationServices

// Temporary: looks at Finder's windows from outside, beside Perch.
// eye watch: every notice Finder gives through Accessibility, with the time. eye list: its windows.
// eye spot PATH: disk and number of a folder. eye follow DISK NUMBER: where that folder is now.
setvbuf(stdout, nil, _IONBF, 0)
let args = Array(CommandLine.arguments.dropFirst())
let clock = DateFormatter(); clock.dateFormat = "HH:mm:ss.SSS"
func say(_ s: String) { print(clock.string(from: Date()) + " " + s) }
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func text(_ e: AXUIElement, _ n: String) -> String { attr(e, n) as? String ?? "" }
typealias Lookup = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
let lookup = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_AXUIElementGetWindow").map { unsafeBitCast($0, to: Lookup.self) }
func number(_ e: AXUIElement) -> UInt32 { var n = CGWindowID(0); return lookup?(e, &n) == .success ? n : 0 }
func about(_ e: AXUIElement) -> String { text(e, "AXRole") + "/" + text(e, "AXSubrole") + " \"" + text(e, "AXTitle") + "\" #" + String(number(e)) }
func finder() -> pid_t { NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.processIdentifier ?? 0 }
func windows(_ pid: pid_t) -> [AXUIElement] { attr(AXUIElementCreateApplication(pid), "AXWindows") as? [AXUIElement] ?? [] }

var watched: [(AXUIElement, UInt32)] = []
var eyeOn: AXObserver?
func follow(_ w: AXUIElement) {
    guard let eyeOn, !watched.contains(where: { CFEqual($0.0, w) }) else { return }
    let r = AXObserverAddNotification(eyeOn, w, "AXUIElementDestroyed" as CFString, nil)
    watched.append((w, number(w))); say("  watches the end of " + about(w) + " " + String(r.rawValue))
}
func note(_ o: AXObserver, _ e: AXUIElement, _ n: CFString, _ r: UnsafeMutableRawPointer?) {
    let was = watched.first(where: { CFEqual($0.0, e) })?.1
    say(n as String + " " + about(e) + (was.map { " was #" + String($0) } ?? ""))
    for w in windows(finder()) { follow(w) }
    if n as String == "AXWindowCreated" { follow(e) }
}
func attach() {
    let pid = finder(); guard pid != 0 else { say("no Finder"); return }
    var made: AXObserver?
    say("Finder \(pid), create \(AXObserverCreate(pid, note, &made).rawValue)")
    guard let made else { return }
    if let eyeOn { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(eyeOn), .defaultMode) }
    eyeOn = made; watched = []
    let app = AXUIElementCreateApplication(pid)
    for n in ["AXWindowCreated", "AXFocusedWindowChanged", "AXMainWindowChanged", "AXTitleChanged", "AXWindowMiniaturized", "AXWindowDeminiaturized", "AXUIElementDestroyed"] {
        say("  " + n + " " + String(AXObserverAddNotification(made, app, n as CFString, nil).rawValue))
    }
    CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(made), .defaultMode)
    for w in windows(pid) { follow(w) }
}
switch args.first ?? "" {
case "watch":
    var last = finder(); attach()
    Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in let now = finder(); if now != last, now != 0 { last = now; attach() } }
    RunLoop.main.run()
case "list":
    let pid = finder()
    for w in windows(pid) {
        var s = about(w) + " document \"" + text(w, "AXDocument") + "\""
        if let u = attr(w, "AXURL") { s += " url " + String(describing: u) }
        if attr(w, "AXMinimized") as? Bool == true { s += " in the Dock" }
        if let tabs = attr(w, "AXTabs") as? [AXUIElement] { s += " tabs \(tabs.count)" }
        for k in attr(w, "AXChildren") as? [AXUIElement] ?? [] where text(k, "AXRole") == "AXTabGroup" {
            let t = (attr(k, "AXTabs") as? [AXUIElement] ?? attr(k, "AXChildren") as? [AXUIElement] ?? [])
            s += " tab group: " + t.map { "\"" + text($0, "AXTitle") + "\"" + ((attr($0, "AXValue") as? Int) == 1 ? "*" : "") }.joined(separator: ", ")
        }
        print("  " + s)
    }
    if args.count > 1, let w = windows(pid).first { var a: CFArray?; AXUIElementCopyAttributeNames(w, &a); print("  attributes", a as? [String] ?? []) }
    let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
    for w in all where w["kCGWindowOwnerPID"] as? Int32 == pid && w["kCGWindowLayer"] as? Int == 0 {
        print("  window server #\(w["kCGWindowNumber"] ?? 0) \"\(w["kCGWindowName"] ?? "")\" on screen \(w["kCGWindowIsOnscreen"] ?? 0)")
    }
case "red":
    // The middle of the red button of the window whose top left corner is at X Y.
    func box(_ e: AXUIElement) -> CGRect {
        var p = CGPoint.zero, z = CGSize.zero
        if let v = attr(e, "AXPosition") { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
        if let v = attr(e, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &z) }
        return CGRect(origin: p, size: z)
    }
    for w in windows(finder()) where Int(box(w).minX) == Int(args[1]) && abs(Int(box(w).minY) - Int(args[2])!) < 3 {
        if let b = attr(w, "AXCloseButton") { let f = box(b as! AXUIElement); print(Int(f.midX), Int(f.midY)); exit(0) }
    }
    FileHandle.standardError.write(Data("no red button at \(args)\n".utf8)); exit(1)
case "spot":
    var i = stat(); guard stat(args[1], &i) == 0 else { print("gone"); exit(1) }
    print(i.st_dev, i.st_ino)
case "follow":
    let vol = "/.vol/" + args[1] + "/" + args[2]
    if let r = realpath(vol, nil) { print("  realpath", String(cString: r)); free(r) } else { print("  realpath fails", errno) }
    let fd = open(vol, O_EVTONLY)
    if fd >= 0 { var b = [CChar](repeating: 0, count: 4096); print("  F_GETPATH", fcntl(fd, F_GETPATH, &b), String(cString: b)); close(fd) } else { print("  open fails", errno) }
    print("  resolvingSymlinks", URL(fileURLWithPath: vol).resolvingSymlinksInPath().path)
    if let u = NSURL(string: "file:///.file/id=" + args[1] + "." + args[2] + "/") { print("  filePathURL", u.filePathURL?.path ?? "nil", "path", u.path ?? "nil") }
    let keys = try? URL(fileURLWithPath: vol).resourceValues(forKeys: [.canonicalPathKey, .pathKey]); print("  canonical", keys?.canonicalPath ?? "nil", "path", keys?.path ?? "nil")
case "mark":
    // A bookmark, and where it leads after a rename: mark PATH NEWPATH
    let old = URL(fileURLWithPath: args[1])
    guard let data = try? old.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) else { print("  no bookmark"); exit(1) }
    rename(args[1], args[2])
    var stale = false; let there = try? URL(resolvingBookmarkData: data, options: [.withoutUI, .withoutMounting], relativeTo: nil, bookmarkDataIsStale: &stale)
    print("  bookmark leads to", there?.path ?? "nowhere", "stale", stale); rename(args[2], args[1])
default: print("?")
}
