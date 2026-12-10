import AppKit
import SwiftUI

// Updates for the apps in Applications, from three places at once: the address a Sparkle app reads
// its own updates from, the App Store, and Homebrew. Nothing here downloads or installs an app: a
// Sparkle app is opened so it offers its own update, the App Store opens at the app, and a cask is
// updated by Homebrew behind a question that names the command. What leaves the Mac: each
// Sparkle app's own appcast address, and itunes.apple.com for App Store apps.

struct AppUpdate: Identifiable, Sendable {
    enum Source: Sendable { case sparkle, appStore, homebrew }

    var id: String { url.path }
    let url: URL
    let name: String
    let installed: String
    let latest: String
    let source: Source
    var storeID: Int?
    var cask: String?

    var sourceTitle: String {
        switch source {
        case .sparkle: return "Its own updater"
        case .appStore: return "App Store"
        case .homebrew: return "Homebrew"
        }
    }
}

enum AppUpdates {
    /// What the check needs to know about one app.
    struct Probe: Sendable {
        let url: URL
        let name: String
        let bundleID: String
        let short: String
        let build: String?
        let feed: URL?
        let source: AppSource
        let cask: String?
    }

    static let timeout: TimeInterval = 10
    static let parallel = 6

    static func probe(_ app: AppEntry) -> Probe {
        let info = NSDictionary(contentsOf: app.url.appendingPathComponent("Contents/Info.plist")) as? [String: Any]
        var feed = (info?["SUFeedURL"] as? String).flatMap { URL(string: $0.trimmingCharacters(in: .whitespaces)) }
        // Plain http is refused here, and every appcast that matters answers on https too.
        if let address = feed, address.scheme == "http", var parts = URLComponents(url: address, resolvingAgainstBaseURL: false) {
            parts.scheme = "https"
            feed = parts.url
        }
        return Probe(
            url: app.url, name: app.name, bundleID: app.bundleID, short: app.version,
            build: info?["CFBundleVersion"] as? String, feed: feed?.scheme == "https" ? feed : nil, source: app.source, cask: app.cask
        )
    }

    /// Every app at once, at most six requests at a time. Homebrew apps are asked of Homebrew only.
    static func check(_ probes: [Probe]) async -> [AppUpdate] {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        config.httpMaximumConnectionsPerHost = 2
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        var out: [AppUpdate] = []
        if let brew = Homebrew.path, probes.contains(where: { $0.cask != nil }) {
            let outdated = Homebrew.outdated(runProcess(brew, ["outdated", "--cask", "--json=v2"]).output).filter(\.cask)
            for probe in probes {
                guard let cask = probe.cask, let package = outdated.first(where: { $0.name == cask }) else { continue }
                out.append(AppUpdate(url: probe.url, name: probe.name, installed: package.installed, latest: package.latest, source: .homebrew, cask: cask))
            }
        }
        var jobs: [@Sendable () async -> AppUpdate?] = []
        for probe in probes where probe.cask == nil {
            if probe.source == .appStore {
                jobs.append { await store(probe, session: session) }
            } else if probe.feed != nil {
                jobs.append { await sparkle(probe, session: session) }
            }
        }
        let found = await withTaskGroup(of: AppUpdate?.self, returning: [AppUpdate].self) { group in
            var next = 0
            var found: [AppUpdate] = []
            while next < min(parallel, jobs.count) {
                let job = jobs[next]
                group.addTask { await job() }
                next += 1
            }
            while let result = await group.next() {
                if let result { found.append(result) }
                if next < jobs.count {
                    let job = jobs[next]
                    group.addTask { await job() }
                    next += 1
                }
            }
            return found
        }
        out += found
        return out.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func sparkle(_ probe: Probe, session: URLSession) async -> AppUpdate? {
        guard let feed = probe.feed, let (data, response) = try? await session.data(from: feed),
              (response as? HTTPURLResponse)?.statusCode == 200, let newest = newest(appcast: data) else { return nil }
        // Sparkle compares the app's build number with sparkle:version; the short version is for people.
        let behind: Bool
        if let version = newest.version, let build = probe.build {
            behind = compare(build, version) == .orderedAscending
        } else {
            behind = compare(probe.short, newest.short ?? newest.version ?? probe.short) == .orderedAscending
        }
        guard behind else { return nil }
        return AppUpdate(url: probe.url, name: probe.name, installed: probe.short, latest: newest.short ?? newest.version ?? "", source: .sparkle)
    }

    static func store(_ probe: Probe, session: URLSession) async -> AppUpdate? {
        var parts = URLComponents(string: "https://itunes.apple.com/lookup")
        parts?.queryItems = [URLQueryItem(name: "bundleId", value: probe.bundleID), URLQueryItem(name: "entity", value: "macSoftware")]
        guard let address = parts?.url, let (data, _) = try? await session.data(from: address),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let first = (root["results"] as? [[String: Any]])?.first, let version = first["version"] as? String,
              compare(probe.short, version) == .orderedAscending else { return nil }
        return AppUpdate(url: probe.url, name: probe.name, installed: probe.short, latest: version, source: .appStore, storeID: first["trackId"] as? Int)
    }

    /// The newest item of an appcast that this Mac can run, on the default channel.
    static func newest(appcast data: Data, system: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) -> (version: String?, short: String?)? {
        let reader = AppcastReader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        guard parser.parse() else { return nil }
        let mac = String(system.majorVersion) + "." + String(system.minorVersion) + "." + String(system.patchVersion)
        let usable = reader.items.filter { item in
            guard item.channel == nil, item.version != nil || item.short != nil else { return false }
            if let minimum = item.minimum, compare(minimum, mac) == .orderedDescending { return false }
            return true
        }
        guard let best = usable.max(by: { compare($0.version ?? $0.short ?? "", $1.version ?? $1.short ?? "") == .orderedAscending }) else { return nil }
        return (best.version, best.short)
    }

    /// Version strings part by part: numbers as numbers, anything else as text, missing parts as 0.
    static func compare(_ a: String, _ b: String) -> ComparisonResult {
        func parts(_ text: String) -> [String] { text.split { !$0.isLetter && !$0.isNumber }.map(String.init) }
        let x = parts(a), y = parts(b)
        for at in 0..<max(x.count, y.count) {
            let p = at < x.count ? x[at] : "0", q = at < y.count ? y[at] : "0"
            if let m = Int(p), let n = Int(q) {
                if m != n { return m < n ? .orderedAscending : .orderedDescending }
            } else if p != q {
                return p.compare(q, options: .numeric)
            }
        }
        return .orderedSame
    }
}

/// Reads the items of a Sparkle appcast: their versions, the oldest macOS each runs on, and the
/// channel of the ones that are not for everyone.
private final class AppcastReader: NSObject, XMLParserDelegate {
    struct Item {
        var version: String?
        var short: String?
        var minimum: String?
        var channel: String?
    }

    var items: [Item] = []
    private var current: Item?
    private var text = ""

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        if name == "item" { current = Item() }
        if name == "enclosure", current != nil {
            if current?.version == nil { current?.version = attributes["sparkle:version"] }
            if current?.short == nil { current?.short = attributes["sparkle:shortVersionString"] }
            if current?.minimum == nil { current?.minimum = attributes["sparkle:minimumSystemVersion"] }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "sparkle:version": if !value.isEmpty { current?.version = value }
        case "sparkle:shortVersionString": if !value.isEmpty { current?.short = value }
        case "sparkle:minimumSystemVersion": if !value.isEmpty { current?.minimum = value }
        case "sparkle:channel": if !value.isEmpty { current?.channel = value }
        case "item":
            if let current { items.append(current) }
            current = nil
        default: break
        }
        text = ""
    }
}

@MainActor
final class AppUpdater: ObservableObject {
    static let shared = AppUpdater()

    @Published private(set) var updates: [AppUpdate] = []
    @Published private(set) var checking = false
    @Published private(set) var checkedAt: Date?
    @Published private(set) var busy = false
    @Published private(set) var note: String?
    private var generation = 0
    private var weekly: Timer?
    private var weeklyPending = false

    private init() {}

    /// Once a week, when its switch is on: a quiet check, and a notice when apps are behind.
    func applyWeekly() {
        weekly?.invalidate()
        weekly = nil
        guard CleanerPrefs.weeklyUpdates else { return }
        weekly = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { _ in
            MainActor.assumeIsolated { AppUpdater.shared.weeklyCheck() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 90) {
            MainActor.assumeIsolated { AppUpdater.shared.weeklyCheck() }
        }
    }

    private func weeklyCheck() {
        guard CleanerPrefs.weeklyUpdates, !checking else { return }
        let last = UserDefaults.standard.object(forKey: "cleaner.weeklyChecked") as? Date ?? .distantPast
        guard Date().timeIntervalSince(last) > 7 * 86_400 else { return }
        UserDefaults.standard.set(Date(), forKey: "cleaner.weeklyChecked")
        weeklyPending = true
        check(force: true)
    }

    var casks: [AppUpdate] { updates.filter { $0.source == .homebrew } }

    /// Looks again unless the last look was less than 12 hours ago.
    func check(force: Bool = false) {
        guard !checking else { return }
        if !force, let checkedAt, Date().timeIntervalSince(checkedAt) < 12 * 3600 { return }
        checking = true
        note = nil
        generation += 1
        let ticket = generation
        let known = AppCenter.shared.apps.map(AppUpdates.probe)
        let context = CleanupContext.live()
        Task.detached(priority: .userInitiated) {
            let probes = known.isEmpty ? AppInventory.list(context, casks: AppInventory.casks()).map(AppUpdates.probe) : known
            let found = await AppUpdates.check(probes)
            await MainActor.run {
                let updater = AppUpdater.shared
                guard ticket == updater.generation else { return }
                updater.updates = found
                updater.checking = false
                updater.checkedAt = Date()
                if updater.weeklyPending {
                    updater.weeklyPending = false
                    if !found.isEmpty {
                        let title = found.count == 1 ? "1 app update" : String(found.count) + " app updates"
                        NoticeCenter.shared.post(.info(symbol: "arrow.down.app.fill", title: title, detail: "In Perch Cleaner"), hold: 6)
                    }
                }
            }
        }
    }

    /// Opens the app so it offers its own update, the App Store at the app, or asks Homebrew.
    func act(_ update: AppUpdate) {
        switch update.source {
        case .sparkle:
            NSWorkspace.shared.openApplication(at: update.url, configuration: NSWorkspace.OpenConfiguration())
        case .appStore:
            if let id = update.storeID, let url = URL(string: "macappstore://apps.apple.com/app/id" + String(id)) { NSWorkspace.shared.open(url) }
        case .homebrew:
            upgrade([update])
        }
    }

    /// brew upgrade --cask for these apps, after a question that shows the command.
    func upgrade(_ list: [AppUpdate]) {
        let tokens = list.compactMap(\.cask)
        guard !tokens.isEmpty, !busy, let brew = Homebrew.path else { return }
        let alert = NSAlert()
        alert.messageText = tokens.count == 1 ? "Update " + list[0].name + " with Homebrew?" : "Update " + String(tokens.count) + " apps with Homebrew?"
        alert.informativeText = "brew upgrade --cask " + tokens.joined(separator: " ")
        alert.addButton(withTitle: "Update")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        busy = true
        note = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let result = runProcess(brew, ["upgrade", "--cask"] + tokens)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let updater = AppUpdater.shared
                    updater.busy = false
                    if result.status == 0 {
                        updater.updates.removeAll { $0.cask.map(tokens.contains) == true }
                        updater.note = tokens.count == 1 ? list[0].name + " is up to date." : String(tokens.count) + " apps are up to date."
                    } else {
                        updater.note = "Homebrew could not update them. Try it in Terminal."
                    }
                }
            }
        }
    }

    func showDemo() {
        let apps = URL(fileURLWithPath: "/Applications")
        updates = [
            AppUpdate(url: apps.appendingPathComponent("Docker.app"), name: "Docker", installed: "4.36.0", latest: "4.37.1", source: .homebrew, cask: "docker"),
            AppUpdate(url: apps.appendingPathComponent("Final Cut Pro.app"), name: "Final Cut Pro", installed: "11.0", latest: "11.1", source: .appStore, storeID: 424_389_933),
            AppUpdate(url: apps.appendingPathComponent("iTerm.app"), name: "iTerm", installed: "3.5.10", latest: "3.5.11", source: .sparkle),
            AppUpdate(url: apps.appendingPathComponent("Raycast.app"), name: "Raycast", installed: "1.88.0", latest: "1.89.2", source: .sparkle),
            AppUpdate(url: apps.appendingPathComponent("Zoom.app"), name: "Zoom", installed: "6.2.11", latest: "6.3.5", source: .homebrew, cask: "zoom"),
        ]
        checkedAt = Date()
        checking = false
    }
}

extension CleanupWindow {
    /// Every app in Applications, from the menu bar panel and the launcher.
    func showApps() {
        let center = AppCenter.shared
        center.tab = .apps
        center.filter = .all
        center.query = ""
        center.reviewing = true
        if center.apps.isEmpty, !center.scanning { center.scan() }
        show(.applications)
    }

    /// The Updates tab of Applications, from the menu bar panel and the launcher.
    func showUpdates() {
        let center = AppCenter.shared
        center.tab = .updates
        center.reviewing = true
        if center.apps.isEmpty, !center.scanning { center.scan() }
        show(.applications)
    }
}

// MARK: The Updates tab

struct UpdatesList: View {
    @ObservedObject private var updater = AppUpdater.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                CleanerLabel(status)
                Spacer()
                if let checked = updater.checkedAt, !updater.checking {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        CleanerLabel(CleanupPane.measured(checked, now: context.date).replacingOccurrences(of: "Measured", with: "Checked"))
                    }
                }
                Button("Check Again") { updater.check(force: true) }
                    .buttonStyle(CleanerLineButton(height: 30))
                    .disabled(updater.checking || updater.busy)
            }
            .padding(.horizontal, 28)
            .frame(height: 52)
            Rectangle().fill(CleanerStyle.hair).frame(height: 1)
            if updater.updates.isEmpty {
                Spacer()
                Text(updater.checking ? "Checking" : updater.checkedAt == nil ? " " : "Every app is up to date")
                    .font(.system(size: 13))
                    .foregroundStyle(CleanerStyle.ink2)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(updater.updates) { update in UpdateRow(update: update) }
                    }
                }
            }
            Rectangle().fill(CleanerStyle.hair).frame(height: 1)
            HStack(spacing: 12) {
                if let note = updater.note {
                    Text(note).font(.system(size: 12.5)).foregroundStyle(CleanerStyle.ink2).lineLimit(2)
                }
                Spacer(minLength: 12)
                if updater.casks.count > 1 {
                    Button("Update All with Homebrew…") { updater.upgrade(updater.casks) }
                        .buttonStyle(CleanerSolidButton(height: 36))
                        .disabled(updater.busy)
                }
            }
            .padding(.horizontal, 28)
            .frame(height: 64)
        }
        .onAppear { updater.check() }
    }

    private var status: String {
        if updater.busy { return "Homebrew is updating" }
        if updater.checking { return "Checking for updates" }
        guard updater.checkedAt != nil else { return "Updates" }
        let count = updater.updates.count
        return count == 1 ? "1 update" : String(count) + " updates"
    }
}

private struct UpdateRow: View {
    let update: AppUpdate
    @ObservedObject private var updater = AppUpdater.shared
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: GreyIcons.icon(update.url.path))
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(update.name).font(.system(size: 13)).foregroundStyle(CleanerStyle.ink).lineLimit(1)
                HStack(spacing: 6) {
                    Text(update.installed)
                    Image(systemName: "arrow.right").font(.system(size: 8, weight: .semibold)).accessibilityLabel("to")
                    Text(update.latest).foregroundStyle(CleanerStyle.ink)
                }
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(CleanerStyle.ink3)
                .lineLimit(1)
            }
            Spacer(minLength: 12)
            CleanerLabel(update.sourceTitle)
                .frame(width: 130, alignment: .trailing)
            Button(action: { updater.act(update) }) {
                Text(title).frame(minWidth: 96)
            }
            .buttonStyle(CleanerLineButton(height: 30))
            .disabled(updater.busy)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 56)
        .background(hovering ? CleanerStyle.hover : Color.clear, in: Film.shape(Film.Radius.m))
        .padding(.horizontal, 16)
        .onHover { inside in withAnimation(CleanerStyle.fade) { hovering = inside } }
        .contextMenu {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([update.url]) }
        }
    }

    private var title: String {
        switch update.source {
        case .sparkle: return "Open " + update.name
        case .appStore: return "App Store"
        case .homebrew: return "Update…"
        }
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

/// Where Homebrew is, and how to read what it says is out of date. App Updates, Applications and the
/// cleanup ask it.
enum Homebrew {
    static var path: String? {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// The packages in the answer of brew outdated --json=v2.
    static func outdated(_ output: String) -> [BrewPackage] {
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
}
