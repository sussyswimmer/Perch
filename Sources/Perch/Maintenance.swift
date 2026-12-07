import AppKit
import SwiftUI

// Housekeeping: files that can be thrown away, apps with what they leave behind, and Homebrew.
// Nothing here deletes. Everything that goes, goes to the Trash, where it can be taken back. The
// finding is done by the cleanup engine (CleanupRules.swift, AppLeftovers.swift); this file holds
// the panel's front for it, the sizes, and Homebrew.

struct SizedItem: Identifiable, Equatable {
    var id: String { url.path }
    let url: URL
    let title: String
    let detail: String
    var bytes: Int64
    var chosen: Bool
}

enum DiskSize {
    /// The room a file or a folder with everything in it takes on disk. A file with several hard
    /// links is counted once. Links to other places are not followed. With stop, the walk asks now
    /// and then whether to give up, and returns what it counted so far.
    nonisolated static func of(_ url: URL, stop: (@Sendable () -> Bool)? = nil) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey, .linkCountKey, .fileResourceIdentifierKey]
        if let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true {
            return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [], errorHandler: { _, _ in true }) else { return 0 }
        var total: Int64 = 0
        var linked = Set<NSObject>()
        var count = 0
        for case let item as URL in walker {
            count += 1
            if count % 2048 == 0, stop?() == true { break }
            guard let values = try? item.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
            if (values.linkCount ?? 1) > 1, let file = values.fileResourceIdentifier as? NSObject, !linked.insert(file).inserted { continue }
            total += Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }
        return total
    }

    static func text(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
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

// MARK: Uninstaller

struct InstalledApp: Identifiable, Equatable {
    var id: String { url.path }
    let url: URL
    let name: String
    let bundleID: String
}

@MainActor
final class Uninstaller: ObservableObject {
    static let shared = Uninstaller()
    @Published private(set) var apps: [InstalledApp] = []
    @Published var query = ""
    @Published private(set) var selected: InstalledApp?
    /// The app itself first, then what it left (AppLeftovers).
    @Published var parts: [CleanupItem] = []
    @Published private(set) var busy = false
    @Published private(set) var note: String?

    private init() {}

    var shown: [InstalledApp] {
        let typed = query.trimmingCharacters(in: .whitespaces).lowercased()
        return typed.isEmpty ? apps : apps.filter { $0.name.lowercased().contains(typed) }
    }

    func load() {
        guard apps.isEmpty else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            var found: [InstalledApp] = []
            let folders = [URL(fileURLWithPath: "/Applications"), FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")]
            for folder in folders {
                for url in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? [] where url.pathExtension == "app" {
                    guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier, !id.hasPrefix("com.apple.") else { continue }
                    found.append(InstalledApp(url: url, name: url.deletingPathExtension().lastPathComponent, bundleID: id))
                }
            }
            let list = found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            DispatchQueue.main.async { MainActor.assumeIsolated { Uninstaller.shared.apps = list } }
        }
    }

    func choose(_ app: InstalledApp?) {
        selected = app
        parts = []
        note = nil
        guard let app else { return }
        busy = true
        let context = CleanupContext.live()
        DispatchQueue.global(qos: .userInitiated).async {
            let pass = CleanupPass(context: context, apps: AppIndex.build(context), run: CleanupRun())
            let record = AppLeftovers.record(at: app.url) ?? AppRecord(url: app.url, name: app.name, bundleID: app.bundleID, executable: nil, teamID: nil)
            let found = AppLeftovers.leftovers(record, pass)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard Uninstaller.shared.selected == app else { return }
                    Uninstaller.shared.parts = found
                    Uninstaller.shared.busy = false
                }
            }
        }
    }

    /// Asks first, with every path listed, then moves the ticked parts to the Trash.
    func uninstall() {
        guard let app = selected, !busy else { return }
        if NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == app.bundleID }) {
            note = "Quit " + app.name + " first."
            return
        }
        let chosen = parts.filter { $0.chosen && $0.selectable }
        guard !chosen.isEmpty else { return }
        MenuPanel.shared.run {
            let context = CleanupContext.live()
            let go = CleanupConfirm.ask(chosen, context: context)
            if go { Uninstaller.shared.move(app, chosen, context: context) }
            MenuPanel.shared.show(page: .uninstaller)
        }
    }

    private func move(_ app: InstalledApp, _ chosen: [CleanupItem], context: CleanupContext) {
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let result = CleanupTrash.move(chosen, context: context)
            let text = result.failed == 0
                ? app.name + " is in the Trash, with " + DiskSize.text(result.bytes) + "."
                : String(result.moved) + " of " + String(result.moved + result.failed) + " parts went to the Trash. The rest needs an administrator; drag the app to the Trash in Finder."
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let tools = Uninstaller.shared
                    tools.busy = false
                    tools.selected = nil
                    tools.parts = []
                    tools.apps.removeAll { !FileManager.default.fileExists(atPath: $0.url.path) }
                    tools.note = text
                }
            }
        }
    }

    func showDemo() {
        let apps = ["Figma", "Notion", "Raycast", "Slack", "Zoom"].map { InstalledApp(url: URL(fileURLWithPath: "/Applications/" + $0 + ".app"), name: $0, bundleID: "com.example." + $0.lowercased()) }
        self.apps = apps
    }
}

// MARK: Homebrew

struct BrewPackage: Identifiable, Equatable {
    var id: String { name }
    let name: String
    let installed: String
    let latest: String
    let cask: Bool
}

@MainActor
final class Brew: ObservableObject {
    static let shared = Brew()
    @Published private(set) var outdated: [BrewPackage] = []
    @Published private(set) var count: (formulae: Int, casks: Int)?
    @Published private(set) var busy: String?
    @Published private(set) var note: String?
    @Published private(set) var log = ""

    private init() {}

    nonisolated static var path: String? {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    var installed: Bool { Self.path != nil }

    /// Asks Homebrew what is out of date. With fetch, Homebrew first reads its catalog again.
    func check(fetch: Bool) {
        guard let brew = Self.path, busy == nil else { return }
        busy = fetch ? "Reading the catalog…" : "Checking…"
        note = nil
        DispatchQueue.global(qos: .userInitiated).async {
            if fetch { _ = runProcess(brew, ["update", "--quiet"]) }
            let result = runProcess(brew, ["outdated", "--json=v2"])
            let list = Brew.outdated(result.output)
            let formulae = runProcess(brew, ["list", "--formula", "-1"]).output.split(separator: "\n").count
            let casks = runProcess(brew, ["list", "--cask", "-1"]).output.split(separator: "\n").count
            let failed = result.status != 0
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let tools = Brew.shared
                    tools.outdated = list.sorted { $0.name < $1.name }
                    tools.count = (formulae, casks)
                    tools.busy = nil
                    tools.note = failed ? "Homebrew didn’t answer" : list.isEmpty ? "All up to date" : nil
                }
            }
        }
    }

    /// The packages in the answer of brew outdated --json=v2.
    nonisolated static func outdated(_ output: String) -> [BrewPackage] {
        var list: [BrewPackage] = []
        // The answer can have warnings before it: the JSON starts at the first brace.
        guard let start = output.firstIndex(of: "{"), let data = String(output[start...]).data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return list }
        for (key, cask) in [("formulae", false), ("casks", true)] {
            for entry in root[key] as? [[String: Any]] ?? [] {
                guard let name = entry["name"] as? String else { continue }
                let installed = (entry["installed_versions"] as? [String])?.last ?? (entry["installed_versions"] as? String) ?? ""
                list.append(BrewPackage(name: name, installed: installed, latest: entry["current_version"] as? String ?? "", cask: cask))
            }
        }
        return list
    }

    /// Updates one package, or all of them when none is named.
    func upgrade(_ package: BrewPackage?) {
        guard let brew = Self.path, busy == nil else { return }
        busy = "Updating " + (package?.name ?? "everything") + "…"
        var args = ["upgrade"]
        if let package {
            args.append(package.cask ? "--cask" : "--formula")
            args.append(package.name)
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let result = runProcess(brew, args)
            let tail = result.output.split(separator: "\n").suffix(12).joined(separator: "\n")
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    Brew.shared.busy = nil
                    Brew.shared.log = tail
                    Brew.shared.check(fetch: false)
                    if result.status != 0 { Brew.shared.note = "Update failed. Try it in Terminal." }
                }
            }
        }
    }

    func showDemo() {
        outdated = [
            BrewPackage(name: "ffmpeg", installed: "7.0.2", latest: "7.1", cask: false),
            BrewPackage(name: "node", installed: "22.9.0", latest: "23.1.0", cask: false),
            BrewPackage(name: "visual-studio-code", installed: "1.94.0", latest: "1.95.1", cask: true),
        ]
        count = (148, 31)
    }
}
