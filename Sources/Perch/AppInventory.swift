import AppKit
import CoreServices

// Applications in Perch Cleaner: every installed app with its size, version, where it came from,
// when it was last opened and what it runs on, and the uninstaller and reset that work from that
// list. Everything moves to the Trash through CleanupTrash, after the same question as the cleanup.
// Homebrew's own uninstall is the one exception, behind a button that names it.

enum AppSource: String, Sendable, CaseIterable {
    case appStore, homebrew, setapp, direct

    var title: String {
        switch self {
        case .appStore: return "App Store"
        case .homebrew: return "Homebrew"
        case .setapp: return "Setapp"
        case .direct: return "Direct"
        }
    }
}

/// What an app's program runs on.
enum AppKind: String, Sendable {
    case appleSilicon, intel, universal, unknown

    var title: String {
        switch self {
        case .appleSilicon: return "Apple silicon"
        case .intel: return "Intel"
        case .universal: return "Universal"
        case .unknown: return "Unknown"
        }
    }
}

struct AppEntry: Identifiable, Equatable, Sendable {
    var id: String { url.path }
    let url: URL
    let name: String
    let bundleID: String
    let version: String
    /// Nil until it is measured.
    var bytes: Int64?
    let source: AppSource
    /// The Homebrew cask that installed it.
    let cask: String?
    let lastOpened: Date?
    let kind: AppKind
    let teamID: String?
    let executable: String?
    /// Where the app itself lies, when what is in the app folder is only a link to it.
    var linkTo: URL? = nil

    /// Its size in words, or nil until it is measured. A link takes no room, and the app it leads to
    /// does not go with it.
    var size: String? { linkTo == nil ? bytes.map(DiskSize.text) : "Link" }

    var record: AppRecord { AppRecord(url: url, name: name, bundleID: bundleID, executable: executable, teamID: teamID) }

    /// Not opened in 90 days, or never as far as Spotlight knows.
    func unused(now: Date = Date()) -> Bool {
        guard let lastOpened else { return true }
        return now.timeIntervalSince(lastOpened) > 90 * 86_400
    }
}

enum AppFilter: String, CaseIterable, Identifiable, Sendable {
    case all, unused, largest, intel, appStore, homebrew, setapp

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All Apps"
        case .unused: return "Not Opened in 90 Days"
        case .largest: return "Largest"
        case .intel: return "Intel Only"
        case .appStore: return "App Store"
        case .homebrew: return "Homebrew"
        case .setapp: return "Setapp"
        }
    }

    func keeps(_ app: AppEntry, now: Date) -> Bool {
        switch self {
        case .all, .largest: return true
        case .unused: return app.unused(now: now)
        case .intel: return app.kind == .intel
        case .appStore: return app.source == .appStore
        case .homebrew: return app.source == .homebrew
        case .setapp: return app.source == .setapp
        }
    }
}

enum AppInventory {
    /// Every app in the app folders, without sizes, by name. Apple's apps that come with macOS
    /// are left out; its App Store apps (Pages, Keynote) stay, since they can be removed.
    static func list(_ context: CleanupContext, casks: [String: String], stop: () -> Bool = { false }) -> [AppEntry] {
        var seen = Set<String>()
        var out: [AppEntry] = []
        for folder in AppLeftovers.appFolders(context) {
            for url in AppLeftovers.apps(in: folder) {
                if stop() { return out }
                let path = url.standardizedFileURL.path
                guard !seen.contains(path), let entry = entry(at: url, casks: casks) else { continue }
                seen.insert(path)
                out.append(entry)
            }
        }
        return out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func entry(at url: URL, casks: [String: String]) -> AppEntry? {
        guard let info = AppLeftovers.info(url), let id = info["CFBundleIdentifier"] as? String, !id.isEmpty else { return nil }
        let store = FileManager.default.fileExists(atPath: url.appendingPathComponent("Contents/_MASReceipt/receipt").path)
        if id.hasPrefix("com.apple."), !store { return nil }
        let executable = info["CFBundleExecutable"] as? String
        let cask = casks[url.lastPathComponent]
        let source: AppSource = store ? .appStore : cask != nil ? .homebrew : url.path.contains("/Applications/Setapp/") ? .setapp : .direct
        let version = (info["CFBundleShortVersionString"] as? String) ?? (info["CFBundleVersion"] as? String) ?? ""
        return AppEntry(
            url: url, name: url.deletingPathExtension().lastPathComponent, bundleID: id, version: version, bytes: nil,
            source: source, cask: cask, lastOpened: lastOpened(url), kind: kind(of: url, executable: executable),
            teamID: AppLeftovers.teamID(of: url), executable: executable, linkTo: CleanupFiles.linked(url)
        )
    }

    /// True while the app runs, asked of macOS at this moment and not of the list the window shows. By
    /// its identifier, so a second copy of it counts, which uses the same data, and so does an app that
    /// shows no window.
    static func runs(_ app: AppEntry) -> Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).contains { !$0.isTerminated }
    }

    /// What is said after a reset. With a part of the data still there the app is not as if new, so then
    /// it is not called that. `unticked` is how many parts were left out from the start.
    static func resetNote(_ name: String, _ result: CleanupMoved, unticked: Int) -> String {
        guard result.moved > 0 else { return result.summary }
        var text = name + " is reset"
        if result.failed + result.kept > 0 {
            text = name + " is only partly reset"
        } else if unticked > 0 {
            text += ", apart from the " + (unticked == 1 ? "part that was" : String(unticked) + " parts that were") + " not ticked"
        }
        return text + ". " + DiskSize.text(result.bytes) + " of its data is in the Trash." + result.keptNote + result.failedNote
    }

    /// What is said once the app is gone from its folder. Of an app that is a link only the link is.
    static func goneNote(_ app: AppEntry, _ result: CleanupMoved, context: CleanupContext) -> String {
        let text: String
        if let real = app.linkTo {
            text = "The link to " + app.name + " is in the Trash" + (result.bytes > 0 ? ", with " + DiskSize.text(result.bytes) + " of its data" : "")
                + ". The app itself is still at " + context.shows(real) + "."
        } else {
            text = app.name + " is in the Trash, with " + DiskSize.text(result.bytes) + " in all."
        }
        return text + result.keptNote + result.failedNote
    }

    /// When the app was last opened, from Spotlight. Nil when Spotlight has no record of it.
    static func lastOpened(_ url: URL) -> Date? {
        guard let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }

    static func kind(of app: URL, executable: String?) -> AppKind {
        // The name comes from the app, so it has to stay in the app's own folder.
        guard let executable, AppLeftovers.plainName(executable) else { return .unknown }
        let url = app.appendingPathComponent("Contents/MacOS").appendingPathComponent(executable)
        guard let handle = try? FileHandle(forReadingFrom: url) else { return .unknown }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 4096) else { return .unknown }
        return kind(header: data)
    }

    /// Reads a Mach-O header: a universal file lists its architectures, a thin one names its own.
    static func kind(header data: Data) -> AppKind {
        let bytes = [UInt8](data)
        func big(_ at: Int) -> UInt32 {
            guard at + 4 <= bytes.count else { return 0 }
            return UInt32(bytes[at]) << 24 | UInt32(bytes[at + 1]) << 16 | UInt32(bytes[at + 2]) << 8 | UInt32(bytes[at + 3])
        }
        func little(_ at: Int) -> UInt32 {
            guard at + 4 <= bytes.count else { return 0 }
            return UInt32(bytes[at + 3]) << 24 | UInt32(bytes[at + 2]) << 16 | UInt32(bytes[at + 1]) << 8 | UInt32(bytes[at])
        }
        let intel: UInt32 = 0x0100_0007, arm: UInt32 = 0x0100_000C
        var types: Set<UInt32> = []
        switch big(0) {
        case 0xCAFE_BABE, 0xCAFE_BABF:
            let count = Int(big(4))
            let size = big(0) == 0xCAFE_BABF ? 32 : 20
            // 0xCAFEBABE also starts a Java class file, which has a far larger number here.
            guard count > 0, count < 16 else { return .unknown }
            for index in 0..<count { types.insert(big(8 + index * size)) }
        case 0xCFFA_EDFE, 0xCEFA_EDFE:
            types.insert(little(4))
        default:
            return .unknown
        }
        switch (types.contains(arm), types.contains(intel)) {
        case (true, true): return .universal
        case (true, false): return .appleSilicon
        case (false, true): return .intel
        default: return .unknown
        }
    }

    /// The apps Homebrew installed, by the app's file name, with the name of the cask.
    static func casks() -> [String: String] {
        guard let brew = Homebrew.path else { return [:] }
        let result = runProcess(brew, ["info", "--cask", "--json=v2", "--installed"])
        guard result.status == 0, let start = result.output.firstIndex(of: "{"),
              let data = String(result.output[start...]).data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["casks"] as? [[String: Any]] else { return [:] }
        var out: [String: String] = [:]
        for cask in list {
            guard let token = cask["token"] as? String else { continue }
            for artifact in cask["artifacts"] as? [[String: Any]] ?? [] {
                for entry in artifact["app"] as? [Any] ?? [] {
                    if let name = entry as? String {
                        out[(name as NSString).lastPathComponent] = token
                    } else if let pair = entry as? [Any] {
                        // ["Name.app", {"target": "Other Name.app"}]
                        let target = (pair.last as? [String: Any])?["target"] as? String ?? pair.first as? String
                        if let target { out[(target as NSString).lastPathComponent] = token }
                    }
                }
            }
        }
        return out
    }

    /// A symbol for a part an app left, by what it is.
    static func symbol(_ part: CleanupItem) -> String? {
        if part.url.pathExtension == "app" { return nil }
        switch part.title {
        case "Cache": return "archivebox"
        case "Settings", "Settings for this Mac": return "slider.horizontal.3"
        case "Starts at login", "Runs in the background": return "power"
        case "Crash reports": return "exclamationmark.triangle"
        case "Plug-in": return "puzzlepiece.extension"
        case "Helper": return "wrench.and.screwdriver"
        case "Cookies", "Web storage", "Web data": return "globe"
        case "Logs": return "doc.plaintext"
        case "Window positions": return "macwindow"
        default: return "folder"
        }
    }
}

enum AppsTab: String, CaseIterable, Identifiable {
    case apps, leftovers, updates

    var id: String { rawValue }

    var title: String {
        switch self {
        case .apps: return "Apps"
        case .leftovers: return "Leftovers"
        case .updates: return "Updates"
        }
    }
}

@MainActor
final class AppCenter: ObservableObject {
    static let shared = AppCenter()
    @Published private(set) var apps: [AppEntry] = []
    /// Data whose app is gone, from AppLeftovers.orphans.
    @Published private(set) var orphans: [CleanupItem] = []
    @Published private(set) var scanning = false
    /// True while sizes are still coming in.
    @Published private(set) var measuring = false
    @Published private(set) var scannedAt: Date?
    @Published var filter: AppFilter = .all
    @Published var query = ""
    @Published var tab: AppsTab = .apps
    /// The lists, after the summary.
    @Published var reviewing = false
    @Published private(set) var selected: AppEntry?
    /// The app first, then what it left.
    @Published var parts: [CleanupItem] = []
    @Published private(set) var loadingParts = false
    @Published private(set) var busy = false
    @Published private(set) var note: String?
    /// An app macOS would not let go without a password; the user can drag it from Finder.
    @Published private(set) var stuck: URL?
    @Published private(set) var running: Set<String> = []

    private var index: AppIndex?
    private var context: CleanupContext?
    private var generation = 0
    private var launches: NSKeyValueObservation?

    private init() {
        // The notices of apps that open and quit leave out the ones that show no Dock icon.
        launches = NSWorkspace.shared.observe(\.runningApplications) { _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { AppCenter.shared.refreshRunning() } }
        }
        refreshRunning()
    }

    func refreshRunning() {
        let now = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        if now != running { running = now }
    }

    var shown: [AppEntry] {
        let now = Date()
        let typed = query.trimmingCharacters(in: .whitespaces).lowercased()
        let list = apps.filter { filter.keeps($0, now: now) && (typed.isEmpty || $0.name.lowercased().contains(typed)) }
        return filter == .largest ? list.sorted { ($0.bytes ?? 0) > ($1.bytes ?? 0) } : list
    }

    func apps(_ filter: AppFilter) -> [AppEntry] {
        let now = Date()
        return apps.filter { filter.keeps($0, now: now) }
    }

    static func total(_ apps: [AppEntry]) -> Int64 { apps.reduce(0) { $0 + ($1.bytes ?? 0) } }

    var orphanBytes: Int64 { orphans.reduce(0) { $0 + $1.bytes } }
    var chosenOrphans: [CleanupItem] { orphans.filter { $0.chosen && $0.selectable } }

    // MARK: Scan

    func scan() {
        guard !scanning else { return }
        generation += 1
        let mine = generation
        scanning = true
        measuring = true
        note = nil
        let context = CleanupContext.live()
        self.context = context
        DispatchQueue.global(qos: .userInitiated).async {
            let casks = context.real ? AppInventory.casks() : [:]
            let index = AppIndex.build(context)
            let list = AppInventory.list(context, casks: casks)
            DispatchQueue.main.async { MainActor.assumeIsolated { AppCenter.shared.took(list, index: index, generation: mine) } }
            let orphans = AppLeftovers.orphans(CleanupPass(context: context, apps: index, run: CleanupRun()))
            DispatchQueue.main.async { MainActor.assumeIsolated { AppCenter.shared.took(orphans: orphans, generation: mine) } }
            DispatchQueue.concurrentPerform(iterations: list.count) { at in
                let path = list[at].id
                let bytes = DiskSize.of(list[at].url)
                DispatchQueue.main.async { MainActor.assumeIsolated { AppCenter.shared.measured(path, bytes, generation: mine) } }
            }
            DispatchQueue.main.async { MainActor.assumeIsolated { AppCenter.shared.finished(generation: mine) } }
        }
    }

    private func took(_ list: [AppEntry], index: AppIndex, generation mine: Int) {
        guard mine == generation else { return }
        self.index = index
        apps = list
        if let selected, !list.contains(where: { $0.id == selected.id }) { choose(nil) }
    }

    private func took(orphans found: [CleanupItem], generation mine: Int) {
        guard mine == generation else { return }
        orphans = found
        scanning = false
        scannedAt = Date()
    }

    private func measured(_ path: String, _ bytes: Int64, generation mine: Int) {
        guard mine == generation, let at = apps.firstIndex(where: { $0.id == path }) else { return }
        apps[at].bytes = bytes
        if selected?.id == path { selected?.bytes = bytes }
    }

    private func finished(generation mine: Int) {
        guard mine == generation else { return }
        measuring = false
    }

    // MARK: One app

    func choose(_ app: AppEntry?) {
        selected = app
        parts = []
        stuck = nil
        note = nil
        guard let app else { return }
        loadParts(app)
    }

    private func loadParts(_ app: AppEntry) {
        loadingParts = true
        let context = self.context ?? CleanupContext.live()
        let index = self.index
        DispatchQueue.global(qos: .userInitiated).async {
            let pass = CleanupPass(context: context, apps: index ?? AppIndex.build(context), run: CleanupRun())
            let found = AppLeftovers.leftovers(app.record, pass)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let center = AppCenter.shared
                    guard center.selected?.id == app.id else { return }
                    center.parts = found
                    center.loadingParts = false
                }
            }
        }
    }

    func setPart(_ id: String, chosen: Bool) {
        guard let at = parts.firstIndex(where: { $0.id == id }), parts[at].selectable else { return }
        parts[at].chosen = chosen
    }

    /// The ticked parts. A reset leaves the app itself where it is.
    func chosenParts(reset: Bool) -> [CleanupItem] {
        let app = selected?.url.standardizedFileURL.path
        return parts.filter { $0.chosen && $0.selectable && !(reset && $0.url.standardizedFileURL.path == app) }
    }

    /// For the window. Before anything goes, AppInventory.runs asks macOS itself.
    func isRunning(_ app: AppEntry) -> Bool { running.contains(app.bundleID) }

    /// Says that an open app has to quit, and shows it as open, with the button that quits it.
    private func quitFirst(_ app: AppEntry) {
        refreshRunning()
        note = "Quit " + app.name + " first."
    }

    /// Asks with every path listed, then moves the ticked parts to the Trash.
    func review(reset: Bool) {
        guard let app = selected, !busy else { return }
        note = nil
        if AppInventory.runs(app) {
            quitFirst(app)
            return
        }
        let context = CleanupContext.live()
        // An app that stays keeps its data. Reset is there to take the data alone.
        if !reset, context.keeps(app.url) {
            note = app.name + " is on your skip list, so it stays, with its data."
            return
        }
        // Finder may have taken the app since. What is left is its data.
        let own = app.url.standardizedFileURL.path
        let rows = chosenParts(reset: reset).filter { $0.url.standardizedFileURL.path != own || FileManager.default.fileExists(atPath: own) }
        guard !rows.isEmpty else {
            // Nothing is left to ask about when only the app was ticked.
            if !reset, !FileManager.default.fileExists(atPath: own) {
                apps.removeAll { $0.id == app.id }
                selected = nil
                parts = []
                stuck = nil
                note = app.name + " is already gone."
            }
            return
        }
        CleanupRouter.shared.review = CleanupReview(rows: rows, context: context) { review in
            AppCenter.shared.move(app, review.rows, context: review.context, reset: reset)
        }
    }

    private func move(_ app: AppEntry, _ rows: [CleanupItem], context: CleanupContext, reset: Bool) {
        // A second click while the question goes away must not start it once more.
        guard !busy else { return }
        busy = true
        let own = app.url.standardizedFileURL.path
        let unticked = parts.filter { part in part.url.path != own && !rows.contains { $0.id == part.id } }.count
        DispatchQueue.global(qos: .userInitiated).async {
            // It can have been opened while the question was on the screen.
            guard !AppInventory.runs(app) else {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        AppCenter.shared.busy = false
                        AppCenter.shared.quitFirst(app)
                    }
                }
                return
            }
            // The app goes first. When it can't, its data stays too: an app that is still there
            // without its data would open as if new.
            let first = reset ? [] : rows.filter { $0.url.path == own }
            var result = CleanupTrash.move(first, context: context)
            let held = !first.isEmpty && FileManager.default.fileExists(atPath: own)
            if !held { result.add(CleanupTrash.move(rows.filter { row in !first.contains { $0.id == row.id } }, context: context)) }
            let gone = !FileManager.default.fileExists(atPath: own)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { AppCenter.shared.moved(app, result, context: context, gone: gone, held: held, reset: reset, unticked: unticked) }
            }
        }
    }

    /// `held`: the app was to go and is still there, so nothing went.
    private func moved(_ app: AppEntry, _ result: CleanupMoved, context: CleanupContext, gone: Bool, held: Bool, reset: Bool, unticked: Int) {
        busy = false
        // When nothing went, the ticks stay as they are.
        if reset {
            if result.moved > 0 { loadParts(app) }
            note = AppInventory.resetNote(app.name, result, unticked: unticked)
        } else if !gone, !held {
            // Only some of its data was ticked, and not the app.
            if result.moved > 0 { loadParts(app) }
            note = result.summary
        } else if gone {
            apps.removeAll { $0.id == app.id }
            selected = nil
            parts = []
            note = AppInventory.goneNote(app, result, context: context)
        } else {
            // An App Store app can belong to the system's own user, and macOS asks for a password to move it.
            // Nothing went, so the ticks stay as they are for the next try.
            stuck = app.url
            note = app.source == .appStore ? "macOS needs your password for this one. Drag it to the Trash in Finder, then press Uninstall again for its data."
                : app.name + " could not be moved. Its data was left alone."
        }
    }

    func quit(_ app: AppEntry) {
        for open in NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID) { open.terminate() }
    }

    /// Homebrew removes the app and what its cask lists as leftovers, without the Trash, so the
    /// question names the command it runs.
    func brewUninstall(_ app: AppEntry) {
        guard let cask = app.cask, let brew = Homebrew.path, !busy else { return }
        note = nil
        // A cask can bring several apps, and all of them go with it.
        let all = [app] + apps.filter { $0.cask == cask && $0.id != app.id }
        if let open = all.first(where: AppInventory.runs) {
            quitFirst(open)
            return
        }
        let alert = NSAlert()
        alert.messageText = "Uninstall " + app.name + " with Homebrew?"
        alert.informativeText = "Perch runs brew uninstall --cask --zap " + cask + ". Homebrew deletes the app and its leftovers itself; they do not go to the Trash."
        alert.addButton(withTitle: "Uninstall with Homebrew")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            // It can have been opened while the question was on the screen.
            if let open = all.first(where: AppInventory.runs) {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        AppCenter.shared.busy = false
                        AppCenter.shared.quitFirst(open)
                    }
                }
                return
            }
            let result = runProcess(brew, ["uninstall", "--cask", "--zap", cask])
            let gone = !FileManager.default.fileExists(atPath: app.url.path)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let center = AppCenter.shared
                    center.busy = false
                    if gone {
                        center.apps.removeAll { $0.id == app.id }
                        center.selected = nil
                        center.parts = []
                        center.note = app.name + " is uninstalled."
                    } else {
                        center.note = "Homebrew could not uninstall " + app.name + (result.status == 0 ? "." : " (exit " + String(result.status) + ").")
                    }
                }
            }
        }
    }

    /// An app dropped on the window: open the uninstaller on it.
    func open(_ url: URL) {
        CleanupRouter.shared.section = .applications
        reviewing = true
        tab = .apps
        filter = .all
        query = ""
        // First, since a scan takes away the note.
        if scannedAt == nil { scan() }
        if let outer = AppLeftovers.outerApp(url.deletingLastPathComponent().path) {
            choose(nil)
            note = url.deletingPathExtension().lastPathComponent + " is a part of " + outer.deletingPathExtension().lastPathComponent + " and stays with it."
        } else if let entry = apps.first(where: { $0.url.standardizedFileURL.path == url.standardizedFileURL.path }) {
            choose(entry)
        } else if let entry = AppInventory.entry(at: url, casks: [:]) {
            choose(entry)
        } else {
            choose(nil)
            note = url.deletingPathExtension().lastPathComponent + " came with macOS and stays."
        }
    }

    // MARK: Leftovers of removed apps

    func setOrphans(_ ids: Set<String>, chosen: Bool) {
        for at in orphans.indices where ids.contains(orphans[at].id) && orphans[at].selectable { orphans[at].chosen = chosen }
    }

    func reviewOrphans() {
        let rows = chosenOrphans
        guard !rows.isEmpty, !busy else { return }
        CleanupRouter.shared.review = CleanupReview(rows: rows, context: CleanupContext.live()) { review in
            AppCenter.shared.moveOrphans(review.rows, context: review.context)
        }
    }

    private func moveOrphans(_ rows: [CleanupItem], context: CleanupContext) {
        guard !busy else { return }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let result = CleanupTrash.move(rows, context: context)
            let gone = Set(rows.filter { !FileManager.default.fileExists(atPath: $0.url.path) }.map(\.id))
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let center = AppCenter.shared
                    center.busy = false
                    center.orphans.removeAll { gone.contains($0.id) }
                    center.note = result.summary
                    // The cleanup lists the same leftovers; its rows are measured again.
                    if CleanupScanner.shared.scannedAt != nil { CleanupScanner.shared.rescan([.leftovers]) }
                }
            }
        }
    }

    // MARK: Pictures

    func showDemo() {
        let now = Date()
        func app(_ name: String, _ id: String, _ version: String, _ megabytes: Int64, _ source: AppSource, days: Double?, kind: AppKind = .appleSilicon, cask: String? = nil) -> AppEntry {
            AppEntry(
                url: URL(fileURLWithPath: "/Applications/" + name + ".app"), name: name, bundleID: id, version: version,
                bytes: megabytes * 1_000_000, source: source, cask: cask, lastOpened: days.map { now.addingTimeInterval(-$0 * 86_400) },
                kind: kind, teamID: nil, executable: name
            )
        }
        apps = [
            app("CleanShot X", "pl.maketheweb.cleanshotx", "4.7.6", 121, .setapp, days: 4),
            app("Docker", "com.docker.docker", "4.40.0", 2_140, .homebrew, days: 120, cask: "docker"),
            app("Figma", "com.figma.Desktop", "124.6.5", 522, .direct, days: 2, kind: .universal),
            app("Final Cut Pro", "com.apple.FinalCut", "11.1", 5_930, .appStore, days: 140),
            app("iTerm", "com.googlecode.iterm2", "3.5.10", 94, .homebrew, days: 1, cask: "iterm2"),
            app("Keynote", "com.apple.iWork.Keynote", "14.3", 712, .appStore, days: 210),
            app("Notion", "notion.id", "4.6.2", 484, .direct, days: 6, kind: .universal),
            app("Raycast", "com.raycast.macos", "1.94.0", 311, .direct, days: 0.1),
            app("Steam", "com.valvesoftware.steam", "4.0", 418, .direct, days: 400, kind: .intel),
            app("Zoom", "us.zoom.xos", "6.4.1", 287, .homebrew, days: 35, cask: "zoom"),
        ]
        func orphan(_ path: String, _ id: String, _ megabytes: Int64, days: Double) -> CleanupItem {
            let name = AppLeftovers.guessName(id)
            var item = CleanupItem(
                URL(fileURLWithPath: "/Users/you/Library/" + path), title: name, detail: "~/Library/" + path,
                bytes: megabytes * 1_000_000, chosen: false, confidence: .likely, category: .leftovers, reason: "No installed app uses this"
            )
            item.ownerApp = name
            item.ownerID = id
            item.date = now.addingTimeInterval(-days * 86_400)
            return item
        }
        orphans = [
            orphan("Application Support/com.tinyspeck.slackmacgap", "com.tinyspeck.slackmacgap", 612, days: 96),
            orphan("Caches/com.tinyspeck.slackmacgap", "com.tinyspeck.slackmacgap", 88, days: 96),
            orphan("Application Support/com.spotify.client", "com.spotify.client", 1_210, days: 240),
            orphan("Preferences/com.spotify.client.plist", "com.spotify.client", 1, days: 240),
            orphan("Containers/com.microsoft.onenote.mac", "com.microsoft.onenote.mac", 340, days: 400),
        ]
        scanning = false
        measuring = false
        scannedAt = now
        let steam = apps[8]
        selected = steam
        func part(_ path: String, _ title: String, _ megabytes: Int64, _ confidence: Confidence = .certain, reason: String? = nil, locked: String? = nil) -> CleanupItem {
            let url = URL(fileURLWithPath: path.hasPrefix("/") ? path : "/Users/you/Library/" + path)
            var item = CleanupItem(
                url, title: title, detail: path.hasPrefix("/") ? path : "~/Library/" + path, bytes: megabytes * 1_000_000,
                chosen: confidence == .certain && locked == nil, confidence: confidence, category: .uninstall, reason: reason
            )
            item.ownerApp = steam.name
            item.ownerID = steam.bundleID
            item.ownerURL = steam.url
            item.locked = locked
            return item
        }
        parts = [
            part("/Applications/Steam.app", "Steam.app", 418),
            part("Application Support/Steam", "Its data", 1_920),
            part("Caches/com.valvesoftware.steam", "Cache", 212),
            part("Preferences/com.valvesoftware.steam.plist", "Settings", 1),
            part("LaunchAgents/com.valvesoftware.steamclean.plist", "Starts at login", 1),
            part("Saved Application State/com.valvesoftware.steam.savedState", "Window positions", 1),
            part("Logs/Steam", "Logs", 6, .unsure, reason: "Matched by name only"),
            part("/Library/PrivilegedHelperTools/com.valvesoftware.helper", "Helper", 2, .admin, locked: CleanupItem.needsAdministrator),
        ]
        loadingParts = false
    }
}
