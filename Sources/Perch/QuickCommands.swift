import AppKit
import Carbon.HIToolbox
import CoreWLAN
import SwiftUI

// Quick commands and web search shortcuts for the launcher. A command is a thing the system
// can do that normally takes a trip through menus or System Settings.

struct QuickCommand: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let keywords: [String]
    /// Asked first, for the ones that cannot be taken back.
    var confirm: (question: String, detail: String, button: String)?
    let run: @MainActor () -> Void
}

@MainActor
enum QuickCommands {
    static let all: [QuickCommand] = [
        QuickCommand(id: "sleep", title: "Sleep", symbol: "moon.zzz.fill", keywords: ["sleep", "suspend"]) {
            background { runProcess("/usr/bin/pmset", ["sleepnow"]) }
        },
        QuickCommand(id: "lock", title: "Lock Screen", symbol: "lock.fill", keywords: ["lock"]) { lockScreen() },
        QuickCommand(
            id: "restart", title: "Restart", symbol: "restart", keywords: ["restart", "reboot"],
            confirm: ("Restart this Mac?", "Apps are asked to quit. Unsaved changes may be lost.", "Restart")
        ) {
            script("tell application \"System Events\" to restart", failure: "Could not restart")
        },
        QuickCommand(
            id: "trash", title: "Empty Trash", symbol: "trash.fill", keywords: ["empty", "trash", "bin"],
            confirm: ("Empty the Trash?", "Items in the Trash are deleted permanently.", "Empty Trash")
        ) {
            script("tell application \"Finder\" to empty trash", failure: "Could not empty the Trash")
        },
        QuickCommand(id: "wifi", title: "Toggle Wi-Fi", symbol: "wifi", keywords: ["wifi", "wi-fi", "wireless", "network"]) { toggleWiFi() },
        QuickCommand(id: "bluetooth", title: "Toggle Bluetooth", symbol: "dot.radiowaves.right", keywords: ["bluetooth", "bt"]) { toggleBluetooth() },
        QuickCommand(id: "eject", title: "Eject All Drives", symbol: "eject.fill", keywords: ["eject", "unmount", "drives", "disks"]) { ejectAll() },
        QuickCommand(id: "dark", title: "Toggle Dark Mode", symbol: "circle.lefthalf.filled", keywords: ["dark", "light", "appearance", "mode"]) {
            script("tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode", failure: "Could not change the appearance")
        },
        QuickCommand(id: "hidden", title: "Show or Hide Hidden Files", symbol: "eye.fill", keywords: ["hidden", "files", "dotfiles", "show", "hide"]) { toggleHiddenFiles() },
        QuickCommand(id: "awake", title: "Keep Awake", symbol: "cup.and.saucer.fill", keywords: ["awake", "caffeinate", "coffee", "sleep"]) {
            let awake = KeepAwake.shared
            if awake.on { awake.release() } else { awake.set(minutes: nil) }
            say("cup.and.saucer.fill", awake.on ? "Keeping the Mac awake" : "The Mac may sleep again", awake.on ? "Run the command again to stop" : "")
        },
    ] + more + volumes + TweakCommands.all

    /// The rest of what the system can do from the launcher: power, apps, sound.
    private static let more: [QuickCommand] = [
        QuickCommand(
            id: "shutdown", title: "Shut Down", symbol: "power", keywords: ["shutdown", "shut", "power", "off"],
            confirm: ("Shut down this Mac?", "Apps are asked to quit. Unsaved changes may be lost.", "Shut Down")
        ) {
            script("tell application \"System Events\" to shut down", failure: "Could not shut down")
        },
        QuickCommand(
            id: "logout", title: "Log Out", symbol: "rectangle.portrait.and.arrow.right", keywords: ["logout", "log", "out", "sign"],
            confirm: ("Log out now?", "Apps are asked to quit. Unsaved changes may be lost.", "Log Out")
        ) {
            script("tell application \"System Events\" to log out", failure: "Could not log out")
        },
        QuickCommand(id: "displaysleep", title: "Sleep Displays", symbol: "display", keywords: ["display", "displays", "screen", "sleep", "off"]) {
            background { runProcess("/usr/bin/pmset", ["displaysleepnow"]) }
        },
        QuickCommand(id: "screensaver", title: "Start Screen Saver", symbol: "sparkles.tv", keywords: ["screensaver", "screen", "saver"]) {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app"))
        },
        QuickCommand(
            id: "quitall", title: "Quit All Applications", symbol: "xmark.square.fill", keywords: ["quit", "all", "apps", "applications", "close"],
            confirm: ("Quit every open app?", "Each app is asked to quit, and may ask about unsaved changes. Finder and Perch stay open.", "Quit All")
        ) {
            let keep = AppTweaks.quitExcluded
            for app in Tweaks.openApps() where app.bundleIdentifier != "com.apple.finder" && !keep.contains(app.bundleIdentifier ?? "") { app.terminate() }
        },
        QuickCommand(id: "hideothers", title: "Hide All Apps Except Frontmost", symbol: "eye.slash.fill", keywords: ["hide", "others", "apps", "except"]) {
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            for app in Tweaks.openApps() where app.processIdentifier != front { app.hide() }
        },
        QuickCommand(id: "unhide", title: "Unhide All Hidden Apps", symbol: "eye.fill", keywords: ["unhide", "show", "apps", "hidden"]) {
            for app in Tweaks.openApps() where app.isHidden { app.unhide() }
        },
        QuickCommand(id: "desktop", title: "Show Desktop", symbol: "menubar.dock.rectangle", keywords: ["desktop", "show", "reveal"]) { showDesktop() },
        QuickCommand(id: "mute", title: "Toggle Mute", symbol: "speaker.slash.fill", keywords: ["mute", "unmute", "sound", "volume", "silence"]) {
            script("set volume output muted (not (output muted of (get volume settings)))", failure: "Could not change the sound")
        },
        QuickCommand(id: "volumeup", title: "Turn Volume Up", symbol: "speaker.plus.fill", keywords: ["volume", "up", "louder", "sound"]) {
            script("set volume output volume ((output volume of (get volume settings)) + 6)", failure: "Could not change the volume")
        },
        QuickCommand(id: "volumedown", title: "Turn Volume Down", symbol: "speaker.minus.fill", keywords: ["volume", "down", "quieter", "sound"]) {
            script("set volume output volume ((output volume of (get volume settings)) - 6)", failure: "Could not change the volume")
        },
    ]

    private static let volumes: [QuickCommand] = [0, 25, 50, 75, 100].map { (level: Int) -> QuickCommand in
        let amount: String = String(level)
        let symbol: String = level == 0 ? "speaker.fill" : (level < 60 ? "speaker.wave.1.fill" : "speaker.wave.3.fill")
        let title: String = "Set Volume to " + amount + "%"
        // The amount is not a keyword: a lone digit typed in the launcher must not find these.
        return QuickCommand(id: "volume" + amount, title: title, symbol: symbol, keywords: ["volume", "sound"]) {
            script("set volume output volume " + amount, failure: "Could not change the volume")
        }
    }

    private static func showDesktop() {
        // The Dock has the call the Show Desktop gesture makes. It is looked up by name, because
        // no kit declares it.
        typealias Send = @convention(c) (CFString, UnsafeRawPointer?) -> Void
        if let handle = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_NOW),
           let symbol = dlsym(handle, "CoreDockSendNotification") {
            unsafeBitCast(symbol, to: Send.self)("com.apple.showdesktop.awake" as CFString, nil)
        } else {
            say("menubar.dock.rectangle", "Could not show the desktop", "This macOS does not let apps do it")
        }
    }

    static func command(_ id: String) -> QuickCommand? { all.first { $0.id == id } }

    /// The commands a typed word asks for: the start of a word of the name, or of a keyword.
    static func matching(_ typed: String) -> [QuickCommand] {
        let query = typed.lowercased()
        guard !query.isEmpty else { return [] }
        return all.filter { command in
            let words = command.title.lowercased().split(separator: " ").map(String.init) + command.keywords
            return words.contains { $0.hasPrefix(query) } || (query.count >= 3 && command.title.lowercased().contains(query))
        }
    }

    /// The apps in front when a command was asked for: the active one and the one whose menus show,
    /// mostly the same. Read before the question, which brings Perch itself to the front.
    private(set) static var inFront: Set<pid_t> = []

    /// Runs a command, after its question if it has one and asking is on. False when there is no
    /// such command or the user said no.
    @discardableResult
    static func run(_ id: String, asking: Bool = true) -> Bool {
        guard let command = command(id) else { return false }
        // Another command can run while the question of this one is up.
        let before = inFront
        defer { inFront = before }
        let workspace = NSWorkspace.shared
        inFront = Set([workspace.frontmostApplication, workspace.menuBarOwningApplication].compactMap { $0?.processIdentifier })
        inFront.remove(ProcessInfo.processInfo.processIdentifier)
        if asking, let confirm = command.confirm {
            let alert = NSAlert()
            alert.messageText = confirm.question
            alert.informativeText = confirm.detail
            alert.alertStyle = .warning
            let go = alert.addButton(withTitle: confirm.button)
            // Return alone does not confirm what cannot be undone. Esc cancels.
            go.keyEquivalent = ""
            go.hasDestructiveAction = true
            alert.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else { return false }
        }
        // Perch notes the windows Finder closes only while this is on, so there is none to bring back.
        if id == "finderReopen", !ToolPrefs.shared.finderReopenTab {
            say("switch.2", "Reopening closed windows is switched off", "Turn on “⇧⌘T reopens a closed window” in Settings, Finder")
            return true
        }
        command.run()
        return true
    }

    /// Sets the sound volume, 0 to 100.
    static func setVolume(_ level: Int) {
        script("set volume output volume " + String(min(max(level, 0), 100)), failure: "Could not change the volume")
    }

    // MARK: How each one is done

    private static func background(_ work: @escaping @Sendable () -> Void) {
        DispatchQueue.global(qos: .userInitiated).async(execute: work)
    }

    private static func say(_ symbol: String, _ title: String, _ detail: String) {
        NoticeCenter.shared.post(.info(symbol: symbol, title: title, detail: detail), hold: 3.5)
    }

    private static func script(_ source: String, failure: String) {
        MediaController.scriptQueue.async {
            let worked = MediaController.runScript(source) != nil
            guard !worked else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { say("exclamationmark.triangle.fill", failure, "Allow Perch under Privacy & Security, Automation") }
            }
        }
    }

    private static func lockScreen() {
        // The login framework has the call the Lock Screen menu item makes. It is looked up by
        // name, because no kit declares it.
        typealias Lock = @convention(c) () -> Int32
        if let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_NOW),
           let symbol = dlsym(handle, "SACLockScreenImmediate") {
            _ = unsafeBitCast(symbol, to: Lock.self)()
            return
        }
        // Without it, the system's own shortcut does the same.
        if AX.trusted {
            Synthetic.press(CGKeyCode(kVK_ANSI_Q), flags: [.maskCommand, .maskControl])
        } else {
            say("lock.fill", "Could not lock the screen", "Press ⌃⌘Q")
        }
    }

    private static func toggleWiFi() {
        guard let interface = CWWiFiClient.shared().interface() else {
            say("wifi.slash", "No Wi-Fi on this Mac", "")
            return
        }
        let turnOn = !interface.powerOn()
        let name = interface.interfaceName ?? "en0"
        background {
            do {
                try interface.setPower(turnOn)
            } catch {
                runProcess("/usr/sbin/networksetup", ["-setairportpower", name, turnOn ? "on" : "off"])
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { say(turnOn ? "wifi" : "wifi.slash", turnOn ? "Wi-Fi is on" : "Wi-Fi is off", "") }
            }
        }
    }

    private static func toggleBluetooth() {
        typealias Get = @convention(c) () -> Int32
        typealias Set = @convention(c) (Int32) -> Void
        guard let handle = dlopen("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", RTLD_NOW),
              let get = dlsym(handle, "IOBluetoothPreferenceGetControllerPowerState"),
              let set = dlsym(handle, "IOBluetoothPreferenceSetControllerPowerState")
        else {
            say("exclamationmark.triangle.fill", "Bluetooth cannot be switched here", "This macOS does not let apps do it")
            return
        }
        let turnOn = unsafeBitCast(get, to: Get.self)() == 0
        unsafeBitCast(set, to: Set.self)(turnOn ? 1 : 0)
        say("dot.radiowaves.right", turnOn ? "Bluetooth is on" : "Bluetooth is off", "")
    }

    private static func ejectAll() {
        let keys: [URLResourceKey] = [.volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsInternalKey, .volumeIsRootFileSystemKey]
        let volumes = (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []).filter { url in
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.volumeIsRootFileSystem != true else { return false }
            return values.volumeIsEjectable == true || values.volumeIsRemovable == true || values.volumeIsInternal == false
        }
        guard !volumes.isEmpty else {
            say("eject.fill", "Nothing to eject", "")
            return
        }
        background {
            var failed: [String] = []
            for volume in volumes {
                do { try NSWorkspace.shared.unmountAndEjectDevice(at: volume) } catch { failed.append(volume.lastPathComponent) }
            }
            let left = failed
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if left.isEmpty {
                        say("eject.fill", "Ejected " + String(volumes.count) + (volumes.count == 1 ? " drive" : " drives"), "")
                    } else {
                        say("exclamationmark.triangle.fill", "Still in use: " + left.joined(separator: ", "), "Quit the apps that use it, then try again")
                    }
                }
            }
        }
    }

    private static func toggleHiddenFiles() {
        let domain = "com.apple.finder" as CFString
        CFPreferencesAppSynchronize(domain)
        // Many guides set this in Terminal as the word YES. Finder takes that for on, and so does this.
        let value = CFPreferencesCopyAppValue("AppleShowAllFiles" as CFString, domain)
        let showing = (value as? Bool) ?? (value as? NSString)?.boolValue ?? false
        background {
            runProcess("/usr/bin/defaults", ["write", "com.apple.finder", "AppleShowAllFiles", "-bool", showing ? "false" : "true"])
            runProcess("/usr/bin/killall", ["Finder"])
            DispatchQueue.main.async {
                MainActor.assumeIsolated { say(showing ? "eye.slash.fill" : "eye.fill", showing ? "Hidden files are hidden" : "Hidden files are showing", "") }
            }
        }
    }
}

// MARK: Web search shortcuts

struct WebShortcut: Codable, Identifiable, Hashable {
    var id = UUID().uuidString
    var keyword: String
    var name: String
    /// A web address, with {query} where typed words go and {clipboard} for what was copied
    /// last, or the path of a file or folder.
    var url: String
}

@MainActor
final class WebShortcuts: ObservableObject {
    static let shared = WebShortcuts()

    static let standard = [
        WebShortcut(id: "g", keyword: "g", name: "Google", url: "https://www.google.com/search?q={query}"),
        WebShortcut(id: "yt", keyword: "yt", name: "YouTube", url: "https://www.youtube.com/results?search_query={query}"),
        WebShortcut(id: "gh", keyword: "gh", name: "GitHub", url: "https://github.com/search?q={query}"),
        WebShortcut(id: "w", keyword: "w", name: "Wikipedia", url: "https://en.wikipedia.org/w/index.php?search={query}"),
        WebShortcut(id: "maps", keyword: "maps", name: "Google Maps", url: "https://www.google.com/maps/search/{query}"),
    ]

    @Published var items: [WebShortcut] {
        didSet {
            guard items != oldValue, let data = try? JSONEncoder().encode(items) else { return }
            UserDefaults.standard.set(data, forKey: "launcher.web")
        }
    }

    private init() {
        items = UserDefaults.standard.data(forKey: "launcher.web").flatMap { try? JSONDecoder().decode([WebShortcut].self, from: $0) } ?? Self.standard
    }

    /// "g swift arrays" gives the Google shortcut and "swift arrays".
    func match(_ typed: String) -> (shortcut: WebShortcut, query: String)? {
        let parts = typed.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard parts.count == 2 else { return nil }
        let keyword = parts[0].lowercased()
        let query = parts[1].trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty, let shortcut = items.first(where: { $0.keyword.lowercased() == keyword && !$0.keyword.isEmpty && $0.url.contains("{query}") }) else { return nil }
        return (shortcut, query)
    }

    /// True for a link that is the path of a file or folder on this Mac.
    private static func isPath(_ pattern: String) -> Bool { pattern.hasPrefix("/") || pattern.hasPrefix("~") }

    /// The address to open: a web address, or a file or folder that is there. A pattern with
    /// any other scheme gives nil.
    static func address(_ shortcut: WebShortcut, query: String) -> URL? {
        make(shortcut.url, query: query) { CopiedText.read() }
    }

    private static func make(_ link: String, query: String, copied: () -> String) -> URL? {
        let pattern = link.trimmingCharacters(in: .whitespaces)
        if isPath(pattern) {
            // A path is opened as it is written. Nothing typed or copied is put into it.
            guard !pattern.contains("{") else { return nil }
            let path = (pattern as NSString).expandingTildeInPath
            return FileManager.default.fileExists(atPath: path) ? URL(fileURLWithPath: path) : nil
        }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let words = query.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        var text = pattern.replacingOccurrences(of: "{query}", with: words)
        if text.contains("{clipboard}") {
            let clip = String(copied().prefix(2000)).addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
            text = text.replacingOccurrences(of: "{clipboard}", with: clip)
        }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http", url.host != nil else { return nil }
        return url
    }

    /// Why a link cannot be used, or nil when it can. The clipboard is not read for this.
    static func problem(with shortcut: WebShortcut) -> String? {
        if shortcut.keyword.trimmingCharacters(in: .whitespaces).contains(" ") { return "A keyword is one word." }
        let pattern = shortcut.url.trimmingCharacters(in: .whitespaces)
        if isPath(pattern) {
            if pattern.contains("{") { return "A path cannot take {query} or {clipboard}." }
            return FileManager.default.fileExists(atPath: (pattern as NSString).expandingTildeInPath) ? nil : "Nothing is at that path."
        }
        if make(pattern, query: "test", copied: { "test" }) == nil { return "The link must start with https:// or http://, or be the path of a file or folder." }
        return nil
    }
}
