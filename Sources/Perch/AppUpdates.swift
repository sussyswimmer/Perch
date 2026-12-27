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

    /// What a check found, and how many of the apps it asked about gave no answer.
    struct Found: Sendable {
        var updates: [AppUpdate] = []
        var asked = 0
        var unanswered = 0
    }

    /// What asking about one app came to. No answer is not the same as no update.
    enum Answer: Sendable { case update(AppUpdate), current, unanswered }

    /// Every app at once, at most six requests at a time. Homebrew apps are asked of Homebrew only.
    static func check(_ probes: [Probe]) async -> Found {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        config.httpMaximumConnectionsPerHost = 2
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        var out = Found()
        let brewed = probes.filter { $0.cask != nil }
        if let brew = Homebrew.path, !brewed.isEmpty {
            out.asked += brewed.count
            if let packages = Homebrew.outdated(runProcess(brew, ["outdated", "--cask", "--json=v2"]).output) {
                for probe in brewed {
                    guard let package = packages.first(where: { $0.cask && $0.name == probe.cask }) else { continue }
                    out.updates.append(AppUpdate(url: probe.url, name: probe.name, installed: package.installed, latest: package.latest, source: .homebrew, cask: package.name))
                }
            } else {
                out.unanswered += brewed.count
            }
        }
        var jobs: [@Sendable () async -> Answer] = []
        for probe in probes where probe.cask == nil {
            if probe.source == .appStore {
                jobs.append { await store(probe, session: session) }
            } else if probe.feed != nil {
                jobs.append { await sparkle(probe, session: session) }
            }
        }
        out.asked += jobs.count
        let answers = await withTaskGroup(of: Answer.self, returning: [Answer].self) { group in
            var next = 0
            var answers: [Answer] = []
            while next < min(parallel, jobs.count) {
                let job = jobs[next]
                group.addTask { await job() }
                next += 1
            }
            while let answer = await group.next() {
                answers.append(answer)
                if next < jobs.count {
                    let job = jobs[next]
                    group.addTask { await job() }
                    next += 1
                }
            }
            return answers
        }
        for answer in answers {
            switch answer {
            case .update(let update): out.updates.append(update)
            case .current: break
            case .unanswered: out.unanswered += 1
            }
        }
        out.updates.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return out
    }

    static func sparkle(_ probe: Probe, session: URLSession) async -> Answer {
        guard let feed = probe.feed, let (data, response) = try? await session.data(from: feed),
              (response as? HTTPURLResponse)?.statusCode == 200, let items = items(appcast: data) else { return .unanswered }
        // A beta is offered to somebody who runs one, and nobody else.
        let trying = unfinished(probe.short) || unfinished(build: probe.build)
        guard let newest = newest(items, unfinished: trying) else { return .current }
        // Sparkle compares the app's build number with sparkle:version; the short version is for people.
        let behind: Bool
        if let version = newest.version, let build = probe.build {
            behind = compare(build, version) == .orderedAscending
        } else {
            behind = compare(probe.short, newest.short ?? newest.version ?? probe.short) == .orderedAscending
        }
        guard behind else { return .current }
        return .update(AppUpdate(url: probe.url, name: probe.name, installed: probe.short, latest: newest.short ?? newest.version ?? "", source: .sparkle))
    }

    static func store(_ probe: Probe, session: URLSession) async -> Answer {
        var parts = URLComponents(string: "https://itunes.apple.com/lookup")
        parts?.queryItems = [URLQueryItem(name: "bundleId", value: probe.bundleID), URLQueryItem(name: "entity", value: "macSoftware")]
        guard let address = parts?.url, let (data, _) = try? await session.data(from: address),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let first = (root["results"] as? [[String: Any]])?.first, let version = first["version"] as? String else { return .unanswered }
        // One for a newer macOS than this is no update here. An app that is one purchase with its iPhone
        // version can be answered with that one's entry, where the number is a version of iOS.
        if first["kind"] as? String == "mac-software", let minimum = first["minimumOsVersion"] as? String, compare(minimum, macOS()) == .orderedDescending { return .current }
        guard compare(probe.short, version) == .orderedAscending else { return .current }
        return .update(AppUpdate(url: probe.url, name: probe.name, installed: probe.short, latest: version, source: .appStore, storeID: first["trackId"] as? Int))
    }

    /// The version of macOS, written as an appcast writes it. macOS 26 can tell an app built before
    /// it that it is 16, a number no macOS has.
    static func macOS(_ system: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) -> String {
        [system.majorVersion == 16 ? 26 : system.majorVersion, system.minorVersion, system.patchVersion].map(String.init).joined(separator: ".")
    }

    // MARK: Appcasts

    /// The items of an appcast. Nil when it can't be read as one, such as the page of a network that
    /// wants a sign-in first.
    static func items(appcast data: Data) -> [AppcastItem]? {
        let reader = AppcastReader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        return parser.parse() && reader.feed ? reader.items : nil
    }

    /// The newest item that this Mac can run, on the default channel. Betas count only for somebody
    /// who already runs one.
    static func newest(_ items: [AppcastItem], unfinished trying: Bool, mac: String = macOS()) -> AppcastItem? {
        let usable = items.filter { item in
            guard item.channel == nil, item.version != nil || item.short != nil, !item.elsewhere || item.here else { return false }
            if !trying, unfinished(item.short ?? "") || unfinished(build: item.version) { return false }
            if let minimum = item.minimum, compare(minimum, mac) == .orderedDescending { return false }
            if let maximum = item.maximum, compare(maximum, mac) == .orderedAscending { return false }
            return true
        }
        return usable.max { compare($0.version ?? $0.short ?? "", $1.version ?? $1.short ?? "") == .orderedAscending }
    }

    /// Whether a file in an appcast is for a Mac: by the system it names, else by the kind of file.
    static func forMac(system: String?, address: String?) -> Bool {
        if let system = system?.trimmingCharacters(in: .whitespaces).lowercased(), !system.isEmpty {
            return ["mac", "osx", "darwin"].contains { system.hasPrefix($0) }
        }
        let kind = address.flatMap { URL(string: $0) }?.pathExtension.lowercased() ?? ""
        return !["exe", "msi", "msix", "appx", "nupkg", "deb", "rpm", "appimage"].contains(kind)
    }

    // MARK: Versions

    /// How finished the version is that a word in it names. Words that are not here say nothing.
    private static let stages: [String: Int] = [
        "dev": 1, "develop": 1, "development": 1, "nightly": 1, "canary": 1, "snapshot": 1, "daily": 1, "experimental": 1, "unstable": 1, "trunk": 1, "internal": 1, "insider": 1, "insiders": 1,
        "alpha": 2, "a": 2, "beta": 3, "b": 3, "pre": 4, "preview": 4, "prerelease": 4, "ea": 4, "eap": 4, "seed": 4, "test": 4, "testing": 4, "rc": 5, "cr": 5, "candidate": 5,
    ]

    /// A version cut into its numbers and what comes after them. 1.0.0-beta.2 is 1 (a zero at the end
    /// says nothing) and beta, 2. A word in front goes: v1.2 is 1.2.
    private static func parts(_ text: String) -> (numbers: [String], rest: [String]) {
        var all: [String] = []
        var inside = false
        for letter in text.lowercased() {
            let digit = letter.isASCII && letter.isNumber
            guard digit || (letter.isASCII && letter.isLetter) else {
                inside = false
                continue
            }
            if inside, let last = all.last?.last, last.isNumber == digit { all[all.count - 1].append(letter) } else { all.append(String(letter)) }
            inside = true
        }
        // Numbers are compared as text, so one of any length counts.
        all = all.map { isNumber($0) && $0.count > 1 ? String($0.drop { $0 == "0" }) : $0 }.map { $0.isEmpty ? "0" : $0 }
        while all.count > 1, !isNumber(all[0]), all[0].count == 1 || stages[all[0]] == nil { all.removeFirst() }
        var numbers = Array(all.prefix(while: isNumber))
        var rest = Array(all.dropFirst(numbers.count))
        while numbers.last == "0" { numbers.removeLast() }
        // "Release Candidate 2" and "mac beta 2": the word that says how finished it is counts first.
        if let stage = rest.firstIndex(where: { stages[$0] != nil }), !rest[..<stage].contains(where: isNumber) { rest.removeFirst(stage) }
        return (numbers, rest)
    }

    private static func isNumber(_ part: String) -> Bool { part.first?.isNumber == true }

    /// A version without the note in brackets behind it, unless that says it is a beta: 1.2 (345).
    private static func bare(_ text: String) -> String {
        guard let open = text.firstIndex(of: "(") else { return text }
        let word = parts(String(text[open...])).rest.first ?? ""
        return word.count > 1 && stages[word] != nil ? text : String(text[..<open])
    }

    /// True for a beta, a release candidate and the like.
    static func unfinished(_ version: String) -> Bool {
        let version = bare(version).trimmingCharacters(in: .whitespaces)
        // A nightly build can be called after its commit: the a in 5a4fa5eb3 is no alpha.
        if version.count > 6, version.allSatisfy(\.isHexDigit), version.split(whereSeparator: \.isNumber).count > 1 { return false }
        return parts(version).rest.first.map { stages[$0] != nil } ?? false
    }

    /// The same for a build number, which can be written as Apple does: 14B47 is no beta.
    static func unfinished(build: String?) -> Bool {
        guard let build, let word = parts(bare(build)).rest.first else { return false }
        return stages[word] != nil && (word.count > 1 || build.contains("."))
    }

    /// Which of two versions is the older one. Numbers count part by part, a missing one as 0. A
    /// version with a word for one that is not finished comes before the same one without it, as
    /// Sparkle has it: 1.0b2, 1.0rc1, 1.0. Any other word says nothing, so 1.0-mac is 1.0. A build
    /// number in brackets counts last, and only against another one.
    static func compare(_ a: String, _ b: String) -> ComparisonResult {
        let found = compare(parts(bare(a)), parts(bare(b)))
        guard found == .orderedSame, let x = a.firstIndex(of: "("), let y = b.firstIndex(of: "(") else { return found }
        return compare(parts(String(a[x...])), parts(String(b[y...])))
    }

    private static func compare(_ x: (numbers: [String], rest: [String]), _ y: (numbers: [String], rest: [String])) -> ComparisonResult {
        func order(_ p: String, _ q: String) -> ComparisonResult {
            if p.count != q.count { return p.count < q.count ? .orderedAscending : .orderedDescending }
            return p == q ? .orderedSame : p < q ? .orderedAscending : .orderedDescending
        }
        for at in 0..<max(x.numbers.count, y.numbers.count) {
            let found = order(at < x.numbers.count ? x.numbers[at] : "0", at < y.numbers.count ? y.numbers[at] : "0")
            if found != .orderedSame { return found }
        }
        for at in 0..<max(x.rest.count, y.rest.count) {
            let p = at < x.rest.count ? x.rest[at] : "0", q = at < y.rest.count ? y.rest[at] : "0"
            if isNumber(p), isNumber(q) {
                let found = order(p, q)
                if found != .orderedSame { return found }
            } else if p != q {
                let left = isNumber(p) ? 9 : stages[p] ?? 9, right = isNumber(q) ? 9 : stages[q] ?? 9
                if left != right { return left < right ? .orderedAscending : .orderedDescending }
                // Two single letters are in the order of the alphabet: 1.0.2j, 1.0.2k.
                return p.count == 1 && q.count == 1 && !isNumber(p) && !isNumber(q) ? order(p, q) : .orderedSame
            }
        }
        return .orderedSame
    }
}

/// One item of a Sparkle appcast.
struct AppcastItem: Sendable {
    var version: String?
    var short: String?
    /// The oldest and the newest macOS it runs on.
    var minimum: String?
    var maximum: String?
    /// Set for one that is not for everyone.
    var channel: String?
    /// It has a file for a Mac, or one for another system. Some have neither, only a link.
    var here = false
    var elsewhere = false
}

/// Reads the items of a Sparkle appcast.
private final class AppcastReader: NSObject, XMLParserDelegate {
    var items: [AppcastItem] = []
    /// It is an appcast, with items or without, and all of it is there.
    var feed = false
    private var current: AppcastItem?
    private var text = ""

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        if name == "item" { current = AppcastItem() }
        if name == "enclosure", current != nil {
            // The version on a file for another system is that file's.
            guard AppUpdates.forMac(system: attributes["sparkle:os"], address: attributes["url"]) else {
                current?.elsewhere = true
                return
            }
            current?.here = true
            if current?.version == nil { current?.version = attributes["sparkle:version"] }
            if current?.short == nil { current?.short = attributes["sparkle:shortVersionString"] }
            if current?.minimum == nil { current?.minimum = attributes["sparkle:minimumSystemVersion"] }
            if current?.maximum == nil { current?.maximum = attributes["sparkle:maximumSystemVersion"] }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "sparkle:version": if !value.isEmpty { current?.version = value }
        case "sparkle:shortVersionString": if !value.isEmpty { current?.short = value }
        case "sparkle:minimumSystemVersion": if !value.isEmpty { current?.minimum = value }
        case "sparkle:maximumSystemVersion": if !value.isEmpty { current?.maximum = value }
        case "sparkle:channel": if !value.isEmpty { current?.channel = value }
        case "item":
            if let current { items.append(current) }
            current = nil
        case "channel": feed = true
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
    /// How many apps the last check asked about, and how many of those gave no answer.
    @Published private(set) var asked = 0
    @Published private(set) var unanswered = 0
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

    /// Looks again unless the last look was less than 12 hours ago. One that got no answer at all,
    /// as on a Mac that is offline, does not count.
    func check(force: Bool = false) {
        guard !checking else { return }
        let silent = asked > 0 && unanswered == asked
        if !force, !silent, let checkedAt, Date().timeIntervalSince(checkedAt) < 12 * 3600 { return }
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
                updater.updates = found.updates
                updater.asked = found.asked
                updater.unanswered = found.unanswered
                updater.checking = false
                updater.checkedAt = Date()
                if updater.weeklyPending {
                    updater.weeklyPending = false
                    // Without one answer the week has not been looked at: the next timer tries again.
                    if found.asked > 0, found.unanswered == found.asked { UserDefaults.standard.removeObject(forKey: "cleaner.weeklyChecked") }
                    let count = found.updates.count
                    if count > 0 {
                        let title = count == 1 ? "1 app update" : String(count) + " app updates"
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

    /// What the list says when it has no rows.
    nonisolated static func nothing(asked: Int, unanswered: Int) -> String {
        if unanswered == 0 { return "Every app is up to date" }
        if unanswered == asked { return "No app could be checked. Look again when this Mac is online." }
        return "No updates found. " + missed(unanswered)
    }

    nonisolated static func missed(_ count: Int) -> String { count == 1 ? "1 app could not be checked." : String(count) + " apps could not be checked." }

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
                Text(updater.checking ? "Checking" : updater.checkedAt == nil ? " " : AppUpdater.nothing(asked: updater.asked, unanswered: updater.unanswered))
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
                if let note = updater.note ?? missed {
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

    /// Below a list with rows. An empty one says it in its middle.
    private var missed: String? {
        updater.checking || updater.updates.isEmpty || updater.unanswered == 0 ? nil : AppUpdater.missed(updater.unanswered)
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

    /// The packages in the answer of brew outdated --json=v2, or nil when it is not an answer.
    static func outdated(_ output: String) -> [BrewPackage]? {
        var list: [BrewPackage] = []
        // The answer can have warnings before it: the JSON starts at the first brace.
        guard let start = output.firstIndex(of: "{"), let data = String(output[start...]).data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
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
