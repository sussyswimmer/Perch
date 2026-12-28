import AppKit
// Temporary: an app with windows of a given place and size, that writes down what it is given.
// Args: --log FILE [--slow SECONDS: busy again and again] [--late SECONDS: busy once for each drag, from its start] [--plain] [--more TITLE of the window a signal adds] "Title:x,y,w,h[;min=WxH][;fixed][;tab][;kept]" ...
var specs: [String] = [], log = "/dev/null", slow = 0.0, late = 0.0, plain = false, extra = "Coral"
var i = 1; let a = CommandLine.arguments
while i < a.count { if a[i] == "--log" { log = a[i + 1]; i += 2 } else if a[i] == "--slow" { slow = Double(a[i + 1]) ?? 0; i += 2 } else if a[i] == "--late" { late = Double(a[i + 1]) ?? 0; i += 2 } else if a[i] == "--more" { extra = a[i + 1]; i += 2 } else if a[i] == "--plain" { plain = true; i += 1 } else { specs.append(a[i]); i += 1 } }
FileManager.default.createFile(atPath: log, contents: nil)
let out = FileHandle(forWritingAtPath: log)
let clock = DateFormatter(); clock.dateFormat = "HH:mm:ss.SSS"
func say(_ s: String) { out?.write((clock.string(from: Date()) + " " + s + "\n").data(using: .utf8)!) }
/// --late: does not answer for that long, once for each drag.
var stalled = Date.distantPast
func stall() { guard late > 0, Date().timeIntervalSince(stalled) > 4 else { return }; say("busy"); usleep(useconds_t(late * 1_000_000)); stalled = Date(); say("awake again") }
/// A window that writes down what it is told to be.
final class Told: NSWindow {
    func words(_ r: NSRect) -> String { "\(Int(r.minX)) \(Int((NSScreen.screens.first?.frame.height ?? 0) - r.maxY)) \(Int(r.width)) \(Int(r.height))" }
    override func setFrame(_ r: NSRect, display d: Bool) { say("SET \(words(r)), was \(words(frame)), button \(NSEvent.pressedMouseButtons)"); super.setFrame(r, display: d); if frame != r { say("GOT \(words(frame))") } }
    override func setFrameOrigin(_ p: NSPoint) { say("ORIGIN \(Int(p.x)) \(Int(p.y)), was \(words(frame))"); super.setFrameOrigin(p) }
    override func setFrameTopLeftPoint(_ p: NSPoint) { say("TOPLEFT \(Int(p.x)) \(Int(p.y)), was \(words(frame))"); super.setFrameTopLeftPoint(p) }
}
final class Delegate: NSObject, NSApplicationDelegate {
    var windows: [NSWindow] = []
    func add(_ spec: String, later: Bool = false) {
            let high = NSScreen.screens[0].frame.height
            let parts = spec.components(separatedBy: ";"), head = parts[0].components(separatedBy: ":")
            let n = head[1].components(separatedBy: ",").map { CGFloat(Double($0)!) }
            var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable]
            if parts.contains("fixed") { style.remove(.resizable) }
            let w = Told(contentRect: NSRect(x: 0, y: 0, width: n[2], height: n[3]), styleMask: style, backing: .buffered, defer: false)
            w.title = head[0]; w.isReleasedWhenClosed = false; w.collectionBehavior = [.fullScreenPrimary]
            let text = NSTextView(frame: w.contentView!.bounds); text.autoresizingMask = [.width, .height]; text.isAutomaticQuoteSubstitutionEnabled = false
            text.isAutomaticTextCompletionEnabled = false; text.isAutomaticSpellingCorrectionEnabled = false; text.font = .systemFont(ofSize: 24); text.isRichText = false
            w.contentView!.addSubview(text); w.initialFirstResponder = text
            if let m = parts.first(where: { $0.hasPrefix("min=") }) { let v = m.dropFirst(4).components(separatedBy: "x").map { CGFloat(Double($0)!) }; w.minSize = NSSize(width: v[0], height: v[1]) }
            w.setFrame(NSRect(x: n[0], y: high - n[1] - n[3], width: n[2], height: n[3]), display: true)
            // tab: behind the first window as a tab. kept: closed at once, and the app keeps it.
            if parts.contains("tab"), let front = windows.first { front.addTabbedWindow(w, ordered: .above); front.makeKeyAndOrderFront(nil) }
            else if later { w.orderFrontRegardless() } else { w.makeKeyAndOrderFront(nil) }
            if parts.contains("kept") { w.close() }
            windows.append(w)
    }
    func applicationDidFinishLaunching(_ n: Notification) {
        for spec in specs { add(spec) }
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .leftMouseUp, .flagsChanged]) { e in
            switch e.type {
            case .keyDown: say("KEY \(e.keyCode) \"\(e.characters ?? "")\" flags \(String(e.modifierFlags.rawValue, radix: 16)) in \"\(e.window?.title ?? "")\"")
            case .leftMouseDown: if late > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { stall() } }; say("DOWN in \"\(e.window?.title ?? "")\" flags \(String(e.modifierFlags.rawValue, radix: 16))")
            case .leftMouseUp: say("UP in \"\(e.window?.title ?? "")\"")
            default: say("FLAGS \(String(e.modifierFlags.rawValue, radix: 16))")
            }
            return e
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { say("FRONT \"\(($0.object as? NSWindow)?.title ?? "")\"") }
        NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: nil, queue: nil) { say("SIZE \(($0.object as? NSWindow)?.frame.size ?? .zero)") }
        NotificationCenter.default.addObserver(forName: NSWindow.willMoveNotification, object: nil, queue: nil) { _ in say("WILL MOVE"); stall() }
        if slow > 0 { Timer.scheduledTimer(withTimeInterval: slow + 0.05, repeats: true) { _ in usleep(useconds_t(slow * 1_000_000)) } }
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows f: Bool) -> Bool {
        say("REOPEN visible \(f)"); return true
    }
}
let app = NSApplication.shared; app.setActivationPolicy(.regular)
let bar = NSMenu(), first = NSMenuItem(), menu = NSMenu(), second = NSMenuItem(), edit = NSMenu(title: "Edit")
menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"); first.submenu = menu; bar.addItem(first)
edit.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"); edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"); second.submenu = edit; bar.addItem(second); app.mainMenu = bar
if !plain { let third = NSMenuItem(), list = NSMenu(title: "Window"); third.submenu = list; bar.addItem(third); app.windowsMenu = list }  // --plain: an app without a Window menu
let d = Delegate(); app.delegate = d
// one more window when asked with a signal, on the desktop in view
signal(SIGUSR1, SIG_IGN); let more = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main); more.setEventHandler { d.add(extra + ":800,300,500,400", later: true) }; more.resume()
app.run()
