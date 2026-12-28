import AppKit

/// Tucks the system Dock away and puts the original settings back.
///
/// Hiding uses the Dock's own auto-hide with a delay so long that resting the pointer at the
/// screen edge never brings it up. macOS can still show a hidden Dock in other ways (a drag to
/// its edge, the pointer sitting on its edge while it restarts), and a Dock shown at the bottom
/// stays up for as long as the pointer is on it, which is exactly where Perch is. So the Dock is
/// also moved to the right edge: if it ever does come up, it is not behind Perch.
@MainActor
enum NativeDock {
    private static let defaultsTool = "/usr/bin/defaults"
    private static let domain = "com.apple.dock"
    private static let store = UserDefaults.standard
    /// Seconds the Dock waits before it slides in. Long enough that it never does.
    nonisolated private static let hiddenDelay = 1000.0
    /// The screen edge the Dock is parked on while hidden.
    nonisolated private static let parkedEdge = "right"
    private static var lastApplied = Date.distantPast
    /// Writes in a row that did not leave the Dock hidden (for example on a managed Mac).
    private static var failures = 0
    private static var showingChecks = 0
    /// True while the kept values are the ones from before this run of Perch hid the Dock. Until
    /// then they come from an earlier run, and the person may have changed the Dock since.
    private static var holding = false

    private struct State: Equatable {
        var autohide: Bool?
        var delay: Double?
        var orientation: String?

        /// The delay no person sets: Perch's, or that of another dock replacement.
        var longDelay: Bool { (delay ?? 0) >= NativeDock.hiddenDelay }
        /// Auto-hide with the long delay, whoever set it.
        var delayed: Bool { autohide == true && longDelay }
        /// Everything Perch sets.
        var hidden: Bool { delayed && orientation == NativeDock.parkedEdge }
    }

    private static func current() -> State {
        CFPreferencesAppSynchronize(domain as CFString)
        func value(_ key: String) -> Any? { CFPreferencesCopyAppValue(key as CFString, domain as CFString) }
        return State(
            autohide: (value("autohide") as? NSNumber)?.boolValue,
            delay: (value("autohide-delay") as? NSNumber)?.doubleValue,
            orientation: value("orientation") as? String
        )
    }

    /// Runs a tool and waits for it with the main run loop at rest. runProcess turns the loop while
    /// it waits, and then the check for a Dock that came back, or a second quit, would run in the
    /// middle of putting the Dock back and take its half-changed values for the person's own.
    nonisolated private static func run(_ path: String, _ arguments: [String]) {
        let done = DispatchSemaphore(value: 0)
        let thread = Thread {
            runProcess(path, arguments)
            done.signal()
        }
        thread.qualityOfService = .userInitiated
        thread.start()
        done.wait()
    }

    /// Writes one setting of the Dock, or takes it away when there is no value.
    private static func write(_ key: String, _ value: [String]?) {
        run(defaultsTool, value.map { ["write", domain, key] + $0 } ?? ["delete", domain, key])
    }

    /// True while the Dock carries every setting Perch uses to hide it.
    static var isHidden: Bool { current().hidden }

    /// True for the first seconds after Perch has put the Dock away. macOS still counts its room then,
    /// until it has started anew, and a window placed meanwhile would come out too small.
    static var leaving: Bool {
        holding && failures == 0 && Date().timeIntervalSince(lastApplied) < 20 && isHidden
    }

    // MARK: The values from before

    /// Keeps the values the Dock had before Perch touched them. The long delay is never kept as an
    /// original value: it only ever comes from a dock replacement.
    private static func keep(_ state: State, foreign: Bool) {
        let autohide = foreign ? "" : state.autohide.map { $0 ? "1" : "0" } ?? ""
        let delay = foreign || state.longDelay ? "" : state.delay.map { String($0) } ?? ""
        store.set(foreign, forKey: "nativeDock.foreign")
        store.set(autohide, forKey: "nativeDock.autohide")
        store.set(delay, forKey: "nativeDock.delay")
        store.set(state.orientation ?? "", forKey: "nativeDock.orientation")
        store.set(true, forKey: "nativeDock.saved")
    }

    /// What the Dock holds once Perch's part is taken out of it: a setting that still has Perch's
    /// value gets the kept one, and anything changed by hand in the meantime stands. Nil when
    /// nothing is kept. Auto-hide that another app had set stays, unless it is to be shown anyway.
    private static func cleared(_ state: State, showing: Bool = false) -> State? {
        guard store.bool(forKey: "nativeDock.saved") else { return nil }
        let foreign = store.bool(forKey: "nativeDock.foreign")
        // The long delay is the first thing Perch sets and the last it takes back. A Dock without
        // it was put back after an earlier run, so all it holds is the person's, the right edge too.
        guard holding || foreign || state.longDelay else { return state }
        func kept(_ key: String) -> String? {
            store.string(forKey: "nativeDock." + key).flatMap { $0.isEmpty ? nil : $0 }
        }
        var cleared = state
        if state.orientation == parkedEdge { cleared.orientation = kept("orientation") }
        if state.longDelay, showing || !foreign {
            cleared.delay = kept("delay").flatMap { Double($0) }
            // If the user switched auto-hide off since (the Dock's shortcut), that choice stands.
            if state.autohide == true { cleared.autohide = kept("autohide").map { $0 == "1" } }
        }
        return cleared
    }

    // MARK: Hiding and putting back

    /// What the Dock holds as a run of Perch first looks at it. After a crash the helper of the copy
    /// before can still be at work, and halfway the Dock is neither hidden nor the person's: the one
    /// of 0.19 and before takes auto-hide back last. So the values count once they stay the same for
    /// half a second. A Dock put back by a normal quit has no kept values and is not waited for.
    private static func settled() -> State {
        var state = current()
        while !holding, store.bool(forKey: "nativeDock.saved"), !state.hidden {
            Thread.sleep(forTimeInterval: 0.5)
            let now = current()
            if now == state { break }
            state = now
        }
        return state
    }

    static func hide() {
        let state = settled()
        if let own = cleared(state) {
            let foreign = store.bool(forKey: "nativeDock.foreign")
            // Values kept by an earlier run are brought up to date: after a crash the helper put the
            // Dock back, and it was the person's until now. The same goes for a Dock the other app
            // has put back. Otherwise the kept values stand: the Dock was shown again after Perch hid
            // it (the Dock's shortcut), and its values now are partly Perch's own.
            if !holding || (foreign && !state.delayed) { keep(own, foreign: foreign && state.delayed) }
        } else {
            // A Dock that already has the long delay was hidden by another dock app, so its
            // auto-hide values say nothing about what the user had before.
            keep(state, foreign: state.delayed)
        }
        holding = true

        armWatchdog()
        lastApplied = Date()
        guard !state.hidden else {
            failures = 0
            return
        }
        // The delay goes first: beside it, and only there, the other two can be Perch's.
        write("autohide-delay", ["-float", String(hiddenDelay)])
        write("autohide", ["-bool", "true"])
        write("orientation", ["-string", parkedEdge])
        run("/usr/bin/killall", ["Dock"])
        failures = isHidden ? 0 : failures + 1
    }

    /// Hides the Dock again if something turned it back on (the Dock's own shortcut, another app).
    /// Stops trying after three writes that did not stick, so the Dock is not restarted forever.
    static func enforce() {
        guard failures < 3, Date().timeIntervalSince(lastApplied) > 20, !isHidden else { return }
        hide()
    }

    /// Puts the kept Dock settings back. On quit, auto-hide that another app had set is left as
    /// found; when the user turns the option off, the Dock is shown again either way.
    static func restore(userInitiated: Bool = false) {
        dropFile()
        // Another copy of Perch has hidden the Dock since. It is that copy's to put back, unless the
        // person asks for the Dock here: the switch is the same for both.
        guard userInitiated || !holding || store.string(forKey: "nativeDock.owner") == String(getpid()) else { return }
        let state = current()
        guard let own = cleared(state, showing: userInitiated) else { return }
        failures = 0
        // The delay goes last, so a Dock left halfway still shows what is Perch's in it.
        if own.orientation != state.orientation { write("orientation", own.orientation.map { ["-string", $0] }) }
        if own.autohide != state.autohide { write("autohide", own.autohide.map { ["-bool", $0 ? "true" : "false"] }) }
        if own.delay != state.delay { write("autohide-delay", own.delay.map { ["-float", String($0)] }) }
        if own != state { run("/usr/bin/killall", ["Dock"]) }

        // The kept values go only once the Dock has them. Until then the helper, or the next start,
        // can still finish the work.
        let after = current()
        guard cleared(after, showing: userInitiated) == after else { return }
        for key in ["saved", "foreign", "autohide", "delay", "orientation", "owner", "restarting"] {
            store.removeObject(forKey: "nativeDock." + key)
        }
        store.synchronize()
        holding = false
    }

    // MARK: Watchdog

    private static var watchdogRunning = false

    /// If Perch dies without quitting (a crash, a force quit), a small helper process puts the Dock
    /// back the same way restore() does, from the values kept in Perch's settings. After a normal
    /// quit there are none, and the helper then does nothing. The settings also say which copy of
    /// Perch the Dock belongs to: after an update or a restart that is the new copy, and the helper
    /// of the copy it replaced leaves the Dock alone. While a restart is under way it gives the new
    /// copy 20 seconds, and puts the Dock back if none has come by then.
    nonisolated static let watchdogScript = """
    pid="$1"
    perch="$2"
    kept() { defaults read "$perch" "nativeDock.$1" 2>/dev/null; }
    dock() { defaults read com.apple.dock "$1" 2>/dev/null; }
    mine() { [ "$(kept saved)" = "1" ] && [ "$(kept owner)" = "$pid" ]; }
    while kill -0 "$pid" 2>/dev/null; do sleep 2; done
    left=20
    while [ "$left" -gt 0 ] && mine && [ "$(kept restarting)" = "1" ]; do
      sleep 1
      left=$((left - 1))
    done
    orientation=$(kept orientation)
    autohide=$(kept autohide)
    delay=$(kept delay)
    foreign=$(kept foreign)
    # Asked after the values were read: a new copy can take them away in between.
    mine || exit 0
    changed=0
    if [ "$(dock orientation)" = "right" ] && [ "$orientation" != "right" ]; then
      if [ -z "$orientation" ]; then
        defaults delete com.apple.dock orientation
      else
        defaults write com.apple.dock orientation -string "$orientation"
      fi
      changed=1
    fi
    now=$(dock autohide-delay)
    if [ "$foreign" != "1" ] && [ "${now%%.*}" -ge 1000 ] 2>/dev/null; then
      if [ "$(dock autohide)" = "1" ]; then
        if [ -z "$autohide" ]; then
          defaults delete com.apple.dock autohide
        elif [ "$autohide" = "1" ]; then
          defaults write com.apple.dock autohide -bool true
        else
          defaults write com.apple.dock autohide -bool false
        fi
      fi
      if [ -z "$delay" ]; then
        defaults delete com.apple.dock autohide-delay
      else
        defaults write com.apple.dock autohide-delay -float "$delay"
      fi
      changed=1
    fi
    if [ "$changed" = "1" ]; then killall Dock; fi
    exit 0
    """

    private static func armWatchdog() {
        store.set(String(getpid()), forKey: "nativeDock.owner")
        store.removeObject(forKey: "nativeDock.restarting")
        // On record before the Dock is touched, so the helper finds them whatever happens to Perch.
        store.synchronize()
        dropFile()
        guard !watchdogRunning else { return }
        let settings = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = ["-c", watchdogScript, "perch-watchdog", String(getpid()), settings]
        helper.environment = ["PATH": "/usr/bin:/bin"]
        helper.standardInput = FileHandle.nullDevice
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        do {
            try helper.run()
            watchdogRunning = true
        } catch {
            // Without the helper, a crash leaves the Dock hidden until Perch starts again.
        }
    }

    /// Up to 0.19 the values to put back were in this file. The helper of a copy that an update
    /// replaced looks for it, and leaves the Dock alone once it is gone.
    private static func dropFile() {
        try? FileManager.default.removeItem(at: LayoutStore.directory.appendingPathComponent("dock-restore"))
    }

    /// Perch restarts, so the helper waits for the new copy to take over before it puts the Dock
    /// back. False when the restart does not happen after all.
    static func restarting(_ on: Bool) {
        guard store.bool(forKey: "nativeDock.saved") else { return }
        store.set(on, forKey: "nativeDock.restarting")
        store.synchronize()
    }

    // MARK: Diagnostics

    /// True while a Dock window covers the main screen. The Dock keeps no such window on screen
    /// while it is hidden, so this is the sign that it is showing (or just starting up).
    static var windowOnScreen: Bool {
        guard let screen = NSScreen.screens.first?.frame else { return false }
        let level = Int(CGWindowLevelForKey(.dockWindow))
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains { window in
            guard window[kCGWindowOwnerName as String] as? String == "Dock",
                  window[kCGWindowLayer as String] as? Int == level,
                  let bounds = window[kCGWindowBounds as String] as? [String: Any],
                  let width = bounds["Width"] as? Double, let height = bounds["Height"] as? Double
            else { return false }
            return abs(width - screen.width) < 2 && abs(height - screen.height) < 2
        }
    }

    /// Writes a line to ~/Library/Logs/Perch.log when the system Dock stays on screen although
    /// it should be hidden, with what the pointer was doing, so the cause can be found.
    static func noteIfShowing(dragging: Bool) {
        guard windowOnScreen else {
            showingChecks = 0
            return
        }
        showingChecks += 1
        // One check can be the Dock starting up; two in a row is a Dock that stays.
        guard showingChecks == 2 else { return }
        let pointer = NSEvent.mouseLocation
        let line = String(
            format: "%@ system Dock on screen: pointer %.0f,%.0f buttons %d dragging %@ sinceHide %.0fs\n",
            ISO8601DateFormatter().string(from: Date()),
            pointer.x, pointer.y,
            NSEvent.pressedMouseButtons,
            dragging ? "yes" : "no",
            Date().timeIntervalSince(lastApplied)
        )
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Perch.log")
        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: url)
        }
    }
}
