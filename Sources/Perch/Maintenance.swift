import AppKit
import SwiftUI

// Housekeeping: files that can be thrown away, apps with what they leave behind, and Homebrew.
// Nothing here deletes. Everything that goes, goes to the Trash, where it can be taken back.

struct SizedItem: Identifiable, Equatable {
    var id: String { url.path }
    let url: URL
    let title: String
    let detail: String
    var bytes: Int64
    var chosen: Bool
}

enum DiskSize {
    /// The room a file or a folder with everything in it takes on disk.
    nonisolated static func of(_ url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey]
        if let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true {
            return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [], errorHandler: { _, _ in true }) else { return 0 }
        var total: Int64 = 0
        for case let item as URL in walker {
            guard let values = try? item.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
            total += Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }
        return total
    }

    static func text(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

// MARK: Cleaner

@MainActor
final class Cleaner: ObservableObject {
    static let shared = Cleaner()
    @Published var items: [SizedItem] = []
    @Published private(set) var scanning = false
    @Published private(set) var note: String?

    private init() {}

    var chosenBytes: Int64 { items.filter(\.chosen).reduce(0) { $0 + $1.bytes } }

    /// The places that fill up and that apps make again by themselves.
    private nonisolated static func places() -> [(url: URL, title: String, detail: String, each: Bool, chosen: Bool)] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let library = home.appendingPathComponent("Library")
        return [
            (library.appendingPathComponent("Caches"), "App caches", "~/Library/Caches", true, true),
            (library.appendingPathComponent("Logs"), "Logs", "~/Library/Logs", true, true),
            (library.appendingPathComponent("Developer/Xcode/DerivedData"), "Xcode build files", "~/Library/Developer/Xcode/DerivedData", false, true),
            (library.appendingPathComponent("Developer/Xcode/iOS DeviceSupport"), "Xcode device files", "~/Library/Developer/Xcode/iOS DeviceSupport", false, false),
            (library.appendingPathComponent("Developer/CoreSimulator/Caches"), "Simulator caches", "~/Library/Developer/CoreSimulator/Caches", false, true),
            (home.appendingPathComponent(".npm/_cacache"), "npm cache", "~/.npm/_cacache", false, false),
            (library.appendingPathComponent("Caches/Homebrew"), "Homebrew downloads", "~/Library/Caches/Homebrew", false, true),
        ]
    }

    func scan() {
        guard !scanning else { return }
        scanning = true
        note = nil
        DispatchQueue.global(qos: .userInitiated).async {
            var found: [SizedItem] = []
            for place in Self.places() {
                guard FileManager.default.fileExists(atPath: place.url.path) else { continue }
                if place.each {
                    // One row for the folder as a whole; what goes to the Trash is its contents.
                    let bytes = DiskSize.of(place.url)
                    if bytes > 1_000_000 { found.append(SizedItem(url: place.url, title: place.title, detail: place.detail, bytes: bytes, chosen: place.chosen)) }
                } else {
                    let bytes = DiskSize.of(place.url)
                    if bytes > 1_000_000 { found.append(SizedItem(url: place.url, title: place.title, detail: place.detail, bytes: bytes, chosen: place.chosen)) }
                }
            }
            // The Homebrew downloads are inside the app caches: counted once.
            if let caches = found.firstIndex(where: { $0.title == "App caches" }), let brew = found.first(where: { $0.title == "Homebrew downloads" }) {
                found[caches].bytes = max(0, found[caches].bytes - brew.bytes)
            }
            let list = found.sorted { $0.bytes > $1.bytes }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    Cleaner.shared.items = list
                    Cleaner.shared.scanning = false
                    if list.isEmpty { Cleaner.shared.note = "Nothing worth cleaning was found." }
                }
            }
        }
    }

    /// Moves what is chosen to the Trash. A folder of caches keeps existing; its contents go.
    func clean() {
        let chosen = items.filter(\.chosen)
        guard !chosen.isEmpty, !scanning else { return }
        scanning = true
        DispatchQueue.global(qos: .userInitiated).async {
            var freed: Int64 = 0
            var failed = 0
            let manager = FileManager.default
            for item in chosen {
                let contents = (try? manager.contentsOfDirectory(at: item.url, includingPropertiesForKeys: nil)) ?? []
                var moved = 0
                for entry in contents {
                    if (try? manager.trashItem(at: entry, resultingItemURL: nil)) != nil { moved += 1 } else { failed += 1 }
                }
                if moved > 0 { freed += item.bytes }
            }
            let text = "Moved about " + DiskSize.text(freed) + " to the Trash." + (failed > 0 ? " " + String(failed) + " items were in use and stayed." : "") + " Empty the Trash to get the room back."
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    Cleaner.shared.scanning = false
                    Cleaner.shared.scan()
                    Cleaner.shared.note = text
                }
            }
        }
    }

    func showDemo() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        items = [
            SizedItem(url: home.appendingPathComponent("Library/Caches"), title: "App caches", detail: "~/Library/Caches", bytes: 4_820_000_000, chosen: true),
            SizedItem(url: home.appendingPathComponent("Library/Developer/Xcode/DerivedData"), title: "Xcode build files", detail: "~/Library/Developer/Xcode/DerivedData", bytes: 2_310_000_000, chosen: true),
            SizedItem(url: home.appendingPathComponent("Library/Logs"), title: "Logs", detail: "~/Library/Logs", bytes: 186_000_000, chosen: true),
            SizedItem(url: home.appendingPathComponent(".npm/_cacache"), title: "npm cache", detail: "~/.npm/_cacache", bytes: 912_000_000, chosen: false),
        ]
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
    /// The app itself first, then what it left in the Library.
    @Published var parts: [SizedItem] = []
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
        DispatchQueue.global(qos: .userInitiated).async {
            let found = Self.leftovers(app)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard Uninstaller.shared.selected == app else { return }
                    Uninstaller.shared.parts = found
                    Uninstaller.shared.busy = false
                }
            }
        }
    }

    /// The app and the files in the Library that carry its bundle identifier. Matching is by the
    /// whole identifier only, so files of another app are never picked up by a similar name.
    private nonisolated static func leftovers(_ app: InstalledApp) -> [SizedItem] {
        let manager = FileManager.default
        let library = manager.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        var out = [SizedItem(url: app.url, title: app.name + ".app", detail: "The app", bytes: DiskSize.of(app.url), chosen: true)]
        let id = app.bundleID
        let exact: [(String, String)] = [
            ("Application Support/" + id, "Its data"), ("Caches/" + id, "Cache"), ("Preferences/" + id + ".plist", "Settings"),
            ("Saved Application State/" + id + ".savedState", "Window positions"), ("Containers/" + id, "Sandbox container"),
            ("HTTPStorages/" + id, "Web storage"), ("WebKit/" + id, "Web data"), ("Logs/" + id, "Logs"),
            ("Application Scripts/" + id, "Scripts"), ("Cookies/" + id + ".binarycookies", "Cookies"),
            ("Application Support/" + app.name, "Its data"), ("Caches/" + app.name, "Cache"), ("Logs/" + app.name, "Logs"),
        ]
        for (path, what) in exact {
            let url = library.appendingPathComponent(path)
            guard manager.fileExists(atPath: url.path) else { continue }
            // A folder named only after the app may belong to something else: shown, not chosen.
            let byName = !path.contains(id)
            out.append(SizedItem(url: url, title: what, detail: "~/Library/" + path, bytes: DiskSize.of(url), chosen: !byName))
        }
        for folder in ["LaunchAgents", "Group Containers"] {
            let base = library.appendingPathComponent(folder)
            for url in (try? manager.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? [] {
                let name = url.lastPathComponent
                guard name == id || name.hasPrefix(id + ".") || name.hasSuffix("." + id) else { continue }
                out.append(SizedItem(url: url, title: folder == "LaunchAgents" ? "Starts at login" : "Shared data", detail: "~/Library/" + folder + "/" + name, bytes: DiskSize.of(url), chosen: true))
            }
        }
        return out
    }

    func uninstall() {
        guard let app = selected, !busy else { return }
        if NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == app.bundleID }) {
            note = "Quit " + app.name + " first."
            return
        }
        let chosen = parts.filter(\.chosen)
        guard !chosen.isEmpty else { return }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            var moved = 0
            var bytes: Int64 = 0
            for part in chosen where (try? FileManager.default.trashItem(at: part.url, resultingItemURL: nil)) != nil {
                moved += 1
                bytes += part.bytes
            }
            let text = moved == chosen.count
                ? app.name + " is in the Trash, with " + DiskSize.text(bytes) + "."
                : String(moved) + " of " + String(chosen.count) + " parts went to the Trash. The rest needs an administrator; drag the app to the Trash in Finder."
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
            var list: [BrewPackage] = []
            // The answer can have warnings before it: the JSON starts at the first brace.
            if let start = result.output.firstIndex(of: "{"), let data = String(result.output[start...]).data(using: .utf8),
               let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                for (key, cask) in [("formulae", false), ("casks", true)] {
                    for entry in root[key] as? [[String: Any]] ?? [] {
                        guard let name = entry["name"] as? String else { continue }
                        let installed = (entry["installed_versions"] as? [String])?.last ?? (entry["installed_versions"] as? String) ?? ""
                        list.append(BrewPackage(name: name, installed: installed, latest: entry["current_version"] as? String ?? "", cask: cask))
                    }
                }
            }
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
