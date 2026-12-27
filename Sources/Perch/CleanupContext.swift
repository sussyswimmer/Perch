import AppKit

// The ground every clean-up scanner stands on: which home folder and which disk it reads, what is
// running, what the user said to skip, and the rows the scanners hand back. A scanner never asks
// for the real home folder itself, so the checks can point it at a made-up one.

/// How sure Perch is that a row can go. Only a certain row is ticked before the user ticks it.
enum Confidence: String, Sendable {
    /// An exact match on the bundle identifier, or a cache the app makes again by itself.
    case certain
    /// Very probably the app's, matched another way.
    case likely
    /// Matched by name or by a guess, or it holds the user's own things.
    case unsure
    /// Outside the home folder and owned by the system or another user.
    case admin
}

/// The groups the rows come in: one for each rule of the cleanup, and one for the uninstaller.
enum CleanupCategory: String, CaseIterable, Sendable {
    case appCaches, systemCaches, appLogs, crashReports, systemLogs, brokenSettings, brokenStartup
    case leftovers, xcode, developer, homebrew, backups, iosUpdates, mailDownloads, installers
    case trash, purgeable
    case uninstall

    var title: String {
        switch self {
        case .appCaches: return "App caches"
        case .systemCaches: return "System caches"
        case .appLogs: return "App logs"
        case .crashReports: return "Crash reports"
        case .systemLogs: return "System logs"
        case .brokenSettings: return "Broken settings files"
        case .brokenStartup: return "Broken startup items"
        case .leftovers: return "Leftovers of deleted apps"
        case .xcode: return "Xcode"
        case .developer: return "Developer caches"
        case .homebrew: return "Homebrew"
        case .backups: return "iPhone and iPad backups"
        case .iosUpdates: return "Old iOS updates"
        case .mailDownloads: return "Mail downloads"
        case .installers: return "Old installers"
        case .trash: return "Trash"
        case .purgeable: return "Purgeable space"
        case .uninstall: return "Uninstall"
        }
    }

    /// The symbol beside a row that has no app icon of its own.
    var symbol: String {
        switch self {
        case .appCaches: return "shippingbox"
        case .systemCaches: return "internaldrive"
        case .appLogs: return "doc.text"
        case .crashReports: return "exclamationmark.triangle"
        case .systemLogs: return "doc.text.magnifyingglass"
        case .brokenSettings: return "gearshape"
        case .brokenStartup: return "power"
        case .leftovers: return "folder"
        case .xcode: return "hammer"
        case .developer: return "chevron.left.forwardslash.chevron.right"
        case .homebrew: return "mug"
        case .backups: return "iphone"
        case .iosUpdates: return "arrow.down.circle"
        case .mailDownloads: return "envelope"
        case .installers: return "arrow.down.doc"
        case .trash: return "trash"
        case .purgeable: return "externaldrive"
        case .uninstall: return "xmark.app"
        }
    }
}

/// A row that is a button naming a command, not a checkbox. These remove things in a way of their
/// own, so they run only when the user presses the button that names them.
enum CleanupAction: String, Sendable {
    case emptyTrash, freePurgeable, brewCleanup, deleteSimulators

    /// The command, as the button names it.
    var command: String {
        switch self {
        case .emptyTrash: return "Empty Trash"
        case .freePurgeable: return "tmutil thinlocalsnapshots / 999999999999 4"
        case .brewCleanup: return "brew cleanup"
        case .deleteSimulators: return "xcrun simctl delete unavailable"
        }
    }
}

/// One row of a scan: a file or a folder that can go to the Trash, or a button.
struct CleanupItem: Identifiable, Equatable, Sendable {
    var id: String { category.rawValue + ":" + url.path }
    let url: URL
    let title: String
    let detail: String
    var bytes: Int64
    var chosen: Bool
    var confidence: Confidence
    /// Why a row starts unticked. One short line.
    var reason: String?
    /// The name of the app the row belongs to, when it is known.
    var ownerApp: String?
    /// That app's bundle identifier, so the row is skipped if the app opens before the move.
    var ownerID: String?
    let category: CleanupCategory
    /// The folder stays and what is in it goes: apps expect their cache folder to be there.
    var empties = false
    /// The files that go when only some of what is in the folder goes, such as old crash reports.
    /// Kept in the same form as url (see init); setting it again inside didSet does not call didSet.
    var members: [URL] = [] {
        didSet { members = members.map(\.standardizedFileURL) }
    }
    /// Set while the row can't be ticked: in use, needs an administrator, needs Full Disk Access.
    var locked: String?
    /// The app the row belongs to, for its icon.
    var ownerURL: URL?
    /// Where the app itself lies, when the row is an app that is only a link to it.
    var linkTo: URL?
    /// Set for a row that is a button rather than a checkbox.
    var action: CleanupAction?
    /// When it last changed, for the rows where that matters.
    var date: Date?

    init(_ url: URL, title: String, detail: String, bytes: Int64, chosen: Bool, confidence: Confidence, category: CleanupCategory, reason: String? = nil) {
        // A folder list can give /private/var/… where the context says /var/…. Every row keeps the
        // short form, so paths compare and print the same whichever way they were found.
        self.url = url.standardizedFileURL
        self.title = title
        self.detail = detail
        self.bytes = bytes
        self.chosen = chosen
        self.confidence = confidence
        self.category = category
        self.reason = reason
    }

    /// True when the row is a checkbox that can be ticked.
    var selectable: Bool { locked == nil && action == nil }

    static let needsFullDiskAccess = "Needs Full Disk Access"
    static let needsAdministrator = "Needs an administrator"
}

/// An app that was open when the scan started.
struct RunningApp: Sendable {
    let id: String?
    let name: String
}

/// Where a scan looks. `home` stands for the user's home folder and `root` for the top of the disk,
/// so /Library is read at root/Library. The checks point both at a made-up folder.
struct CleanupContext: Sendable {
    let home: URL
    let root: URL
    /// The apps that were open when the context was made. Their caches are skipped.
    var running: [RunningApp] = []
    /// Paths the user said to always skip, with everything below them.
    var ignored: [String] = [] { didSet { skipped = ignored.flatMap(Self.forms) } }
    /// The same paths as they are compared.
    private var skipped: [String] = []
    /// False when Perch can't read the places macOS keeps behind Full Disk Access.
    var fullDiskAccess = true
    var uid: uid_t = getuid()

    init(home: URL, root: URL) {
        self.home = home.standardizedFileURL
        self.root = root.standardizedFileURL
    }

    /// The context of this Mac and this user, as it is now.
    @MainActor
    static func live() -> CleanupContext {
        var context = CleanupContext(home: FileManager.default.homeDirectoryForCurrentUser, root: URL(fileURLWithPath: "/"))
        context.running = openNow()
        context.ignored = Prefs.shared.cleanupIgnored
        context.fullDiskAccess = FullDiskAccess.granted(home: context.home)
        return context
    }

    /// The apps that are open at this moment, with those that show no window.
    static func openNow() -> [RunningApp] {
        NSWorkspace.shared.runningApplications.map {
            RunningApp(id: $0.bundleIdentifier, name: $0.localizedName ?? $0.executableURL?.lastPathComponent ?? "")
        }
    }

    /// A made-up home folder for the checks. Without a root of its own, the system places are read
    /// in its `root` folder, so a check never sees the real /Library or /Applications.
    @MainActor
    static func fake(home: URL, root: URL? = nil) -> CleanupContext {
        var context = CleanupContext(home: home, root: root ?? home.appendingPathComponent("root"))
        context.running = CleanupContext.live().running
        return context
    }

    /// True when this is the real home folder and the real disk. Commands that act on the whole
    /// Mac (brew, xcrun, tmutil) run only then.
    var real: Bool {
        home.path == FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path && root.path == "/"
    }

    var library: URL { home.appendingPathComponent("Library") }

    /// A place in the user's Library.
    func library(_ path: String) -> URL { library.appendingPathComponent(path) }

    /// A place on the disk, such as "Library/Caches" for /Library/Caches.
    func system(_ path: String) -> URL { root.appendingPathComponent(path) }

    /// True when the path is the folder or anything below it.
    static func path(_ path: String, isIn folder: String) -> Bool {
        if folder == "/" { return path.hasPrefix("/") }
        return path == folder || path.hasPrefix(folder + "/")
    }

    func isAtHome(_ url: URL) -> Bool { Self.path(url.standardizedFileURL.path, isIn: home.path) }

    /// The path as a person reads it, with ~ for the home folder.
    func shows(_ url: URL) -> String {
        let path = url.standardizedFileURL.path
        guard Self.path(path, isIn: home.path) else { return path }
        return "~" + path.dropFirst(home.path.count)
    }

    /// A path as the skip list compares it, which people also write by hand: without "..", a last
    /// slash or capitals, since a Mac's disk mostly does not tell a from A. One that goes through a
    /// link also counts as the place it leads to.
    private static func forms(_ path: String) -> [String] {
        let url = URL(fileURLWithPath: path).standardizedFileURL
        let plain = url.path.lowercased()
        let real = url.resolvingSymlinksInPath().path.lowercased()
        return plain == real ? [plain] : [plain, real]
    }

    /// True for a path the user said to always skip, or one below it.
    func skips(_ url: URL) -> Bool {
        guard !skipped.isEmpty else { return false }
        return Self.forms(url.path).contains { form in skipped.contains { Self.path(form, isIn: $0) } }
    }

    /// True for a path that has to stay where it is: one the user said to skip, or a folder with
    /// such a path in it, which would take it along.
    func keeps(_ url: URL) -> Bool { skips(url) || holdsSkipped(url) }

    /// True for a folder that is not on the skip list itself but has something in it that is.
    func holdsSkipped(_ url: URL) -> Bool {
        guard !skipped.isEmpty, !skips(url) else { return false }
        return Self.forms(url.path).contains { form in skipped.contains { Self.path($0, isIn: form) } }
    }

    /// The open app that a folder of that name belongs to, if one is open. Matches the bundle
    /// identifier, the maker's part of it ("Google" for com.google.Chrome), or the app's name. A
    /// folder no installed app is known for also matches when its name only starts with one of those
    /// two ("BraveSoftware" for com.brave.Browser): better one cache too many that waits. Not for
    /// Apple's own, which are always open and name their caches after their identifier.
    func user(of name: String, ownerID: String? = nil) -> RunningApp? {
        let wanted = name.lowercased()
        let owner = ownerID?.lowercased()
        let word = owner == nil && !wanted.contains(".") ? Self.letters(wanted) : ""
        for app in running {
            let title = app.name.lowercased()
            let id = app.id?.lowercased() ?? ""
            let parts = id.split(separator: ".")
            let maker = parts.count > 2 ? String(parts[1]) : ""
            if !id.isEmpty, id == wanted || wanted.hasPrefix(id + ".") || id == owner || maker == wanted { return app }
            if !title.isEmpty, title == wanted || title.hasPrefix(wanted + " ") { return app }
            guard !word.isEmpty, !id.hasPrefix("com.apple.") else { continue }
            if [maker, title].map(Self.letters).contains(where: { $0.count > 3 && word.hasPrefix($0) }) { return app }
        }
        return nil
    }

    /// Only the letters and digits: "Plex Media Server" and "PlexMediaServer" are one name.
    private static func letters(_ text: String) -> String { text.filter { $0.isLetter || $0.isNumber } }
}

/// Full Disk Access, which macOS gives only in System Settings and never asks for by itself.
enum FullDiskAccess {
    /// The Full Disk Access list in System Settings.
    static let settingsURL = "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"

    /// Safari's folder can be listed only with Full Disk Access, so a refusal there means there is no grant.
    static func granted(home: URL) -> Bool {
        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: home.appendingPathComponent("Library/Safari").path)
            return true
        } catch {
            let code = (error as NSError).code
            return !(code == NSFileReadNoPermissionError || code == NSFileReadUnknownError)
        }
    }
}

/// The places this version never offers to move, whatever found them. Every row and every file
/// that is about to go passes through here.
enum CleanupGuard {
    /// Folders of the system that are never touched. A Mac's disk mostly does not tell a from A, so
    /// everything here is compared in small letters.
    private static let system = ["system", "usr", "bin", "sbin", "private/var/db", "library/apple"]
    /// Folders in the user's Library that hold iCloud Drive, keys, mail, messages and photos.
    private static let personal: Set<String> = ["mobile documents", "cloudstorage", "keychains", "mail", "messages", "photos"]
    /// Folders in Application Support that macOS keeps a person's own things in: contacts, calls,
    /// iCloud, and the backups of devices, of which a rule offers one at a time.
    private static let data: Set<String> = ["addressbook", "callhistorydb", "callhistorytransactions", "clouddocs", "fileprovider", "icloud", "knowledge", "mobilesync", "syncservices"]
    /// The only Apple folders in the user's Library that a rule names on purpose.
    private static let named = ["caches/com.apple.safari", "containers/com.apple.mail/data/library/mail downloads"]

    static func forbidden(_ url: URL, in context: CleanupContext) -> Bool {
        let path = url.standardizedFileURL.path.lowercased()
        for top in Set([context.root.path.lowercased(), "/"]) {
            for place in system where CleanupContext.path(path, isIn: join(top, place)) { return true }
        }
        if url.pathComponents.contains(where: { $0.lowercased().hasSuffix(".photoslibrary") }) { return true }
        for home in Set([context.home.path, FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path]) {
            let library = home.lowercased() + "/library"
            guard CleanupContext.path(path, isIn: library), path != library else { continue }
            let rest = String(path.dropFirst(library.count + 1))
            if let first = rest.split(separator: "/").first, personal.contains(String(first)) { return true }
            if rest.contains("com.apple"), !named.contains(where: { rest == $0 || rest.hasPrefix($0 + "/") }) { return true }
        }
        return false
    }

    /// False for what must never go, and for the folders that hold everything else: the home folder
    /// and every folder right inside it (Documents, Desktop, Downloads, the Trash), the Library and
    /// the folders right inside it, the ones the rules look in, and the top of the disk. A rule
    /// empties such a folder; it never moves it. Only an app can lie right in one of the first.
    static func movable(_ url: URL, in context: CleanupContext) -> Bool {
        guard !forbidden(url, in: context) else { return false }
        let path = url.standardizedFileURL.path.lowercased()
        let home = context.home.path.lowercased()
        let root = context.root.path.lowercased()
        // The home folder, and every folder it is in.
        if CleanupContext.path(home, isIn: path) || path == root { return false }
        let folder = url.standardizedFileURL.deletingLastPathComponent().path.lowercased()
        if folder == home || folder == root { return path.hasSuffix(".app") }
        if folder == home + "/library" || holders.contains(where: { path == home + "/" + $0 }) { return false }
        if folder == home + "/library/application support", data.contains(url.lastPathComponent.lowercased()) { return false }
        return !["applications/utilities", "applications/setapp"].contains { path == join(root, $0) }
    }

    /// Where the rows of each kind come from, seen from the home folder, and how far below such a
    /// folder a file can be. A cache is emptied, so what goes is one folder further down.
    private static func places(_ category: CleanupCategory) -> (folders: [String], deep: Int) {
        switch category {
        case .appCaches: return (["Library/Caches"], 2)
        case .appLogs: return (["Library/Logs"], 2)
        case .crashReports: return (["Library/Logs/DiagnosticReports"], 1)
        case .brokenSettings: return (["Library/Preferences"], 1)
        case .brokenStartup: return (["Library/LaunchAgents"], 1)
        case .leftovers: return (AppLeftovers.orphanPlaces.map { "Library/" + $0.folder }, 1)
        case .xcode: return (CleanupRules.xcodePlaces.map { "Library/" + $0.path }, 1)
        case .developer: return (CleanupRules.developerPlaces.map(\.path), 1)
        case .backups: return (["Library/Application Support/MobileSync/Backup"], 1)
        case .iosUpdates: return (["Library/iTunes"], 2)
        case .mailDownloads: return (["Library/Containers/com.apple.mail/Data/Library/Mail Downloads"], 1)
        case .installers: return (["Downloads"], 1)
        case .uninstall: return (AppLeftovers.places.map { "Library/" + $0 }, 1)
        case .systemCaches, .systemLogs, .homebrew, .trash, .purgeable: return ([], 0)
        }
    }

    /// All of those folders, in small letters.
    private static let holders = Set(CleanupCategory.allCases.flatMap { places($0).folders }.map { $0.lowercased() })

    /// The folders the rows of a kind come from, as they are on the disk now.
    static func tops(_ category: CleanupCategory, in context: CleanupContext) -> Set<String> {
        Set(places(category).folders.map { context.home.appendingPathComponent($0).resolvingSymlinksInPath().path })
    }

    /// The second look, whatever the list says: an app goes only when it is the one the row is about,
    /// and any other file only from the folders its kind of row comes from. The file's own folder is
    /// taken as it is now, so one that has become a link counts as the place it leads to.
    static func fits(_ url: URL, _ category: CleanupCategory, app: URL?, tops: Set<String>) -> Bool {
        let file = url.standardizedFileURL
        if category == .uninstall, file.path == app?.standardizedFileURL.path {
            return file.pathExtension.lowercased() == "app" && AppLeftovers.outerApp(file.deletingLastPathComponent().path) == nil
        }
        var folder = file.deletingLastPathComponent().resolvingSymlinksInPath()
        for _ in 0..<places(category).deep {
            if tops.contains(folder.path) { return true }
            folder.deleteLastPathComponent()
        }
        return false
    }

    private static func join(_ top: String, _ place: String) -> String {
        top == "/" ? "/" + place : top + "/" + place
    }
}

/// Small file questions the scanners all ask. Lists leave out hidden files; nothing here follows a
/// symbolic link.
enum CleanupFiles {
    static func children(_ folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []
    }

    static func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    static func isFolder(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        return values?.isDirectory == true && values?.isSymbolicLink != true
    }

    static func isLink(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true
    }

    /// The place a link leads to in the end, or nil for what is no link.
    static func linked(_ url: URL) -> URL? { isLink(url) ? url.resolvingSymlinksInPath() : nil }

    static func modified(_ url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    /// The newest change to a folder or to anything right inside it. With `inside` false only the
    /// folder itself is read, for places macOS guards, where looking in would ask the user.
    static func lastChange(_ url: URL, inside: Bool = true) -> Date? {
        var newest = modified(url)
        guard inside, isFolder(url) else { return newest }
        for child in children(url) {
            if let date = modified(child), newest.map({ date > $0 }) ?? true { newest = date }
        }
        return newest
    }

    /// The contents of a settings file, or nil when it can't be read as one.
    static func plist(_ url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
    }
}

enum DiskSize {
    /// The room that comes back when a file, or a folder with everything in it, goes. A file with
    /// several hard links counts once, and only when all of them are in the folder: with one left
    /// elsewhere the file stays on the disk. Links to other places are not followed. With stop, the
    /// walk asks now and then whether to give up, and returns what it counted so far.
    nonisolated static func of(_ url: URL, stop: (@Sendable () -> Bool)? = nil) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey, .linkCountKey, .fileResourceIdentifierKey]
        if let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true {
            guard (values.linkCount ?? 1) < 2 else { return 0 }
            return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [], errorHandler: { _, _ in true }) else { return 0 }
        var total: Int64 = 0
        var seen: [NSObject: Int] = [:]
        var count = 0
        for case let item as URL in walker {
            count += 1
            if count % 2048 == 0, stop?() == true { break }
            guard let values = try? item.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
            if let links = values.linkCount, links > 1 {
                guard let file = values.fileResourceIdentifier as? NSObject else { continue }
                seen[file, default: 0] += 1
                guard seen[file] == links else { continue }
            }
            total += Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }
        return total
    }

    static func text(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
