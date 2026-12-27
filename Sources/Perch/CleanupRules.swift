import AppKit

// The cleanup as data: one rule for each kind of thing that piles up. Each rule says what it is,
// whether its rows may start ticked, what it needs, and how its rows are found. The scanner in
// CleanupScan.swift runs them; nothing here moves a file.
//
// Removing unused language files from apps is left out on purpose. Every app is signed, changing
// anything inside a signed .app breaks its signature, and macOS may then refuse to open the app.

/// What a rule gets: where to look, the installed apps, and the scan, to stop when it is cancelled.
struct CleanupPass: Sendable {
    let context: CleanupContext
    let apps: AppIndex
    let run: CleanupRun

    /// For the long walks, which ask now and then whether to stop.
    var stop: @Sendable () -> Bool {
        let run = run
        return { run.cancelled }
    }
}

struct CleanupRule: Identifiable, Sendable {
    let id: CleanupCategory
    let explanation: String
    /// Whether its rows may start ticked. Even then only a certain row is.
    var ticked = false
    var fullDiskAccess = false
    var admin = false
    /// Runs a command that acts on the whole Mac (brew, tmutil), so a check on a made-up home leaves it out.
    var thisMacOnly = false
    let find: @Sendable (CleanupPass) -> [CleanupItem]

    var title: String { id.title }
}

enum CleanupRules {
    static let all: [CleanupRule] = [
        CleanupRule(id: .appCaches, explanation: "Files apps keep so they start faster. Apps make them again by themselves.", ticked: true, find: { appCaches($0) }),
        CleanupRule(id: .systemCaches, explanation: "The caches of macOS itself.", admin: true, find: { admin($0, $0.context.system("Library/Caches"), "System caches", .systemCaches) }),
        CleanupRule(id: .appLogs, explanation: "What apps wrote down while they ran.", ticked: true, find: { appLogs($0) }),
        CleanupRule(id: .crashReports, explanation: "Reports of apps that quit unexpectedly, older than a week.", ticked: true, find: { crashReports($0) }),
        CleanupRule(id: .systemLogs, explanation: "The logs of macOS itself.", admin: true, find: { systemLogs($0) }),
        CleanupRule(id: .brokenSettings, explanation: "Settings files that can no longer be read.", find: { brokenSettings($0) }),
        CleanupRule(id: .brokenStartup, explanation: "Items that start at login a program that is gone.", find: { brokenStartup($0) }),
        CleanupRule(id: .leftovers, explanation: "Data of apps that are no longer installed.", find: { AppLeftovers.orphans($0) }),
        CleanupRule(id: .xcode, explanation: "Build files, simulator caches, device files and archives.", ticked: true, find: { xcode($0) }),
        CleanupRule(id: .developer, explanation: "Packages that npm, Yarn, pnpm, pip, Cargo, Gradle, CocoaPods and Go downloaded.", find: { developer($0) }),
        CleanupRule(id: .homebrew, explanation: "Downloads and old versions Homebrew no longer needs.", thisMacOnly: true, find: { homebrew($0) }),
        CleanupRule(id: .backups, explanation: "Backups of iPhones and iPads made on this Mac.", fullDiskAccess: true, find: { backups($0) }),
        CleanupRule(id: .iosUpdates, explanation: "iOS updates downloaded for a device and already installed.", ticked: true, find: { iosUpdates($0) }),
        CleanupRule(id: .mailDownloads, explanation: "Attachments opened from Mail.", fullDiskAccess: true, find: { mailDownloads($0) }),
        CleanupRule(id: .installers, explanation: "Disk images, packages and archives downloaded more than 30 days ago.", find: { installers($0) }),
        CleanupRule(id: .trash, explanation: "What is in the Trash.", find: { trash($0) }),
        CleanupRule(id: .purgeable, explanation: "Room macOS holds for local Time Machine snapshots and gives back when it is needed.", thisMacOnly: true, find: { purgeable($0) }),
    ]

    static func rule(_ id: CleanupCategory) -> CleanupRule? { all.first { $0.id == id } }

    /// Rows smaller than this are not worth a line among the caches and logs.
    static let small: Int64 = 1_000_000

    // MARK: Caches and logs

    /// Folders in Caches that another rule counts.
    private static let countedElsewhere: Set<String> = ["homebrew", "yarn", "pip", "cocoapods", "go-build"]

    /// Folders that some tools keep among their caches though nothing makes them again by itself.
    private static let precious = [
        ("virtualenvs", "Holds the Python environments of your projects"),
        ("LocalHistory", "Holds the local history of your projects"),
        ("renv", "Holds the R packages your projects link to"),
        ("location_data", "Holds what your Deno programs saved"),
    ]
    /// Caches of whole programs that come back only when somebody has the tool install them again.
    private static let installed: Set<String> = ["ms-playwright", "cypress"]

    /// Why a folder in Caches is more than a cache, or nil when it is only that. pypoetry has its
    /// environments right inside it and Deno what programs saved, JetBrains its history in a folder for
    /// each version, and R its packages in a folder named R.
    static func beyondCache(_ url: URL) -> String? {
        if installed.contains(url.lastPathComponent.lowercased()) { return "Its tool has to be told to download these again" }
        guard CleanupFiles.isFolder(url) else { return nil }
        for folder in [url] + CleanupFiles.children(url).filter(CleanupFiles.isFolder) {
            for (name, reason) in precious where CleanupFiles.exists(folder.appendingPathComponent(name)) { return reason }
        }
        return nil
    }

    static func appCaches(_ pass: CleanupPass) -> [CleanupItem] {
        let context = pass.context
        // iCloud's own process keeps the CloudKit cache open the whole time it runs.
        let iCloudBusy = context.real && runProcess("/usr/bin/pgrep", ["-x", "cloudd"]).status != 1
        var out: [CleanupItem] = []
        for url in CleanupFiles.children(context.library("Caches")) {
            if pass.run.cancelled { break }
            let name = url.lastPathComponent
            guard !countedElsewhere.contains(name.lowercased()), usable(url, context) else { continue }
            // The cache of an app that is gone is a leftover, and counted there.
            if AppLeftovers.orphanID(name, in: "Caches", apps: pass.apps) != nil, AppLeftovers.settled(CleanupFiles.lastChange(url)) { continue }
            let bytes = DiskSize.of(url, stop: pass.stop)
            guard bytes >= small else { continue }
            let owner = pass.apps.owner(ofFolder: name)
            var item = CleanupItem(url, title: owner?.name ?? named(name), detail: context.shows(url), bytes: bytes, chosen: true, confidence: .certain, category: .appCaches)
            item.empties = CleanupFiles.isFolder(url)
            item.ownerApp = owner?.name
            item.ownerID = owner?.bundleID ?? (AppLeftovers.bundleLike(name) ? name : nil)
            item.ownerURL = owner?.url
            if let more = beyondCache(url) {
                item.confidence = .unsure
                item.reason = more
                item.chosen = false
            }
            if name == "CloudKit", iCloudBusy {
                item.locked = "Skipped while iCloud is using it"
            } else if let user = context.user(of: name, ownerID: owner?.bundleID) {
                item.locked = "Skipped while " + user.name + " is open"
            }
            if item.locked != nil { item.chosen = false }
            out.append(item)
        }
        return out
    }

    static func appLogs(_ pass: CleanupPass) -> [CleanupItem] {
        let context = pass.context
        var out: [CleanupItem] = []
        for url in CleanupFiles.children(context.library("Logs")) where url.lastPathComponent != "DiagnosticReports" {
            if pass.run.cancelled { break }
            guard usable(url, context) else { continue }
            let bytes = DiskSize.of(url, stop: pass.stop)
            guard bytes >= small else { continue }
            let owner = pass.apps.owner(ofFolder: url.lastPathComponent)
            var item = CleanupItem(url, title: owner?.name ?? named(url.lastPathComponent), detail: context.shows(url), bytes: bytes, chosen: true, confidence: .certain, category: .appLogs)
            item.empties = CleanupFiles.isFolder(url)
            item.ownerApp = owner?.name
            item.ownerURL = owner?.url
            out.append(item)
        }
        return out
    }

    static func crashReports(_ pass: CleanupPass) -> [CleanupItem] {
        let context = pass.context
        let folder = context.library("Logs/DiagnosticReports")
        let old = CleanupFiles.children(folder).filter { url in
            AppLeftovers.crashKinds.contains(url.pathExtension.lowercased()) && !CleanupFiles.isFolder(url) && !context.skips(url)
                && (CleanupFiles.modified(url).map { Date().timeIntervalSince($0) > 7 * 86_400 } ?? false)
        }
        guard !old.isEmpty else { return [] }
        var item = CleanupItem(
            folder, title: "Crash reports", detail: String(old.count) + (old.count == 1 ? " report" : " reports"),
            bytes: old.reduce(Int64(0)) { $0 + DiskSize.of($1) }, chosen: true, confidence: .certain, category: .crashReports
        )
        item.members = old
        return [item]
    }

    static func systemLogs(_ pass: CleanupPass) -> [CleanupItem] {
        admin(pass, pass.context.system("private/var/log"), "System logs", .systemLogs)
            + admin(pass, pass.context.system("Library/Logs"), "Logs of system services", .systemLogs)
    }

    // MARK: Broken files

    static func brokenSettings(_ pass: CleanupPass) -> [CleanupItem] {
        let context = pass.context
        var out: [CleanupItem] = []
        for url in CleanupFiles.children(context.library("Preferences")) where url.pathExtension == "plist" && !CleanupFiles.isFolder(url) {
            guard usable(url, context), let data = try? Data(contentsOf: url) else { continue }
            guard (try? PropertyListSerialization.propertyList(from: data, format: nil)) == nil else { continue }
            out.append(CleanupItem(
                url, title: url.deletingPathExtension().lastPathComponent, detail: context.shows(url), bytes: DiskSize.of(url),
                chosen: false, confidence: .likely, category: .brokenSettings, reason: "This settings file can't be read."
            ))
        }
        return out
    }

    static func brokenStartup(_ pass: CleanupPass) -> [CleanupItem] {
        let context = pass.context
        var out: [CleanupItem] = []
        for url in CleanupFiles.children(context.library("LaunchAgents")) where url.pathExtension == "plist" {
            guard usable(url, context), let plist = CleanupFiles.plist(url), let program = AppLeftovers.program(plist), program.hasPrefix("/") else { continue }
            // A program on a disk that is not connected now is not gone.
            let parts = program.split(separator: "/")
            if parts.first == "Volumes", parts.count > 1, !CleanupFiles.exists(URL(fileURLWithPath: "/Volumes/" + parts[1])) { continue }
            guard !FileManager.default.fileExists(atPath: program) else { continue }
            out.append(CleanupItem(
                url, title: plist["Label"] as? String ?? url.deletingPathExtension().lastPathComponent,
                detail: context.shows(URL(fileURLWithPath: program)), bytes: DiskSize.of(url),
                chosen: false, confidence: .likely, category: .brokenStartup, reason: "The program it starts is gone"
            ))
        }
        return out
    }

    // MARK: Developer tools

    /// What Xcode keeps, seen from the user's Library.
    static let xcodePlaces: [(path: String, title: String, confidence: Confidence, reason: String?)] = [
        ("Developer/Xcode/DerivedData", "Xcode build files", .certain, nil),
        ("Developer/CoreSimulator/Caches", "Simulator caches", .certain, nil),
        ("Developer/Xcode/iOS DeviceSupport", "Device support files", .likely, "Xcode copies these again from a device"),
        ("Developer/Xcode/Archives", "Xcode archives", .unsure, "Builds you archived"),
    ]

    static func xcode(_ pass: CleanupPass) -> [CleanupItem] {
        var out = xcodePlaces.compactMap { path, title, confidence, reason in
            folder(pass, pass.context.library(path), title, .xcode, confidence: confidence, reason: reason)
        }
        if pass.context.real, let simulators = simulators(pass) { out.append(simulators) }
        return out
    }

    /// Simulators whose runtime is gone. simctl removes them itself, so this is a button.
    private static func simulators(_ pass: CleanupPass) -> CleanupItem? {
        let devices = pass.context.library("Developer/CoreSimulator/Devices")
        guard CleanupFiles.exists(devices), CleanupFiles.exists(URL(fileURLWithPath: "/Library/Developer/PrivateFrameworks/CoreSimulator.framework")) else { return nil }
        let result = runProcess("/usr/bin/xcrun", ["simctl", "list", "-j", "devices", "unavailable"])
        guard result.status == 0, let data = result.output.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let groups = root["devices"] as? [String: [[String: Any]]] else { return nil }
        let ids = groups.values.flatMap { $0 }.compactMap { $0["udid"] as? String }
        guard !ids.isEmpty else { return nil }
        var item = CleanupItem(
            devices, title: "Unavailable simulators", detail: String(ids.count) + (ids.count == 1 ? " simulator" : " simulators"),
            bytes: ids.reduce(Int64(0)) { $0 + DiskSize.of(devices.appendingPathComponent($1), stop: pass.stop) },
            chosen: false, confidence: .likely, category: .xcode
        )
        item.action = .deleteSimulators
        return item
    }

    /// What package managers downloaded, seen from the home folder.
    static let developerPlaces: [(title: String, path: String)] = [
        ("npm cache", ".npm/_cacache"), ("Yarn cache", "Library/Caches/Yarn"), ("pnpm store", "Library/pnpm/store"),
        ("pip cache", "Library/Caches/pip"), ("Cargo downloads", ".cargo/registry/cache"), ("Gradle caches", ".gradle/caches"),
        ("CocoaPods cache", "Library/Caches/CocoaPods"), ("Go build cache", "Library/Caches/go-build"),
    ]

    static func developer(_ pass: CleanupPass) -> [CleanupItem] {
        developerPlaces.compactMap { title, path in
            folder(pass, pass.context.home.appendingPathComponent(path), title, .developer, confidence: .likely, reason: "Downloaded again when a project needs it")
        }
    }

    static func homebrew(_ pass: CleanupPass) -> [CleanupItem] {
        guard let brew = Homebrew.path else { return [] }
        let lines = runProcess(brew, ["cleanup", "-n"]).output.split(separator: "\n").map(String.init)
        let removals = lines.filter { $0.hasPrefix("Would remove") }
        guard !removals.isEmpty else { return [] }
        let total = lines.first { $0.contains("would free approximately") }.flatMap(brewSize)
        var item = CleanupItem(
            pass.context.library("Caches/Homebrew"), title: "Old downloads and versions",
            detail: String(removals.count) + (removals.count == 1 ? " file" : " files"),
            bytes: total ?? removals.reduce(Int64(0)) { $0 + (brewSize($1) ?? 0) },
            chosen: false, confidence: .likely, category: .homebrew
        )
        item.action = .brewCleanup
        return [item]
    }

    /// The last size in a line of Homebrew's, such as "(12.3MB)". Homebrew counts in steps of 1024.
    static func brewSize(_ line: String) -> Int64? {
        guard let pattern = try? NSRegularExpression(pattern: "([0-9]+(?:\\.[0-9]+)?)\\s*([KMGT]?)B\\b"),
              let match = pattern.matches(in: line, range: NSRange(line.startIndex..., in: line)).last,
              let number = Range(match.range(at: 1), in: line).flatMap({ Double(line[$0]) }),
              let unit = Range(match.range(at: 2), in: line).map({ String(line[$0]) }) else { return nil }
        let power = ["": 0, "K": 1, "M": 2, "G": 3, "T": 4][unit] ?? 0
        return Int64(number * pow(1024, Double(power)))
    }

    // MARK: Devices, Mail, Downloads

    static func backups(_ pass: CleanupPass) -> [CleanupItem] {
        let context = pass.context
        let folder = context.library("Application Support/MobileSync/Backup")
        guard CleanupFiles.exists(folder) else { return [] }
        let list: [URL]
        do {
            list = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        } catch {
            var item = CleanupItem(folder, title: "iPhone and iPad backups", detail: context.shows(folder), bytes: 0, chosen: false, confidence: .unsure, category: .backups)
            item.locked = CleanupItem.needsFullDiskAccess
            return [item]
        }
        var out: [CleanupItem] = []
        for url in list where CleanupFiles.isFolder(url) && !context.skips(url) {
            let info = CleanupFiles.plist(url.appendingPathComponent("Info.plist"))
            let date = info?["Last Backup Date"] as? Date
            var item = CleanupItem(
                url, title: info?["Device Name"] as? String ?? "A device",
                detail: date.map { "Backed up " + $0.formatted(date: .abbreviated, time: .omitted) } ?? context.shows(url),
                bytes: DiskSize.of(url, stop: pass.stop), chosen: false, confidence: .unsure, category: .backups,
                reason: "A backup you may still need"
            )
            item.date = date
            out.append(item)
        }
        return out
    }

    static func iosUpdates(_ pass: CleanupPass) -> [CleanupItem] {
        let context = pass.context
        var out: [CleanupItem] = []
        for folder in CleanupFiles.children(context.library("iTunes")) where folder.lastPathComponent.hasSuffix("Software Updates") {
            for url in CleanupFiles.children(folder) where url.pathExtension.lowercased() == "ipsw" && usable(url, context) {
                out.append(CleanupItem(url, title: url.lastPathComponent, detail: context.shows(url), bytes: DiskSize.of(url), chosen: true, confidence: .certain, category: .iosUpdates))
            }
        }
        return out
    }

    static func mailDownloads(_ pass: CleanupPass) -> [CleanupItem] {
        let context = pass.context
        let container = context.library("Containers/com.apple.mail")
        let downloads = container.appendingPathComponent("Data/Library/Mail Downloads")
        guard CleanupFiles.exists(container), !context.skips(downloads) else { return [] }
        guard context.fullDiskAccess else {
            var item = CleanupItem(downloads, title: "Mail downloads", detail: context.shows(downloads), bytes: 0, chosen: false, confidence: .likely, category: .mailDownloads)
            item.locked = CleanupItem.needsFullDiskAccess
            return [item]
        }
        return [folder(pass, downloads, "Mail downloads", .mailDownloads, confidence: .likely, reason: "Mail keeps its own copy")].compactMap { $0 }
    }

    static func installers(_ pass: CleanupPass) -> [CleanupItem] {
        let context = pass.context
        let kinds: Set<String> = ["dmg", "pkg", "zip", "xip"]
        var out: [CleanupItem] = []
        for url in CleanupFiles.children(context.home.appendingPathComponent("Downloads")) where kinds.contains(url.pathExtension.lowercased()) {
            guard usable(url, context) else { continue }
            let values = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
            guard let made = values?.creationDate ?? values?.contentModificationDate, Date().timeIntervalSince(made) > 30 * 86_400 else { continue }
            var item = CleanupItem(
                url, title: url.lastPathComponent, detail: context.shows(url), bytes: DiskSize.of(url),
                chosen: false, confidence: .unsure, category: .installers, reason: "Downloaded more than 30 days ago"
            )
            item.date = made
            out.append(item)
        }
        return out
    }

    // MARK: Buttons

    static func trash(_ pass: CleanupPass) -> [CleanupItem] {
        let context = pass.context
        let own = context.home.appendingPathComponent(".Trash")
        var places = [own]
        for volume in CleanupFiles.children(context.system("Volumes")) where !CleanupFiles.isLink(volume) {
            let place = volume.appendingPathComponent(".Trashes/" + String(context.uid))
            if CleanupFiles.exists(place) { places.append(place) }
        }
        var bytes: Int64 = 0
        var unread = false
        for place in places where CleanupFiles.exists(place) {
            // The Trash can be read only with Full Disk Access.
            if (try? FileManager.default.contentsOfDirectory(atPath: place.path)) == nil {
                unread = true
            } else {
                bytes += DiskSize.of(place, stop: pass.stop)
            }
        }
        guard bytes > 0 || unread else { return [] }
        var item = CleanupItem(own, title: "Trash", detail: unread ? "Its size needs Full Disk Access" : context.shows(own), bytes: bytes, chosen: false, confidence: .certain, category: .trash)
        item.members = places
        item.action = .emptyTrash
        return [item]
    }

    static func purgeable(_ pass: CleanupPass) -> [CleanupItem] {
        let context = pass.context
        let values = try? context.root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        guard let important = values?.volumeAvailableCapacityForImportantUsage, let available = values?.volumeAvailableCapacity else { return [] }
        let room = max(0, important - Int64(available))
        let snapshots = runProcess("/usr/bin/tmutil", ["listlocalsnapshots", "/"]).output.split(separator: "\n").filter { $0.contains("com.apple.TimeMachine") }.count
        guard room > 0 || snapshots > 0 else { return [] }
        var item = CleanupItem(
            context.root, title: "Purgeable space",
            detail: snapshots == 0 ? "Startup disk" : String(snapshots) + (snapshots == 1 ? " local snapshot" : " local snapshots"),
            bytes: room, chosen: false, confidence: .likely, category: .purgeable
        )
        item.action = .freePurgeable
        // Thinning frees only Time Machine's local snapshots; the rest macOS gives back by itself.
        if snapshots == 0 { item.locked = "No local snapshots" }
        return [item]
    }

    // MARK: Helpers

    /// False for a link, a place that is never touched, and a place the user skips.
    private static func usable(_ url: URL, _ context: CleanupContext) -> Bool {
        !CleanupFiles.isLink(url) && !CleanupGuard.forbidden(url, in: context) && !context.skips(url)
    }

    /// A readable name for a folder in Caches or Logs: the app's last name part for an identifier.
    private static func named(_ name: String) -> String {
        AppLeftovers.bundleLike(name) ? AppLeftovers.guessName(name) : name
    }

    /// A folder that is emptied, not moved, as one row.
    private static func folder(_ pass: CleanupPass, _ url: URL, _ title: String, _ category: CleanupCategory, confidence: Confidence, reason: String?) -> CleanupItem? {
        guard CleanupFiles.exists(url), usable(url, pass.context) else { return nil }
        let bytes = DiskSize.of(url, stop: pass.stop)
        guard bytes > 0 else { return nil }
        var item = CleanupItem(url, title: title, detail: pass.context.shows(url), bytes: bytes, chosen: confidence == .certain, confidence: confidence, category: category, reason: reason)
        item.empties = true
        return item
    }

    /// A place only an administrator can clean: shown with its size, never ticked.
    private static func admin(_ pass: CleanupPass, _ url: URL, _ title: String, _ category: CleanupCategory) -> [CleanupItem] {
        guard CleanupFiles.exists(url), !CleanupGuard.forbidden(url, in: pass.context), !pass.context.skips(url) else { return [] }
        let bytes = DiskSize.of(url, stop: pass.stop)
        guard bytes > 0 else { return [] }
        var item = CleanupItem(url, title: title, detail: pass.context.shows(url), bytes: bytes, chosen: false, confidence: .admin, category: category)
        item.locked = CleanupItem.needsAdministrator
        return [item]
    }
}
