import AppKit
import ApplicationServices
import Carbon.HIToolbox

// Shared ground for the small tweaks of Finder, windows, apps, sound and the system: what has
// the keyboard focus, which app is in front for the threads of the key taps, settings of other
// apps that Perch changes and must put back, and the lists of commands and features the tweaks
// add to the launcher and to custom shortcuts.

// MARK: What has the focus

enum FocusCheck {
    /// The roles of elements that take typed text.
    private static let textRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField"]

    /// The element with the keyboard focus, or nil when the app in front does not answer.
    static func focused() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.15)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &ref) == .success,
              let value = ref, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)
    }

    /// True when keys go into text: a file being renamed, a search field, an address bar, a
    /// field on a web page. When the app does not answer, the same, so a remap never eats typing.
    static func typing() -> Bool {
        guard let element = focused() else { return true }
        if let role = AppWindows.text(element, kAXRoleAttribute), textRoles.contains(role) { return true }
        if AppWindows.text(element, kAXSubroleAttribute) == "AXSearchField" { return true }
        // Text that can be edited has a selection range that can be set, whatever its role.
        var settable: DarwinBoolean = false
        if AXUIElementIsAttributeSettable(element, kAXSelectedTextRangeAttribute as CFString, &settable) == .success, settable.boolValue {
            return true
        }
        return false
    }

    /// True when the window in front of the app is not an ordinary window: a Quick Look panel,
    /// a sheet, a dialog. Keys there belong to it.
    static func panelInFront(_ pid: pid_t) -> Bool {
        // A window of Perch, such as the choice of an area, can have the keyboard over the app in front.
        var owner: pid_t = 0
        if let element = focused(), AXUIElementGetPid(element, &owner) == .success, owner == getpid() { return true }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.15)
        guard let window = AppWindows.element(app, kAXFocusedWindowAttribute) else { return true }
        if AppWindows.text(window, kAXSubroleAttribute) != kAXStandardWindowSubrole { return true }
        // A sheet hangs on its window as a child.
        var ref: CFTypeRef?
        if AXUIElementCopyAttributeValue(window, kAXChildrenAttribute as CFString, &ref) == .success, let children = ref as? [AXUIElement] {
            if children.contains(where: { AppWindows.text($0, kAXRoleAttribute) == kAXSheetRole }) { return true }
        }
        return quickLookShowing()
    }

    /// True while a Quick Look panel is on screen, in any app.
    static func quickLookShowing() -> Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains { ($0[kCGWindowOwnerName as String] as? String)?.contains("QuickLook") == true }
    }

    /// True while a mouse button is held, as in a drag.
    static var dragging: Bool {
        CGEventSource.buttonState(.combinedSessionState, button: .left) || CGEventSource.buttonState(.combinedSessionState, button: .right)
    }

    /// True while a password field somewhere holds the keyboard. macOS then hides every key from
    /// the taps, so the key tweaks cannot work until it ends.
    static var secureInput: Bool { IsSecureEventInputEnabled() }
}

// MARK: The app in front

/// The app in front, for the threads of the key taps, which must not ask AppKit.
final class FrontApp: @unchecked Sendable {
    static let shared = FrontApp()
    private let lock = NSLock()
    private var bundle: String?
    private var process: pid_t = 0
    private var observer: NSObjectProtocol?
    /// Called on the main thread when another app comes forward, with the one before it.
    @MainActor private var watchers: [String: (NSRunningApplication, NSRunningApplication?) -> Void] = [:]
    @MainActor private var previous: NSRunningApplication?

    private init() {}

    var id: String? { lock.withLock { bundle } }
    var pid: pid_t { lock.withLock { process } }
    func is_(_ id: String) -> Bool { lock.withLock { bundle == id } }

    /// Starts following the app in front. Cheap, and safe to call again.
    @MainActor
    func start() {
        let front = NSWorkspace.shared.frontmostApplication
        lock.withLock {
            bundle = front?.bundleIdentifier
            process = front?.processIdentifier ?? 0
        }
        guard observer == nil else { return }
        previous = front
        observer = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            MainActor.assumeIsolated { FrontApp.shared.activated(app) }
        }
    }

    @MainActor
    private func activated(_ app: NSRunningApplication) {
        lock.withLock {
            bundle = app.bundleIdentifier
            process = app.processIdentifier
        }
        let before = previous
        previous = app
        for watcher in watchers.values { watcher(app, before) }
    }

    /// The app that was in front before the one in front now.
    @MainActor var before: NSRunningApplication? { previous }

    @MainActor
    func watch(_ name: String, _ on: Bool, _ handler: @escaping (NSRunningApplication, NSRunningApplication?) -> Void) {
        if on { watchers[name] = handler } else { watchers[name] = nil }
    }
}

// MARK: Settings of other apps

/// Settings that belong to macOS or to other apps and that a tweak changes while its switch is
/// on. The value from before is kept in a file. Turning the switch off or quitting puts it back,
/// and if Perch dies without quitting, a small helper process puts it back from the file, the
/// same way the system Dock is put back.
@MainActor
enum DefaultsKeeper {
    enum Value: Codable, Equatable {
        case bool(Bool), int(Int), double(Double), string(String), strings([String])

        var plist: Any {
            switch self {
            case .bool(let value): return value
            case .int(let value): return value
            case .double(let value): return value
            case .string(let value): return value
            case .strings(let value): return value
            }
        }

        /// The arguments of the defaults tool that write it.
        var arguments: [String] {
            switch self {
            case .bool(let value): return ["-bool", value ? "true" : "false"]
            case .int(let value): return ["-int", String(value)]
            case .double(let value): return ["-float", String(value)]
            case .string(let value): return ["-string", value]
            case .strings(let value): return ["-array"] + value
            }
        }

        /// What the defaults tool prints for it, or nil for a kind that it prints in more than one way.
        var printed: String? {
            switch self {
            case .bool(let value): return value ? "1" : "0"
            case .int(let value): return String(value)
            case .string(let value): return value
            case .double, .strings: return nil
            }
        }

        init?(_ any: Any?) {
            switch any {
            case let number as NSNumber where CFGetTypeID(number) == CFBooleanGetTypeID(): self = .bool(number.boolValue)
            case let number as NSNumber where CFNumberIsFloatType(number): self = .double(number.doubleValue)
            case let number as NSNumber: self = .int(number.intValue)
            case let text as String: self = .string(text)
            case let list as [String]: self = .strings(list)
            default: return nil
            }
        }
    }

    struct Entry: Codable {
        var id: String
        var domain: String
        var key: String
        var currentHost: Bool
        /// Nil when the setting was not there before.
        var original: Value?
        var value: Value
        /// A process to restart after the change, such as "Dock".
        var restart: String?
    }

    private static var entries: [Entry] = firstLook()
    /// Shell lines that undo a change that is not a setting, such as a key mapping, by id.
    private static var undo: [String: String] = (UserDefaults.standard.dictionary(forKey: "tweaks.undo") as? [String: String]) ?? [:]
    private static var watchdogRunning = false
    /// The copy of Perch that wrote the lines for the helper last: what is held is its to put back.
    private static let owner = "tweaks.owner"
    /// True from when this copy quits while such another one runs.
    private(set) static var handedOver = false
    /// True from when another copy quit and put back what this one held too, until that is set again.
    private static var putBack = false

    private static var file: URL { LayoutStore.directory.appendingPathComponent("defaults-restore.json") }
    private static var script: URL { LayoutStore.directory.appendingPathComponent("tweaks-restore.sh") }
    /// There while the helper puts things back, with its process number in it.
    private static var helperNote: URL { LayoutStore.directory.appendingPathComponent("tweaks-restore.pid") }

    private static func firstLook() -> [Entry] {
        waitForHelper()
        return load() ?? []
    }

    private static func load() -> [Entry]? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode([Entry].self, from: data)
    }

    /// Looks at the file again: a second copy of Perch may have put something in it or taken it out.
    /// Without a file this copy goes by what it knows itself.
    private static func reload() {
        if isPutBack {
            // By the helper of that copy, perhaps, which may still be at it.
            waitForHelper()
            entries = []
            undo = [:]
            putBack = true
        }
        let known = entries
        entries = load() ?? known
    }

    /// Whether another copy of Perch, the last to write the lines for the helper, has ended and put
    /// everything back. Nothing is left on disk then of what this copy still counts as held.
    private static var isPutBack: Bool {
        guard !entries.isEmpty || !undo.isEmpty else { return false }
        let last = pid_t(UserDefaults.standard.integer(forKey: owner))
        guard last <= 0 || kill(last, 0) != 0 else { return false }
        return ![file, script].contains { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// True once after another copy of Perch put back what this one still shows as on. It is to be set again.
    static func lost() -> Bool {
        reload()
        defer { putBack = false }
        return putBack
    }

    /// Perch can be opened again in the very moment in which the helper of a run that ended suddenly puts
    /// things back. The helper finishes first, or it would undo what this run sets now. That takes a part
    /// of a second; a note that was left lying does not hold Perch up for long, and only once.
    private static func waitForHelper() {
        let end = Date().addingTimeInterval(4)
        while let text = try? String(contentsOf: helperNote, encoding: .utf8) {
            // Empty for the moment in which it is written.
            let helper = pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines))
            if Date() > end || helper.map({ kill($0, 0) != 0 }) == true {
                try? FileManager.default.removeItem(at: helperNote)
                return
            }
            usleep(20_000)
        }
    }

    nonisolated static func read(_ domain: String, _ key: String, currentHost: Bool = false) -> Any? {
        let host = currentHost ? kCFPreferencesCurrentHost : kCFPreferencesAnyHost
        // The defaults tool calls the global domain NSGlobalDomain; this API has its own name for it.
        let name = domain == "NSGlobalDomain" ? kCFPreferencesAnyApplication : domain as CFString
        CFPreferencesSynchronize(name, kCFPreferencesCurrentUser, host)
        return CFPreferencesCopyValue(key as CFString, name, kCFPreferencesCurrentUser, host)
    }

    private static func write(_ domain: String, _ key: String, _ value: Value?, currentHost: Bool) {
        var args = currentHost ? ["-currentHost"] : []
        if let value {
            args += ["write", domain, key] + value.arguments
        } else {
            args += ["delete", domain, key]
        }
        runProcess("/usr/bin/defaults", args)
    }

    static func holds(_ id: String) -> Bool {
        reload()
        return entries.contains { $0.id == id }
    }

    /// True while the file says that it is to be put back. Another copy of Perch that put it back when it
    /// quit took it out of there, which this copy does not know by itself.
    static func isNoted(_ id: String) -> Bool { load()?.contains { $0.id == id } ?? false }

    /// Sets a setting for a tweak and remembers what it was. Calling it again changes nothing.
    static func hold(_ id: String, domain: String, key: String, _ value: Value, currentHost: Bool = false, restart: String? = nil) {
        reload()
        let now = Value(read(domain, key, currentHost: currentHost))
        if let index = entries.firstIndex(where: { $0.id == id }) {
            guard entries[index].value != value || now != value else { return }
            // Set by somebody else since: then that is what goes back later.
            if let now, now != entries[index].value { entries[index].original = now }
            entries[index].value = value
        } else {
            entries.append(Entry(id: id, domain: domain, key: key, currentHost: currentHost, original: now, value: value, restart: restart))
        }
        save()
        write(domain, key, value, currentHost: currentHost)
        if let restart { runProcess("/usr/bin/killall", [restart]) }
    }

    /// Puts the setting back as it was, unless it was changed by hand since.
    static func release(_ id: String) {
        guard !handedOver else { return }
        reload()
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        let entry = entries.remove(at: index)
        save()
        let now = Value(read(entry.domain, entry.key, currentHost: entry.currentHost))
        guard now == entry.value || now == nil else { return }
        write(entry.domain, entry.key, entry.original, currentHost: entry.currentHost)
        if let restart = entry.restart { runProcess("/usr/bin/killall", [restart]) }
    }

    /// Notes the shell lines that undo a change, for the helper to run if Perch ends suddenly. Nil
    /// when there is nothing to undo any more.
    static func noteUndo(_ id: String, _ lines: String?) {
        guard !handedOver else { return }
        reload()
        guard undo[id] != lines else { return }
        undo[id] = lines
        UserDefaults.standard.set(undo, forKey: "tweaks.undo")
        save()
    }

    private static func save() {
        try? FileManager.default.createDirectory(at: LayoutStore.directory, withIntermediateDirectories: true)
        if entries.isEmpty {
            try? FileManager.default.removeItem(at: file)
        } else if let data = try? JSONEncoder().encode(entries) {
            try? data.write(to: file, options: .atomic)
        }
        writeScript()
    }

    private static func quote(_ text: String) -> String { "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    /// The lines the helper runs. Like release, they leave a setting that was changed by hand since.
    /// Removed when there is nothing to put back.
    private static func writeScript() {
        guard !entries.isEmpty || !undo.isEmpty else {
            try? FileManager.default.removeItem(at: script)
            return
        }
        // After an update or a restart the helper of the copy before may still be waiting when this
        // copy writes its own lines. While this copy runs there is nothing to undo.
        let note = quote(helperNote.path)
        var lines = ["echo $$ > " + note, "if kill -0 " + String(getpid()) + " 2>/dev/null; then rm -f " + note + "; exit 1; fi"]
        // Taken away at once: what lies here later is from a run that began in the meantime.
        lines.append("rm -f " + quote(script.path))
        var restarts = Set<String>()
        for entry in entries {
            let host = entry.currentHost ? "-currentHost " : ""
            let name = quote(entry.domain) + " " + quote(entry.key)
            var back = "defaults " + host + "delete " + name + " 2>/dev/null"
            if let original = entry.original {
                back = "defaults " + host + "write " + name + " " + original.arguments.map(quote).joined(separator: " ")
            }
            if let ours = entry.value.printed {
                lines.append("now=$(defaults " + host + "read " + name + " 2>/dev/null)")
                back = "if [ -z \"$now\" ] || [ \"$now\" = " + quote(ours) + " ]; then " + back + "; fi"
            }
            lines.append(back)
            if let restart = entry.restart { restarts.insert(restart) }
        }
        lines += undo.values.sorted()
        lines += restarts.sorted().map { "killall " + quote($0) + " 2>/dev/null" }
        // All of it is back, so the next start of Perch looks at every setting afresh.
        lines.append("rm -f " + quote(file.path) + " " + note)
        lines.append("exit 0")
        try? (lines.joined(separator: "\n") + "\n").write(to: script, atomically: true, encoding: .utf8)
        UserDefaults.standard.set(Int(getpid()), forKey: owner)
        armWatchdog()
    }

    /// Waits for Perch to end. If the lines are still there then, Perch did not quit normally.
    private static let watchdogScript = """
    pid="$1"
    script="$2"
    while kill -0 "$pid" 2>/dev/null; do sleep 2; done
    [ -f "$script" ] && /bin/sh "$script"
    exit 0
    """

    private static func armWatchdog() {
        guard !watchdogRunning, Tools.running else { return }
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = ["-c", watchdogScript, "perch-tweaks-watchdog", String(getpid()), script.path]
        helper.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        helper.standardInput = FileHandle.nullDevice
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        if (try? helper.run()) != nil { watchdogRunning = true }
    }

    /// Makes sure the helper waits on this run of Perch while anything is held. Tweaks.applyAll calls
    /// it on quit too, and then what the other copy holds is no longer this one's.
    static func arm() {
        guard !handedOver else { return }
        reload()
        guard !entries.isEmpty || !undo.isEmpty else { return }
        writeScript()
        // A helper that began just before these lines were there still goes by the old ones.
        waitForHelper()
    }

    /// Called first when Perch quits. With another copy that took these settings over since, they
    /// stay as they are, for that copy or its helper to put back.
    static func leave() {
        let last = pid_t(UserDefaults.standard.integer(forKey: owner))
        handedOver = last > 0 && last != getpid() && kill(last, 0) == 0
    }

    /// Everything back as it was. Called when Perch quits, after every tweak was turned off.
    static func releaseAll() {
        guard !handedOver else { return }
        reload()
        for entry in entries { release(entry.id) }
        undo = [:]
        for key in ["tweaks.undo", owner] { UserDefaults.standard.removeObject(forKey: key) }
        try? FileManager.default.removeItem(at: script)
    }
}

// MARK: Scripts

enum TweakScript {
    /// Runs AppleScript off the main thread. The answer, or nil when it failed, comes back on the
    /// main thread. A failure says where the permission is, unless quiet.
    static func run(_ source: String, failure: String? = nil, done: @escaping @MainActor (String?) -> Void = { _ in }) {
        MediaController.scriptQueue.async {
            let answer = MediaController.runScript(source)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if answer == nil, let failure { Tweaks.say("exclamationmark.triangle.fill", failure, "Allow Automation in System Settings") }
                    done(answer)
                }
            }
        }
    }

    /// Text made safe to put between double quotes in AppleScript.
    static func quoted(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}

// MARK: The tweaks as one

/// Starts and stops every tweak after its switch. Tools.applyAll calls it, so it runs when Perch
/// starts, when a switch moves, when Accessibility arrives, and with everything off on quit.
@MainActor
enum Tweaks {
    static func applyAll() {
        if Tools.running { FrontApp.shared.start() }
        FinderKeys.shared.apply()
        FinderExtras.apply()
        WindowClicks.shared.apply()
        WindowExtras.apply()
        AppTweaks.apply()
        KeyExtras.shared.apply()
        MediaKeyTap.shared.apply()
        SoundExtras.apply()
        ScreenExtras.apply()
        ShotExtras.apply()
        ClipboardExtras.apply()
        PointerExtras.shared.apply()
        TrackpadTouches.shared.apply()
        NotificationTweaks.apply()
        DownloadTweaks.shared.apply()
        SystemTweaks.apply()
        AppleAppTweaks.shared.apply()
        DefaultsKeeper.arm()
    }

    static func stop() {
        PointerExtras.shared.showPointer()
        DefaultsKeeper.releaseAll()
    }

    static func say(_ symbol: String, _ title: String, _ detail: String = "", hold: Double = 3.5) {
        NoticeCenter.shared.post(.info(symbol: symbol, title: title, detail: detail), hold: hold)
    }

    /// The apps with windows of their own, without Perch.
    static func openApps() -> [NSRunningApplication] {
        let me = ProcessInfo.processInfo.processIdentifier
        return NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !$0.isTerminated && $0.processIdentifier != me }
    }
}

/// The quick commands the tweaks add. QuickCommands lists them with its own, so they are in the
/// launcher, in custom shortcuts and in the panel.
@MainActor
enum TweakCommands {
    static var all: [QuickCommand] {
        WindowExtras.commands + AppTweaks.commands + FinderExtras.commands + ClipboardExtras.commands + ScreenExtras.commands
            + ShotExtras.commands + PointerExtras.commands + NotificationTweaks.commands + SystemTweaks.commands + AppleAppTweaks.commands
            + TweakFeatures.all.map { item in QuickCommand(id: item.id, title: item.title, symbol: item.symbol, keywords: item.keywords) { item.run() } }
    }
}

/// Perch's own tools the tweaks add, for keys and the launcher ("Perch Feature").
@MainActor
enum TweakFeatures {
    struct Item {
        let id: String
        let title: String
        let symbol: String
        let keywords: [String]
        let run: @MainActor () -> Void
    }

    static let all: [Item] = [
        Item(id: "tweak.finderVisor", title: "Show or Hide Finder", symbol: "folder.fill", keywords: ["finder", "show", "hide", "visor"]) { FinderExtras.toggleApp("com.apple.finder") },
        Item(id: "tweak.terminalVisor", title: "Show or Hide Terminal", symbol: "terminal.fill", keywords: ["terminal", "show", "hide", "visor"]) { FinderExtras.toggleApp(ToolPrefs.shared.terminalApp) },
        Item(id: "tweak.translate", title: "Capture and Translate", symbol: "character.bubble.fill", keywords: ["translate", "capture", "text", "language"]) { ScreenExtras.captureAndTranslate() },
        Item(id: "tweak.qrScreen", title: "Scan QR Code on Screen", symbol: "qrcode.viewfinder", keywords: ["qr", "barcode", "scan", "code"]) { ScreenExtras.scanScreen() },
        Item(id: "tweak.qrClipboard", title: "Scan QR Code in Clipboard", symbol: "qrcode", keywords: ["qr", "barcode", "scan", "clipboard"]) { ScreenExtras.scanClipboard() },
        Item(id: "tweak.inspector", title: "Shortcut Inspector", symbol: "keyboard.badge.eye", keywords: ["shortcut", "inspector", "keys", "conflict", "who"]) { ShortcutInspector.shared.show() },
        Item(id: "tweak.latestShot", title: "Open Latest Screenshot", symbol: "photo.fill", keywords: ["screenshot", "latest", "last", "open"]) { ShotExtras.openLatest() },
    ]

    static func item(_ id: String) -> Item? { all.first { $0.id == id } }

    static func run(_ id: String) { item(id)?.run() }
}
