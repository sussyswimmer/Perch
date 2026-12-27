import AppKit
import Carbon

// Temporary. Runs the fixed functions of Perch on a throwaway Mac, one case a process, because on the
// old code some of them end the process. It is linked with Perch's sources instead of Perch's own main.
enum Sent { nonisolated(unsafe) static var list: [String] = [] }

@main
@MainActor
struct FixCheck {
    static var bad = 0
    static func ok(_ what: String, _ good: Bool, _ saw: @autoclosure () -> String = "") {
        if !good { bad += 1 }
        print((good ? "  ok    " : "  WRONG ") + what + (good ? "" : "  saw: " + saw()))
    }
    static func wait(_ seconds: Double, _ done: () -> Bool = { false }) async {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end, !done() { try? await Task.sleep(for: .milliseconds(100)) }
    }
    static func sh(_ line: String) { _ = runProcess("/bin/bash", ["-c", line]) }
    static let fm = FileManager.default
    static func there(_ path: String) -> Bool { fm.fileExists(atPath: path) }

    static func main() {
        setvbuf(stdout, nil, _IONBF, 0)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            if TallyCheck.run() || CleanupCheck.run() { return }
            let name = CommandLine.arguments.last ?? ""
            guard let test = cases[name] else { print("no case " + name); exit(2) }
            await test()
            exit(bad == 0 ? 0 : 1)
        }
        app.run()
    }

    static let cases: [String: @MainActor () async -> Void] = [
        "link": link, "asks": asks, "sites": sites, "held": held, "skip": skip, "copies": copies, "stuck": stuck,
        "uninstall": uninstall, "skipped": skipped, "gone": gone, "dataonly": dataonly, "quit": quit, "others": others, "clip": clip,
    ]

    static func link() async {
        let event = NSAppleEventDescriptor.appleEvent(withEventClass: AEEventClass(kInternetEventClass), eventID: AEEventID(kAEGetURL), targetDescriptor: nil, returnID: -1, transactionID: 0)
        event.setParam(NSAppleEventDescriptor(string: "perch://spotify?code=a&code=b&state=x&state=y"), forKeyword: AEKeyword(keyDirectObject))
        SpotifyQueue.shared.perform(Selector(("opened:reply:")), with: event, with: event)
        ok("a link that names a thing twice leaves Perch running", true)
    }

    static func asks() async {
        ok("the answers ask first as Perch comes", AIControl.asks)
        LauncherStore.shared.setOn(false, "ai.asks")
        ok("they stop asking when somebody says so", !AIControl.asks)
        LauncherStore.shared.setOn(true, "ai.asks")
        ok("and ask again after", AIControl.asks)
    }

    static func sites() async {
        #if !OLD
        for (site, page, want) in [
            ("x.com", "https://x.com/home", true), ("x.com", "https://mobile.x.com/", true), ("x.com", "https://www.netflix.com/browse", false), ("youtube", "https://www.youtube.com/", true),
            ("youtube", "https://youtube.co.uk", true), ("reddit.com", "https://old.reddit.com/r/all", true), ("t.co", "https://microsoft.com", false), ("", "https://a.com", false), (" X.com ", "https://x.com", true),
            ("https://www.youtube.com/", "https://www.youtube.com/watch?v=1", true), ("https://youtube.com", "https://m.youtube.com", true), ("www.reddit.com", "https://old.reddit.com", true),
            ("youtube.com/shorts", "https://www.youtube.com/shorts/1", true), ("youtube.com/shorts", "https://www.youtube.com/watch?v=1", false), ("youtube.com/s", "https://www.youtube.com/shorts/1", false),
            ("localhost:3000", "http://localhost:3000/a", true), ("*.x.com", "https://x.com", true), ("youtube.com/*", "https://www.youtube.com/watch?v=1", true), ("*://*.x.com/*", "https://x.com/home", true), ("youtube.com/shorts/*", "https://www.youtube.com/shorts/1", true),
            ("a.com/login?next=https://b.com", "https://b.com/", false), ("münchen.de", "https://xn--mnchen-3ya.de/", true), ("x.com", "https://a.com/?next=https://x.com", false), ("x.com", "https://x.com@evil.com/", false), ("x.com", "about:blank", false),
        ] { ok(site + " and " + page, FocusSession.blocks(site, page: page) == want) }
        #endif
    }

    static func held() async {
        @discardableResult func press(_ code: CGKeyCode, again: Bool = false) -> Bool {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)!
            event.flags = .maskCommand
            event.setIntegerValueField(.keyboardEventAutorepeat, value: again ? 1 : 0)
            return SwitcherTap.shared.handle(.keyDown, event)
        }
        press(48)
        press(12)
        for _ in 0..<6 { press(12, again: true) }
        press(13)
        for _ in 0..<6 { press(13, again: true) }
        for _ in 0..<3 { press(48, again: true) }
        ok("Q held quits one app", Sent.list.filter { $0 == "quitApp" }.count == 1, String(describing: Sent.list))
        ok("W held closes one window", Sent.list.filter { $0 == "closeWindow" }.count == 1)
        ok("Tab held still steps along", Sent.list.filter { $0.hasPrefix("step") }.count == 3)
        press(12)
        ok("a second press quits another", Sent.list.filter { $0 == "quitApp" }.count == 2)
        let kept = press(36), after = press(36, again: true)
        ok("Return held does not reach the next app", kept && after)
        let up = CGEvent(keyboardEventSource: nil, virtualKey: 36, keyDown: false)!
        _ = SwitcherTap.shared.handle(.keyUp, up)
        ok("the next Return does", !press(36) && !press(36, again: true))
    }

    static func skip() async {
        let home = NSHomeDirectory() + "/fix-check-home"
        sh("rm -rf '\(home)'; mkdir -p '\(home)/Library/Caches/com.t.A/Keep/deep' '\(home)/Library/Caches/com.t.A/Go' '\(home)/Library/Application Support/com.t.A/Mine'; cd '\(home)/Library'; head -c 3000000 /dev/zero > Caches/com.t.A/Go/a.bin; head -c 5000000 /dev/zero > Caches/com.t.A/Keep/deep/x.bin; echo 1 > 'Application Support/com.t.A/Mine/note'; echo 1 > 'Application Support/com.t.A/other'")
        var context = CleanupContext.fake(home: URL(fileURLWithPath: home))
        context.ignored = [home + "/Library/Caches/com.t.A/Keep/deep", home + "/Library/Application Support/com.t.A/Mine"]
        let cache = context.library("Caches/com.t.A")
        var row = CleanupItem(cache, title: "A", detail: "", bytes: DiskSize.of(cache), chosen: true, confidence: .certain, category: .appCaches)
        row.empties = true
        let data = context.library("Application Support/com.t.A")
        let whole = CleanupItem(data, title: "A", detail: "", bytes: DiskSize.of(data), chosen: true, confidence: .certain, category: .uninstall)
        print("  lines: " + CleanupConfirm.lines([row, whole], context: context).map(\.path).joined(separator: " | "))
        let result = CleanupTrash.move([row, whole], context: context)
        print("  " + result.summary)
        ok("the skipped folder stays", there(cache.path + "/Keep/deep/x.bin"))
        ok("the rest of the cache goes", !there(cache.path + "/Go"))
        ok("a folder with a skipped one in it stays whole", there(data.path + "/Mine/note") && there(data.path + "/other"))
        ok("what stayed is not counted as moved", result.bytes > 2_000_000 && result.bytes < 4_500_000, String(result.bytes))
        // Lines as people write them.
        sh("mkdir -p '\(home)/Real/Keep' '\(home)/Library/Caches/com.t.B/Keep'; ln -s '\(home)/Real' '\(home)/Library/Link'; echo 1 > '\(home)/Real/Keep/a'")
        #if !OLD
        for line in ["Library/Caches/com.t.B/Keep/", "library/caches/COM.T.B/keep", "Library/Logs/../Caches/com.t.B/Keep"] {
            context.ignored = [home + "/" + line]
            var row = CleanupItem(context.library("Caches/com.t.B/Keep"), title: "B", detail: "", bytes: 5_000_000, chosen: true, confidence: .certain, category: .appCaches)
            row.empties = true
            ok("the question does not count it", CleanupConfirm.title([row], context: context).contains(" 0 items"), CleanupConfirm.title([row], context: context))
            ok("keeps what " + line + " is in", context.keeps(context.library("Caches/com.t.B")) && context.skips(context.library("Caches/com.t.B/Keep/x")) && !context.keeps(context.library("Caches/com.t.C")))
        }
        context.ignored = [home + "/Real/Keep"]
        ok("keeps a place reached through a link", context.keeps(context.library("Link/Keep")) && context.keeps(context.library("Link")))
        #endif
        sh("rm -rf '\(home)'")
    }

    // MARK: The uninstaller, on the real home of the throwaway Mac

    static func bundle(_ path: String, _ id: String) -> String {
        "mkdir -p '\(path)/Contents/MacOS'; cp /tmp/probe '\(path)/Contents/MacOS/Probe'; printf '<?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>CFBundleIdentifier</key><string>\(id)</string><key>CFBundleExecutable</key><string>Probe</string><key>CFBundleName</key><string>Probe</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>' > '\(path)/Contents/Info.plist'; codesign --force -s - '\(path)'; "
    }
    static func open(_ path: String) async -> [CleanupItem] {
        guard let entry = AppInventory.entry(at: URL(fileURLWithPath: path), casks: [:]) else { ok("reads " + path, false); return [] }
        AppCenter.shared.choose(entry)
        await wait(240) { !AppCenter.shared.loadingParts }
        return AppCenter.shared.parts
    }
    static func press() async {
        AppCenter.shared.review(reset: false)
        guard let review = CleanupRouter.shared.review else { return ok("the question comes up", false) }
        review.perform?(review)
        await wait(60) { !AppCenter.shared.busy }
        print("  note: " + (AppCenter.shared.note ?? "none"))
    }

    static func stuck() async {
        let app = "/Applications/FixStuck.app", data = NSHomeDirectory() + "/Library/Application Support/com.fix.stuck"
        sh(bundle(app, "com.fix.stuck") + "mkdir -p '\(data)' '\(NSHomeDirectory())/Library/Caches/com.fix.stuck'; echo 1 > '\(data)/a'; chflags uchg '\(app)'")
        let parts = await open(app)
        ok("its data is ticked", parts.contains { $0.url.path == data && $0.chosen })
        if let cache = parts.first(where: { $0.url.path.hasSuffix("Caches/com.fix.stuck") }) { AppCenter.shared.setPart(cache.id, chosen: false) }
        await press()
        ok("the app could not go", there(app))
        ok("so its data stays", there(data + "/a"))
        ok("what was not ticked is still not ticked", AppCenter.shared.parts.contains { $0.url.path.hasSuffix("Caches/com.fix.stuck") && !$0.chosen })
        sh("chflags nouchg '\(app)'; rm -rf '\(app)'")
        await press()
        ok("once Finder has taken the app, Uninstall takes the data", !there(data))
        ok("and nothing is said to have failed", !(AppCenter.shared.note ?? "").contains("could not"), AppCenter.shared.note ?? "")
        sh("rm -rf '\(data)' '\(NSHomeDirectory())/Library/Caches/com.fix.stuck'")
    }

    /// Finder took the app, and nothing but the app was ticked.
    static func gone() async {
        let app = "/Applications/FixAway.app"
        sh(bundle(app, "com.fix.away"))
        _ = await open(app)
        sh("rm -rf '\(app)'")
        CleanupRouter.shared.review = nil
        AppCenter.shared.review(reset: false)
        ok("nothing is asked about an app that is gone", CleanupRouter.shared.review == nil)
        ok("its page closes and says why", AppCenter.shared.selected == nil && (AppCenter.shared.note ?? "").contains("already gone"), AppCenter.shared.note ?? "")
    }

    static func skipped() async {
        let app = "/Applications/FixSkipped.app", data = NSHomeDirectory() + "/Library/Application Support/com.fix.skipped"
        sh(bundle(app, "com.fix.skipped") + "mkdir -p '\(data)'; echo 1 > '\(data)/a'")
        Prefs.shared.cleanupIgnore = app
        _ = await open(app)
        AppCenter.shared.review(reset: false)
        if let review = CleanupRouter.shared.review { review.perform?(review) }
        await wait(60) { !AppCenter.shared.busy }
        print("  note: " + (AppCenter.shared.note ?? "none"))
        ok("an app on the skip list stays, with its data", there(app) && there(data + "/a"))
        Prefs.shared.cleanupIgnore = ""
        sh("rm -rf '\(app)' '\(data)'")
    }

    static func uninstall() async {
        let app = "/Applications/FixGone.app", data = NSHomeDirectory() + "/Library/Application Support/com.fix.gone"
        sh(bundle(app, "com.fix.gone") + "mkdir -p '\(data)'; echo 1 > '\(data)/a'")
        _ = await open(app)
        await press()
        ok("the app and its data are gone", !there(app) && !there(data))
        ok("and nothing is chosen any more", AppCenter.shared.selected == nil)
    }

    static func dataonly() async {
        let app = "/Applications/FixData.app", data = NSHomeDirectory() + "/Library/Application Support/com.fix.data"
        sh(bundle(app, "com.fix.data") + "mkdir -p '\(data)'; echo 1 > '\(data)/a'")
        for part in await open(app) where part.url.path == app { AppCenter.shared.setPart(part.id, chosen: false) }
        await press()
        ok("with the app not ticked only its data goes", there(app) && !there(data))
        ok("and the words say so", !(AppCenter.shared.note ?? "").contains("could not"), AppCenter.shared.note ?? "")
        sh("rm -rf '\(app)'")
    }

    static func copies() async {
        let app = "/Applications/FixTwin.app", data = NSHomeDirectory() + "/Library/Application Support/com.fix.twin", second = NSHomeDirectory() + "/Desktop/FixTwin old.app"
        sh(bundle(app, "com.fix.twin") + bundle(second, "com.fix.twin") + "mkdir -p '\(data)'; echo 1 > '\(data)/a'; /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f '\(second)'")
        await wait(2)
        let parts = await open(app)
        ok("only the app itself starts ticked", parts.filter(\.chosen).map(\.url.path) == [app], parts.filter(\.chosen).map(\.url.path).joined(separator: ", "))
        print("  reason: " + (parts.first { $0.url.path == data }?.reason ?? "none"))
        sh("rm -rf '\(second)'")
        let after = await open(app)
        ok("with the second copy gone its data is ticked", after.contains { $0.url.path == data && $0.chosen })
        sh("rm -rf '\(app)' '\(data)'")
    }

    // MARK: Quitting

    static func start(_ id: String, stay: Bool = false) async -> NSRunningApplication? {
        let path = "/tmp/apps/" + id + ".app"
        sh("rm -rf '\(path)' /tmp/asked-\(id); mkdir -p /tmp/apps; " + bundle(path, id) + (stay ? "/usr/libexec/PlistBuddy -c 'Add :PERCHSTAY bool true' '\(path)/Contents/Info.plist'; codesign --force -s - '\(path)'; " : "") + "open -n '\(path)'")
        await wait(20) { NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.isFinishedLaunching == true }
        await wait(1.5)
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).first
    }

    static func quit() async {
        guard let app = await start("com.fix.unsaved", stay: true) else { return ok("the app starts", false) }
        ProcessTools.shared.quit(RunningProcess(id: app.processIdentifier, parent: 1, name: "Unsaved", path: "", user: NSUserName(), cpu: 0, memory: 0))
        await wait(3)
        print("  note: " + (ProcessTools.shared.note ?? "none"))
        ok("the app was asked and could say no", there("/tmp/asked-com.fix.unsaved") && kill(app.processIdentifier, 0) == 0)
        app.forceTerminate()
        let sleeper = Process()
        sleeper.executableURL = URL(fileURLWithPath: "/bin/sleep")
        sleeper.arguments = ["60"]
        try? sleeper.run()
        ProcessTools.shared.quit(RunningProcess(id: sleeper.processIdentifier, parent: 1, name: "sleep", path: "", user: NSUserName(), cpu: 0, memory: 0))
        await wait(3) { !sleeper.isRunning }
        ok("what is no app still ends", !sleeper.isRunning)
        // A helper as browsers have them: a bundle of its own, started by another app, with no Quit.
        sh(bundle("/tmp/apps/helper.app", "com.fix.helper") + "/usr/libexec/PlistBuddy -c 'Add :LSUIElement bool true' -c 'Add :PERCHSTAY bool true' /tmp/apps/helper.app/Contents/Info.plist; codesign --force -s - /tmp/apps/helper.app")
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/tmp/apps/helper.app/Contents/MacOS/Probe")
        try? helper.run()
        await wait(3)
        ProcessTools.shared.quit(RunningProcess(id: helper.processIdentifier, parent: ProcessInfo.processInfo.processIdentifier, name: "Helper", path: "", user: NSUserName(), cpu: 0, memory: 0))
        await wait(3) { !helper.isRunning }
        ok("a helper of an app ends", !helper.isRunning)
        if helper.isRunning { helper.terminate() }
        // Finder has no Quit, and macOS opens it again only after a signal.
        func finder() -> pid_t? { NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first { !$0.isTerminated }?.processIdentifier }
        guard let old = finder() else { return print("  no Finder here") }
        ProcessTools.shared.quit(RunningProcess(id: old, parent: 1, name: "Finder", path: "", user: NSUserName(), cpu: 0, memory: 0))
        await wait(30) { finder().map { $0 != old } ?? false }
        ok("Finder comes back", finder().map { $0 != old } ?? false)
    }

    static func others() async {
        guard let one = await start("com.fix.behind"), let two = await start("com.fix.front") else { return ok("the apps start", false) }
        two.activate()
        await wait(1.5)
        print("  in front: " + (NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none"))
        Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { _ in }
        let timer = Timer(timeInterval: 1.5, repeats: false) { _ in MainActor.assumeIsolated { NSApp.stopModal(withCode: .alertFirstButtonReturn) } }
        RunLoop.main.add(timer, forMode: .common)
        ok("the command runs after its question", QuickCommands.run("quitothers"))
        await wait(4) { one.isTerminated }
        ok("the app behind quits", one.isTerminated)
        ok("the app in front stays", !two.isTerminated)
        two.forceTerminate()
    }

    // MARK: The clipboard

    static func clip() async {
        let service = ClipboardService.shared, folder = ClipboardService.directory
        try? fm.removeItem(at: folder)
        func files() -> [String] { ((try? fm.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix(".txt") } }
        func copyOut(_ text: String) async {
            try? text.write(toFile: "/tmp/clip.txt", atomically: true, encoding: .utf8)
            sh("LC_ALL=en_US.UTF-8 pbcopy < /tmp/clip.txt")
            await wait(2.5)
        }
        func onBoard() -> String { NSPasteboard.general.string(forType: .string) ?? "" }
        NotchPrefs.shared.clipsEnabled = true
        service.apply()
        let long = (1...6_000).map { "Dòng \($0) of a long note" }.joined(separator: "\n") + "\nTHE END"
        await copyOut(long)
        guard let clip = service.clips.first else { return ok("a long text is kept", false) }
        ok("the card has only its beginning", clip.text?.count == 20_000)
        await copyOut("something short")
        service.copy(clip)
        ok("copying it back gives all of it", onBoard() == long, String(onBoard().count) + " of " + String(long.count) + " characters")
        #if !OLD
        ok("its file is for this user only", ((try? fm.attributesOfItem(atPath: folder.path + "/" + (clip.full ?? "")))?[.posixPermissions] as? Int) == 0o600)
        await copyOut("in between")
        let name = clip.full
        await copyOut(long)
        ok("a row that was open before still finds its text", service.clips.first?.full == name && service.copy(clip) && onBoard() == long)
        ok("the same text again is one clip and one file", service.clips.filter { $0.full != nil }.count == 1 && files().count == 1, String(files().count))
        await copyOut(long + " but not quite")
        ok("one that ends another way is a second", service.clips.filter { $0.full != nil }.count == 2 && files().count == 2, String(files().count))
        if let first = service.clips.first { service.delete(first) }
        ok("deleting it takes its file", files().count == 1, String(files().count))
        await copyOut("still here")
        if let left = service.clips.first(where: { $0.full != nil }) {
            try? fm.removeItem(at: folder.appendingPathComponent(left.full ?? ""))
            ok("with the file gone nothing is copied", !service.copy(left) && onBoard() == "still here", onBoard())
        }
        let count = service.clips.count
        await copyOut(String(repeating: "word and word ", count: 1_000_000))
        ok("a text of 14 MB is not kept", service.clips.count == count)
        service.saveNow(wait: true)
        let old = #"{"clips":[{"id":"A","kind":"text","text":"from before","date":0,"pinned":false}],"folders":[]}"#
        struct Index: Codable { var clips: [Clip]; var folders: [String] }
        ok("a history from before still reads", (try? JSONDecoder().decode(Index.self, from: Data(old.utf8)))?.clips.first?.text == "from before")
        #endif
        service.clear()
        ok("Clear all leaves no text behind", files().isEmpty)
    }
}
