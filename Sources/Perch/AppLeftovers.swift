import AppKit
import Security

// What apps leave behind. For one app: everything in the Library that carries its identifier, for
// the uninstaller. For the whole Mac: data whose app is gone. Matching is by the whole bundle
// identifier wherever it can be; a row matched any other way starts unticked.

/// An installed app as the leftover finder sees it.
struct AppRecord: Sendable, Equatable {
    let url: URL
    let name: String
    let bundleID: String
    let executable: String?
    let teamID: String?
}

/// Every app on the Mac, to tell data that belongs to an app from data whose app is gone.
struct AppIndex: Sendable {
    /// The apps in the folders apps are installed in.
    let apps: [AppRecord]
    /// The bundle identifiers of every app, its helpers and extensions, and the system's apps, lowercased.
    let owned: Set<String>
    /// Each of those cut short at every dot, so a folder named com.example.app matches com.example.app.mac.
    let prefixes: Set<String>
    /// The team identifiers of the installed apps.
    let teams: Set<String>
    /// The maker's part of each app's identifier (com.example), with how many apps share it.
    let vendors: [String: Int]
    /// Also asks Launch Services, which knows apps outside those folders. Only on the real Mac.
    let lookUp: Bool

    static func build(_ context: CleanupContext, run: CleanupRun? = nil) -> AppIndex {
        var apps: [AppRecord] = []
        var owned = Set<String>()
        var seen = Set<String>()
        for folder in AppLeftovers.appFolders(context) {
            for url in AppLeftovers.apps(in: folder) where seen.insert(url.path).inserted {
                if run?.cancelled == true { break }
                guard let record = AppLeftovers.record(at: url) else { continue }
                apps.append(record)
                owned.insert(record.bundleID.lowercased())
                owned.formUnion(AppLeftovers.nestedIDs(of: url))
            }
        }
        // The system's own apps own their data too, though none of it is ever offered.
        for folder in ["System/Applications", "System/Applications/Utilities", "System/Library/CoreServices"] {
            for url in AppLeftovers.apps(in: context.system(folder)) {
                if let id = AppLeftovers.bundleID(of: url) { owned.insert(id.lowercased()) }
            }
        }
        var prefixes = Set<String>()
        for id in owned {
            var parts = id.split(separator: ".")
            while parts.count > 2 {
                parts.removeLast()
                prefixes.insert(parts.joined(separator: "."))
            }
        }
        var vendors: [String: Int] = [:]
        for app in apps { vendors[AppLeftovers.vendor(app.bundleID), default: 0] += 1 }
        return AppIndex(
            apps: apps, owned: owned, prefixes: prefixes, teams: Set(apps.compactMap(\.teamID)),
            vendors: vendors, lookUp: context.real
        )
    }

    /// True when an installed app has this identifier, or it is a part of one (com.example.app.helper).
    func owns(_ id: String) -> Bool {
        let low = id.lowercased()
        if owned.contains(low) || prefixes.contains(low) { return true }
        var parts = low.split(separator: ".")
        while parts.count > 2 {
            parts.removeLast()
            if owned.contains(parts.joined(separator: ".")) { return true }
        }
        return lookUp && NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil
    }

    func app(id: String) -> AppRecord? {
        let low = id.lowercased()
        return apps.first { $0.bundleID.lowercased() == low }
    }

    /// The app a Library folder of that name belongs to: by bundle identifier, then by the app's name.
    func owner(ofFolder name: String) -> AppRecord? {
        let low = name.lowercased()
        if let exact = app(id: name) { return exact }
        if let part = apps.first(where: { low.hasPrefix($0.bundleID.lowercased() + ".") }) { return part }
        return apps.first { $0.name.lowercased() == low }
    }
}

enum AppLeftovers {
    /// Where apps keep data named after their bundle identifier, and what each place adds to the name.
    static let orphanPlaces: [(folder: String, suffix: String?)] = [
        ("Application Support", nil), ("Caches", nil), ("Containers", nil), ("Group Containers", nil),
        ("Preferences", ".plist"), ("Saved Application State", ".savedState"), ("HTTPStorages", nil), ("WebKit", nil),
    ]

    /// The folders apps are installed in, and one level of folders inside each.
    static func appFolders(_ context: CleanupContext) -> [URL] {
        let tops = [
            context.system("Applications"), context.system("Applications/Utilities"),
            context.home.appendingPathComponent("Applications"), context.system("Applications/Setapp"),
        ]
        var out: [URL] = []
        for top in tops where !out.contains(top) {
            out.append(top)
            for url in CleanupFiles.children(top) where url.pathExtension != "app" && CleanupFiles.isFolder(url) && !out.contains(url) {
                out.append(url)
            }
        }
        return out
    }

    static func apps(in folder: URL) -> [URL] {
        CleanupFiles.children(folder).filter { $0.pathExtension == "app" }
    }

    static func info(_ bundle: URL) -> [String: Any]? {
        NSDictionary(contentsOf: bundle.appendingPathComponent("Contents/Info.plist")) as? [String: Any]
    }

    static func bundleID(of bundle: URL) -> String? {
        info(bundle)?["CFBundleIdentifier"] as? String
    }

    static func record(at url: URL) -> AppRecord? {
        guard let info = info(url), let id = info["CFBundleIdentifier"] as? String, !id.isEmpty else { return nil }
        return AppRecord(
            url: url, name: url.deletingPathExtension().lastPathComponent, bundleID: id,
            executable: info["CFBundleExecutable"] as? String, teamID: teamID(of: url)
        )
    }

    /// The places inside an app that hold helpers and extensions with identifiers of their own.
    private static let nested = [
        "Contents/PlugIns", "Contents/Library/LoginItems", "Contents/Library/LaunchServices", "Contents/Helpers",
        "Contents/XPCServices", "Contents/Frameworks", "Contents/Library/SystemExtensions",
    ]

    static func nestedIDs(of app: URL) -> [String] {
        nested.flatMap { CleanupFiles.children(app.appendingPathComponent($0)) }.compactMap { bundleID(of: $0)?.lowercased() }
    }

    /// The team that signed the app. An app signed without one (ad hoc) can still name its team in
    /// its app groups, which macOS requires to start with the team identifier.
    static func teamID(of url: URL) -> String? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code else { return nil }
        var info: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation | kSecCSRequirementInformation)
        guard SecCodeCopySigningInformation(code, flags, &info) == errSecSuccess, let found = info as? [String: Any] else { return nil }
        if let team = found[kSecCodeInfoTeamIdentifier as String] as? String, !team.isEmpty { return team }
        let entitlements = found[kSecCodeInfoEntitlementsDict as String] as? [String: Any]
        for group in entitlements?["com.apple.security.application-groups"] as? [String] ?? [] {
            let first = String(group.split(separator: ".").first ?? "")
            if teamShaped(first) { return first }
        }
        return nil
    }

    /// Ten capital letters and digits, the shape of a team identifier.
    static func teamShaped(_ text: String) -> Bool {
        text.count == 10 && text.allSatisfy { ($0.isUppercase && $0.isASCII) || $0.isNumber }
    }

    /// True for a name shaped like a bundle identifier: three or more parts with dots, the first a
    /// short lowercase word (com, org, io). A plain name with no dots is never one.
    static func bundleLike(_ name: String) -> Bool {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 3, let first = parts.first, (2...10).contains(first.count),
              first.allSatisfy({ $0.isLowercase && $0.isASCII }) else { return false }
        return parts.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" } }
    }

    /// The maker's part of an identifier, lowercased: com.example for com.example.App.
    static func vendor(_ id: String) -> String {
        String(plain(id).lowercased().split(separator: ".").prefix(2).joined(separator: "."))
    }

    /// The identifier without the team or group. in front of it that shared containers carry.
    private static func plain(_ id: String) -> String {
        let parts = id.split(separator: ".", maxSplits: 1).map(String.init)
        if parts.count == 2, teamShaped(parts[0]) || parts[0] == "group" { return parts[1] }
        return id
    }

    /// A name for an app that is gone: the last part of its identifier, with a capital.
    static func guessName(_ id: String) -> String {
        let parts = plain(id).split(separator: ".").map(String.init)
        guard !parts.isEmpty else { return id }
        // com.spotify.client is Spotify and us.zoom.xos is Zoom: a last part that names no app
        // gives way to the one before it.
        var at = parts.count - 1
        while at > 1, generic.contains(parts[at].lowercased()) { at -= 1 }
        var word = parts[at]
        for suffix in ["macgap", "macos", "desktop", "mac"] where word.lowercased().hasSuffix(suffix) && word.count - suffix.count >= 3 {
            word = String(word.dropLast(suffix.count))
            break
        }
        return word.prefix(1).uppercased() + word.dropFirst()
    }

    private static let generic: Set<String> = [
        "client", "mac", "macos", "osx", "app", "desktop", "application", "launcher", "helper", "agent", "main", "xos", "electron", "beta", "nightly",
    ]

    /// The bundle identifier a Library entry is named after, when it is named like one and no
    /// installed app has it. Nil for everything else.
    static func orphanID(_ name: String, in folder: String, apps: AppIndex) -> String? {
        var id = name
        for place in orphanPlaces where place.folder == folder {
            if let suffix = place.suffix, id.hasSuffix(suffix) { id.removeLast(suffix.count) }
        }
        if folder == "HTTPStorages", id.hasSuffix(".binarycookies") { id.removeLast(".binarycookies".count) }
        if folder == "Group Containers" {
            let parts = id.split(separator: ".", maxSplits: 1).map(String.init)
            if parts.count == 2, teamShaped(parts[0]) {
                return apps.teams.contains(parts[0]) || apps.owns(parts[1]) ? nil : id
            }
            if id.hasPrefix("group.") {
                let rest = String(id.dropFirst(6))
                return bundleLike(rest) && !apps.owns(rest) ? id : nil
            }
        }
        guard bundleLike(id), !apps.owns(id) else { return nil }
        return id
    }

    /// True for data at least two weeks old: anything newer may belong to an app that is being reinstalled.
    static func settled(_ date: Date?, now: Date = Date()) -> Bool {
        guard let date else { return false }
        return now.timeIntervalSince(date) > 14 * 86_400
    }

    // MARK: Data whose app is gone

    static func orphans(_ pass: CleanupPass) -> [CleanupItem] {
        let context = pass.context
        var out: [CleanupItem] = []
        for place in orphanPlaces {
            for url in CleanupFiles.children(context.library(place.folder)) {
                if pass.run.cancelled { return out }
                guard let id = orphanID(url.lastPathComponent, in: place.folder, apps: pass.apps),
                      !CleanupGuard.forbidden(url, in: context), !context.skips(url), !CleanupFiles.isLink(url) else { continue }
                // Other apps' containers are guarded by macOS: without Full Disk Access, looking in would ask.
                let shut = (place.folder == "Containers" || place.folder == "Group Containers") && !context.fullDiskAccess
                let changed = CleanupFiles.lastChange(url, inside: !shut)
                guard settled(changed) else { continue }
                let name = guessName(id)
                let sibling = pass.apps.vendors[vendor(id)] != nil
                var item = CleanupItem(
                    url, title: name, detail: context.shows(url),
                    bytes: shut ? 0 : DiskSize.of(url, stop: { pass.run.cancelled }), chosen: false,
                    confidence: sibling ? .unsure : .likely, category: .leftovers,
                    reason: sibling ? "Another app by the same maker is installed" : "No installed app uses this"
                )
                item.ownerApp = name
                item.ownerID = id
                item.date = changed
                if shut { item.locked = CleanupItem.needsFullDiskAccess }
                out.append(item)
            }
        }
        return out
    }

    // MARK: What one app left

    /// The app that has this bundle identifier, from the app folders, or on the real Mac from Launch Services.
    static func find(_ bundleID: String, _ pass: CleanupPass) -> AppRecord? {
        if let app = pass.apps.app(id: bundleID) { return app }
        guard pass.context.real, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        return record(at: url)
    }

    static let crashKinds: Set<String> = ["ips", "crash", "spin", "hang", "diag"]

    /// True for a crash report of that program: "Name-2026-01-02-030405.ips", or the older "Name_2026-01-02_….crash".
    static func crashReport(_ url: URL, of executable: String) -> Bool {
        guard crashKinds.contains(url.pathExtension.lowercased()) else { return false }
        let name = url.lastPathComponent
        for mark in ["-", "_"] where name.hasPrefix(executable + mark) {
            let date = Array(name.dropFirst(executable.count + 1).prefix(10))
            guard date.count == 10 else { continue }
            let digits = [0, 1, 2, 3, 5, 6, 8, 9].allSatisfy { date[$0].isNumber }
            if digits, date[4] == "-", date[7] == "-" { return true }
        }
        return false
    }

    /// The program a launch agent starts, when it names one.
    static func program(_ plist: [String: Any]?) -> String? {
        plist?["Program"] as? String ?? (plist?["ProgramArguments"] as? [String])?.first
    }

    /// Other copies of the app on this Mac. They have the same identifier, so they use the same
    /// data: an old version in Downloads, or a second one in the Applications folder of the user.
    static func copies(of app: AppRecord, _ pass: CleanupPass) -> [URL] {
        let own = app.url.resolvingSymlinksInPath().path
        let low = app.bundleID.lowercased()
        var found = pass.apps.apps.filter { $0.bundleID.lowercased() == low }.map(\.url)
        // Launch Services knows those outside the app folders too. It also remembers some that are gone.
        if pass.context.real { found += NSWorkspace.shared.urlsForApplications(withBundleIdentifier: app.bundleID) }
        var seen: Set<String> = [own]
        return found.filter { url in
            let path = url.resolvingSymlinksInPath().path
            return !path.contains("/.Trash") && CleanupFiles.exists(url) && seen.insert(path).inserted
        }
    }

    /// The app, then everything it left: certain rows ticked, the rest unticked with the reason,
    /// and the parts only an administrator can move listed and locked. With another copy of the
    /// app on the Mac nothing but the app itself is certain, because that copy uses the rest.
    static func leftovers(_ app: AppRecord, _ pass: CleanupPass) -> [CleanupItem] {
        let context = pass.context
        let id = app.bundleID
        let low = id.lowercased()
        var out: [CleanupItem] = []
        let other = copies(of: app, pass).first

        // `own`: no other copy of the app can need it.
        func add(_ url: URL, _ what: String, _ sure: Confidence, reason why: String? = nil, locked: String? = nil, members: [URL] = [], own: Bool = false) {
            guard !out.contains(where: { $0.url.path == url.path }), !CleanupGuard.forbidden(url, in: context), !context.skips(url) else { return }
            var confidence = sure
            var reason = why
            if !own, sure == .certain, let other {
                confidence = .unsure
                reason = "Used by the other copy too: " + context.shows(other)
            }
            let bytes = members.isEmpty ? DiskSize.of(url) : members.reduce(Int64(0)) { $0 + DiskSize.of($1) }
            var item = CleanupItem(
                url, title: what, detail: context.shows(url), bytes: bytes,
                chosen: confidence == .certain && locked == nil, confidence: confidence, category: .uninstall, reason: reason
            )
            item.ownerApp = app.name
            item.ownerID = id
            item.ownerURL = app.url
            item.locked = locked
            item.members = members
            out.append(item)
        }

        // The app itself is ticked though it is outside the home folder: it is what the user picked.
        add(app.url, app.name + ".app", .certain, own: true)

        let exact: [(String, String)] = [
            ("Application Support/" + id, "Its data"), ("Caches/" + id, "Cache"), ("Containers/" + id, "Sandbox container"),
            ("HTTPStorages/" + id, "Web storage"), ("HTTPStorages/" + id + ".binarycookies", "Cookies"), ("WebKit/" + id, "Web data"),
            ("Logs/" + id, "Logs"), ("Application Scripts/" + id, "Scripts"),
            ("Saved Application State/" + id + ".savedState", "Window positions"),
            ("Preferences/" + id + ".plist", "Settings"), ("Cookies/" + id + ".binarycookies", "Cookies"),
        ]
        for (path, what) in exact where CleanupFiles.exists(context.library(path)) { add(context.library(path), what, .certain) }
        for url in CleanupFiles.children(context.library("Preferences/ByHost")) where url.pathExtension == "plist" && url.lastPathComponent.hasPrefix(id + ".") {
            add(url, "Settings for this Mac", .certain)
        }

        // Shared data. A container named after the app is certain. One named after its team is
        // certain only when no other installed app comes from that team.
        for url in CleanupFiles.children(context.library("Group Containers")) {
            let name = url.lastPathComponent
            let lower = name.lowercased()
            if lower == low || lower.hasPrefix(low + ".") || lower.hasSuffix("." + low) || lower == "group." + low || lower.hasPrefix("group." + low + ".") {
                add(url, "Shared data", .certain)
            } else if let team = app.teamID, name.hasPrefix(team + ".") {
                let others = pass.apps.apps.filter { $0.teamID == team && $0.bundleID != id }.map(\.name)
                if others.isEmpty {
                    add(url, "Shared data", .certain)
                } else {
                    add(url, "Shared data", .unsure, reason: "Shared with " + others.joined(separator: ", "))
                }
            }
        }

        // Launch agents named after the app, or that start a program inside it.
        for url in CleanupFiles.children(context.library("LaunchAgents")) where url.pathExtension == "plist" {
            let plist = CleanupFiles.plist(url)
            let names = [url.deletingPathExtension().lastPathComponent.lowercased(), (plist?["Label"] as? String)?.lowercased() ?? ""]
            let named = names.contains { $0 == low || $0.hasPrefix(low + ".") || $0.hasSuffix("." + low) }
            // One of the two can say /var and the other /private/var, or go through a link.
            let inside = program(plist).map { CleanupContext.path(URL(fileURLWithPath: $0).resolvingSymlinksInPath().path, isIn: app.url.resolvingSymlinksInPath().path) } ?? false
            if named || inside { add(url, "Starts at login", .certain, own: inside) }
        }

        if let executable = app.executable {
            let reports = CleanupFiles.children(context.library("Logs/DiagnosticReports")).filter { crashReport($0, of: executable) }
            if !reports.isEmpty { add(context.library("Logs/DiagnosticReports"), "Crash reports", .certain, members: reports) }
        }

        // Folders named only after the app may belong to something else.
        if app.name.lowercased() != low {
            for (folder, what) in [("Application Support", "Its data"), ("Caches", "Cache"), ("Logs", "Logs")] {
                let url = context.library(folder + "/" + app.name)
                if CleanupFiles.exists(url) { add(url, what, .unsure, reason: "Matched by name only") }
            }
        }

        // The maker's part of the identifier counts only when no other installed app has the same maker.
        let maker = vendor(id)
        let alone = (pass.apps.vendors[maker] ?? 0) <= 1
        for (folder, what) in [("LaunchAgents", "Starts at login"), ("LaunchDaemons", "Runs in the background"), ("PrivilegedHelperTools", "Helper"), ("Application Support", "Its data")] {
            for url in CleanupFiles.children(context.system("Library/" + folder)) {
                let name = url.lastPathComponent.lowercased()
                if name == low || name.hasPrefix(low + ".") || (alone && name.hasPrefix(maker + ".")) {
                    add(url, what, .admin, locked: CleanupItem.needsAdministrator)
                }
            }
        }

        for folder in ["Internet Plug-Ins", "QuickLook", "Spotlight", "PreferencePanes"] {
            for url in CleanupFiles.children(context.library(folder)) {
                guard let plugin = bundleID(of: url)?.lowercased() else { continue }
                if plugin.hasPrefix(low + ".") || (alone && plugin.hasPrefix(maker + ".")) {
                    add(url, "Plug-in", .likely, reason: "Its identifier starts like the app's")
                }
            }
        }

        // System extensions can only be removed in System Settings; they are listed so none is missed.
        if context.real, let team = app.teamID {
            for line in runProcess("/usr/bin/systemextensionsctl", ["list"]).output.split(separator: "\n") {
                let fields = line.split(separator: "\t").map { $0.trimmingCharacters(in: .whitespaces) }
                guard fields.count > 4, fields[2] == team else { continue }
                let identifier = String(fields[3].split(separator: " ").first ?? "")
                var item = CleanupItem(
                    URL(fileURLWithPath: "/Library/SystemExtensions").appendingPathComponent(identifier), title: fields[4],
                    detail: identifier, bytes: 0, chosen: false, confidence: .admin, category: .uninstall
                )
                item.locked = "Remove it in System Settings > General > Login Items & Extensions"
                item.ownerApp = app.name
                out.append(item)
            }
        }

        let rank: [Confidence: Int] = [.certain: 0, .likely: 1, .unsure: 2, .admin: 3]
        let first = out.prefix(1)
        let rest = out.dropFirst().enumerated().sorted { a, b in
            let left = rank[a.element.confidence] ?? 0, right = rank[b.element.confidence] ?? 0
            return left != right ? left < right : a.offset < b.offset
        }.map(\.element)
        return Array(first) + rest
    }
}
