import AppKit
// Temporary: an app with windows of a given place and size, that writes down what it is given.
// Args: --log FILE [--slow SECONDS] [--list FOLDER] "Title:x,y,w,h[;min=WxH][;fixed]" ...
var specs: [String] = [], log = "/dev/null", slow = 0.0, look = ""
var i = 1; let a = CommandLine.arguments
while i < a.count { if a[i] == "--log" { log = a[i + 1]; i += 2 } else if a[i] == "--list" { look = a[i + 1]; i += 2 } else if a[i] == "--slow" { slow = Double(a[i + 1]) ?? 0; i += 2 } else { specs.append(a[i]); i += 1 } }
FileManager.default.createFile(atPath: log, contents: nil)
let out = FileHandle(forWritingAtPath: log)
let clock = DateFormatter(); clock.dateFormat = "HH:mm:ss.SSS"
func say(_ s: String) { out?.write((clock.string(from: Date()) + " " + s + "\n").data(using: .utf8)!) }
final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var windows: [NSWindow] = [], asking = Set<ObjectIdentifier>()
    func windowShouldClose(_ w: NSWindow) -> Bool {
        guard asking.contains(ObjectIdentifier(w)) else { return true }
        let a = NSAlert(); a.messageText = "Do you want to keep the changes?"; a.addButton(withTitle: "Keep"); a.addButton(withTitle: "Throw Away")
        say("ASKED \"\(w.title)\""); a.beginSheetModal(for: w) { if $0 == .alertSecondButtonReturn { w.close() } }; return false
    }
    func add(_ spec: String, later: Bool = false) {
            let high = NSScreen.screens[0].frame.height
            let parts = spec.components(separatedBy: ";"), head = parts[0].components(separatedBy: ":")
            let n = head[1].components(separatedBy: ",").map { CGFloat(Double($0)!) }
            var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable]
            if parts.contains("fixed") { style.remove(.resizable) }
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: n[2], height: n[3]), styleMask: style, backing: .buffered, defer: false)
            w.title = head[0]; w.isReleasedWhenClosed = false; w.collectionBehavior = [.fullScreenPrimary]
            let text = NSTextView(frame: w.contentView!.bounds); text.autoresizingMask = [.width, .height]; text.isAutomaticQuoteSubstitutionEnabled = false
            text.isAutomaticTextCompletionEnabled = false; text.isAutomaticSpellingCorrectionEnabled = false; text.font = .systemFont(ofSize: 24); text.isRichText = false
            w.contentView!.addSubview(text); w.initialFirstResponder = text
            // ;secret is a password field, ;asks a window that asks before it closes, as one with unsaved changes does
            if parts.contains("secret") { let f = NSSecureTextField(frame: NSRect(x: 40, y: 200, width: 400, height: 40)); f.font = .systemFont(ofSize: 24); text.removeFromSuperview(); w.contentView!.addSubview(f); w.initialFirstResponder = f }
            if parts.contains("asks") { w.delegate = self; asking.insert(ObjectIdentifier(w)) }
            if let m = parts.first(where: { $0.hasPrefix("min=") }) { let v = m.dropFirst(4).components(separatedBy: "x").map { CGFloat(Double($0)!) }; w.minSize = NSSize(width: v[0], height: v[1]) }
            w.setFrame(NSRect(x: n[0], y: high - n[1] - n[3], width: n[2], height: n[3]), display: true)
            if later { w.orderFrontRegardless() } else { w.makeKeyAndOrderFront(nil) }; windows.append(w)
    }
    func applicationDidFinishLaunching(_ n: Notification) {
        for spec in specs { add(spec) }
        if !look.isEmpty { say("LIST " + ((try? FileManager.default.contentsOfDirectory(atPath: look))?.joined(separator: ", ") ?? "not allowed")) }
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .leftMouseUp, .flagsChanged]) { e in
            switch e.type {
            case .keyDown: say("KEY \(e.keyCode) \"\(e.characters ?? "")\" flags \(String(e.modifierFlags.rawValue, radix: 16)) in \"\(e.window?.title ?? "")\"")
            case .leftMouseDown: say("DOWN in \"\(e.window?.title ?? "")\" flags \(String(e.modifierFlags.rawValue, radix: 16))")
            case .leftMouseUp: say("UP in \"\(e.window?.title ?? "")\"")
            default: say("FLAGS \(String(e.modifierFlags.rawValue, radix: 16))")
            }
            return e
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { say("FRONT \"\(($0.object as? NSWindow)?.title ?? "")\"") }
        NotificationCenter.default.addObserver(forName: NSText.didChangeNotification, object: nil, queue: .main) { say("TEXT " + (($0.object as? NSTextView)?.string.replacingOccurrences(of: "\n", with: " ").suffix(200).description ?? "")) }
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
edit.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"); edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"); edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"); second.submenu = edit; bar.addItem(second); let third = NSMenuItem(), list = NSMenu(title: "Window"); third.submenu = list; bar.addItem(third); app.mainMenu = bar; app.windowsMenu = list
let d = Delegate(); app.delegate = d
// one more window when asked with a signal, on the desktop in view
signal(SIGUSR1, SIG_IGN); let more = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main); more.setEventHandler { d.add("Coral:800,300,500,400", later: true) }; more.resume()
app.run()
