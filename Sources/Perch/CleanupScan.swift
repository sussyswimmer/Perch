import AppKit
import SwiftUI

// Runs the cleanup rules and moves what the user chose. The scan reads only; the one way anything
// leaves its place is CleanupTrash.move, after the user has seen every path in CleanupConfirm.

/// A scan in progress. The rules look here between files and stop once it is cancelled.
final class CleanupRun: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false

    var cancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopped
    }

    func cancel() {
        lock.lock()
        stopped = true
        lock.unlock()
    }
}

enum CleanupEngine {
    /// Rules run at the same time, this many at most, so the disk is not asked for everything at once.
    static let width = 4

    /// Runs the rules and hands back each rule's rows as soon as that rule is done, then calls done.
    /// Nothing is moved. The installed apps are read once, before the first rule starts.
    static func run(
        _ rules: [CleanupRule], context: CleanupContext, run: CleanupRun,
        each: @escaping @Sendable (CleanupCategory, [CleanupItem]) -> Void, done: @escaping @Sendable () -> Void
    ) {
        let group = DispatchGroup()
        let gate = DispatchSemaphore(value: width)
        DispatchQueue(label: "dev.perch.cleanup.feeder", qos: .userInitiated).async {
            let pass = CleanupPass(context: context, apps: AppIndex.build(context, run: run), run: run)
            for rule in rules {
                if run.cancelled { break }
                if rule.thisMacOnly, !context.real { continue }
                gate.wait()
                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    defer {
                        gate.signal()
                        group.leave()
                    }
                    guard !run.cancelled else { return }
                    let rows = settle(rule.find(pass), rule: rule, context: context)
                    if !run.cancelled { each(rule.id, rows) }
                }
            }
            group.notify(queue: .global(qos: .userInitiated)) { done() }
        }
    }

    /// The same, waiting until every rule is done, with the rows in the order of the rules.
    static func runAll(_ rules: [CleanupRule], context: CleanupContext) -> [CleanupItem] {
        let lock = NSLock()
        nonisolated(unsafe) var found: [CleanupCategory: [CleanupItem]] = [:]
        let finished = DispatchSemaphore(value: 0)
        run(rules, context: context, run: CleanupRun(), each: { category, rows in
            lock.lock()
            found[category] = rows
            lock.unlock()
        }, done: { finished.signal() })
        finished.wait()
        return merge(found, order: rules.map(\.id))
    }

    /// What every rule's rows go through. Places that are never touched and places the user skips
    /// are dropped. A row starts ticked only when its rule allows it, it is certain, it can be
    /// ticked, and it is in the home folder.
    static func settle(_ rows: [CleanupItem], rule: CleanupRule, context: CleanupContext) -> [CleanupItem] {
        var out: [CleanupItem] = []
        for var row in rows {
            guard !CleanupGuard.forbidden(row.url, in: context), !context.skips(row.url) else { continue }
            row.members.removeAll { CleanupGuard.forbidden($0, in: context) || context.skips($0) }
            if rule.admin {
                row.confidence = .admin
                row.locked = row.locked ?? "Needs an administrator"
            }
            row.chosen = row.chosen && rule.ticked && row.confidence == .certain && row.selectable && context.isAtHome(row.url)
            out.append(row)
        }
        return out.sorted { $0.bytes > $1.bytes }
    }

    /// The rows of all rules in the order of the rules. A path found by two rules stays with the first.
    static func merge(_ found: [CleanupCategory: [CleanupItem]], order: [CleanupCategory]) -> [CleanupItem] {
        var seen = Set<String>()
        var out: [CleanupItem] = []
        for category in order {
            for row in found[category] ?? [] where row.action != nil || seen.insert(row.url.path).inserted {
                out.append(row)
            }
        }
        return out
    }
}

// MARK: The scan the panel and the window show

@MainActor
final class CleanupScanner: ObservableObject {
    static let shared = CleanupScanner()
    /// The rows of every rule that has answered, in the order of the rules.
    @Published var items: [CleanupItem] = []
    @Published private(set) var scanning = false
    /// The rules that have answered in this scan.
    @Published private(set) var finished: Set<CleanupCategory> = []
    @Published private(set) var scannedAt: Date?

    private var found: [CleanupCategory: [CleanupItem]] = [:]
    private var order: [CleanupCategory] = []
    private var current: CleanupRun?
    /// Counts scans, so the rows of one that was cancelled are not taken.
    private var generation = 0

    private init() {}

    /// Starts a scan, unless one is running.
    func scan(_ rules: [CleanupRule] = CleanupRules.all) {
        guard !scanning else { return }
        found = [:]
        finished = []
        items = []
        order = rules.map(\.id)
        start(rules)
    }

    /// Runs some rules again and replaces only their rows, as after a button has acted on them.
    func rescan(_ categories: Set<CleanupCategory>) {
        guard !scanning else { return }
        let rules = CleanupRules.all.filter { categories.contains($0.id) }
        guard !rules.isEmpty else { return }
        if order.isEmpty { order = CleanupRules.all.map(\.id) }
        finished.subtract(categories)
        start(rules)
    }

    /// "Always skip this": the path goes on the ignore list, and its rows leave the list at once.
    func skip(_ item: CleanupItem) {
        Prefs.shared.skip(item.url)
        let path = item.url.path
        found = found.mapValues { rows in rows.filter { !CleanupContext.path($0.url.path, isIn: path) } }
        items.removeAll { CleanupContext.path($0.url.path, isIn: path) }
    }

    /// Ticks or unticks the rows with these ids, as the box beside a group does.
    func set(_ ids: Set<String>, chosen: Bool) {
        for index in items.indices where ids.contains(items[index].id) && items[index].selectable {
            items[index].chosen = chosen
        }
    }

    private func start(_ rules: [CleanupRule]) {
        scanning = true
        generation += 1
        let mine = generation
        let run = CleanupRun()
        current = run
        CleanupEngine.run(rules, context: CleanupContext.live(), run: run, each: { category, rows in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { CleanupScanner.shared.take(category, rows, generation: mine) }
            }
        }, done: {
            DispatchQueue.main.async {
                MainActor.assumeIsolated { CleanupScanner.shared.end(generation: mine) }
            }
        })
    }

    func cancel() {
        current?.cancel()
        current = nil
        generation += 1
        scanning = false
    }

    private func take(_ category: CleanupCategory, _ rows: [CleanupItem], generation mine: Int) {
        guard mine == generation else { return }
        found[category] = rows
        finished.insert(category)
        // A row the user ticked or unticked while the scan went on keeps that choice.
        let picked = Dictionary(items.map { ($0.id, $0.chosen) }, uniquingKeysWith: { first, _ in first })
        items = CleanupEngine.merge(found, order: order).map { row in
            var row = row
            if let chosen = picked[row.id] { row.chosen = chosen }
            return row
        }
    }

    private func end(generation mine: Int) {
        guard mine == generation else { return }
        scanning = false
        current = nil
        scannedAt = Date()
    }

    func showDemo() {
        func row(_ path: String, _ title: String, _ bytes: Int64, _ category: CleanupCategory, _ confidence: Confidence = .certain, reason: String? = nil, locked: String? = nil, app: String? = nil) -> CleanupItem {
            let home = path.hasPrefix("/") ? "" : "/Users/you/"
            var item = CleanupItem(
                URL(fileURLWithPath: home + path), title: title, detail: path.hasPrefix("/") ? path : "~/" + path, bytes: bytes,
                chosen: confidence == .certain && locked == nil, confidence: confidence, category: category, reason: reason
            )
            item.locked = locked
            item.empties = category == .appCaches || category == .xcode || category == .developer
            item.ownerURL = app.map { URL(fileURLWithPath: "/Applications/" + $0 + ".app") }
            return item
        }
        func button(_ path: String, _ title: String, _ detail: String, _ bytes: Int64, _ category: CleanupCategory, _ action: CleanupAction, locked: String? = nil) -> CleanupItem {
            var item = CleanupItem(URL(fileURLWithPath: path), title: title, detail: detail, bytes: bytes, chosen: false, confidence: .likely, category: category)
            item.action = action
            item.locked = locked
            return item
        }
        items = [
            row("Library/Caches/com.spotify.client", "Spotify", 2_140_000_000, .appCaches, app: "Spotify"),
            row("Library/Caches/com.apple.Safari", "Safari", 412_000_000, .appCaches, locked: "Skipped while Safari is open", app: "Safari"),
            row("/Library/Caches", "System caches", 31_000_000, .systemCaches, .admin, locked: CleanupItem.needsAdministrator),
            row("Library/Developer/Xcode/DerivedData", "Xcode build files", 2_310_000_000, .xcode),
            row("Library/Developer/Xcode/Archives", "Xcode archives", 840_000_000, .xcode, .unsure, reason: "Builds you archived"),
            row("Library/Application Support/com.tinyspeck.slackmacgap", "Slack", 612_000_000, .leftovers, .likely, reason: "No installed app uses this"),
            row(".npm/_cacache", "npm cache", 912_000_000, .developer, .likely, reason: "Downloaded again when a project needs it"),
            button("/opt/homebrew", "Old downloads and versions", "14 files", 410_000_000, .homebrew, .brewCleanup),
            row("Library/Application Support/MobileSync/Backup", "iPhone and iPad backups", 0, .backups, .unsure, locked: CleanupItem.needsFullDiskAccess),
            button("/Users/you/.Trash", "Trash", "~/.Trash", 296_000_000, .trash, .emptyTrash),
            button("/", "Purgeable space", "Startup disk", 18_600_000_000, .purgeable, .freePurgeable, locked: "No local snapshots"),
        ]
        finished = Set(items.map(\.category))
        scannedAt = Date()
        scanning = false
    }
}

// MARK: Cleaner

/// Perch Cleaner's Cleanup, in front of the cleanup scanner. The scan and its rows are
/// CleanupScanner's; this adds the move after the review sheet, and what to say after.
@MainActor
final class Cleaner: ObservableObject {
    static let shared = Cleaner()
    @Published private(set) var moving = false
    @Published private(set) var note: String?
    /// The group whose button is running its command.
    @Published private(set) var acting: CleanupCategory?

    private var scanner: CleanupScanner { CleanupScanner.shared }

    private init() {}

    var scanning: Bool { scanner.scanning || moving }

    func scan() {
        guard !moving else { return }
        note = nil
        scanner.scan()
    }

    /// Moves rows the user has already confirmed, then scans again.
    func move(_ rows: [CleanupItem], context: CleanupContext) {
        // A second click while the question goes away must not start it once more.
        guard !moving else { return }
        moving = true
        DispatchQueue.global(qos: .userInitiated).async {
            let result = CleanupTrash.move(rows, context: context)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    Cleaner.shared.moving = false
                    Cleaner.shared.note = result.summary
                    CleanupScanner.shared.scan()
                }
            }
        }
    }

    /// Runs a row's button (Empty Trash, brew cleanup and the like) after its own question.
    func perform(_ item: CleanupItem) {
        guard let action = item.action, item.locked == nil, acting == nil else { return }
        if CleanupActions.confirm(action) { act(action, category: item.category) }
    }

    private func act(_ action: CleanupAction, category: CleanupCategory) {
        acting = category
        // Finder's AppleScript runs on the queue Perch keeps for scripts.
        let queue = action == .emptyTrash ? MediaController.scriptQueue : DispatchQueue.global(qos: .userInitiated)
        queue.async {
            let said = CleanupActions.run(action)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    Cleaner.shared.acting = nil
                    Cleaner.shared.note = said
                    CleanupScanner.shared.rescan([category])
                }
            }
        }
    }

    func showDemo() {
        note = nil
        acting = nil
        scanner.showDemo()
    }
}

// MARK: Moving

struct CleanupMoved: Sendable {
    var moved = 0
    var failed = 0
    /// Rows left where they were because their app was open.
    var skipped = 0
    /// Files and folders left where they were because the user skips them, or something in them.
    var kept = 0
    var bytes: Int64 = 0

    /// What the user reads after a move.
    var summary: String {
        var text = "Moved " + DiskSize.text(bytes) + " to the Trash."
        if skipped > 0 { text += " " + String(skipped) + (skipped == 1 ? " item was" : " items were") + " in use and stayed." }
        text += keptNote + failedNote
        return moved > 0 ? text + " Empty the Trash to get the room back." : text
    }

    /// What stayed for the skip list, as a sentence with a space before it, or nothing.
    var keptNote: String {
        kept == 0 ? "" : " " + String(kept) + (kept == 1 ? " item" : " items") + " stayed, as your skip list says."
    }

    /// What could not be moved, the same way.
    var failedNote: String {
        failed == 0 ? "" : " " + String(failed) + (failed == 1 ? " item" : " items") + " could not be moved."
    }

    mutating func add(_ other: CleanupMoved) {
        moved += other.moved
        failed += other.failed
        skipped += other.skipped
        kept += other.kept
        bytes += other.bytes
    }
}

enum CleanupTrash {
    /// What goes to the Trash for a row: the files it names, what is in its folder, or the row itself.
    static func targets(of row: CleanupItem) -> [URL] {
        if !row.members.isEmpty { return row.members }
        if row.empties {
            return (try? FileManager.default.contentsOfDirectory(at: row.url, includingPropertiesForKeys: nil)) ?? []
        }
        return [row.url]
    }

    /// Moves the rows to the Trash with FileManager.trashItem, and nothing else: nothing here
    /// deletes. A folder that empties keeps existing. A launch agent is stopped first. A cache
    /// whose app opened since the scan stays where it is, and so does what the user skips: a row can
    /// be a folder with a skipped folder in it, and then the part of it that holds that one stays.
    /// Every file is looked at once more, without trusting the list: it has to lie where its kind of
    /// row comes from, and what an app left must not belong to another app that is installed now.
    static func move(_ rows: [CleanupItem], context: CleanupContext) -> CleanupMoved {
        var result = CleanupMoved()
        var context = context
        let agents = context.library("LaunchAgents").standardizedFileURL.path
        var tops: [CleanupCategory: Set<String>] = [:]
        lazy var installed = AppLeftovers.installed(context)
        lazy var signatures = AppLeftovers.signatures(context)
        func mayGo(_ target: URL, _ row: CleanupItem) -> Bool {
            let places = tops[row.category] ?? CleanupGuard.tops(row.category, in: context)
            tops[row.category] = places
            guard CleanupGuard.movable(target, in: context), CleanupGuard.fits(target, row.category, app: row.ownerURL, tops: places) else { return false }
            guard row.category == .uninstall || row.category == .leftovers, target.standardizedFileURL.path != row.ownerURL?.standardizedFileURL.path else { return true }
            let own = row.category == .uninstall ? row.ownerID : nil
            guard !AppLeftovers.belongsToAnother(target, owner: own, installed: installed, real: context.real) else { return false }
            // Only signatures say who shares a container. A row that named the others was ticked by hand, so it goes.
            guard target.deletingLastPathComponent().lastPathComponent == "Group Containers", own == nil || row.confidence == .certain else { return true }
            let name = target.lastPathComponent, team = String(name.prefix { $0 != "." })
            return !signatures.contains { $0.id != own?.lowercased() && ($0.groups.contains(name) || (own == nil && $0.team == team)) }
        }
        for row in rows where row.selectable {
            if row.category == .appCaches {
                // Looked at for every row, since an app can open while the question is on the screen.
                context.running = CleanupContext.openNow()
                if context.user(of: row.url.lastPathComponent, ownerID: row.ownerID) != nil {
                    result.skipped += 1
                    continue
                }
            }
            var any = false
            var stayed: Int64 = 0
            for target in targets(of: row) {
                // Gone since the list was made: macOS clears the window positions of an app when it opens.
                // Nothing of it stayed, so nothing is said about it.
                var info = stat()
                if lstat(target.path, &info) != 0, errno == ENOENT { continue }
                if context.keeps(target) {
                    result.kept += 1
                    stayed += DiskSize.of(target)
                    continue
                }
                guard mayGo(target, row) else {
                    result.failed += 1
                    stayed += DiskSize.of(target)
                    continue
                }
                if context.real, target.pathExtension == "plist", target.deletingLastPathComponent().standardizedFileURL.path == agents {
                    // A launch agent that is loaded would start again from memory; a failure means it was not loaded.
                    runProcess("/bin/launchctl", ["bootout", "gui/" + String(context.uid), target.path])
                }
                if (try? FileManager.default.trashItem(at: target, resultingItemURL: nil)) != nil {
                    result.moved += 1
                    any = true
                } else {
                    result.failed += 1
                    stayed += DiskSize.of(target)
                }
            }
            if any { result.bytes += max(0, row.bytes - stayed) }
        }
        return result
    }
}

/// One line of the question before a move: a path that goes to the Trash and the room it takes.
struct CleanupReviewLine: Identifiable, Sendable {
    let id: Int
    let path: String
    /// Empty for a line that belongs to the row above it: a file of it, whose size is in the row's own
    /// line, or a word about it.
    let size: String
}

/// The question before anything moves: every path that goes to the Trash, with its size and the
/// total. "Move to Trash" is the only button that acts. The window shows the lines in a sheet
/// (CleanupReviewSheet).
@MainActor
enum CleanupConfirm {
    static func lines(_ rows: [CleanupItem], context: CleanupContext) -> [CleanupReviewLine] {
        var out: [CleanupReviewLine] = []
        for row in rows {
            let size = DiskSize.text(row.bytes)
            if going([row], context).isEmpty {
                out.append(CleanupReviewLine(id: out.count, path: context.shows(row.url) + " (stays: it is on your skip list, or something in it is)", size: ""))
            } else if let real = row.linkTo {
                out.append(CleanupReviewLine(id: out.count, path: context.shows(row.url), size: "Link"))
                out.append(CleanupReviewLine(id: out.count, path: "Only the link goes. The app stays at " + context.shows(real), size: ""))
            } else if !row.members.isEmpty {
                let going = row.members.filter { !context.keeps($0) }
                for member in going { out.append(CleanupReviewLine(id: out.count, path: context.shows(member), size: "")) }
                out.append(CleanupReviewLine(id: out.count, path: String(going.count) + " files from " + context.shows(row.url), size: size))
            } else if row.empties {
                out.append(CleanupReviewLine(id: out.count, path: context.shows(row.url) + (context.holdsSkipped(row.url) ? "/ (what is in it, without what you skip)" : "/ (what is in it)"), size: size))
            } else {
                out.append(CleanupReviewLine(id: out.count, path: context.shows(row.url), size: size))
            }
        }
        return out
    }

    /// The rows of which something goes. One that is kept whole is only listed.
    private static func going(_ rows: [CleanupItem], _ context: CleanupContext) -> [CleanupItem] {
        rows.filter { row in
            if !row.members.isEmpty { return row.members.contains { !context.keeps($0) } }
            return row.empties ? !context.skips(row.url) : !context.keeps(row.url)
        }
    }

    static func title(_ rows: [CleanupItem], context: CleanupContext) -> String {
        let count = going(rows, context).count
        return "Move " + String(count) + (count == 1 ? " item" : " items") + " to the Trash?"
    }

    static func total(_ rows: [CleanupItem], context: CleanupContext) -> String {
        let going = going(rows, context)
        // What stays inside a folder that is emptied was measured with the rest of it.
        let most = going.contains { context.holdsSkipped($0.url) }
        let bytes = going.reduce(Int64(0)) { $0 + $1.bytes }
        return (bytes == 0 ? "" : (most ? "At most " : "") + DiskSize.text(bytes) + " in all. ") + "It stays in the Trash until you empty it."
    }
}

// MARK: Buttons

/// The rows that are buttons. Each runs a command that macOS or Homebrew carries out itself, so
/// what it removes does not go to the Trash: the user is told so, and the button names the command.
enum CleanupActions {
    /// The words on the confirmation before a button acts.
    @MainActor
    static func confirm(_ action: CleanupAction) -> Bool {
        let alert = NSAlert()
        switch action {
        case .emptyTrash:
            alert.messageText = "Empty the Trash?"
            alert.informativeText = "Items in the Trash are deleted permanently."
        case .brewCleanup:
            alert.messageText = "Run brew cleanup?"
            alert.informativeText = "Homebrew deletes its old downloads and versions itself. They do not go to the Trash."
        case .deleteSimulators:
            alert.messageText = "Run xcrun simctl delete unavailable?"
            alert.informativeText = "Simulators whose iOS version is gone are deleted. They do not go to the Trash."
        case .freePurgeable:
            alert.messageText = "Remove local Time Machine snapshots?"
            alert.informativeText = "This runs tmutil thinlocalsnapshots. The snapshots are deleted; backups on your Time Machine disk stay."
        }
        alert.alertStyle = .warning
        alert.addButton(withTitle: action.command)
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// Runs the command and says what came of it. Call it off the main thread.
    static func run(_ action: CleanupAction) -> String {
        switch action {
        case .emptyTrash:
            // Finder empties the Trash of every disk, as the Finder menu does.
            let result = MediaController.runScript("tell application \"Finder\" to empty trash")
            return result == nil ? "Could not empty the Trash. Allow Perch to control Finder in System Settings." : "Emptied the Trash."
        case .brewCleanup:
            guard let brew = Homebrew.path else { return "Homebrew is not installed." }
            let result = runProcess(brew, ["cleanup"])
            guard result.status == 0 else { return "brew cleanup stopped with an error." }
            let freed = result.output.split(separator: "\n").last { $0.contains("freed") }.flatMap { CleanupRules.brewSize(String($0)) }
            return freed.map { "Homebrew freed " + DiskSize.text($0) + "." } ?? "Homebrew has nothing more to remove."
        case .deleteSimulators:
            let result = runProcess("/usr/bin/xcrun", ["simctl", "delete", "unavailable"])
            return result.status == 0 ? "Deleted the unavailable simulators." : "simctl stopped with an error."
        case .freePurgeable:
            let result = runProcess("/usr/bin/tmutil", ["thinlocalsnapshots", "/", "999999999999", "4"])
            if result.status != 0 || result.output.lowercased().contains("root") { return CleanupItem.needsAdministrator + " to remove the snapshots." }
            return "Removed the local snapshots. macOS shows the room as free in a minute or two."
        }
    }
}

// MARK: Checks from the command line

/// --cleanup-dry-run [--home /path] [--root /path] prints, as JSON, every row each rule finds.
/// --leftovers-test <bundleID> [--home /path] prints what the uninstaller would show for that app.
/// Both move nothing.
@MainActor
enum CleanupCheck {
    static func run() -> Bool {
        let args = CommandLine.arguments
        if args.contains("--cleanup-dry-run") {
            let context = self.context()
            let started = Date()
            let rows = CleanupEngine.runAll(CleanupRules.all, context: context)
            print(json(rows, context: context))
            let ticked = rows.filter(\.chosen).reduce(Int64(0)) { $0 + $1.bytes }
            note(String(rows.count) + " rows, " + DiskSize.text(ticked) + " ticked, " + String(format: "%.1f s", Date().timeIntervalSince(started)) + (context.real ? "" : ", made-up home " + context.home.path))
            exit(0)
        }
        if args.contains("--apps-check") {
            // The Applications module's list of this Mac (or of --home), sizes measured; nothing moves.
            let context = self.context()
            let started = Date()
            let casks = context.real ? AppInventory.casks() : [:]
            var apps = AppInventory.list(context, casks: casks)
            for at in apps.indices { apps[at].bytes = DiskSize.of(apps[at].url) }
            let orphans = AppLeftovers.orphans(CleanupPass(context: context, apps: AppIndex.build(context), run: CleanupRun()))
            let stamp = ISO8601DateFormatter()
            for app in apps.sorted(by: { ($0.bytes ?? 0) > ($1.bytes ?? 0) }) {
                print([app.name, app.version, app.source.title, app.kind.title, app.lastOpened.map { stamp.string(from: $0) } ?? "never", DiskSize.text(app.bytes ?? 0), app.cask ?? ""].joined(separator: "\t"))
            }
            let counts: [String] = [
                String(apps.count) + " apps",
                String(apps.filter { $0.unused() }.count) + " not opened in 90 days",
                String(apps.filter { $0.kind == .intel }.count) + " Intel only",
                String(apps.filter { $0.source == .homebrew }.count) + " from Homebrew",
                String(apps.filter { $0.source == .appStore }.count) + " from the App Store",
                String(orphans.count) + " leftovers of removed apps",
                String(format: "%.1f s", Date().timeIntervalSince(started)),
            ]
            note(counts.joined(separator: ", "))
            // The Mach-O reader on made-up headers: a universal file, and a thin Intel one.
            let universal = Data([0xCA, 0xFE, 0xBA, 0xBE, 0, 0, 0, 2, 0x01, 0, 0, 0x07] + [UInt8](repeating: 0, count: 16) + [0x01, 0, 0, 0x0C] + [UInt8](repeating: 0, count: 16))
            let intel = Data([0xCF, 0xFA, 0xED, 0xFE, 0x07, 0, 0, 0x01])
            let read = AppInventory.kind(header: universal) == .universal && AppInventory.kind(header: intel) == .intel
            note(read ? "PASS: the Mach-O reader" : "FAIL: the Mach-O reader")
            exit(read ? 0 : 1)
        }
        if args.contains("--updates-check") {
            // The version reader and the appcast reader on made-up input, then the real check
            // (network: each app's appcast and itunes.apple.com).
            var wrong: [String] = []
            let pairs: [(String, String, ComparisonResult)] = [
                ("1.9", "1.10", .orderedAscending), ("2.0", "2", .orderedSame), ("3.5.10", "3.5.9", .orderedDescending), ("v1.0", "1.0", .orderedSame),
                ("1.0b2", "1.0b10", .orderedAscending), ("1.0b2", "1.0", .orderedAscending), ("1.0", "1.0.0-beta", .orderedDescending),
                ("2.0-rc1", "2.0", .orderedAscending), ("2.0-beta.3", "2.0-rc.1", .orderedAscending), ("1.1b1", "1.0", .orderedDescending),
                ("1.0-mac", "1.0", .orderedSame), ("3.8 (5)", "3.8.1 (6)", .orderedAscending), ("3.8 (5)", "3.8", .orderedSame),
            ]
            for (a, b, expected) in pairs where AppUpdates.compare(a, b) != expected { wrong.append(a + " vs " + b) }
            let feed = """
            <rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel>
            <item><enclosure url="https://example.com/a.zip" sparkle:version="120" sparkle:shortVersionString="1.2"/></item>
            <item><sparkle:version>140</sparkle:version><sparkle:shortVersionString>1.4</sparkle:shortVersionString><enclosure url="https://example.com/b.zip"/></item>
            <item><enclosure url="https://example.com/r.zip" sparkle:version="145" sparkle:shortVersionString="1.5rc1"/></item>
            <item><sparkle:channel>beta</sparkle:channel><enclosure url="https://example.com/c.zip" sparkle:version="150" sparkle:shortVersionString="1.5b1"/></item>
            <item><sparkle:minimumSystemVersion>99.0</sparkle:minimumSystemVersion><enclosure url="https://example.com/d.zip" sparkle:version="160" sparkle:shortVersionString="1.6"/></item>
            <item><enclosure url="https://example.com/e.zip" sparkle:os="windows" sparkle:version="170" sparkle:shortVersionString="1.7"/></item>
            </channel></rss>
            """
            if AppUpdates.unfinished("5a4fa5eb3 (2026-12-15)") || !AppUpdates.unfinished("20241105b1") { wrong.append("a commit was read as a beta, or a beta as a commit") }
            let items = AppUpdates.items(appcast: Data(feed.utf8)) ?? []
            for (trying, version) in [(false, "140"), (true, "145")] {
                let newest = AppUpdates.newest(items, unfinished: trying)
                if newest?.version != version { wrong.append("appcast gave " + (newest?.short ?? "nothing") + (trying ? " to somebody with a beta" : "")) }
            }
            if AppUpdates.items(appcast: Data("<html><body>Sign in</body></html>".utf8)) != nil { wrong.append("a web page was read as an appcast") }
            note(wrong.isEmpty ? "PASS: versions and appcasts" : "FAIL: " + wrong.joined(separator: "; "))
            let started = Date()
            let probes = AppInventory.list(.live(), casks: AppInventory.casks()).map(AppUpdates.probe)
            let lock = NSLock()
            var found = AppUpdates.Found()
            let done = DispatchSemaphore(value: 0)
            Task.detached {
                let list = await AppUpdates.check(probes)
                lock.withLock { found = list }
                done.signal()
            }
            done.wait()
            for update in found.updates { print([update.name, update.installed, update.latest, update.sourceTitle].joined(separator: "\t")) }
            note(String(probes.count) + " apps, " + String(found.asked) + " asked about, " + String(found.unanswered) + " without an answer, " + String(found.updates.count) + " updates, " + String(format: "%.1f s", Date().timeIntervalSince(started)))
            exit(wrong.isEmpty ? 0 : 1)
        }
        if let id = CommandLine.value(after: "--leftovers-test") {
            let context = self.context()
            let pass = CleanupPass(context: context, apps: AppIndex.build(context), run: CleanupRun())
            guard let app = AppLeftovers.find(id, pass) else {
                note("No app with the bundle identifier " + id)
                exit(1)
            }
            print(json(AppLeftovers.leftovers(app, pass), context: context))
            note(app.name + " at " + app.url.path + ", team " + (app.teamID ?? "none"))
            exit(0)
        }
        return false
    }

    private static func context() -> CleanupContext {
        guard let home = CommandLine.value(after: "--home") else { return .live() }
        return .fake(home: URL(fileURLWithPath: home), root: CommandLine.value(after: "--root").map { URL(fileURLWithPath: $0) })
    }

    /// One object a line, inside one array, so the output is JSON and still reads line by line.
    private static func json(_ rows: [CleanupItem], context: CleanupContext) -> String {
        let lines = rows.compactMap { row -> String? in
            var object: [String: Any] = [
                "category": row.category.rawValue, "title": row.title, "path": row.url.path, "bytes": row.bytes,
                "chosen": row.chosen, "confidence": row.confidence.rawValue,
            ]
            if let reason = row.reason { object["reason"] = reason }
            if let locked = row.locked { object["locked"] = locked }
            if let action = row.action { object["action"] = action.command }
            if let owner = row.ownerApp { object["owner"] = owner }
            if row.empties { object["empties"] = true }
            if !row.members.isEmpty { object["members"] = row.members.map(\.path) }
            guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes]) else { return nil }
            return String(data: data, encoding: .utf8)
        }
        return "[\n" + lines.joined(separator: ",\n") + "\n]"
    }

    private static func note(_ text: String) {
        FileHandle.standardError.write((text + "\n").data(using: .utf8) ?? Data())
    }
}
