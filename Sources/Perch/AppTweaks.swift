import AppKit
import ApplicationServices
import Carbon.HIToolbox
import CoreAudio
import SwiftUI
import UniformTypeIdentifiers

// Tweaks for apps and the keyboard: apps that quit or hide when left alone, exporting an app's
// settings to a file, resetting an app's privacy permissions, agreeing to disk image licenses,
// quitting every app, Caps Lock without its delay, a sound for chosen key combinations, the mic
// muted while typing, the media keys sent to one player, finer volume and brightness steps, keys
// for the keyboard light, and a window that tells who uses a key combination.

struct AutoQuitRule: Codable, Identifiable, Hashable {
    var id = UUID().uuidString
    var bundle: String
    var name: String
    var minutes: Double = 30
    /// Hide instead of quit.
    var hide = false
}

@MainActor
enum AppTweaks {
    private static var timer: Timer?
    private static var lastFront: [String: Date] = [:]
    private static var licenseTimer: Timer?

    static var quitExcluded: Set<String> { Set(ToolPrefs.list(ToolPrefs.shared.quitExclude)) }

    static var rules: [AutoQuitRule] {
        get { (try? JSONDecoder().decode([AutoQuitRule].self, from: Data(ToolPrefs.shared.autoQuitRules.utf8))) ?? [] }
        set {
            let data = (try? JSONEncoder().encode(newValue)) ?? Data("[]".utf8)
            ToolPrefs.shared.autoQuitRules = String(decoding: data, as: UTF8.self)
        }
    }

    static func apply() {
        let prefs = ToolPrefs.shared
        let quitting = prefs.autoQuit && Tools.running
        FrontApp.shared.watch("autoQuit", quitting) { app, before in
            let now = Date()
            if let id = app.bundleIdentifier { AppTweaks.lastFront[id] = now }
            if let id = before?.bundleIdentifier { AppTweaks.lastFront[id] = now }
        }
        if quitting, timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in MainActor.assumeIsolated { AppTweaks.sweep() } }
            timer?.tolerance = 5
        } else if !quitting {
            timer?.invalidate()
            timer = nil
            lastFront = [:]
        }
        let agreeing = prefs.dmgLicense && Tools.running && AX.trusted
        if agreeing, licenseTimer == nil {
            licenseTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { _ in MainActor.assumeIsolated { AppTweaks.agreeToLicense() } }
            licenseTimer?.tolerance = 0.5
        } else if !agreeing {
            licenseTimer?.invalidate()
            licenseTimer = nil
        }
    }

    // MARK: Quit when unused

    private static func sweep() {
        let rules = rules
        guard !rules.isEmpty, !CaptureWatch.shared.camera else { return }
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let listening = Self.appsUsingMic()
        let now = Date()
        for rule in rules where rule.bundle != front {
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: rule.bundle).first(where: { $0.activationPolicy == .regular }) else {
                lastFront[rule.bundle] = nil
                continue
            }
            // An app Perch has not seen in front yet counts from the moment Perch notices it.
            guard let seen = lastFront[rule.bundle] else {
                lastFront[rule.bundle] = now
                continue
            }
            guard now.timeIntervalSince(seen) > max(1, rule.minutes) * 60, !listening.contains(app.processIdentifier) else { continue }
            if rule.hide {
                if !app.isHidden { app.hide() }
                lastFront[rule.bundle] = now
            } else {
                app.terminate()
                lastFront[rule.bundle] = nil
            }
        }
    }

    /// The processes that are taking sound from a microphone now (macOS 14.2 and later).
    static func appsUsingMic() -> Set<pid_t> {
        var out = Set<pid_t>()
        for process in AudioHW.list(AudioHW.system, kAudioHardwarePropertyProcessObjectList) {
            let input: UInt32 = AudioHW.get(process, kAudioProcessPropertyIsRunningInput, kAudioObjectPropertyScopeGlobal, UInt32(0)) ?? 0
            guard input != 0, let pid: pid_t = AudioHW.get(process, kAudioProcessPropertyPID, kAudioObjectPropertyScopeGlobal, pid_t(0)), pid > 0 else { continue }
            out.insert(pid)
        }
        return out
    }

    // MARK: Disk image licenses

    /// The license sheet of a disk image comes from a small agent of macOS. Its default button is Agree.
    private static func agreeToLicense() {
        guard let agent = NSWorkspace.shared.runningApplications.first(where: { ($0.bundleIdentifier ?? "").contains("DiskImages") || ($0.localizedName ?? "").contains("DiskImages") }) else { return }
        for window in AppWindows.list(agent.processIdentifier) {
            var ref: CFTypeRef?
            guard AXUIElementCopyAttributeValue(window, kAXChildrenAttribute as CFString, &ref) == .success, let children = ref as? [AXUIElement] else { continue }
            let buttons = children.filter { AppWindows.text($0, kAXRoleAttribute) == kAXButtonRole }
            // A license window has two answers. Anything else the agent shows is left alone.
            guard buttons.count >= 2, let agree = AppWindows.element(window, kAXDefaultButtonAttribute) else { continue }
            AXUIElementPerformAction(agree, kAXPressAction as CFString)
        }
    }

    // MARK: Commands

    static let commands: [QuickCommand] = [
        QuickCommand(
            id: "quitothers", title: "Quit All Except Front", symbol: "xmark.rectangle.portrait.fill", keywords: ["quit", "others", "except", "front", "apps"],
            confirm: ("Quit every other app?", "Each app is asked to quit, and may ask about unsaved changes.", "Quit Others")
        ) {
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            let keep = quitExcluded
            for app in Tweaks.openApps() where app.processIdentifier != front && app.bundleIdentifier != "com.apple.finder" && !keep.contains(app.bundleIdentifier ?? "") { app.terminate() }
        },
        QuickCommand(id: "exportsettings", title: "Export App Settings…", symbol: "square.and.arrow.up.fill", keywords: ["export", "settings", "backup", "preferences", "app"]) { exportSettings() },
        QuickCommand(id: "importsettings", title: "Import App Settings…", symbol: "square.and.arrow.down.fill", keywords: ["import", "settings", "restore", "preferences", "app"]) { importSettings() },
        QuickCommand(id: "resetpermissions", title: "Reset an App's Permissions…", symbol: "hand.raised.slash.fill", keywords: ["reset", "permissions", "privacy", "tcc", "app"]) { resetPermissions() },
    ]

    /// Asks for an app. Nil when the choice was cancelled or the app has no bundle ID.
    private static func chooseApp(_ prompt: String) -> (url: URL, id: String, name: String)? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = prompt
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url, let bundle = Bundle(url: url), let id = bundle.bundleIdentifier else { return nil }
        return (url, id, FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""))
    }

    private static func isElectron(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.appendingPathComponent("Contents/Frameworks/Electron Framework.framework").path)
    }

    static func exportSettings() {
        guard let app = chooseApp("Export") else { return }
        let save = NSSavePanel()
        save.nameFieldStringValue = app.name + " Settings.plist"
        save.allowedContentTypes = [.propertyList]
        guard save.runModal() == .OK, let target = save.url else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let done = runProcess("/usr/bin/defaults", ["export", app.id, target.path]).status == 0
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if done {
                        Tweaks.say("square.and.arrow.up.fill", "Exported the settings of " + app.name, isElectron(app.url) ? "This app keeps more settings in its own files" : target.lastPathComponent)
                    } else {
                        Tweaks.say("exclamationmark.triangle.fill", "Could not export the settings of " + app.name)
                    }
                }
            }
        }
    }

    static func importSettings() {
        let open = NSOpenPanel()
        open.allowedContentTypes = [.propertyList]
        open.prompt = "Choose"
        NSApp.activate(ignoringOtherApps: true)
        guard open.runModal() == .OK, let file = open.url, let app = chooseApp("Import Into") else { return }
        let alert = NSAlert()
        alert.messageText = "Replace the settings of " + app.name + "?"
        alert.informativeText = "Its settings now are replaced by the ones in " + file.lastPathComponent + "."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Replace")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: app.id).first
        running?.terminate()
        DispatchQueue.global(qos: .userInitiated).async {
            // The app writes its settings as it quits, so it has a moment to finish first.
            if running != nil { usleep(1_200_000) }
            let done = runProcess("/usr/bin/defaults", ["import", app.id, file.path]).status == 0
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    Tweaks.say(done ? "square.and.arrow.down.fill" : "exclamationmark.triangle.fill", done ? "Imported the settings of " + app.name : "Could not import the settings")
                }
            }
        }
    }

    static func resetPermissions() {
        guard let app = chooseApp("Choose") else { return }
        let alert = NSAlert()
        alert.messageText = "Reset the permissions of " + app.name + "?"
        alert.informativeText = "macOS forgets every privacy permission it gave or refused this app, and asks again the next time the app needs one."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Reset")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let done = runProcess("/usr/bin/tccutil", ["reset", "All", app.id]).status == 0
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    Tweaks.say(done ? "hand.raised.slash.fill" : "exclamationmark.triangle.fill", done ? "Permissions of " + app.name + " reset" : "Could not reset the permissions")
                }
            }
        }
    }
}

// MARK: Keys seen as they are typed

/// One key tap for the tweaks that only listen: a sound for chosen combinations, and the
/// microphone muted while typing. No key is held back or changed, and none is kept.
final class KeyExtras: @unchecked Sendable {
    static let shared = KeyExtras()

    struct Config: Equatable {
        var sounds: Set<KeyCombo> = []
        var muteTyping = false
        var any: Bool { !sounds.isEmpty || muteTyping }
    }

    private let lock = NSLock()
    private var config = Config()
    private var tap: KeyTap?
    private var lastTyped = 0.0
    @MainActor private var mutedByUs = false
    private nonisolated static let mutedMark = "keys.micMutedByPerch"
    @MainActor private var unmuteTimer: Timer?
    @MainActor private var sound: NSSound?

    private init() {}

    static var soundCombos: [KeyCombo] {
        get { UserDefaults.standard.data(forKey: "keys.soundCombos").flatMap { try? JSONDecoder().decode([KeyCombo].self, from: $0) } ?? [] }
        set {
            if let data = try? JSONEncoder().encode(newValue) { UserDefaults.standard.set(data, forKey: "keys.soundCombos") }
            MainActor.assumeIsolated { KeyExtras.shared.apply() }
        }
    }

    @MainActor
    func apply() {
        let prefs = ToolPrefs.shared
        var made = Config()
        if prefs.shortcutSounds { made.sounds = Set(Self.soundCombos) }
        made.muteTyping = prefs.muteWhileTyping
        sound = NSSound(named: NSSound.Name(prefs.shortcutSoundName))
        let wanted = made.any && Tools.running && AX.trusted
        lock.withLock { config = wanted ? made : Config() }
        if wanted {
            if tap == nil { tap = KeyTap(name: "perch.key-listen", events: [.keyDown]) { [unowned self] _, event in self.seen(event) } }
            tap?.start()
        } else {
            tap?.stop()
            tap = nil
        }
        if !made.muteTyping || !wanted { giveMicBack() }
        // A run that ended while it held the microphone muted left this mark: the next run lets it go.
        if Tools.running, !mutedByUs, UserDefaults.standard.bool(forKey: Self.mutedMark) {
            UserDefaults.standard.removeObject(forKey: Self.mutedMark)
            if AudioHW.micMuted { _ = AudioHW.setMicMuted(false) }
        }
        CapsDelay.apply(prefs.capsNoDelay && Tools.running)
    }

    private func seen(_ event: CGEvent) -> Bool {
        if Synthetic.isOurs(event) { return false }
        let now = lock.withLock { config }
        let repeated = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        let flags = event.flags
        if !now.sounds.isEmpty, !repeated {
            var mods: UInt32 = 0
            if flags.contains(.maskCommand) { mods |= KeyCombo.command }
            if flags.contains(.maskAlternate) { mods |= KeyCombo.option }
            if flags.contains(.maskControl) { mods |= KeyCombo.control }
            if flags.contains(.maskShift) { mods |= KeyCombo.shift }
            let combo = KeyCombo(Int(event.getIntegerValueField(.keyboardEventKeycode)), mods)
            if now.sounds.contains(combo) { DispatchQueue.main.async { MainActor.assumeIsolated { KeyExtras.shared.play() } } }
        }
        // Typing is keys without ⌘ or ⌃; shortcuts do not count.
        if now.muteTyping, flags.intersection([.maskCommand, .maskControl]).isEmpty {
            lock.withLock { lastTyped = ProcessInfo.processInfo.systemUptime }
            DispatchQueue.main.async { MainActor.assumeIsolated { KeyExtras.shared.typed() } }
        }
        return false
    }

    @MainActor
    private func play() {
        sound?.stop()
        sound?.play()
    }

    /// Mutes the microphone while an app is listening to it, and lets it go a moment after the last key.
    @MainActor
    private func typed() {
        if !mutedByUs {
            guard CaptureWatch.shared.mic, !AudioHW.micMuted, AudioHW.setMicMuted(true) else { return }
            mutedByUs = true
            UserDefaults.standard.set(true, forKey: Self.mutedMark)
        }
        guard unmuteTimer == nil else { return }
        unmuteTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { _ in
            MainActor.assumeIsolated {
                let shared = KeyExtras.shared
                let quiet = ProcessInfo.processInfo.systemUptime - shared.lock.withLock { shared.lastTyped }
                if quiet > max(0.2, ToolPrefs.shared.muteTypingDelay) { shared.giveMicBack() }
            }
        }
    }

    @MainActor
    private func giveMicBack() {
        unmuteTimer?.invalidate()
        unmuteTimer = nil
        guard mutedByUs else { return }
        mutedByUs = false
        UserDefaults.standard.removeObject(forKey: Self.mutedMark)
        _ = AudioHW.setMicMuted(false)
    }
}

/// Caps Lock waits a moment before it switches, so a brush of the key does not lock the case.
/// The wait is a property of the keyboard driver (hidutil), which lasts until the Mac restarts.
@MainActor
enum CapsDelay {
    private static let key = "keys.capsDelaySet"
    /// Said in Settings after the switch goes off: the driver has no way back to its own wait.
    static var restartNeeded: Bool { UserDefaults.standard.bool(forKey: "keys.capsDelayRestart") }

    static func apply(_ on: Bool) {
        let done = UserDefaults.standard.bool(forKey: key)
        guard on != done else { return }
        if on {
            if runProcess("/usr/bin/hidutil", ["property", "--set", #"{"CapsLockDelayOverride":0}"#]).status == 0 {
                UserDefaults.standard.set(true, forKey: key)
                UserDefaults.standard.set(false, forKey: "keys.capsDelayRestart")
            }
        } else {
            // The driver keeps no value of its own to go back to: macOS sets it again on restart.
            UserDefaults.standard.set(false, forKey: key)
            UserDefaults.standard.set(true, forKey: "keys.capsDelayRestart")
        }
    }
}

// MARK: Media keys

/// What the media, volume and brightness keys do, when a tweak takes them over. The keys arrive
/// on the tap of MediaKeys (Hardware.swift), which keeps a key from the system when this says so.
@MainActor
final class MediaKeyTap {
    static let shared = MediaKeyTap()
    private(set) var wanted = false

    private init() {}

    func apply() {
        let prefs = ToolPrefs.shared
        let now = (prefs.mediaKeysTarget || prefs.fineSteps) && Tools.running && AX.trusted
        if now != wanted {
            wanted = now
            MediaKeys.shared.apply()
        }
        Tools.bind("lightUp", title: "Keyboard Light Brighter", on: prefs.keyboardLightKeys) { KeyboardLight.step(1) }
        Tools.bind("lightDown", title: "Keyboard Light Dimmer", on: prefs.keyboardLightKeys) { KeyboardLight.step(-1) }
    }

    /// True keeps the key from the system. Called on the main thread with the key's number.
    func take(_ key: Int, down: Bool, repeated: Bool) -> Bool {
        guard wanted else { return false }
        let prefs = ToolPrefs.shared
        switch key {
        case 16...20 where prefs.mediaKeysTarget:
            // A key never opens a player that is closed: then it does what macOS does with it.
            guard Self.playerOpen(prefs.mediaApp) else { return false }
            if down, !repeated { sendToPlayer(key) }
            return true
        case 0...1 where prefs.fineSteps:
            if down { Levels.stepVolume(by: (key == 0 ? 1 : -1) * step) }
            return true
        case 2...3 where prefs.fineSteps:
            if down { Levels.stepBrightness(by: (key == 2 ? 1 : -1) * step) }
            return true
        default:
            return false
        }
    }

    private static func playerOpen(_ app: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: app == "spotify" ? "com.spotify.client" : "com.apple.Music").isEmpty
    }

    private func sendToPlayer(_ key: Int) {
        let app = ToolPrefs.shared.mediaApp == "spotify" ? "Spotify" : "Music"
        let verb: String
        switch key {
        case 16: verb = "playpause"
        case 17, 19: verb = "next track"
        default: verb = "previous track"
        }
        TweakScript.run("tell application \"" + app + "\" to " + verb, failure: "Could not reach " + app)
    }

    private var step: Double { (1.0 / 16.0) * (ToolPrefs.shared.fineStep >= 0.5 ? 0.5 : 0.25) }
}

/// The light of the built-in keyboard, set through the system's own brightness library, looked
/// up by name. Experimental: it is not a public part of macOS.
@MainActor
enum KeyboardLight {
    static func step(_ direction: Double) {
        dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)
        guard let kind = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return }
        let client = kind.init()
        let selector = NSSelectorFromString("setBrightness:forKeyboard:")
        guard client.responds(to: selector), let method = client.method(for: selector) else {
            Tweaks.say("light.max", "No keyboard light to set")
            return
        }
        let now = Hardware.keyboardBrightness() ?? 0.5
        let next = min(max(now + direction / 16, 0), 1)
        typealias Write = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool
        _ = unsafeBitCast(method, to: Write.self)(client, selector, Float(next), 1)
        NoticeCenter.shared.post(.keyboard(next), hold: 1.4)
    }
}

// MARK: Shortcut Inspector

/// A small window: press a key combination and see what uses it, among Perch's keys, the
/// system's shortcuts and the menus of every open app.
@MainActor
final class ShortcutInspector: ObservableObject {
    static let shared = ShortcutInspector()
    @Published var combo: KeyCombo?
    @Published var users: [String] = []
    @Published var searching = false
    private var window: NSWindow?
    private var monitor: Any?

    private init() {}

    func show() {
        if window == nil {
            let made = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 300), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            made.title = "Shortcut Inspector"
            made.titlebarAppearsTransparent = true
            made.appearance = NSAppearance(named: .darkAqua)
            made.backgroundColor = Film.groundNS
            made.isReleasedWhenClosed = false
            made.contentView = NSHostingView(rootView: ShortcutInspectorView())
            made.center()
            window = made
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: made, queue: .main) { _ in
                MainActor.assumeIsolated {
                    let shared = ShortcutInspector.shared
                    if let monitor = shared.monitor { NSEvent.removeMonitor(monitor) }
                    shared.monitor = nil
                }
            }
        }
        if monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                MainActor.assumeIsolated {
                    guard let shared = Optional(ShortcutInspector.shared), event.window === shared.window else { return event }
                    if event.keyCode == UInt16(kVK_Escape), event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty { return event }
                    guard let combo = KeyCombo(event: event) else { return event }
                    shared.inspect(combo, character: event.charactersIgnoringModifiers)
                    return nil
                }
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func inspect(_ combo: KeyCombo, character: String?) {
        self.combo = combo
        var found: [String] = []
        if let owner = HotkeyCenter.shared.owner(of: combo) { found.append("Perch: " + owner) }
        if SystemShortcuts.holds(combo) { found.append("macOS: a system shortcut") }
        if let meaning = CommonShortcuts.meaning(combo) { found.append("Most apps: " + meaning) }
        users = found
        guard AX.trusted else { return }
        searching = true
        Task.detached(priority: .userInitiated) {
            let apps = MenuScan.users(of: combo, character: character, limit: 30)
            await MainActor.run {
                let shared = ShortcutInspector.shared
                guard shared.combo == combo else { return }
                shared.users = found + apps
                shared.searching = false
            }
        }
    }
}

struct ShortcutInspectorView: View {
    @ObservedObject private var inspector = ShortcutInspector.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(inspector.combo?.display ?? "Press a key combination")
                .filmHeading(26)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 18)
            FilmRule()
            if inspector.combo != nil {
                if inspector.users.isEmpty && !inspector.searching {
                    Text("Nothing open uses it").foregroundStyle(Film.secondary)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(inspector.users, id: \.self) { line in
                            Text(line).font(.system(size: 13)).textSelection(.enabled)
                        }
                        if inspector.searching {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Reading the menus of open apps").foregroundStyle(Film.secondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .frame(width: 420, height: 300)
        .background(Film.ground)
        .environment(\.colorScheme, .dark)
    }
}
