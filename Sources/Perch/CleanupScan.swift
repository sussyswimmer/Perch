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

    var chosenBytes: Int64 { items.filter { $0.chosen && $0.selectable }.reduce(0) { $0 + $1.bytes } }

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

/// The Cleaner page of the menu bar panel, in front of the cleanup scanner. The scan and its rows
/// are CleanupScanner's; this adds the move, with the question before it, and what to say after.
@MainActor
final class Cleaner: ObservableObject {
    static let shared = Cleaner()
    @Published private(set) var moving = false
    @Published private(set) var note: String?
    /// The group whose button is running its command.
    @Published private(set) var acting: CleanupCategory?

    private var scanner: CleanupScanner { CleanupScanner.shared }

    private init() {}

    var items: [CleanupItem] { scanner.items }
    var scanning: Bool { scanner.scanning || moving }
    var chosenBytes: Int64 { scanner.chosenBytes }

    func scan() {
        guard !moving else { return }
        note = nil
        scanner.scan()
    }

    /// Asks first, with every path listed; then moves what is ticked to the Trash and scans again.
    func clean() {
        let chosen = scanner.items.filter { $0.chosen && $0.selectable }
        guard !chosen.isEmpty, !scanning else { return }
        // The panel closes for the question, and opens again on this page after it.
        MenuPanel.shared.run {
            let context = CleanupContext.live()
            let go = CleanupConfirm.ask(chosen, context: context)
            if go { Cleaner.shared.move(chosen, context: context) }
            MenuPanel.shared.show(page: .cleaner)
        }
    }

    /// Moves rows the user has already confirmed, then scans again.
    func move(_ rows: [CleanupItem], context: CleanupContext) {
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
    /// From the panel, the panel closes for the question and opens again on this page.
    func perform(_ item: CleanupItem, fromPanel: Bool = false) {
        guard let action = item.action, item.locked == nil, acting == nil else { return }
        let ask = {
            if CleanupActions.confirm(action) { Cleaner.shared.act(action, category: item.category) }
            if fromPanel { MenuPanel.shared.show(page: .cleaner) }
        }
        if fromPanel { MenuPanel.shared.run(ask) } else { ask() }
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
    var bytes: Int64 = 0

    /// What the user reads after a move.
    var summary: String {
        var text = "Moved " + DiskSize.text(bytes) + " to the Trash."
        if skipped > 0 { text += " " + String(skipped) + (skipped == 1 ? " item was" : " items were") + " in use and stayed." }
        if failed > 0 { text += " " + String(failed) + (failed == 1 ? " item" : " items") + " could not be moved." }
        return text + " Empty the Trash to get the room back."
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
    /// whose app opened since the scan stays where it is.
    static func move(_ rows: [CleanupItem], context: CleanupContext) -> CleanupMoved {
        var result = CleanupMoved()
        let agents = context.library("LaunchAgents").standardizedFileURL.path
        for row in rows where row.selectable {
            if row.category == .appCaches, context.user(of: row.url.lastPathComponent, ownerID: row.ownerID) != nil {
                result.skipped += 1
                continue
            }
            var any = false
            for target in targets(of: row) {
                guard CleanupGuard.movable(target, in: context) else {
                    result.failed += 1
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
                }
            }
            if any { result.bytes += row.bytes }
        }
        return result
    }
}

/// One line of the question before a move: a path that goes to the Trash and the room it takes.
struct CleanupReviewLine: Identifiable, Sendable {
    let id: Int
    let path: String
    /// Empty for a file listed under its row, whose size is in the row's own line.
    let size: String
}

/// The question before anything moves: every path that goes to the Trash, with its size and the
/// total. "Move to Trash" is the only button that acts. The panel asks with an alert; the window
/// shows the same lines in a sheet (CleanupReviewSheet).
@MainActor
enum CleanupConfirm {
    static func lines(_ rows: [CleanupItem], context: CleanupContext) -> [CleanupReviewLine] {
        var out: [CleanupReviewLine] = []
        for row in rows {
            let size = DiskSize.text(row.bytes)
            if !row.members.isEmpty {
                for member in row.members { out.append(CleanupReviewLine(id: out.count, path: context.shows(member), size: "")) }
                out.append(CleanupReviewLine(id: out.count, path: String(row.members.count) + " files from " + context.shows(row.url), size: size))
            } else if row.empties {
                out.append(CleanupReviewLine(id: out.count, path: context.shows(row.url) + "/ (what is in it)", size: size))
            } else {
                out.append(CleanupReviewLine(id: out.count, path: context.shows(row.url), size: size))
            }
        }
        return out
    }

    static func title(_ rows: [CleanupItem]) -> String {
        "Move " + String(rows.count) + (rows.count == 1 ? " item" : " items") + " to the Trash?"
    }

    static func total(_ rows: [CleanupItem]) -> String {
        DiskSize.text(rows.reduce(Int64(0)) { $0 + $1.bytes }) + " in all. It stays in the Trash until you empty it."
    }

    static func ask(_ rows: [CleanupItem], context: CleanupContext) -> Bool {
        let alert = NSAlert()
        alert.messageText = title(rows)
        alert.informativeText = total(rows)
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 480, height: 220))
        text.string = lines(rows, context: context).map { $0.size.isEmpty ? "    " + $0.path : $0.path + "    " + $0.size }.joined(separator: "\n")
        text.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        text.isEditable = false
        text.textContainerInset = NSSize(width: 4, height: 6)
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 480, height: 220))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.documentView = text
        alert.accessoryView = scroll
        alert.addButton(withTitle: "Move to Trash")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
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
        if args.contains("--startup-check") {
            // Startup & Extensions as the window reads them, on this Mac or on --home; nothing changes.
            let context = self.context()
            let items = StartupScan.all(context)
            for item in items {
                var state: [String] = []
                if item.running { state.append("running") }
                if item.off { state.append("off") }
                if item.programMissing { state.append("program gone") }
                if item.admin { state.append("admin") }
                print([item.group.rawValue, item.title, item.detail, state.joined(separator: ","), context.shows(item.url)].joined(separator: "\t"))
            }
            let counts = StartupGroup.allCases.map { group in String(items.filter { $0.group == group }.count) + " " + group.title.lowercased() }
            note(counts.joined(separator: ", "))
            exit(0)
        }
        if args.contains("--updates-check") {
            // The version reader and the appcast reader on made-up input, then the real check
            // (network: each app's appcast and itunes.apple.com).
            var wrong: [String] = []
            let pairs: [(String, String, ComparisonResult)] = [("1.9", "1.10", .orderedAscending), ("2.0", "2", .orderedSame), ("3.5.10", "3.5.9", .orderedDescending), ("1.0b2", "1.0b10", .orderedAscending)]
            for (a, b, expected) in pairs where AppUpdates.compare(a, b) != expected { wrong.append(a + " vs " + b) }
            let feed = """
            <rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel>
            <item><enclosure url="https://example.com/a.zip" sparkle:version="120" sparkle:shortVersionString="1.2"/></item>
            <item><sparkle:version>140</sparkle:version><sparkle:shortVersionString>1.4</sparkle:shortVersionString><enclosure url="https://example.com/b.zip"/></item>
            <item><sparkle:channel>beta</sparkle:channel><enclosure url="https://example.com/c.zip" sparkle:version="150" sparkle:shortVersionString="1.5b1"/></item>
            <item><sparkle:minimumSystemVersion>99.0</sparkle:minimumSystemVersion><enclosure url="https://example.com/d.zip" sparkle:version="160" sparkle:shortVersionString="1.6"/></item>
            </channel></rss>
            """
            let newest = AppUpdates.newest(appcast: Data(feed.utf8))
            if newest?.version != "140" || newest?.short != "1.4" { wrong.append("appcast gave " + (newest?.short ?? "nothing")) }
            note(wrong.isEmpty ? "PASS: versions and appcasts" : "FAIL: " + wrong.joined(separator: "; "))
            let started = Date()
            let probes = AppInventory.list(.live(), casks: AppInventory.casks()).map(AppUpdates.probe)
            let lock = NSLock()
            var found: [AppUpdate] = []
            let done = DispatchSemaphore(value: 0)
            Task.detached {
                let list = await AppUpdates.check(probes)
                lock.withLock { found = list }
                done.signal()
            }
            done.wait()
            for update in found { print([update.name, update.installed, update.latest, update.sourceTitle].joined(separator: "\t")) }
            let asked = probes.filter { $0.cask == nil && ($0.source == .appStore || $0.feed != nil) }.count
            note(String(probes.count) + " apps, " + String(asked) + " asked over the network, " + String(found.count) + " updates, " + String(format: "%.1f s", Date().timeIntervalSince(started)))
            exit(wrong.isEmpty ? 0 : 1)
        }
        if args.contains("--lens-test") {
            // Space Lens: first a made-up folder with known sizes, then the home folder (or the
            // folder after the flag) with the time and memory the walk took.
            let fixture = lensFixture()
            note(fixture ?? "PASS: Space Lens counted the made-up folder exactly")
            var root = context().home
            if let path = value(after: "--lens-test"), !path.hasPrefix("--") { root = URL(fileURLWithPath: path) }
            let started = Date()
            let tree = LensWalk(root: root).run()
            let seconds = Date().timeIntervalSince(started)
            var usage = rusage()
            getrusage(RUSAGE_SELF, &usage)
            for child in tree.children.prefix(12) {
                print(DiskSize.text(child.bytes) + "\t" + child.name + (child.locked ? "\tlocked" : ""))
            }
            let parts: [String] = [
                root.path + ": " + DiskSize.text(tree.bytes),
                String(tree.files) + " files",
                String(tree.count) + " nodes kept",
                String(format: "%.1f s", seconds),
                "peak memory " + DiskSize.text(Int64(usage.ru_maxrss)),
            ]
            note(parts.joined(separator: ", "))
            exit(fixture == nil ? 0 : 1)
        }
        if let id = value(after: "--leftovers-test") {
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

    /// A folder with a 3 MB file and a second name for it, five small files, a link to the top of
    /// the disk and a folder no one can open. Nil when Space Lens counts it as it should.
    private static func lensFixture() -> String? {
        let files = FileManager.default
        let top = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("perch-lens-" + UUID().uuidString)
        let closed = top.appendingPathComponent("closed")
        defer {
            try? files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: closed.path)
            try? files.removeItem(at: top)
        }
        do {
            try files.createDirectory(at: top.appendingPathComponent("sub"), withIntermediateDirectories: true)
            try files.createDirectory(at: closed, withIntermediateDirectories: true)
            let big = top.appendingPathComponent("big.bin")
            try Data(repeating: 7, count: 3_000_000).write(to: big)
            try files.linkItem(at: big, to: top.appendingPathComponent("sub/same.bin"))
            for index in 0..<5 { try Data(repeating: 1, count: 10_000).write(to: top.appendingPathComponent("small-" + String(index) + ".txt")) }
            try files.createSymbolicLink(at: top.appendingPathComponent("out"), withDestinationURL: URL(fileURLWithPath: "/"))
            try files.setAttributes([.posixPermissions: 0], ofItemAtPath: closed.path)
        } catch {
            return "FAIL: could not make the made-up folder: " + error.localizedDescription
        }
        func allocated(_ name: String) -> Int64 {
            let values = try? top.appendingPathComponent(name).resourceValues(forKeys: [.totalFileAllocatedSizeKey])
            return Int64(values?.totalFileAllocatedSize ?? 0)
        }
        let small = (0..<5).reduce(Int64(0)) { $0 + allocated("small-" + String($1) + ".txt") }
        let expected = allocated("big.bin") + small
        let tree = LensWalk(root: top).run()
        let names = Set(tree.children.map(\.name))
        let smaller = tree.children.first { $0.kind == .smaller }
        var wrong: [String] = []
        if tree.bytes != expected { wrong.append("total " + String(tree.bytes) + ", expected " + String(expected)) }
        if smaller?.files != 5 || smaller?.bytes != small { wrong.append("smaller items wrong") }
        if names.contains("out") { wrong.append("followed the link") }
        if tree.children.first(where: { $0.name == "closed" })?.locked != true { wrong.append("the closed folder is not marked") }
        if tree.children.first(where: { $0.name == "big.bin" })?.kind != .file { wrong.append("the big file has no node of its own") }
        return wrong.isEmpty ? nil : "FAIL: Space Lens " + wrong.joined(separator: "; ")
    }

    private static func value(after flag: String) -> String? {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: flag), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }

    private static func context() -> CleanupContext {
        guard let home = value(after: "--home") else { return .live() }
        return .fake(home: URL(fileURLWithPath: home), root: value(after: "--root").map { URL(fileURLWithPath: $0) })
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
