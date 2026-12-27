import AppKit
import Security

// What apps leave behind. For one app: everything in the Library that carries its identifier, for
// the uninstaller. For the whole Mac: data whose app is gone. Matching is by the whole bundle
// identifier wherever it can be; a row matched any other way starts unticked, and one that belongs
// more closely to another installed app is left out.

/// An installed app as the leftover finder sees it.
struct AppRecord: Sendable, Equatable {
    let url: URL
    let name: String
    let bundleID: String
    let executable: String?
    let teamID: String?
    /// The shared containers its signature names. Only the index has them.
    var groups: [String] = []
}

/// Every app on the Mac, to tell data that belongs to an app from data whose app is gone.
struct AppIndex: Sendable {
    /// The apps in the folders apps are installed in.
    let apps: [AppRecord]
    /// The bundle identifiers of every app, its helpers and extensions, and the system's apps, lowercased.
    let owned: Set<String>
    /// The apps behind each of those: the app that has the identifier, or has a part inside it that does.
    let holders: [String: [AppRecord]]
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
        var holders: [String: [AppRecord]] = [:]
        var seen = Set<String>()
        for url in AppLeftovers.everyApp(context) where seen.insert(url.path).inserted {
            if run?.cancelled == true { break }
            guard let record = AppLeftovers.record(at: url) else { continue }
            apps.append(record)
            for id in Set([record.bundleID.lowercased()] + AppLeftovers.nestedIDs(of: url)) {
                owned.insert(id)
                holders[id, default: []].append(record)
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
            apps: apps, owned: owned, holders: holders, prefixes: prefixes, teams: Set(apps.compactMap(\.teamID)),
            vendors: vendors, lookUp: context.real
        )
    }

    /// True when an installed app has this identifier, or it is a part of one (com.example.app.helper).
    func owns(_ id: String) -> Bool {
        if prefixes.contains(id.lowercased()) { return true }
        return AppLeftovers.starts(of: id).contains { start in
            owned.contains(start.lowercased()) || (lookUp && NSWorkspace.shared.urlForApplication(withBundleIdentifier: start) != nil)
        }
    }

    /// The other installed app that a name in the Library belongs to more closely than to this one,
    /// because its identifier, or that of a part inside it, covers more of the name. With both
    /// com.example.app and com.example.app.beta installed, com.example.app.beta.helper is the beta's.
    func closer(to name: String, than app: AppRecord) -> String? {
        let own = app.bundleID.lowercased()
        for id in AppLeftovers.starts(of: name) {
            if id.lowercased() == own { return nil }
            if let other = holders[id.lowercased()]?.first(where: { $0.bundleID.lowercased() != own }) { return other.name }
            if lookUp, let url = AppLeftovers.elsewhere(id, besides: own) { return url.deletingPathExtension().lastPathComponent }
        }
        return nil
    }

    /// Another app that has this one inside it, and so uses the same data.
    func host(of app: AppRecord) -> String? {
        let own = app.bundleID.lowercased()
        if let host = holders[own]?.first(where: { $0.bundleID.lowercased() != own }) { return host.name }
        guard lookUp else { return nil }
        // Launch Services is not told of every part, but of the app: com.example.app has com.example.app.helper.
        return AppLeftovers.starts(of: app.bundleID).dropFirst().lazy.compactMap { AppLeftovers.elsewhere($0, besides: own) }
            .first { AppLeftovers.nestedIDs(of: $0).contains(own) }?.deletingPathExtension().lastPathComponent
    }

    func app(id: String) -> AppRecord? {
        let low = id.lowercased()
        return apps.first { $0.bundleID.lowercased() == low }
    }

    /// The app a Library folder of that name belongs to: by bundle identifier, then by the app's name.
    func owner(ofFolder name: String) -> AppRecord? {
        let low = name.lowercased()
        if let exact = app(id: name) { return exact }
        let starts = apps.filter { low.hasPrefix($0.bundleID.lowercased() + ".") }
        if let closest = starts.max(by: { $0.bundleID.count < $1.bundleID.count }) { return closest }
        return apps.first { $0.name.lowercased() == low }
    }
}

enum AppLeftovers {
    /// Where apps keep data named after their bundle identifier, and what each place adds to the name.
    static let orphanPlaces: [(folder: String, suffix: String?)] = [
        ("Application Support", nil), ("Caches", nil), ("Containers", nil), ("Group Containers", nil),
        ("Preferences", ".plist"), ("Saved Application State", ".savedState"), ("HTTPStorages", nil), ("WebKit", nil),
    ]

    /// The folders of the user's Library that the uninstaller takes things from. What goes lies right
    /// inside one of them.
    static let places = [
        "Application Support", "Caches", "Containers", "HTTPStorages", "WebKit", "Logs", "Application Scripts", "Saved Application State",
        "Preferences", "Preferences/ByHost", "Cookies", "Group Containers", "LaunchAgents", "Logs/DiagnosticReports",
        "Internet Plug-Ins", "QuickLook", "Spotlight", "PreferencePanes",
    ]

    /// The folders apps are installed in, and as many levels of folders inside each.
    static func appFolders(_ context: CleanupContext, levels: Int = 1) -> [URL] {
        let tops = [
            context.system("Applications"), context.system("Applications/Utilities"),
            context.home.appendingPathComponent("Applications"), context.system("Applications/Setapp"),
        ]
        var seen = Set<String>()
        var out: [URL] = []
        for top in tops where seen.insert(top.path).inserted {
            var level = [top]
            for _ in 0..<levels {
                out += level
                level = level.flatMap { CleanupFiles.children($0) }.filter {
                    $0.pathExtension != "app" && CleanupFiles.isFolder($0) && seen.insert($0.path).inserted
                }
            }
            out += level
        }
        return out
    }

    static func apps(in folder: URL) -> [URL] {
        CleanupFiles.children(folder).filter { $0.pathExtension == "app" }
    }

    /// Every app in the app folders, to know what is in use: also hidden ones, and those deeper than
    /// the list of apps looks, since a suite can keep its apps in folders of folders.
    static func everyApp(_ context: CleanupContext) -> [URL] {
        appFolders(context, levels: 3).flatMap { folder in
            ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "app" }
        }
    }

    static func info(_ bundle: URL) -> [String: Any]? {
        NSDictionary(contentsOf: bundle.appendingPathComponent("Contents/Info.plist")) as? [String: Any]
    }

    /// The app inside an app for iPhone or iPad. macOS keeps those in a folder of their own, and they
    /// have no folder Contents.
    private static func wrapped(_ app: URL) -> URL? {
        let inner = app.appendingPathComponent("WrappedBundle")
        return CleanupFiles.exists(inner) ? inner.resolvingSymlinksInPath() : nil
    }

    private static func anyInfo(_ bundle: URL) -> [String: Any]? {
        info(bundle) ?? wrapped(bundle).flatMap { NSDictionary(contentsOf: $0.appendingPathComponent("Info.plist")) as? [String: Any] }
    }

    static func bundleID(of bundle: URL) -> String? {
        anyInfo(bundle)?["CFBundleIdentifier"] as? String
    }

    static func record(at url: URL) -> AppRecord? {
        guard let info = anyInfo(url), let id = info["CFBundleIdentifier"] as? String, !id.isEmpty else { return nil }
        let signed = signature(of: url)
        return AppRecord(
            url: url, name: url.deletingPathExtension().lastPathComponent, bundleID: id,
            executable: info["CFBundleExecutable"] as? String, teamID: signed.team, groups: signed.groups
        )
    }

    /// True for an identifier that can only name a file of its own: letters, digits, - and _ between
    /// single dots. That is what Apple asks for, but an app can say anything there.
    static func plainID(_ id: String) -> Bool {
        id.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { part in
            !part.isEmpty && part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
        }
    }

    /// True for a name that stays in the folder it is looked for in.
    static func plainName(_ name: String) -> Bool { !name.isEmpty && !name.hasPrefix(".") && !name.contains("/") }

    /// The outermost app a path goes through, or nil when it goes through none. A folder can be
    /// named com.example.app without being one.
    static func outerApp(_ path: String) -> URL? {
        var url = URL(fileURLWithPath: "/")
        for part in path.split(separator: "/") {
            url.appendPathComponent(String(part))
            if part.lowercased().hasSuffix(".app"), bundleID(of: url) != nil { return url }
        }
        return nil
    }

    /// An app that Launch Services knows by this identifier, without the ones that are gone or in the
    /// Trash, and without the app that has the identifier `own` and what is inside it.
    static func elsewhere(_ id: String, besides own: String?) -> URL? {
        NSWorkspace.shared.urlsForApplications(withBundleIdentifier: id).first { url in
            guard !url.path.contains("/.Trash"), CleanupFiles.exists(url) else { return false }
            return own == nil || outerApp(url.path).flatMap(bundleID)?.lowercased() != own
        }
    }

    /// The places inside an app that hold helpers and extensions with identifiers of their own.
    private static let nested = [
        "Contents/PlugIns", "Contents/Library/LoginItems", "Contents/Library/LaunchServices", "Contents/Helpers",
        "Contents/XPCServices", "Contents/Frameworks", "Contents/Library/SystemExtensions",
    ]

    static func nestedIDs(of app: URL) -> [String] {
        nested.flatMap { CleanupFiles.children(app.appendingPathComponent($0)) }.compactMap { bundleID(of: $0)?.lowercased() }
    }

    static func teamID(of url: URL) -> String? { signature(of: url).team }

    /// The team that signed the app, and the containers it shares with other apps. An app signed
    /// without a team (ad hoc) can still name it in those, which macOS requires to start with the
    /// team identifier.
    static func signature(of url: URL) -> (team: String?, groups: [String]) {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath((wrapped(url) ?? url) as CFURL, [], &code) == errSecSuccess, let code else { return (nil, []) }
        var info: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation | kSecCSRequirementInformation)
        guard SecCodeCopySigningInformation(code, flags, &info) == errSecSuccess, let found = info as? [String: Any] else { return (nil, []) }
        let entitlements = found[kSecCodeInfoEntitlementsDict as String] as? [String: Any]
        let groups = entitlements?["com.apple.security.application-groups"] as? [String] ?? []
        if let team = found[kSecCodeInfoTeamIdentifier as String] as? String, !team.isEmpty { return (team, groups) }
        return (groups.compactMap { $0.split(separator: ".").first.map(String.init) }.first(where: teamShaped), groups)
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

    /// A name, then what is left of it when it is cut at its last dot, again and again:
    /// com.example.app.helper, com.example.app, com.example, com.
    static func starts(of name: String) -> [String] {
        var out = [name]
        while let dot = out[out.count - 1].lastIndex(of: ".") { out.append(String(out[out.count - 1][..<dot])) }
        return out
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
            // An app can use one that does not carry its identifier: its signature names it.
            if apps.apps.contains(where: { $0.groups.contains(name) }) { return nil }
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
                // Whose team it is can only be read from the apps themselves, and those are looked at only in Applications.
                let team = teamShaped(String(id.prefix { $0 != "." }))
                var item = CleanupItem(
                    url, title: name, detail: context.shows(url),
                    bytes: shut ? 0 : DiskSize.of(url, stop: { pass.run.cancelled }), chosen: false,
                    confidence: sibling || team ? .unsure : .likely, category: .leftovers,
                    reason: sibling ? "Another app by the same maker is installed" : team ? "No app in Applications uses this" : "No installed app uses this"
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

    /// The identifier of the app a crash report is about, in small letters. The first line of an .ips
    /// file says it; older kinds do not.
    static func crashed(_ url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let start = try? handle.read(upToCount: 4096), let line = start.split(separator: 10, maxSplits: 1).first,
              let head = try? JSONSerialization.jsonObject(with: line) as? [String: Any], let id = head["bundleID"] as? String, !id.isEmpty else { return nil }
        return id.lowercased()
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
            // One inside the app goes with it.
            return !path.contains("/.Trash") && !path.hasPrefix(own + "/") && CleanupFiles.exists(url) && seen.insert(path).inserted
        }
    }

    /// How a name in the Library says it is the app's: by its whole identifier or that of a part
    /// inside it, or only by starting with it. Nil when it does not, or is another app's more closely.
    enum Claim { case whole, start }

    static func claim(_ name: String, _ app: AppRecord, parts: Set<String>, _ apps: AppIndex) -> Claim? {
        let own = app.bundleID.lowercased()
        let name = plain(name)
        let low = name.lowercased()
        // A word without a dot starts too many names to say anything.
        guard low == own || (own.contains(".") && low.hasPrefix(own + ".")), apps.closer(to: name, than: app) == nil else { return nil }
        return low == own || parts.contains { low == $0 || low.hasPrefix($0 + ".") } ? .whole : .start
    }

    /// The identifier in the name of a settings file kept for one Mac: com.example.app.<the Mac's
    /// UUID>.plist, or twelve digits of its network card on old ones. Nil for any other name.
    static func hostSettings(_ name: String) -> String? {
        guard name.hasSuffix(".plist") else { return nil }
        let bare = name.dropLast(6)
        guard let dot = bare.lastIndex(of: ".") else { return nil }
        let host = String(bare[bare.index(after: dot)...])
        guard UUID(uuidString: host) != nil || (host.count == 12 && host.allSatisfy(\.isHexDigit)) else { return nil }
        return String(bare[..<dot])
    }

    /// The apps in the app folders now, by the identifiers they and the parts inside them have. Only
    /// their Info.plist files are read, so this is quick enough to ask again right before a move.
    static func installed(_ context: CleanupContext) -> [String: Set<String>] {
        var out: [String: Set<String>] = [:]
        for url in everyApp(context) {
            guard let id = bundleID(of: url)?.lowercased() else { continue }
            for part in [id] + nestedIDs(of: url) { out[part, default: []].insert(id) }
        }
        return out
    }

    /// True when a file found for one app belongs to another that is installed, whatever the list
    /// said: asked again at the move itself, of the apps as they are then. `owner` is the app the row
    /// is about, or nil for data whose app was gone, which any installed app can own.
    static func belongsToAnother(_ url: URL, owner: String?, installed: [String: Set<String>], real: Bool) -> Bool {
        var name = url.lastPathComponent
        for suffix in [".plist", ".savedState", ".binarycookies"] where name.hasSuffix(suffix) { name = String(name.dropLast(suffix.count)) }
        // A plug-in says whose it is in its Info.plist, a crash report in its first line, a launch agent
        // by its label and its program.
        let folder = url.deletingLastPathComponent().lastPathComponent
        var names = [name, bundleID(of: url) ?? "", folder == "DiagnosticReports" ? crashed(url) ?? "" : ""]
        let own = owner?.lowercased()
        if folder == "LaunchAgents", let plist = CleanupFiles.plist(url) {
            names.append(plist["Label"] as? String ?? "")
            let started = program(plist).map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
            if let app = started.flatMap(outerApp), bundleID(of: app)?.lowercased() != own { return true }
        }
        if own == nil, installed.keys.contains(where: { $0.hasPrefix(plain(name).lowercased() + ".") }) { return true }
        return names.contains { name in
            for id in starts(of: plain(name)) {
                let low = id.lowercased()
                if low == own { return false }
                if installed[low]?.contains(where: { $0 != own }) == true { return true }
                if real, elsewhere(id, besides: own) != nil { return true }
            }
            return false
        }
    }

    /// The signatures of the apps in the app folders now. Slower to read than their identifiers, so this
    /// is asked only for a shared container.
    static func signatures(_ context: CleanupContext) -> [(id: String, team: String?, groups: [String])] {
        everyApp(context).compactMap { url in
            guard let id = bundleID(of: url)?.lowercased() else { return nil }
            let signed = signature(of: url)
            return (id, signed.team, signed.groups)
        }
    }

    /// The app, then everything it left: certain rows ticked, the rest unticked with the reason,
    /// and the parts only an administrator can move listed and locked. With another copy of the
    /// app on the Mac nothing but the app itself is certain, because that copy uses the rest. The same
    /// for an app that is only a link: the link goes, and the app it leads to stays. What another
    /// installed app owns more closely is not listed at all.
    static func leftovers(_ app: AppRecord, _ pass: CleanupPass) -> [CleanupItem] {
        let context = pass.context
        let id = app.bundleID
        let low = id.lowercased()
        // An identifier that is no plain one says nothing about what is the app's, so none is asked for.
        let plainly = plainID(id)
        // One without a dot is a word, which another app can have as its name.
        let full = plainly && id.contains(".")
        let parts = Set(nestedIDs(of: app.url))
        let tops = CleanupGuard.tops(.uninstall, in: context)
        var out: [CleanupItem] = []
        let real = CleanupFiles.linked(app.url)
        let shared = real.map { "Used by the app at " + context.shows($0) + ", which stays" }
            ?? copies(of: app, pass).first.map { "Used by the other copy too: " + context.shows($0) }
            ?? pass.apps.host(of: app).map { "Used by " + $0 + " too" }

        // `own`: no other copy of the app can need it.
        func add(_ url: URL, _ what: String, _ sure: Confidence, reason why: String? = nil, locked: String? = nil, members: [URL] = [], own: Bool = false) {
            guard !out.contains(where: { $0.url.path == url.path }), !CleanupGuard.forbidden(url, in: context), !context.skips(url) else { return }
            // What the move would refuse is not offered. One with members only names the folder they are in.
            guard locked != nil || !members.isEmpty || (CleanupGuard.movable(url, in: context) && CleanupGuard.fits(url, .uninstall, app: app.url, tops: tops)) else { return }
            var confidence = sure
            var reason = why
            if !own, sure == .certain, let shared {
                confidence = .unsure
                reason = shared
            }
            let bytes = members.isEmpty ? DiskSize.of(url) : members.reduce(Int64(0)) { $0 + DiskSize.of($1) }
            let leads = url == app.url ? real : nil
            var item = CleanupItem(
                url, title: what, detail: context.shows(url) + (leads.map { " → " + context.shows($0) } ?? ""), bytes: bytes,
                chosen: confidence == .certain && locked == nil, confidence: confidence, category: .uninstall, reason: reason
            )
            item.linkTo = leads
            item.ownerApp = app.name
            item.ownerID = id
            item.ownerURL = app.url
            item.locked = locked
            item.members = members
            out.append(item)
        }

        func says(_ name: String) -> Claim? { plainly ? claim(name, app, parts: parts, pass.apps) : nil }

        // Adds a file whose name says it is the app's: ticked when it says so in full.
        func add(_ url: URL, _ what: String, named name: String) {
            switch says(name) {
            case .whole: add(url, what, full ? .certain : .unsure, reason: full ? nil : "Matched by name only")
            case .start: add(url, what, .likely, reason: "Its name starts like the app's")
            case nil: break
            }
        }

        // The app itself is ticked though it is outside the home folder: it is what the user picked.
        add(app.url, real == nil ? app.name + ".app" : "Link to " + app.name + ".app", .certain, own: true)

        let exact: [(String, String)] = [
            ("Application Support/" + id, "Its data"), ("Caches/" + id, "Cache"), ("Containers/" + id, "Sandbox container"),
            ("HTTPStorages/" + id, "Web storage"), ("HTTPStorages/" + id + ".binarycookies", "Cookies"), ("WebKit/" + id, "Web data"),
            ("Logs/" + id, "Logs"), ("Application Scripts/" + id, "Scripts"),
            ("Saved Application State/" + id + ".savedState", "Window positions"),
            ("Preferences/" + id + ".plist", "Settings"), ("Cookies/" + id + ".binarycookies", "Cookies"),
        ]
        for (path, what) in exact where plainly && CleanupFiles.exists(context.library(path)) { add(context.library(path), what, named: id) }
        for url in CleanupFiles.children(context.library("Preferences/ByHost")) {
            if let name = hostSettings(url.lastPathComponent) { add(url, "Settings for this Mac", named: name) }
        }

        // Shared data. A container named after the app is certain, and one that only starts like it is
        // when the app's signature names it, both unless another app is known to use it. One named
        // after the team never is: nothing on the Mac can say that no other app of the team is there.
        let groups = plainly ? signature(of: app.url).groups : []
        let others = pass.apps.apps.filter { $0.bundleID.lowercased() != low }
        for url in CleanupFiles.children(context.library("Group Containers")) {
            let name = url.lastPathComponent
            let team = String(name.split(separator: ".").first ?? "")
            if let claim = says(name) {
                let users = others.filter { $0.groups.contains(name) }.map(\.name)
                if !users.isEmpty {
                    add(url, "Shared data", .unsure, reason: "Shared with " + users.joined(separator: ", "))
                } else if teamShaped(team), team != app.teamID {
                    add(url, "Shared data", .unsure, reason: "Matched by name only")
                } else if claim == .start, groups.contains(name) {
                    add(url, "Shared data", .certain)
                } else {
                    add(url, "Shared data", named: name)
                }
            } else if let own = app.teamID, team == own, pass.apps.closer(to: plain(name), than: app) == nil {
                let mates = others.filter { $0.teamID == own || $0.groups.contains(name) }.map(\.name)
                add(url, "Shared data", .unsure, reason: mates.isEmpty ? "Other apps by this maker may use it" : "Shared with " + mates.joined(separator: ", "))
            }
        }

        // Launch agents that start a program inside the app, or are named after it. One that starts a
        // program of another app that is there is that app's, and so is one with that app's name.
        let home = app.url.resolvingSymlinksInPath().path.lowercased()
        for url in CleanupFiles.children(context.library("LaunchAgents")) where url.pathExtension == "plist" {
            let plist = CleanupFiles.plist(url)
            // One of the two can say /var and the other /private/var, or go through a link.
            let started = program(plist).map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
            let names = [url.deletingPathExtension().lastPathComponent, plist?["Label"] as? String ?? ""]
            guard !names.contains(where: { pass.apps.closer(to: plain($0), than: app) != nil }) else { continue }
            if let started, real == nil, CleanupContext.path(started.lowercased(), isIn: home) {
                add(url, "Starts at login", .certain, own: true)
            } else if started.flatMap(outerApp) == nil, let name = names.first(where: { says($0) == .whole }) ?? names.first(where: { says($0) != nil }) {
                add(url, "Starts at login", named: name)
            }
        }

        if let executable = app.executable {
            // Many apps can have a program of one name, such as Electron. A report that says whose it is counts by that.
            let named = CleanupFiles.children(context.library("Logs/DiagnosticReports")).filter { crashReport($0, of: executable) && !context.skips($0) }
                .map { (url: $0, id: crashed($0)) }.filter { $0.id == nil || $0.id == low }
            let reports = named.map(\.url)
            let namesakes = named.contains { $0.id == nil } ? others.filter { $0.executable == executable }.map(\.name) : []
            if !reports.isEmpty {
                add(context.library("Logs/DiagnosticReports"), "Crash reports", namesakes.isEmpty ? .certain : .unsure,
                    reason: namesakes.isEmpty ? nil : "Can be reports of " + namesakes.joined(separator: ", ") + " too", members: reports)
            }
        }

        // Folders named only after the app may belong to something else.
        if app.name.lowercased() != low, plainName(app.name), pass.apps.closer(to: plain(app.name), than: app) == nil {
            for (folder, what) in [("Application Support", "Its data"), ("Caches", "Cache"), ("Logs", "Logs")] {
                let url = context.library(folder + "/" + app.name)
                if CleanupFiles.exists(url) { add(url, what, .unsure, reason: "Matched by name only") }
            }
        }

        // The maker's part of the identifier counts only when no other installed app has the same maker.
        let maker = vendor(id)
        let alone = (pass.apps.vendors[maker] ?? 0) <= 1
        // True for a name that starts like the app's identifier or its maker's, and is not another app's.
        func related(_ name: String) -> Bool {
            let name = name.hasSuffix(".plist") ? String(name.dropLast(6)) : name
            let lower = name.lowercased()
            guard full, lower.hasPrefix(low + ".") || (alone && lower.hasPrefix(maker + ".")) else { return false }
            return pass.apps.closer(to: name, than: app) == nil
        }
        for (folder, what) in [("LaunchAgents", "Starts at login"), ("LaunchDaemons", "Runs in the background"), ("PrivilegedHelperTools", "Helper"), ("Application Support", "Its data")] {
            for url in CleanupFiles.children(context.system("Library/" + folder)) {
                if url.lastPathComponent.lowercased() == low || related(url.lastPathComponent) {
                    add(url, what, .admin, locked: CleanupItem.needsAdministrator)
                }
            }
        }

        for folder in ["Internet Plug-Ins", "QuickLook", "Spotlight", "PreferencePanes"] {
            for url in CleanupFiles.children(context.library(folder)) {
                guard let plugin = bundleID(of: url), related(plugin) else { continue }
                add(url, "Plug-in", .likely, reason: "Its identifier starts like the app's")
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
