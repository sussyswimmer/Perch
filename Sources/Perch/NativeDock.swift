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

    private struct State {
        var autohide: Bool?
        var delay: Double?
        var orientation: String?

        /// Auto-hide with the long delay, whoever set it.
        var delayed: Bool { autohide == true && (delay ?? 0) >= NativeDock.hiddenDelay }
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

    /// True while the Dock carries every setting Perch uses to hide it.
    static var isHidden: Bool { current().hidden }

    /// Records the auto-hide values from before Perch touched them. The long delay is never
    /// recorded as an original value: it only ever comes from a dock replacement.
    private static func snapshot(_ state: State, foreign: Bool) {
        let autohide = foreign ? "" : state.autohide.map { $0 ? "1" : "0" } ?? ""
        let delay = foreign ? "" : state.delay.flatMap { $0 < hiddenDelay ? String($0) : nil } ?? ""
        store.set(foreign, forKey: "nativeDock.foreign")
        store.set(autohide, forKey: "nativeDock.autohide")
        store.set(delay, forKey: "nativeDock.delay")
        store.set(true, forKey: "nativeDock.saved")
    }

    static func hide() {
        let state = current()
        let saved = store.bool(forKey: "nativeDock.saved")
        if !saved {
            // A Dock that already has the long delay was hidden by another dock app, so its
            // auto-hide values say nothing about what the user had before.
            snapshot(state, foreign: state.delayed)
        } else if !state.delayed, store.bool(forKey: "nativeDock.foreign") {
            // The other app has put the Dock back, so these are the user's own values.
            snapshot(state, foreign: false)
        }
        // Otherwise the earlier snapshot stands: the Dock was shown again after Perch hid it
        // (the Dock's shortcut, a crash), and its values now are partly Perch's own.

        // The edge is recorded once, while it is still the user's.
        if store.object(forKey: "nativeDock.orientation") == nil {
            store.set(state.orientation ?? "", forKey: "nativeDock.orientation")
        }

        armWatchdog()
        lastApplied = Date()
        guard !state.hidden else {
            failures = 0
            return
        }
        runProcess(defaultsTool, ["write", domain, "autohide", "-bool", "true"])
        runProcess(defaultsTool, ["write", domain, "autohide-delay", "-float", String(hiddenDelay)])
        runProcess(defaultsTool, ["write", domain, "orientation", "-string", parkedEdge])
        runProcess("/usr/bin/killall", ["Dock"])
        failures = isHidden ? 0 : failures + 1
    }

    /// Hides the Dock again if something turned it back on (the Dock's own shortcut, another app).
    /// Stops trying after three writes that did not stick, so the Dock is not restarted forever.
    static func enforce() {
        guard failures < 3, Date().timeIntervalSince(lastApplied) > 20, !isHidden else { return }
        hide()
    }

    /// Puts the saved Dock settings back. On quit, auto-hide that another app had set is left as
    /// found; when the user turns the option off, the Dock is shown again either way.
    static func restore(userInitiated: Bool = false) {
        disarmWatchdog()
        guard store.bool(forKey: "nativeDock.saved") else { return }
        let foreign = store.bool(forKey: "nativeDock.foreign")
        let autohide = store.string(forKey: "nativeDock.autohide") ?? ""
        let delay = store.string(forKey: "nativeDock.delay") ?? ""
        let orientation = store.string(forKey: "nativeDock.orientation") ?? ""
        for key in ["saved", "foreign", "autohide", "delay", "orientation"] {
            store.removeObject(forKey: "nativeDock." + key)
        }
        failures = 0

        let state = current()
        var changed = false
        // Each setting goes back only if it still holds Perch's value. Anything changed by hand
        // in the meantime stands.
        if state.orientation == parkedEdge, orientation != parkedEdge {
            if orientation.isEmpty {
                runProcess(defaultsTool, ["delete", domain, "orientation"])
            } else {
                runProcess(defaultsTool, ["write", domain, "orientation", "-string", orientation])
            }
            changed = true
        }
        if (state.delay ?? 0) >= hiddenDelay, userInitiated || !foreign {
            if delay.isEmpty {
                runProcess(defaultsTool, ["delete", domain, "autohide-delay"])
            } else {
                runProcess(defaultsTool, ["write", domain, "autohide-delay", "-float", delay])
            }
            // Auto-hide goes back only if it is still on. If the user switched it off since
            // (the Dock's shortcut), that choice stands.
            if state.autohide == true {
                if autohide.isEmpty {
                    runProcess(defaultsTool, ["delete", domain, "autohide"])
                } else {
                    runProcess(defaultsTool, ["write", domain, "autohide", "-bool", autohide == "1" ? "true" : "false"])
                }
            }
            changed = true
        }
        if changed { runProcess("/usr/bin/killall", ["Dock"]) }
    }

    // MARK: Watchdog

    /// The values to put back, kept in a file while the Dock is hidden. If Perch dies without
    /// quitting (a crash, a force quit), a small helper process reads the file and puts the
    /// Dock back. A normal quit removes the file first, and the helper then does nothing.
    /// The file ends with the pid of the copy that wrote it: after an update, the new copy
    /// writes its own, and the helper of the copy it replaced then leaves the Dock alone.
    private static var ticket: URL { LayoutStore.directory.appendingPathComponent("dock-restore") }
    private static var watchdogRunning = false

    /// Waits for Perch to end, then restores the Dock the same way restore() does: each setting
    /// goes back only if it still holds the value Perch gave it.
    nonisolated static let watchdogScript = """
    pid="$1"
    ticket="$2"
    while kill -0 "$pid" 2>/dev/null; do sleep 2; done
    [ -f "$ticket" ] || exit 0
    { IFS= read -r orientation; IFS= read -r autohide; IFS= read -r delay; IFS= read -r foreign; IFS= read -r owner; } < "$ticket"
    [ -z "$owner" ] || [ "$owner" = "$pid" ] || exit 0
    rm -f "$ticket"
    changed=0
    if [ "$(defaults read com.apple.dock orientation 2>/dev/null)" = "right" ] && [ "$orientation" != "right" ]; then
      if [ -z "$orientation" ]; then
        defaults delete com.apple.dock orientation
      else
        defaults write com.apple.dock orientation -string "$orientation"
      fi
      changed=1
    fi
    now=$(defaults read com.apple.dock autohide-delay 2>/dev/null)
    if [ "$foreign" != "1" ] && [ "${now%%.*}" -ge 1000 ] 2>/dev/null; then
      if [ -z "$delay" ]; then
        defaults delete com.apple.dock autohide-delay
      else
        defaults write com.apple.dock autohide-delay -float "$delay"
      fi
      if [ "$(defaults read com.apple.dock autohide 2>/dev/null)" = "1" ]; then
        if [ -z "$autohide" ]; then
          defaults delete com.apple.dock autohide
        elif [ "$autohide" = "1" ]; then
          defaults write com.apple.dock autohide -bool true
        else
          defaults write com.apple.dock autohide -bool false
        fi
      fi
      changed=1
    fi
    if [ "$changed" = "1" ]; then killall Dock; fi
    exit 0
    """

    private static func armWatchdog() {
        let lines = [
            store.string(forKey: "nativeDock.orientation") ?? "",
            store.string(forKey: "nativeDock.autohide") ?? "",
            store.string(forKey: "nativeDock.delay") ?? "",
            store.bool(forKey: "nativeDock.foreign") ? "1" : "0",
            String(getpid()),
        ]
        try? FileManager.default.createDirectory(at: LayoutStore.directory, withIntermediateDirectories: true)
        try? (lines.joined(separator: "\n") + "\n").write(to: ticket, atomically: true, encoding: .utf8)
        guard !watchdogRunning else { return }
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = ["-c", watchdogScript, "perch-watchdog", String(getpid()), ticket.path]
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

    /// Tells the helper there is nothing to put back: Perch does it itself, or restarts.
    static func disarmWatchdog() {
        try? FileManager.default.removeItem(at: ticket)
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
