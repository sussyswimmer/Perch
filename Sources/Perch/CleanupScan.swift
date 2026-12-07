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
        scanning = true
        generation += 1
        let mine = generation
        let run = CleanupRun()
        current = run
        found = [:]
        finished = []
        items = []
        order = rules.map(\.id)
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
        func row(_ path: String, _ title: String, _ bytes: Int64, _ category: CleanupCategory, _ confidence: Confidence = .certain, reason: String? = nil, locked: String? = nil) -> CleanupItem {
            var item = CleanupItem(
                URL(fileURLWithPath: "/Users/you/" + path), title: title, detail: "~/" + path, bytes: bytes,
                chosen: confidence == .certain && locked == nil, confidence: confidence, category: category, reason: reason
            )
            item.locked = locked
            item.empties = category == .appCaches || category == .xcode
            return item
        }
        items = [
            row("Library/Caches/com.spotify.client", "Spotify", 2_140_000_000, .appCaches),
            row("Library/Caches/com.apple.Safari", "Safari", 412_000_000, .appCaches, locked: "Skipped while Safari is open"),
            row("Library/Developer/Xcode/DerivedData", "Xcode build files", 2_310_000_000, .xcode),
            row("Library/Developer/Xcode/Archives", "Xcode archives", 840_000_000, .xcode, .unsure, reason: "Builds you archived"),
            row("Library/Application Support/com.tinyspeck.slackmacgap", "Slack", 612_000_000, .leftovers, .likely, reason: "No installed app uses this"),
            row(".npm/_cacache", "npm cache", 912_000_000, .developer, .likely, reason: "Downloaded again when a project needs it"),
        ]
        finished = Set(items.map(\.category))
        scanning = false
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
        var text = "Moved about " + DiskSize.text(bytes) + " to the Trash."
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

/// The question before anything moves: every path that goes to the Trash, with its size and the
/// total. "Move to Trash" is the only button that acts.
@MainActor
enum CleanupConfirm {
    static func ask(_ rows: [CleanupItem], context: CleanupContext) -> Bool {
        let total = rows.reduce(Int64(0)) { $0 + $1.bytes }
        var lines: [String] = []
        for row in rows {
            let size = DiskSize.text(row.bytes)
            if !row.members.isEmpty {
                lines += row.members.map { context.shows($0) }
                lines.append("    " + size + " in all")
            } else if row.empties {
                lines.append(context.shows(row.url) + "/  (everything in it)    " + size)
            } else {
                lines.append(context.shows(row.url) + "    " + size)
            }
        }
        let alert = NSAlert()
        alert.messageText = "Move " + String(rows.count) + (rows.count == 1 ? " item" : " items") + " to the Trash?"
        alert.informativeText = DiskSize.text(total) + " in all. It stays in the Trash until you empty it."
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 480, height: 220))
        text.string = lines.joined(separator: "\n")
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
