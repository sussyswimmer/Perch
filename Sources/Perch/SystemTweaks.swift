import AppKit
import ApplicationServices
import Carbon.HIToolbox
import IOKit
import IOKit.hidsystem

// Tweaks for notifications and the menu bar, AirDrop and Downloads, the system's own switches,
// and Apple's apps.

// MARK: Notification Center

/// Notification Center, read and pressed through Accessibility. Its windows are walked off the
/// main thread, on its own queue.
enum NotificationCenterUI {
    static let queue = DispatchQueue(label: "perch.notifications", qos: .userInitiated)
    private static let gate = NSLock()
    nonisolated(unsafe) private static var busy = false

    /// Runs work on the queue, unless the last run has not ended yet.
    static func once(_ work: @escaping @Sendable () -> Void) {
        let free = gate.withLock { () -> Bool in
            if busy { return false }
            busy = true
            return true
        }
        guard free else { return }
        queue.async {
            work()
            gate.withLock { busy = false }
        }
    }

    private static func app() -> AXUIElement? {
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first else { return nil }
        let element = AXUIElementCreateApplication(running.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.3)
        return element
    }

    static func children(_ element: AXUIElement) -> [AXUIElement] {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &ref) == .success else { return [] }
        return ref as? [AXUIElement] ?? []
    }

    static func actions(_ element: AXUIElement) -> [String] {
        var names: CFArray?
        guard AXUIElementCopyActionNames(element, &names) == .success else { return [] }
        return names as? [String] ?? []
    }

    /// The action whose name starts with one of the words. Notification Center writes its own
    /// actions as "Name:Close", followed by lines of its own.
    static func action(_ element: AXUIElement, _ words: [String]) -> String? {
        actions(element).first { action in
            let name = action.hasPrefix("Name:") ? String(action.dropFirst(5).prefix { $0 != "\n" }) : action
            return words.contains { name.hasPrefix($0) }
        }
    }

    /// Every element in the windows of Notification Center, depth first.
    static func elements(limit: Int = 400) -> [AXUIElement] {
        guard let app = app() else { return [] }
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &ref) == .success, let windows = ref as? [AXUIElement] else { return [] }
        var out: [AXUIElement] = []
        func walk(_ element: AXUIElement, _ depth: Int) {
            guard depth < 9, out.count < limit else { return }
            for child in children(element) {
                out.append(child)
                walk(child, depth + 1)
            }
        }
        for window in windows { walk(window, 0) }
        return out
    }

    /// The words of a notification and of what is in it.
    static func words(_ element: AXUIElement) -> String {
        var parts: [String] = []
        for attribute in [kAXDescriptionAttribute, kAXTitleAttribute, kAXValueAttribute] {
            if let text = AppWindows.text(element, attribute) { parts.append(text) }
        }
        for child in children(element) {
            for attribute in [kAXDescriptionAttribute, kAXValueAttribute] {
                if let text = AppWindows.text(child, attribute) { parts.append(text) }
            }
        }
        return parts.joined(separator: " ")
    }

    /// Closes notifications one at a time, and groups with Clear All. Returns how many went.
    static func closeAll() -> Int {
        var closed = 0
        for _ in 0..<80 {
            let next = elements().lazy.compactMap { element in action(element, ["Clear All", "Close"]).map { (element, $0) } }.first
            guard let (element, name) = next, AXUIElementPerformAction(element, name as CFString) == .success else { break }
            closed += 1
            usleep(150_000)
        }
        return closed
    }

    /// Opens the notification at the top, the way a click on it does.
    static func pressTop() -> Bool {
        guard let top = elements().first(where: { action($0, ["Close"]) != nil && actions($0).contains(kAXPressAction) }) else { return false }
        return AXUIElementPerformAction(top, kAXPressAction as CFString) == .success
    }

    /// Closes the banners Shortcuts shows while an automation runs.
    static func closeShortcutsBanners() {
        for element in elements(limit: 200) {
            guard let close = action(element, ["Close"]) else { continue }
            // A notification names its app first; a message that only mentions Shortcuts stays.
            let app = (AppWindows.text(element, kAXDescriptionAttribute) ?? "").lowercased()
            let text = words(element).lowercased()
            guard app.hasPrefix("shortcuts"), text.contains("running") || text.contains("automation") else { continue }
            AXUIElementPerformAction(element, close as CFString)
        }
    }

    /// Presses an item on the right of the menu bar whose name has one of the words.
    static func pressMenuExtra(_ words: [String]) -> Bool {
        let first = ["com.apple.controlcenter", "com.apple.systemuiserver"]
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy != .regular || first.contains($0.bundleIdentifier ?? "") }
            .sorted { first.contains($0.bundleIdentifier ?? "") && !first.contains($1.bundleIdentifier ?? "") }
        for app in apps {
            let element = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(element, 0.2)
            var ref: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, "AXExtrasMenuBar" as CFString, &ref) == .success, let bar = ref, CFGetTypeID(bar) == AXUIElementGetTypeID() else { continue }
            for item in children(bar as! AXUIElement) {
                let name = [kAXIdentifierAttribute, kAXDescriptionAttribute, kAXTitleAttribute].compactMap { AppWindows.text(item, $0) }.joined(separator: " ").lowercased()
                if words.contains(where: name.contains) { return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success }
            }
        }
        return false
    }
}

@MainActor
enum NotificationTweaks {
    private static var timer: Timer?

    static func apply() {
        let on = ToolPrefs.shared.hideShortcutsBanners && Tools.running && AX.trusted
        if on, timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
                NotificationCenterUI.once { NotificationCenterUI.closeShortcutsBanners() }
            }
            timer?.tolerance = 0.3
        } else if !on {
            timer?.invalidate()
            timer = nil
        }
    }

    private static func access() -> Bool {
        PermissionAsk.accessibility("To reach Notification Center and the menu bar, Perch has to read and press their buttons, and macOS allows that only with Accessibility.")
    }

    static func clear() {
        guard access() else { return }
        NotificationCenterUI.queue.async {
            var closed = NotificationCenterUI.closeAll()
            // Older notifications are only there while Notification Center is open. The clock opens it.
            if NotificationCenterUI.pressMenuExtra(["clock"]) {
                usleep(700_000)
                closed += NotificationCenterUI.closeAll()
                _ = NotificationCenterUI.pressMenuExtra(["clock"])
            }
            let count = closed
            DispatchQueue.main.async {
                MainActor.assumeIsolated { Tweaks.say("bell.slash.fill", count == 0 ? "No notifications" : "Notifications cleared") }
            }
        }
    }

    static func pressTop() {
        guard access() else { return }
        NotificationCenterUI.queue.async {
            guard !NotificationCenterUI.pressTop() else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { Tweaks.say("bell.fill", "No notification to open") } }
        }
    }

    /// Opens a menu bar item, or the app when the item is not in the menu bar.
    private static func menuExtra(_ words: [String], app: String?, missing: String) {
        guard access() else { return }
        NotificationCenterUI.queue.async {
            guard !NotificationCenterUI.pressMenuExtra(words) else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if let app, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) {
                        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
                    } else {
                        Tweaks.say("menubar.rectangle", missing)
                    }
                }
            }
        }
    }

    static let commands: [QuickCommand] = [
        QuickCommand(id: "clearnotifications", title: "Clear Notifications", symbol: "bell.slash.fill", keywords: ["clear", "notifications", "dismiss", "banners"]) { NotificationTweaks.clear() },
        QuickCommand(id: "topnotification", title: "Click Top Notification", symbol: "bell.badge.fill", keywords: ["click", "open", "notification", "top", "latest"]) { NotificationTweaks.pressTop() },
        QuickCommand(id: "nowplayingmenu", title: "Show Now Playing", symbol: "play.circle.fill", keywords: ["now", "playing", "music", "menu", "bar"]) {
            NotificationTweaks.menuExtra(["now playing", "now-playing", "nowplaying"], app: nil, missing: "Now Playing is not in the menu bar")
        },
        QuickCommand(id: "passwordsmenu", title: "Show Passwords", symbol: "key.fill", keywords: ["passwords", "keychain", "menu", "bar"]) {
            NotificationTweaks.menuExtra(["password"], app: "com.apple.Passwords", missing: "Passwords is not in the menu bar")
        },
        QuickCommand(id: "weathermenu", title: "Show Weather", symbol: "cloud.sun.fill", keywords: ["weather", "forecast", "menu", "bar"]) {
            NotificationTweaks.menuExtra(["weather"], app: "com.apple.weather", missing: "Weather is not in the menu bar")
        },
    ]
}

// MARK: AirDrop and Downloads

@MainActor
final class DownloadTweaks {
    static let shared = DownloadTweaks()
    nonisolated static let archiveName = "Older Downloads"
    private var sources: [DispatchSourceFileSystemObject] = []
    private var known: [String: Set<String>] = [:]
    private var sweepTimer: Timer?
    private var pickTimer: Timer?
    private var arrivedAt: Date?
    private var finderAt: Date?
    private var beforeFinder: NSRunningApplication?

    private init() {}

    nonisolated static var downloads: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory() + "/Downloads")
    }

    nonisolated static var cloudDownloads: URL {
        URL(fileURLWithPath: NSHomeDirectory() + "/Library/Mobile Documents/com~apple~CloudDocs/Downloads")
    }

    private static var invites: URL { LayoutStore.directory.appendingPathComponent("Invites", isDirectory: true) }

    func apply() {
        let prefs = ToolPrefs.shared
        let running = Tools.running
        let watching = running && (prefs.airdropMove || prefs.airdropNoFinder || prefs.downloadsLowercase || prefs.icsAutoOpen)
        if watching, sources.isEmpty {
            watch()
            try? FileManager.default.removeItem(at: Self.invites)
        } else if !watching, !sources.isEmpty {
            sources.forEach { $0.cancel() }
            sources = []
            known = [:]
        }
        let sweeping = running && prefs.downloadsArchive
        if sweeping, sweepTimer == nil {
            sweepTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in MainActor.assumeIsolated { DownloadTweaks.shared.sweep() } }
            sweepTimer?.tolerance = 300
            sweep()
        } else if !sweeping {
            sweepTimer?.invalidate()
            sweepTimer = nil
        }
        FrontApp.shared.watch("airdropNoFinder", running && prefs.airdropNoFinder) { app, before in
            guard app.bundleIdentifier == FinderKeys.finder else { return }
            MainActor.assumeIsolated {
                let shared = DownloadTweaks.shared
                shared.finderAt = Date()
                shared.beforeFinder = before
                if let arrived = shared.arrivedAt, Date().timeIntervalSince(arrived) < 4 { shared.sendBack() }
            }
        }
        let picking = running && prefs.airdropTarget && !prefs.airdropDevice.isEmpty && AX.trusted
        if picking, pickTimer == nil {
            pickTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in MainActor.assumeIsolated { AirDropPicker.look() } }
            pickTimer?.tolerance = 0.3
        } else if !picking {
            pickTimer?.invalidate()
            pickTimer = nil
        }
    }

    // MARK: New files

    nonisolated private static func names(in folder: URL) -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
    }

    private func watch() {
        for folder in [Self.downloads, Self.cloudDownloads] {
            let descriptor = open(folder.path, O_EVTONLY)
            guard descriptor >= 0 else { continue }
            known[folder.path] = Self.names(in: folder)
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
            source.setEventHandler { MainActor.assumeIsolated { DownloadTweaks.shared.changed(folder) } }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            sources.append(source)
        }
    }

    private func changed(_ folder: URL) {
        let now = Self.names(in: folder)
        let added = now.subtracting(known[folder.path] ?? [])
        known[folder.path] = now
        let partial: Set<String> = ["download", "crdownload", "part", "partial", "opdownload"]
        for name in added where !name.hasPrefix(".") {
            let url = folder.appendingPathComponent(name)
            guard !partial.contains(url.pathExtension.lowercased()) else { continue }
            // A file still being written is looked at once its size holds still.
            settle(url) { DownloadTweaks.shared.arrived(url, in: folder) }
        }
    }

    nonisolated private static func size(_ url: URL) -> Int {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? -1
    }

    private func settle(_ url: URL, tries: Int = 0, _ then: @escaping @MainActor () -> Void) {
        let size = Self.size(url)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            MainActor.assumeIsolated {
                guard FileManager.default.fileExists(atPath: url.path) else { return }
                if Self.size(url) == size || tries >= 30 { then() } else { DownloadTweaks.shared.settle(url, tries: tries + 1, then) }
            }
        }
    }

    private func arrived(_ url: URL, in folder: URL) {
        let prefs = ToolPrefs.shared
        var url = url
        if prefs.downloadsLowercase, let lower = lowercase(url, in: folder) { url = lower }
        // The rest is for the Mac's own Downloads folder.
        guard folder.standardizedFileURL == Self.downloads.standardizedFileURL else { return }
        if Self.fromAirDrop(url) {
            arrivedAt = Date()
            if prefs.airdropNoFinder, let at = finderAt, Date().timeIntervalSince(at) < 4 { sendBack() }
            let path = (prefs.airdropFolder as NSString).expandingTildeInPath
            if prefs.airdropMove, !path.isEmpty, FileManager.default.fileExists(atPath: path) {
                let target = URL(fileURLWithPath: path, isDirectory: true).appendingPathComponent(url.lastPathComponent)
                try? FileManager.default.moveItem(at: url, to: FinderExtras.free(target))
            }
            return
        }
        if prefs.icsAutoOpen, url.pathExtension.lowercased() == "ics" { openInvite(url, strip: prefs.icsStripAlarms) }
    }

    /// AirDrop marks what it delivers with its own name in the quarantine note.
    nonisolated static func fromAirDrop(_ url: URL) -> Bool {
        let name = "com.apple.quarantine"
        let length = getxattr(url.path, name, nil, 0, 0, 0)
        guard length > 0 else { return false }
        var bytes = [UInt8](repeating: 0, count: length)
        guard getxattr(url.path, name, &bytes, length, 0, 0) == length else { return false }
        let fields = String(decoding: bytes, as: UTF8.self).split(separator: ";", omittingEmptySubsequences: false)
        guard fields.count > 2 else { return false }
        let agent = fields[2].lowercased()
        return agent.contains("sharingd") || agent.contains("airdrop")
    }

    /// Finder came forward for an AirDrop delivery: the app in front before gets it back.
    private func sendBack() {
        arrivedAt = nil
        finderAt = nil
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == FinderKeys.finder, let app = beforeFinder, !app.isTerminated else { return }
        app.activate()
    }

    /// "Photo.JPG" becomes "Photo.jpg". Through a hidden name first, since most disks ignore case.
    private func lowercase(_ url: URL, in folder: URL) -> URL? {
        let ext = url.pathExtension
        guard !ext.isEmpty, ext != ext.lowercased() else { return nil }
        let target = url.deletingPathExtension().appendingPathExtension(ext.lowercased())
        let hidden = folder.appendingPathComponent(".perch-" + UUID().uuidString)
        guard (try? FileManager.default.moveItem(at: url, to: hidden)) != nil else { return nil }
        guard (try? FileManager.default.moveItem(at: hidden, to: target)) != nil else {
            try? FileManager.default.moveItem(at: hidden, to: url)
            return nil
        }
        known[folder.path]?.insert(target.lastPathComponent)
        return target
    }

    /// Calendar gets a copy, without its alarms when asked; the download goes to the Trash.
    private func openInvite(_ url: URL, strip: Bool) {
        guard let calendar = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal"), let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        try? FileManager.default.createDirectory(at: Self.invites, withIntermediateDirectories: true)
        let copy = FinderExtras.free(Self.invites.appendingPathComponent(url.lastPathComponent))
        guard (try? (strip ? Self.withoutAlarms(text) : text).write(to: copy, atomically: true, encoding: .utf8)) != nil else { return }
        NSWorkspace.shared.open([copy], withApplicationAt: calendar, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
        try? FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    nonisolated static func withoutAlarms(_ text: String) -> String {
        // Invites end their lines with CR LF, which Swift counts as one character.
        let newline = text.contains("\r\n") ? "\r\n" : "\n"
        var kept: [String] = []
        var alarm = false
        for line in text.components(separatedBy: newline) {
            let bare = line.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if bare == "BEGIN:VALARM" {
                alarm = true
            } else if alarm {
                if bare == "END:VALARM" { alarm = false }
            } else {
                kept.append(line)
            }
        }
        return kept.joined(separator: newline)
    }

    // MARK: Old downloads

    /// Once a day, items added to Downloads more than the days set ago go into a folder there.
    private func sweep() {
        let last = UserDefaults.standard.double(forKey: "files.downloadsSwept")
        guard Date().timeIntervalSince1970 - last > 20 * 3600 else { return }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "files.downloadsSwept")
        let days = max(1, ToolPrefs.shared.downloadsDays)
        DispatchQueue.global(qos: .utility).async {
            let folder = Self.downloads
            let limit = Date().addingTimeInterval(-days * 86400)
            let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.addedToDirectoryDateKey], options: [.skipsHiddenFiles])) ?? []
            let old = items.filter { item in
                guard item.lastPathComponent != Self.archiveName, !item.pathExtension.lowercased().hasSuffix("download") else { return false }
                return ((try? item.resourceValues(forKeys: [.addedToDirectoryDateKey]).addedToDirectoryDate) ?? Date()) < limit
            }
            guard !old.isEmpty else { return }
            let target = folder.appendingPathComponent(Self.archiveName, isDirectory: true)
            try? FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            for item in old {
                try? FileManager.default.moveItem(at: item, to: FinderExtras.free(target.appendingPathComponent(item.lastPathComponent)))
            }
        }
    }
}

/// Presses the chosen device in the AirDrop window as soon as it shows. Experimental: the window
/// is the system's own and changes with macOS updates.
enum AirDropPicker {
    private static let queue = DispatchQueue(label: "perch.airdrop", qos: .utility)
    nonisolated(unsafe) private static var pressed = Set<CGWindowID>()
    private static let gate = NSLock()
    nonisolated(unsafe) private static var busy = false
    /// The processes that show the AirDrop window, by the names macOS gives them.
    private static let owners: Set<String> = ["sharingd", "SharingUIService", "AirDrop"]

    @MainActor
    static func look() {
        let device = ToolPrefs.shared.airdropDevice.trimmingCharacters(in: .whitespaces).lowercased()
        guard !device.isEmpty else { return }
        let free = gate.withLock { () -> Bool in
            if busy { return false }
            busy = true
            return true
        }
        guard free else { return }
        queue.async {
            pick(device)
            gate.withLock { busy = false }
        }
    }

    private static func pick(_ device: String) {
        let raw = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let windows = raw.filter { info in
            let owner = info[kCGWindowOwnerName as String] as? String ?? ""
            let name = info[kCGWindowName as String] as? String ?? ""
            return owners.contains(owner) || name.localizedCaseInsensitiveContains("airdrop")
        }
        let showing = Set(windows.compactMap { $0[kCGWindowNumber as String] as? CGWindowID })
        pressed.formIntersection(showing)
        for info in windows {
            guard let number = info[kCGWindowNumber as String] as? CGWindowID, !pressed.contains(number), let pid = info[kCGWindowOwnerPID as String] as? pid_t else { continue }
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.3)
            for window in AppWindows.list(pid) {
                if let button = find(device, in: window, depth: 0) {
                    AXUIElementPerformAction(button, kAXPressAction as CFString)
                    pressed.insert(number)
                    return
                }
            }
        }
    }

    private static func find(_ device: String, in element: AXUIElement, depth: Int) -> AXUIElement? {
        guard depth < 10 else { return nil }
        for child in NotificationCenterUI.children(element) {
            let name = [kAXTitleAttribute, kAXDescriptionAttribute].compactMap { AppWindows.text(child, $0) }.joined(separator: " ").lowercased()
            if name.contains(device), NotificationCenterUI.actions(child).contains(kAXPressAction) { return child }
            if let found = find(device, in: child, depth: depth + 1) { return found }
        }
        return nil
    }
}

// MARK: The system's own switches

/// Switches of macOS that have no setting an app may change: some are reached through the
/// system's libraries, looked up by name, and are experimental.
enum SystemSwitch {
    private static func client(_ names: [String]) -> NSObject? {
        dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)
        for name in names {
            if let kind = NSClassFromString(name) as? NSObject.Type { return kind.init() }
        }
        return nil
    }

    // Night Shift
    static var nightShift: Bool? {
        guard let client = client(["CBBlueLightClient"]) else { return nil }
        let selector = NSSelectorFromString("getBlueLightStatus:")
        guard client.responds(to: selector), let method = client.method(for: selector) else { return nil }
        typealias Read = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer) -> Bool
        let status = UnsafeMutableRawPointer.allocate(byteCount: 64, alignment: 8)
        defer { status.deallocate() }
        status.initializeMemory(as: UInt8.self, repeating: 0, count: 64)
        guard unsafeBitCast(method, to: Read.self)(client, selector, status) else { return nil }
        // The status starts with two flags: active now, and switched on.
        return status.load(fromByteOffset: 1, as: Bool.self)
    }

    static func setNightShift(_ on: Bool) -> Bool {
        guard let client = client(["CBBlueLightClient"]) else { return false }
        return send(client, "setEnabled:", on)
    }

    // True Tone
    static var trueTone: Bool? {
        guard let client = client(["CBTrueToneClient", "CBAdaptationClient"]) else { return nil }
        for name in ["enabled", "getEnabled"] {
            let selector = NSSelectorFromString(name)
            guard client.responds(to: selector), let method = client.method(for: selector) else { continue }
            typealias Read = @convention(c) (AnyObject, Selector) -> Bool
            return unsafeBitCast(method, to: Read.self)(client, selector)
        }
        return nil
    }

    static func setTrueTone(_ on: Bool) -> Bool {
        guard let client = client(["CBTrueToneClient", "CBAdaptationClient"]) else { return false }
        return send(client, "setEnabled:", on)
    }

    private static func send(_ client: NSObject, _ name: String, _ value: Bool) -> Bool {
        let selector = NSSelectorFromString(name)
        guard client.responds(to: selector), let method = client.method(for: selector) else { return false }
        typealias Write = @convention(c) (AnyObject, Selector, Bool) -> Bool
        return unsafeBitCast(method, to: Write.self)(client, selector, value)
    }

    // Grayscale
    private static let access = dlopen("/System/Library/PrivateFrameworks/UniversalAccess.framework/UniversalAccess", RTLD_LAZY)

    static var grayscale: Bool? {
        guard let access, let symbol = dlsym(access, "UAGrayscaleIsEnabled") else { return nil }
        typealias Read = @convention(c) () -> Bool
        return unsafeBitCast(symbol, to: Read.self)()
    }

    static func setGrayscale(_ on: Bool) -> Bool {
        guard let access, let symbol = dlsym(access, "UAGrayscaleSetEnabled") else { return false }
        typealias Write = @convention(c) (Bool) -> Void
        unsafeBitCast(symbol, to: Write.self)(on)
        return true
    }

    // Hot corners
    static let cornerKeys = ["wvous-tl-corner", "wvous-tr-corner", "wvous-bl-corner", "wvous-br-corner"]

    static var corners: Bool {
        cornerKeys.contains { (DefaultsKeeper.read("com.apple.dock", $0) as? Int ?? 0) > 1 }
    }

    /// Off keeps what each corner did, for when they are turned on again.
    static func setCorners(_ on: Bool) -> Bool {
        if on {
            guard let saved = UserDefaults.standard.dictionary(forKey: "system.savedCorners") as? [String: Int], !saved.isEmpty else { return false }
            for (key, value) in saved { runProcess("/usr/bin/defaults", ["write", "com.apple.dock", key, "-int", String(value)]) }
            UserDefaults.standard.removeObject(forKey: "system.savedCorners")
        } else {
            var saved: [String: Int] = [:]
            for key in cornerKeys {
                if let value = DefaultsKeeper.read("com.apple.dock", key) as? Int, value > 1 { saved[key] = value }
            }
            guard !saved.isEmpty else { return false }
            UserDefaults.standard.set(saved, forKey: "system.savedCorners")
            for key in saved.keys { runProcess("/usr/bin/defaults", ["write", "com.apple.dock", key, "-int", "1"]) }
        }
        runProcess("/usr/bin/killall", ["Dock"])
        return true
    }

    // The menu bar, hidden until the pointer reaches the top
    static var menuBarHidden: Bool { DefaultsKeeper.read("NSGlobalDomain", "_HIHideMenuBar") as? Bool ?? false }

    static func setMenuBarHidden(_ on: Bool) -> Bool {
        guard runProcess("/usr/bin/defaults", ["write", "NSGlobalDomain", "_HIHideMenuBar", "-bool", on ? "true" : "false"]).status == 0 else { return false }
        DistributedNotificationCenter.default().postNotificationName(.init("AppleInterfaceMenuBarHidingChangedNotification"), object: nil, userInfo: nil, deliverImmediately: true)
        return true
    }

    // F1, F2… as standard function keys
    static var functionKeys: Bool { DefaultsKeeper.read("NSGlobalDomain", "com.apple.keyboard.fnState") as? Bool ?? false }

    static func setFunctionKeys(_ on: Bool) -> Bool {
        guard runProcess("/usr/bin/defaults", ["write", "NSGlobalDomain", "com.apple.keyboard.fnState", "-bool", on ? "true" : "false"]).status == 0 else { return false }
        // The setting is read at login. The keyboard driver is told now.
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"))
        guard service != 0 else { return true }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connection) == KERN_SUCCESS else { return true }
        defer { IOServiceClose(connection) }
        var mode: UInt32 = on ? 1 : 0
        IOHIDSetParameter(connection, "HIDFKeyMode" as CFString, &mode, IOByteCount(MemoryLayout<UInt32>.size))
        return true
    }

    // Widgets on the desktop
    static var widgets: Bool { !(DefaultsKeeper.read("com.apple.WindowManager", "StandardHideWidgets") as? Bool ?? false) }

    static func setWidgets(_ on: Bool) -> Bool {
        var done = true
        for key in ["StandardHideWidgets", "StageManagerHideWidgets"] {
            done = runProcess("/usr/bin/defaults", ["write", "com.apple.WindowManager", key, "-bool", on ? "false" : "true"]).status == 0 && done
        }
        return done
    }
}

/// The system's switches as toggles: in the launcher and in the Quick Toggles tile.
@MainActor
final class SystemToggles: ObservableObject {
    static let shared = SystemToggles()
    nonisolated static let ids = ["nightShift", "trueTone", "grayscale", "corners", "menuBar", "fnKeys", "widgets"]
    @Published private(set) var states: [String: Bool] = [:]

    private init() {}

    static func title(_ id: String) -> String {
        ["nightShift": "Night Shift", "trueTone": "True Tone", "grayscale": "Grayscale", "corners": "Hot Corners", "menuBar": "Hide the Menu Bar", "fnKeys": "Standard Function Keys", "widgets": "Desktop Widgets"][id] ?? id
    }

    static func symbol(_ id: String) -> String {
        ["nightShift": "sunset.fill", "trueTone": "sun.max.fill", "grayscale": "camera.filters", "corners": "rectangle.dashed", "menuBar": "menubar.rectangle", "fnKeys": "fn", "widgets": "square.grid.2x2.fill"][id] ?? "circle"
    }

    nonisolated private static func state(_ id: String) -> Bool? {
        switch id {
        case "nightShift": return SystemSwitch.nightShift
        case "trueTone": return SystemSwitch.trueTone
        case "grayscale": return SystemSwitch.grayscale
        case "corners": return SystemSwitch.corners
        case "menuBar": return SystemSwitch.menuBarHidden
        case "fnKeys": return SystemSwitch.functionKeys
        case "widgets": return SystemSwitch.widgets
        default: return nil
        }
    }

    nonisolated private static func set(_ id: String, _ on: Bool) -> Bool {
        switch id {
        case "nightShift": return SystemSwitch.setNightShift(on)
        case "trueTone": return SystemSwitch.setTrueTone(on)
        case "grayscale": return SystemSwitch.setGrayscale(on)
        case "corners": return SystemSwitch.setCorners(on)
        case "menuBar": return SystemSwitch.setMenuBarHidden(on)
        case "fnKeys": return SystemSwitch.setFunctionKeys(on)
        case "widgets": return SystemSwitch.setWidgets(on)
        default: return false
        }
    }

    func on(_ id: String) -> Bool { states[id] ?? false }

    func read() {
        DispatchQueue.global(qos: .userInitiated).async {
            var made: [String: Bool] = [:]
            for id in Self.ids { made[id] = Self.state(id) ?? false }
            let found = made
            DispatchQueue.main.async { MainActor.assumeIsolated { SystemToggles.shared.states = found } }
        }
    }

    func flip(_ id: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            guard let now = Self.state(id) else {
                DispatchQueue.main.async { MainActor.assumeIsolated { Tweaks.say(SystemToggles.symbol(id), SystemToggles.title(id) + " is not available on this Mac") } }
                return
            }
            let done = Self.set(id, !now)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if done {
                        Tweaks.say(SystemToggles.symbol(id), SystemToggles.title(id) + (now ? " off" : " on"))
                    } else {
                        Tweaks.say("exclamationmark.triangle.fill", "Could not change " + SystemToggles.title(id))
                    }
                    SystemToggles.shared.read()
                }
            }
        }
    }
}

@MainActor
enum SystemTweaks {
    static func apply() {
        let prefs = ToolPrefs.shared
        let running = Tools.running
        if prefs.accentColors, running {
            DefaultsKeeper.hold("tweak.accent", domain: "NSGlobalDomain", key: "NSColorSimulateHardwareAccent", .bool(true))
            DefaultsKeeper.hold("tweak.accentSet", domain: "NSGlobalDomain", key: "NSColorSimulatedHardwareEnclosureNumber", .int(prefs.accentSet))
        } else {
            DefaultsKeeper.release("tweak.accent")
            DefaultsKeeper.release("tweak.accentSet")
        }
        if prefs.noTextClippings, running {
            DefaultsKeeper.hold("tweak.textClippings", domain: "NSGlobalDomain", key: "NSDragAndDropTextDelay", .int(-1))
        } else {
            DefaultsKeeper.release("tweak.textClippings")
        }
    }

    private static func settings(_ anchor: String) {
        if let url = URL(string: "x-apple.systempreferences:" + anchor) { NSWorkspace.shared.open(url) }
    }

    static var commands: [QuickCommand] {
        let toggles = SystemToggles.ids.map { id in
            QuickCommand(id: "toggle." + id, title: "Turn " + SystemToggles.title(id) + " On or Off", symbol: SystemToggles.symbol(id), keywords: ["toggle", "switch"] + SystemToggles.title(id).lowercased().split(separator: " ").map(String.init)) {
                SystemToggles.shared.flip(id)
            }
        }
        return toggles + [
            QuickCommand(id: "flushdns", title: "Flush DNS Cache", symbol: "network", keywords: ["flush", "dns", "cache", "network", "reset"]) {
                TweakScript.run("do shell script \"/usr/bin/dscacheutil -flushcache; /usr/bin/killall -HUP mDNSResponder\" with administrator privileges") { answer in
                    if answer != nil { Tweaks.say("network", "DNS cache flushed") }
                }
            },
            QuickCommand(id: "hidemyemail", title: "Hide My Email Settings", symbol: "envelope.badge.shield.half.filled", keywords: ["hide", "my", "email", "icloud", "settings"]) { settings("com.apple.systempreferences.AppleIDSettings:icloud") },
            QuickCommand(id: "privaterelay", title: "Private Relay Settings", symbol: "network.badge.shield.half.filled", keywords: ["private", "relay", "icloud", "settings"]) { settings("com.apple.systempreferences.AppleIDSettings:icloud") },
            QuickCommand(id: "vpnsettings", title: "VPN and Filters Settings", symbol: "lock.shield.fill", keywords: ["vpn", "filters", "network", "settings"]) { settings("com.apple.NetworkExtensionSettingsUI.NESettingsUIExtension") },
        ]
    }
}

// MARK: Apple's apps

final class AppleAppTweaks: @unchecked Sendable {
    static let shared = AppleAppTweaks()
    private let lock = NSLock()
    private var deleteNav = false
    private var back = CGKeyCode(kVK_ANSI_LeftBracket)
    private var forward = CGKeyCode(kVK_ANSI_RightBracket)
    private var tap: KeyTap?
    // The tap's thread only.
    private var keptUp = false

    private init() {}

    @MainActor
    func apply() {
        let prefs = ToolPrefs.shared
        let running = Tools.running
        let nav = prefs.safariDeleteNav && running && AX.trusted
        let left = CGKeyCode(KeyNames.code(for: "[") ?? UInt32(kVK_ANSI_LeftBracket))
        let right = CGKeyCode(KeyNames.code(for: "]") ?? UInt32(kVK_ANSI_RightBracket))
        lock.withLock {
            deleteNav = nav
            back = left
            forward = right
        }
        if nav {
            if tap == nil { tap = KeyTap(name: "perch.safari", events: [.keyDown, .keyUp]) { [unowned self] type, event in self.handle(type, event) } }
            tap?.start()
        } else {
            tap?.stop()
            tap = nil
        }
        if prefs.textEditBlank, running {
            DefaultsKeeper.hold("tweak.textEditBlank", domain: "com.apple.TextEdit", key: "NSShowAppCentricOpenPanelInsteadOfUntitledFile", .bool(false))
        } else {
            DefaultsKeeper.release("tweak.textEditBlank")
        }
        let language = prefs.mapsLanguageCode.trimmingCharacters(in: .whitespaces)
        if prefs.mapsLanguage, running, !language.isEmpty {
            DefaultsKeeper.hold("tweak.mapsLanguage", domain: "com.apple.Maps", key: "AppleLanguages", .strings([language]))
        } else {
            DefaultsKeeper.release("tweak.mapsLanguage")
        }
    }

    /// Delete goes back a page in Safari, ⇧Delete forward, unless a field has the focus.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if Synthetic.isOurs(event) { return false }
        guard event.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_Delete) else { return false }
        if type == .keyUp {
            defer { keptUp = false }
            return keptUp
        }
        let (on, left, right) = lock.withLock { (deleteNav, back, forward) }
        guard on, FrontApp.shared.is_("com.apple.Safari") else { return false }
        let mods = event.flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift])
        guard mods.isEmpty || mods == .maskShift else { return false }
        guard !FocusCheck.dragging, !FocusCheck.typing(), !FocusCheck.panelInFront(FrontApp.shared.pid) else { return false }
        keptUp = true
        if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
            Synthetic.press(mods.isEmpty ? left : right, flags: .maskCommand)
        }
        return true
    }

    static let commands: [QuickCommand] = [
        QuickCommand(id: "maillink", title: "Copy Mail Message Link", symbol: "envelope.fill", keywords: ["copy", "mail", "message", "link", "email"]) { AppleAppTweaks.copyMailLink() },
        QuickCommand(id: "noteslink", title: "Copy Notes Link", symbol: "note.text", keywords: ["copy", "notes", "note", "link"]) { AppleAppTweaks.copyNotesLink() },
    ]

    @MainActor
    private static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    @MainActor
    static func copyMailLink() {
        let script = "tell application \"Mail\"\nset picked to selection\nif picked is {} then return \"\"\nreturn message id of item 1 of picked\nend tell"
        TweakScript.run(script, failure: "Could not reach Mail") { answer in
            guard let id = answer?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty else {
                Tweaks.say("envelope", "No message selected in Mail")
                return
            }
            let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
            copy("message://%3C" + encoded + "%3E")
            Tweaks.say("envelope.fill", "Copied the message link")
        }
    }

    /// Notes has its own Copy Link in its menus; it is found and pressed.
    @MainActor
    static func copyNotesLink() {
        guard let notes = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Notes").first else {
            Tweaks.say("note.text", "Notes is not open")
            return
        }
        guard PermissionAsk.accessibility("To press Copy Link in Notes, Perch has to read its menus, and macOS allows that only with Accessibility.") else { return }
        let pid = notes.processIdentifier
        DispatchQueue.global(qos: .userInitiated).async {
            let entry = MenuScanner.scan(pid: pid).first { $0.title.hasPrefix("Copy Link") }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let entry else {
                        Tweaks.say("note.text", "No note selected in Notes")
                        return
                    }
                    MenuScanner.press(entry)
                    Tweaks.say("note.text", "Copied the note link")
                }
            }
        }
    }
}
