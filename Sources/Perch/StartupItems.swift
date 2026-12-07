import AppKit
import ServiceManagement

// What starts on its own: launch agents and background services, browser extensions, and the
// plug-ins other apps put in the Library. The user's own launch agents can be turned off (launchd
// keeps the switch, so it lasts past a restart) and turned on again; anything that is removed goes
// to the Trash through the same question as every other move. The parts in /Library are listed and
// need an administrator. macOS keeps other apps' login items to itself, so the list ends with the
// button that opens them in System Settings.

enum StartupGroup: String, CaseIterable, Identifiable, Sendable {
    case agents, systemAgents, daemons, extensions, plugins

    var id: String { rawValue }

    var title: String {
        switch self {
        case .agents: return "Launch agents"
        case .systemAgents: return "Launch agents for every user"
        case .daemons: return "Background services"
        case .extensions: return "Browser extensions"
        case .plugins: return "Plug-ins"
        }
    }

    var symbol: String {
        switch self {
        case .agents: return "power"
        case .systemAgents: return "person.2"
        case .daemons: return "gearshape.2"
        case .extensions: return "puzzlepiece.extension"
        case .plugins: return "puzzlepiece"
        }
    }

    /// The groups whose items launchd starts.
    var launched: Bool { self == .agents || self == .systemAgents || self == .daemons }
}

enum StartupBrowser: String, CaseIterable, Sendable {
    case chrome, brave, edge, arc

    var title: String {
        switch self {
        case .chrome: return "Chrome"
        case .brave: return "Brave"
        case .edge: return "Edge"
        case .arc: return "Arc"
        }
    }

    /// Where its profiles are, inside ~/Library/Application Support.
    var folder: String {
        switch self {
        case .chrome: return "Google/Chrome"
        case .brave: return "BraveSoftware/Brave-Browser"
        case .edge: return "Microsoft Edge"
        case .arc: return "Arc/User Data"
        }
    }

    var bundleID: String {
        switch self {
        case .chrome: return "com.google.Chrome"
        case .brave: return "com.brave.Browser"
        case .edge: return "com.microsoft.edgemac"
        case .arc: return "company.thebrowser.Browser"
        }
    }

    var open: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty }
}

struct StartupItem: Identifiable, Sendable {
    var id: String { url.path }
    let url: URL
    let group: StartupGroup
    let title: String
    let detail: String
    var bytes: Int64 = 0
    /// launchd's name for it.
    var label: String?
    var programMissing = false
    var owner: URL?
    var ownerName: String?
    var admin = false
    var browser: StartupBrowser?
    /// Turned off in launchd, or by the Disabled key in its own file.
    var off = false
    var running = false

    init(url: URL, group: StartupGroup, title: String, detail: String) {
        self.url = url
        self.group = group
        self.title = title
        self.detail = detail
    }

    /// The row the list and the question before a move show.
    var row: CleanupItem {
        var item = CleanupItem(url, title: title, detail: detail, bytes: bytes, chosen: false, confidence: .unsure, category: .startup,
                               reason: programMissing ? "The program it starts is gone" : nil)
        item.ownerURL = owner
        item.ownerApp = ownerName
        if admin { item.locked = CleanupItem.needsAdministrator }
        return item
    }
}

enum StartupScan {
    static func all(_ context: CleanupContext) -> [StartupItem] {
        let index = AppIndex.build(context)
        let state = context.real ? launchd(context.uid) : (running: Set<String>(), disabled: Set<String>())
        var out: [StartupItem] = []
        out += agents(context.library("LaunchAgents"), .agents, admin: false, context: context, index: index, state: state)
        out += agents(context.system("Library/LaunchAgents"), .systemAgents, admin: true, context: context, index: index, state: state)
        out += agents(context.system("Library/LaunchDaemons"), .daemons, admin: true, context: context, index: index, state: state)
        out += extensions(context)
        out += plugins(context)
        return out
    }

    static func agents(_ folder: URL, _ group: StartupGroup, admin: Bool, context: CleanupContext, index: AppIndex,
                       state: (running: Set<String>, disabled: Set<String>)) -> [StartupItem] {
        var out: [StartupItem] = []
        let locked = admin || !FileManager.default.isWritableFile(atPath: folder.path)
        for url in CleanupFiles.children(folder) where url.pathExtension == "plist" {
            guard !CleanupGuard.forbidden(url, in: context) else { continue }
            let plist = CleanupFiles.plist(url)
            let label = plist?["Label"] as? String ?? url.deletingPathExtension().lastPathComponent
            let program = AppLeftovers.program(plist)
            let app = owner(program: program, label: label, index: index)
            let detail = app != nil ? label : program.map { context.shows(URL(fileURLWithPath: $0)) } ?? label
            var item = StartupItem(url: url, group: group, title: app?.name ?? label, detail: detail)
            item.label = label
            item.bytes = DiskSize.of(url)
            item.owner = app?.url
            item.ownerName = app?.name
            item.admin = locked
            if let program, program.hasPrefix("/") {
                // A program on a disk that is not connected now is not gone.
                let parts = program.split(separator: "/")
                let away = parts.first == "Volumes" && parts.count > 1 && !CleanupFiles.exists(URL(fileURLWithPath: "/Volumes/" + parts[1]))
                item.programMissing = !away && !FileManager.default.fileExists(atPath: program)
            }
            item.off = state.disabled.contains(label) || plist?["Disabled"] as? Bool == true
            item.running = state.running.contains(label)
            out.append(item)
        }
        return out.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    /// The app a launch agent belongs to: the app its program is inside, the app whose identifier
    /// starts its label, or the only app from the same maker.
    static func owner(program: String?, label: String, index: AppIndex) -> AppRecord? {
        if let program, let range = program.range(of: ".app/") {
            let path = String(program[..<range.lowerBound]) + ".app"
            if let app = index.apps.first(where: { $0.url.path == path }) { return app }
        }
        let low = label.lowercased()
        if let app = index.apps.first(where: { low.hasPrefix($0.bundleID.lowercased()) }) { return app }
        let maker = low.split(separator: ".").prefix(2).joined(separator: ".")
        let same = index.apps.filter { $0.bundleID.lowercased().hasPrefix(maker + ".") }
        return same.count == 1 ? same[0] : nil
    }

    /// The labels launchd runs now in the user's session, and the ones turned off there.
    static func launchd(_ uid: uid_t) -> (running: Set<String>, disabled: Set<String>) {
        var running = Set<String>()
        for line in runProcess("/bin/launchctl", ["list"]).output.split(separator: "\n").dropFirst() {
            let parts = line.split(separator: "\t")
            if parts.count == 3, Int(parts[0]) != nil { running.insert(String(parts[2])) }
        }
        var disabled = Set<String>()
        for line in runProcess("/bin/launchctl", ["print-disabled", "gui/" + String(uid)]).output.split(separator: "\n") {
            let text = String(line)
            guard text.hasSuffix("=> disabled") || text.hasSuffix("=> true"), let open = text.firstIndex(of: "\"") else { continue }
            let rest = text[text.index(after: open)...]
            if let close = rest.firstIndex(of: "\"") { disabled.insert(String(rest[..<close])) }
        }
        return (running, disabled)
    }

    static func extensions(_ context: CleanupContext) -> [StartupItem] {
        var out: [StartupItem] = []
        for browser in StartupBrowser.allCases {
            let top = context.library("Application Support/" + browser.folder)
            let names = profileNames(top)
            for profile in CleanupFiles.children(top) where CleanupFiles.isFolder(profile) {
                let name = profile.lastPathComponent
                guard name == "Default" || name.hasPrefix("Profile ") else { continue }
                for folder in CleanupFiles.children(profile.appendingPathComponent("Extensions")) where folder.lastPathComponent.count == 32 && CleanupFiles.isFolder(folder) {
                    let versions = CleanupFiles.children(folder).filter(CleanupFiles.isFolder)
                    guard let newest = versions.max(by: { AppUpdates.compare($0.lastPathComponent, $1.lastPathComponent) == .orderedAscending }),
                          let data = try? Data(contentsOf: newest.appendingPathComponent("manifest.json")),
                          let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                    let locale = manifest["default_locale"] as? String
                    let title = message(manifest["name"] as? String ?? folder.lastPathComponent, in: newest, locale: locale)
                    var where_ = browser.title
                    if let shown = names[name] ?? (name == "Default" ? nil : name), names.count > 1 || name != "Default" { where_ += " · " + shown }
                    if let version = manifest["version"] as? String { where_ += " · " + version }
                    var item = StartupItem(url: folder, group: .extensions, title: title, detail: where_)
                    item.browser = browser
                    item.bytes = DiskSize.of(folder)
                    out.append(item)
                }
            }
        }
        return out.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    /// The names people gave their profiles, from the browser's Local State, by folder.
    static func profileNames(_ top: URL) -> [String: String] {
        guard let data = try? Data(contentsOf: top.appendingPathComponent("Local State")),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cache = (root["profile"] as? [String: Any])?["info_cache"] as? [String: Any] else { return [:] }
        var out: [String: String] = [:]
        for (folder, info) in cache {
            if let name = (info as? [String: Any])?["name"] as? String, !name.isEmpty { out[folder] = name }
        }
        return out
    }

    /// An extension's name, read from its messages when the manifest names a message.
    static func message(_ value: String, in folder: URL, locale: String?) -> String {
        guard value.hasPrefix("__MSG_"), value.hasSuffix("__") else { return value }
        let key = String(value.dropFirst(6).dropLast(2)).lowercased()
        for code in [locale, "en", "en_US"].compactMap({ $0 }) {
            let file = folder.appendingPathComponent("_locales/" + code + "/messages.json")
            guard let data = try? Data(contentsOf: file), let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            for (name, entry) in root where name.lowercased() == key {
                if let text = (entry as? [String: Any])?["message"] as? String { return text }
            }
        }
        return value
    }

    static func plugins(_ context: CleanupContext) -> [StartupItem] {
        var out: [StartupItem] = []
        // Only the bundles each folder is for: macOS keeps folders of its own in some of them.
        let kinds: [(String, String, Set<String>)] = [
            ("QuickLook", "Quick Look", ["qlgenerator"]), ("Spotlight", "Spotlight", ["mdimporter"]),
            ("PreferencePanes", "Settings pane", ["prefpane"]), ("Internet Plug-Ins", "Internet plug-in", ["plugin", "webplugin"]),
        ]
        for (folder, what, types) in kinds {
            for (base, admin) in [(context.library(folder), false), (context.system("Library/" + folder), true)] {
                let locked = admin || !FileManager.default.isWritableFile(atPath: base.path)
                for url in CleanupFiles.children(base) where types.contains(url.pathExtension.lowercased()) && !CleanupGuard.forbidden(url, in: context) {
                    var item = StartupItem(url: url, group: .plugins, title: url.deletingPathExtension().lastPathComponent, detail: what + " · " + context.shows(url))
                    item.admin = locked
                    item.bytes = DiskSize.of(url)
                    out.append(item)
                }
            }
        }
        return out.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
}

@MainActor
final class StartupCenter: ObservableObject {
    static let shared = StartupCenter()

    @Published private(set) var items: [StartupItem] = []
    @Published private(set) var scanning = false
    @Published private(set) var scannedAt: Date?
    @Published var chosen = Set<String>()
    @Published var reviewing = false
    /// The group the list opens at.
    @Published var focus: StartupGroup?
    @Published private(set) var note: String?
    @Published private(set) var moving = false
    @Published private(set) var perchAtLogin = SMAppService.mainApp.status == .enabled
    private var generation = 0

    private init() {}

    static let loginItemsURL = "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"

    func items(_ group: StartupGroup) -> [StartupItem] { items.filter { $0.group == group } }

    func scan() {
        guard !scanning, !moving else { return }
        scanning = true
        note = nil
        generation += 1
        let ticket = generation
        let context = CleanupContext.live()
        DispatchQueue.global(qos: .userInitiated).async {
            let found = StartupScan.all(context)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let center = StartupCenter.shared
                    guard ticket == center.generation else { return }
                    center.items = found
                    center.chosen = center.chosen.filter { id in found.contains { $0.id == id } }
                    center.scanning = false
                    center.scannedAt = Date()
                    center.perchAtLogin = SMAppService.mainApp.status == .enabled
                }
            }
        }
    }

    /// Why an item can't be ticked right now, beyond its row: a browser that is open.
    func blocked(_ item: StartupItem) -> String? {
        guard let browser = item.browser, browser.open else { return nil }
        return "Quit " + browser.title + " first"
    }

    func row(_ item: StartupItem) -> CleanupItem {
        var row = item.row
        if row.locked == nil, let blocked = blocked(item) { row.locked = blocked }
        return row
    }

    /// Turns one of the user's launch agents off or on. Off lasts past a restart: launchd keeps it.
    func toggle(_ item: StartupItem) {
        guard item.group == .agents, !item.admin, let label = item.label else { return }
        let uid = String(getuid())
        let off = !item.off
        DispatchQueue.global(qos: .userInitiated).async {
            if off {
                runProcess("/bin/launchctl", ["disable", "gui/" + uid + "/" + label])
                runProcess("/bin/launchctl", ["bootout", "gui/" + uid, item.url.path])
            } else {
                runProcess("/bin/launchctl", ["enable", "gui/" + uid + "/" + label])
                runProcess("/bin/launchctl", ["bootstrap", "gui/" + uid, item.url.path])
            }
            let state = StartupScan.launchd(getuid())
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let center = StartupCenter.shared
                    guard let at = center.items.firstIndex(where: { $0.id == item.id }) else { return }
                    center.items[at].off = state.disabled.contains(label)
                    center.items[at].running = state.running.contains(label)
                    center.note = center.items[at].off ? item.title + " is off. It stays off after a restart." : item.title + " is on."
                }
            }
        }
    }

    func togglePerch() {
        do {
            if perchAtLogin { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch {
            note = "macOS did not change Perch's login item."
        }
        perchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func openLoginItems() {
        if let url = URL(string: Self.loginItemsURL) { NSWorkspace.shared.open(url) }
    }

    var chosenRows: [CleanupItem] {
        items.filter { chosen.contains($0.id) }.map(row).filter(\.selectable)
    }

    func review() {
        let rows = chosenRows.map { row -> CleanupItem in
            var row = row
            row.chosen = true
            return row
        }
        guard !rows.isEmpty, !moving else { return }
        CleanupRouter.shared.review = CleanupReview(rows: rows, context: .live()) { review in
            StartupCenter.shared.move(review.rows, context: review.context)
        }
    }

    private func move(_ rows: [CleanupItem], context: CleanupContext) {
        moving = true
        // A browser rewrites its extensions folder while it is open, so those stay until it is closed.
        let open = Set(items.compactMap { item in item.browser.flatMap { $0.open ? item.id : nil } })
        let going = rows.filter { !open.contains($0.url.path) }
        let held = rows.count - going.count
        DispatchQueue.global(qos: .userInitiated).async {
            var result = CleanupTrash.move(going, context: context)
            result.skipped += held
            let gone = Set(going.filter { !FileManager.default.fileExists(atPath: $0.url.path) }.map(\.url.path))
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let center = StartupCenter.shared
                    center.moving = false
                    center.items.removeAll { gone.contains($0.id) }
                    center.chosen.subtract(gone)
                    center.note = result.summary
                }
            }
        }
    }

    func showDemo() {
        let home = URL(fileURLWithPath: "/Users/you/Library")
        let lib = URL(fileURLWithPath: "/Library")
        let apps = URL(fileURLWithPath: "/Applications")
        func agent(_ label: String, _ name: String?, _ group: StartupGroup, running: Bool = false, off: Bool = false, missing: Bool = false, app: String? = nil) -> StartupItem {
            let folder = group == .agents ? home.appendingPathComponent("LaunchAgents") : group == .systemAgents ? lib.appendingPathComponent("LaunchAgents") : lib.appendingPathComponent("LaunchDaemons")
            var item = StartupItem(url: folder.appendingPathComponent(label + ".plist"), group: group, title: name ?? label,
                                   detail: name != nil ? label : "/Users/you/.local/bin/" + label.split(separator: ".").last.map(String.init)!)
            item.label = label
            item.bytes = 1_200
            item.running = running
            item.off = off
            item.programMissing = missing
            item.admin = group != .agents
            item.ownerName = name
            item.owner = app.map { apps.appendingPathComponent($0 + ".app") }
            return item
        }
        func ext(_ name: String, _ browser: StartupBrowser, _ version: String, _ kb: Int64) -> StartupItem {
            var item = StartupItem(url: home.appendingPathComponent("Application Support/" + browser.folder + "/Default/Extensions/" + name.lowercased()),
                                   group: .extensions, title: name, detail: browser.title + " · " + version)
            item.browser = browser
            item.bytes = kb * 1_000
            return item
        }
        func plugin(_ name: String, _ what: String, _ folder: String, admin: Bool = false) -> StartupItem {
            let url = (admin ? lib : home).appendingPathComponent(folder + "/" + name)
            var item = StartupItem(url: url, group: .plugins, title: (name as NSString).deletingPathExtension, detail: what + " · " + (admin ? "" : "~") + url.path.replacingOccurrences(of: "/Users/you", with: ""))
            item.admin = admin
            item.bytes = 2_400_000
            return item
        }
        items = [
            agent("com.google.keystone.agent", "Google Chrome", .agents, running: true, app: "Google Chrome"),
            agent("com.spotify.webhelper", "Spotify", .agents, off: true, app: "Spotify"),
            agent("com.docker.helper", "Docker", .agents, running: true, app: "Docker"),
            agent("com.example.sync", nil, .agents, missing: true),
            agent("homebrew.mxcl.postgresql@16", nil, .agents, running: true),
            agent("com.zoom.updater", "Zoom", .systemAgents, app: "Zoom"),
            agent("com.adobe.ARMDCHelper", nil, .systemAgents),
            agent("com.docker.vmnetd", "Docker", .daemons, running: true, app: "Docker"),
            agent("com.expressvpn.helper", "ExpressVPN", .daemons, running: true, app: "ExpressVPN"),
            ext("Grammarly", .chrome, "14.1201.0", 18_400),
            ext("uBlock Origin Lite", .chrome, "2024.11.25", 3_100),
            ext("React Developer Tools", .chrome, "6.0.1", 2_700),
            ext("1Password", .arc, "8.10.54", 24_800),
            plugin("QLMarkdown.qlgenerator", "Quick Look", "QuickLook"),
            plugin("Flash Player.plugin", "Internet plug-in", "Internet Plug-Ins", admin: true),
        ]
        chosen = [items[3].id, items[11].id]
        scannedAt = Date()
        scanning = false
    }
}
