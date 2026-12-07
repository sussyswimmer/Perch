import AppKit
import Carbon.HIToolbox
import SwiftUI
import UniformTypeIdentifiers

// Custom global hot keys: any key combination bound to an app, a file, an address, a quick
// command, a Shortcuts shortcut, a shell script, a snippet, or one of Perch's own features.

/// The features of Perch a key or the launcher can start.
@MainActor
enum Features {
    struct Feature {
        let id: String
        let title: String
        let symbol: String
        let keywords: [String]
    }

    static let all: [Feature] = {
        var list = [
            Feature(id: "launcher", title: "Launcher", symbol: "magnifyingglass", keywords: ["search", "launch"]),
            Feature(id: "clipboard", title: "Clipboard History", symbol: "doc.on.clipboard.fill", keywords: ["clipboard", "paste", "history"]),
            Feature(id: "focus", title: "Start Focus Session", symbol: "moon.fill", keywords: ["focus", "session", "block"]),
            Feature(id: "pomodoro", title: "Start or Pause Pomodoro", symbol: "timer", keywords: ["pomodoro", "timer", "tomato"]),
            Feature(id: "daylight.menuBar", title: "Show or Hide Daylight in the Menu Bar", symbol: "sun.horizon", keywords: ["daylight", "day", "progress", "workday"]),
            Feature(id: "daylight.settings", title: "Daylight Settings", symbol: "sun.horizon", keywords: ["daylight", "day", "progress", "workday"]),
            Feature(id: "lyrics.toggle", title: "Show or Hide Desktop Lyrics", symbol: "music.mic", keywords: ["lyrics", "desktop", "song", "words"]),
            Feature(id: "lyrics.earlier", title: "Lyrics Earlier for This Song", symbol: "forward.frame", keywords: ["lyrics", "sync", "earlier"]),
            Feature(id: "lyrics.later", title: "Lyrics Later for This Song", symbol: "backward.frame", keywords: ["lyrics", "sync", "later"]),
            Feature(id: "glow", title: "Turn Screen Glow On or Off", symbol: "light.max", keywords: ["glow", "rimlight", "edge", "light", "music"]),
            Feature(id: "shot.area", title: "Screenshot: Area", symbol: "rectangle.dashed", keywords: ["screenshot", "capture", "area", "snap"]),
            Feature(id: "shot.window", title: "Screenshot: Window", symbol: "macwindow", keywords: ["screenshot", "capture", "window"]),
            Feature(id: "shot.full", title: "Screenshot: Full Screen", symbol: "display", keywords: ["screenshot", "capture", "screen"]),
            Feature(id: "shot.scrolling", title: "Screenshot: Scrolling", symbol: "scroll", keywords: ["screenshot", "capture", "scrolling", "long"]),
            Feature(id: "shot.picker", title: "Screenshot: Choose a Mode", symbol: "camera.viewfinder", keywords: ["screenshot", "capture"]),
            Feature(id: "shot.pin", title: "Pin Last Screenshot", symbol: "pin.fill", keywords: ["pin", "screenshot"]),
        ]
        for item in TweakFeatures.all {
            list.append(Feature(id: item.id, title: item.title, symbol: item.symbol, keywords: item.keywords))
        }
        for action in WindowAction.allCases {
            list.append(Feature(id: "tile." + action.rawValue, title: "Window: " + action.title, symbol: action.symbol, keywords: ["tile", "window"]))
        }
        return list
    }()

    static func feature(_ id: String) -> Feature? { all.first { $0.id == id } }

    /// What the launcher lists under Commands: the features that are switched on, without the
    /// launcher itself and without the tiling actions, which it lists by itself.
    static func launcherItems() -> [(id: String, title: String, symbol: String, keywords: [String])] {
        all.filter { feature in
            if feature.id == "launcher" || feature.id.hasPrefix("tile.") { return false }
            if feature.id.hasPrefix("shot.") { return SystemPrefs.shared.shots }
            if feature.id == "clipboard" { return NotchPrefs.shared.clipsEnabled && NotchPrefs.shared.shows(.clips) }
            if feature.id.hasPrefix("lyrics.") { return available(feature.id) }
            return true
        }.map { ($0.id, $0.title, $0.symbol, $0.keywords) }
    }

    /// False while the feature behind an id is switched off in Settings. A shortcut for it
    /// would take its keys from every app and do nothing with them.
    static func available(_ id: String) -> Bool {
        let prefs = SystemPrefs.shared
        if id.hasPrefix("shot.") { return prefs.shots }
        if id == "launcher" { return prefs.launcher }
        // The switch itself always works; moving the sync needs the lyrics on.
        if id == "lyrics.earlier" || id == "lyrics.later" { return DesktopLyrics.shared.enabled }
        if id == "clipboard" { return NotchPrefs.shared.clipsEnabled && NotchPrefs.shared.shows(.clips) }
        return true
    }

    private static func off(_ name: String, _ pane: String) {
        NoticeCenter.shared.post(.info(symbol: "switch.2", title: name + " is switched off", detail: "Turn it on in Settings, " + pane), hold: 4)
    }

    static func run(_ id: String) {
        let prefs = SystemPrefs.shared
        if id.hasPrefix("tile."), let action = WindowAction(rawValue: String(id.dropFirst(5))) {
            WindowMover.shared.perform(action)
            return
        }
        if id.hasPrefix("shot.") {
            guard prefs.shots else { return off("The screenshot tool", "Screenshots") }
            switch id {
            case "shot.picker": Screenshotter.shared.showPicker()
            case "shot.pin": Screenshotter.shared.pinLast()
            default: if let mode = ShotMode(rawValue: String(id.dropFirst(5))) { Screenshotter.shared.start(mode) }
            }
            return
        }
        switch id {
        case "launcher":
            guard prefs.launcher else { return off("The launcher", "Launcher") }
            Launcher.shared.toggle()
        case "clipboard":
            guard NotchPrefs.shared.clipsEnabled else { return off("The clipboard history", "Clipboard") }
            guard NotchPrefs.shared.shows(.clips) else { return off("The Clipboard tab", "Features") }
            NotchController.shared.toggleDetached(tab: .clips)
        case "focus":
            FocusSession.shared.start()
        case "pomodoro":
            Pomodoro.shared.toggle()
        case "daylight.menuBar":
            guard Daylight.shared.settings.enabled else { return off("Daylight", "Daylight") }
            Daylight.shared.settings.menuBar.toggle()
        case "daylight.settings":
            AppDelegate.shared?.showSettings(pane: .daylight)
        case "lyrics.toggle":
            DesktopLyrics.shared.setEnabled(!DesktopLyrics.shared.enabled)
        case "glow":
            ScreenGlow.shared.setEnabled(!ScreenGlow.shared.enabled)
        case "lyrics.earlier", "lyrics.later":
            guard DesktopLyrics.shared.enabled else { return off("Lyrics on the desktop", "Desktop Lyrics") }
            DesktopLyrics.shared.nudge(by: id == "lyrics.earlier" ? 50 : -50)
        default:
            TweakFeatures.run(id)
        }
    }
}

struct ShortcutAction: Codable, Hashable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case app, file, url, command, shortcut, script, snippet, feature
        var id: String { rawValue }

        var title: String {
            switch self {
            case .app: return "Open App"
            case .file: return "Open File or Folder"
            case .url: return "Open URL"
            case .command: return "Quick Command"
            case .shortcut: return "Run Shortcut"
            case .script: return "Shell Script"
            case .snippet: return "Paste Snippet"
            case .feature: return "Perch Feature"
            }
        }
    }

    var kind: Kind
    /// A path, an address, the id of a command or feature, the name of a shortcut, the text of
    /// a script, or the trigger of a snippet.
    var value: String

    @MainActor
    var title: String {
        switch kind {
        case .app:
            return value.isEmpty ? "Open an app" : "Open " + ((value as NSString).lastPathComponent as NSString).deletingPathExtension
        case .file: return value.isEmpty ? "Open a file or folder" : "Open " + (value as NSString).lastPathComponent
        case .url: return value.isEmpty ? "Open a URL" : "Open " + (URL(string: value)?.host ?? value)
        case .command: return QuickCommands.command(value)?.title ?? "Quick command"
        case .shortcut: return value.isEmpty ? "Run a shortcut" : "Run “" + value + "”"
        case .script: return "Script: " + (value.split(separator: "\n").first.map { String($0.prefix(40)) } ?? "empty")
        case .snippet: return value.isEmpty ? "Paste a snippet" : "Paste " + value
        case .feature: return Features.feature(value)?.title ?? "Perch feature"
        }
    }
}

struct ShortcutBinding: Codable, Identifiable, Hashable {
    var id = UUID().uuidString
    var combo: KeyCombo?
    var action: ShortcutAction
}

/// Everything "Export" writes and "Import" reads: the custom shortcuts and the keys of tiling
/// and of the screenshot tool. A key that is null was removed on purpose.
private struct ShortcutFile: Codable {
    var version = 1
    var shortcuts: [ShortcutBinding] = []
    var tiling: [String: KeyCombo?]?
    var screenshots: [String: KeyCombo?]?
}

@MainActor
final class CustomShortcuts: ObservableObject {
    static let shared = CustomShortcuts()

    static let standard: [ShortcutBinding] = [
        ShortcutBinding(id: "clipboard", combo: KeyCombo(kVK_ANSI_V, KeyCombo.command | KeyCombo.shift), action: ShortcutAction(kind: .feature, value: "clipboard")),
        ShortcutBinding(id: "focus", combo: KeyCombo(kVK_ANSI_F, KeyCombo.command | KeyCombo.shift), action: ShortcutAction(kind: .feature, value: "focus")),
        ShortcutBinding(id: "pin", combo: KeyCombo(kVK_ANSI_P, KeyCombo.command | KeyCombo.shift), action: ShortcutAction(kind: .feature, value: "shot.pin")),
    ]

    @Published var bindings: [ShortcutBinding] {
        didSet {
            guard bindings != oldValue else { return }
            save()
            apply()
        }
    }
    @Published private(set) var note: String?
    /// Menu items of open apps on the same keys, by binding. Filled in after a key is recorded.
    @Published private(set) var menuUsers: [String: [String]] = [:]

    private static var fileURL: URL { LayoutStore.directory.appendingPathComponent("shortcuts.json") }

    private init() {
        bindings = (try? Data(contentsOf: Self.fileURL)).flatMap { try? JSONDecoder().decode([ShortcutBinding].self, from: $0) } ?? Self.standard
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(bindings) else { return }
        try? FileManager.default.createDirectory(at: LayoutStore.directory, withIntermediateDirectories: true)
        try? data.write(to: Self.fileURL, options: .atomic)
        // A script in this file runs when its keys are pressed. Only the user may change it.
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.fileURL.path)
    }

    static func hotkeyID(_ binding: ShortcutBinding) -> String { "user." + binding.id }

    /// Takes the keys, or gives them back, after the switch.
    func apply() {
        let center = HotkeyCenter.shared
        center.clear(prefix: "user.")
        availability = availableNow()
        guard SystemPrefs.shared.shortcuts else { return }
        for binding in bindings {
            guard let combo = binding.combo else { continue }
            let action = binding.action
            // The keys of a feature that is switched off stay with the apps.
            if action.kind == .feature, !Features.available(action.value) { continue }
            center.set(Self.hotkeyID(binding), combo, title: action.title) {
                CustomShortcuts.shared.run(action)
            }
        }
    }

    /// Which shortcuts had their feature switched on at the last apply.
    private var availability: [Bool] = []

    private func availableNow() -> [Bool] {
        bindings.map { $0.action.kind != .feature || Features.available($0.action.value) }
    }

    /// A feature went on or off in another pane: its keys are taken, or given back.
    func syncAvailability() {
        if SystemPrefs.shared.shortcuts, availableNow() != availability { apply() }
    }

    // MARK: Running

    func run(_ action: ShortcutAction) {
        let value = action.value
        switch action.kind {
        case .app, .file:
            let path = (value as NSString).expandingTildeInPath
            guard !value.isEmpty, FileManager.default.fileExists(atPath: path) else {
                NoticeCenter.shared.post(.info(symbol: "questionmark.folder", title: "Nothing to open", detail: value.isEmpty ? "The shortcut has no file yet" : (value as NSString).lastPathComponent + " is gone"))
                return
            }
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        case .url:
            let text = value.trimmingCharacters(in: .whitespaces)
            guard let url = URL(string: text.contains("://") || text.hasPrefix("mailto:") ? text : "https://" + text), url.scheme != nil else { return }
            NSWorkspace.shared.open(url)
        case .command:
            QuickCommands.run(value)
        case .shortcut:
            if !value.isEmpty { ShortcutsRunner.run(value) }
        case .script:
            Self.runScript(value)
        case .snippet:
            guard let snippet = SnippetStore.shared.items.first(where: { $0.trigger == value }) else {
                NoticeCenter.shared.post(.info(symbol: "text.badge.xmark", title: "No snippet " + value, detail: "It was removed or renamed"))
                return
            }
            if AX.trusted {
                SnippetExpander.shared.insert(snippet.text)
            } else {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(SnippetStore.expand(snippet.text), forType: .string)
                ClipboardService.shared.noteOwnCopy()
                NoticeCenter.shared.post(.info(symbol: "doc.on.clipboard", title: "Copied the snippet", detail: "Press ⌘V. Typing it needs Accessibility"))
            }
        case .feature:
            Features.run(value)
        }
    }

    private static var runningScripts = Set<String>()

    /// Runs the user's own script with zsh, from the home folder. It is told when one fails.
    private static func runScript(_ source: String) {
        guard !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        // One run of a script at a time: a script that hangs is not started again on each press.
        guard !runningScripts.contains(source) else {
            NoticeCenter.shared.post(.info(symbol: "terminal", title: "The script is still running", detail: "Its last run has not ended"), hold: 3)
            return
        }
        runningScripts.insert(source)
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/zsh")
            process.arguments = ["-c", source]
            process.currentDirectoryURL = URL(fileURLWithPath: NSHomeDirectory())
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.standardInput = FileHandle.nullDevice
            var status: Int32 = -1
            do {
                try process.run()
                process.waitUntilExit()
                status = process.terminationStatus
            } catch {}
            let code = status
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    runningScripts.remove(source)
                    guard code != 0 else { return }
                    NoticeCenter.shared.post(.info(symbol: "terminal", title: "The script failed", detail: "It ended with status " + String(code)), hold: 4)
                }
            }
        }
    }

    // MARK: Conflicts

    /// What stands in the way of a binding's keys, or what they take away from other apps.
    func warnings(for binding: ShortcutBinding) -> [String] {
        guard let combo = binding.combo else { return [] }
        var out = KeyConflicts.warnings(id: Self.hotkeyID(binding), combo: combo)
        if out.isEmpty, let twin = bindings.first(where: { $0.id != binding.id && $0.combo == combo }) {
            out.append("The same keys are on “" + twin.action.title + "”. Only one of the two will run.")
        }
        if let meaning = CommonShortcuts.meaning(combo) {
            out.append("In most apps these keys are " + meaning + ". A global shortcut takes them away from every app.")
        }
        for user in menuUsers[binding.id] ?? [] {
            out.append("Used by " + user + ".")
        }
        return out
    }

    /// Looks through the menus of the open apps for the same keys. Needs Accessibility.
    func scanMenus(for binding: ShortcutBinding) {
        menuUsers[binding.id] = nil
        guard let combo = binding.combo, AX.trusted else { return }
        let character = KeyNames.character(combo.code)
        let id = binding.id
        Task.detached(priority: .utility) {
            let found = MenuScan.users(of: combo, character: character)
            await MainActor.run {
                // Only if the keys are still the ones that were looked for.
                guard CustomShortcuts.shared.bindings.first(where: { $0.id == id })?.combo == combo else { return }
                CustomShortcuts.shared.menuUsers[id] = found.isEmpty ? nil : found
            }
        }
    }

    func setCombo(_ combo: KeyCombo?, for id: String) {
        guard let index = bindings.firstIndex(where: { $0.id == id }) else { return }
        bindings[index].combo = combo
        scanMenus(for: bindings[index])
    }

    func add() {
        bindings.append(ShortcutBinding(combo: nil, action: ShortcutAction(kind: .app, value: "")))
    }

    func remove(_ id: String) {
        bindings.removeAll { $0.id == id }
        menuUsers[id] = nil
    }

    // MARK: Files

    func exportJSON() {
        var file = ShortcutFile(shortcuts: bindings)
        var shots: [String: KeyCombo?] = [:]
        for key in ShotKey.allCases { shots[key.rawValue] = .some(Screenshotter.shared.combo(key)) }
        file.screenshots = shots
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Perch shortcuts.json"
        panel.allowedContentTypes = [.json]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try encoder.encode(file).write(to: url, options: .atomic)
            note = "Saved " + String(bindings.count) + " shortcuts and the screenshot keys."
        } catch {
            note = "Could not save: " + error.localizedDescription
        }
    }

    func importJSON() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = try? Data(contentsOf: url), data.count < 2_000_000, let file = try? JSONDecoder().decode(ShortcutFile.self, from: data) else {
            note = "That file is not a set of Perch shortcuts."
            return
        }
        var incoming = Array(file.shortcuts.prefix(200))
        for index in incoming.indices {
            incoming[index].action.value = String(incoming[index].action.value.prefix(20_000))
            // Keys no hot key may take, such as a bare letter, are dropped. The action comes in without keys.
            if let combo = incoming[index].combo, !combo.usable { incoming[index].combo = nil }
        }
        // Files from before the window ring can carry tiling keys. The ring has keys of its own, so they are left out.
        let screenshots = (file.screenshots ?? [:]).filter { $0.value?.usable ?? true }
        guard !incoming.isEmpty || !screenshots.isEmpty else {
            note = "That file has no shortcuts in it."
            return
        }
        // A key from a file opens, runs or sends something each time it is pressed. So all of
        // the file is shown, every script in full, before any of it is taken in.
        let scripts = incoming.filter { $0.action.kind == .script }.count
        var listing = incoming.map { binding -> String in
            let keys = binding.combo?.display ?? "no keys"
            let value = binding.action.value
            if binding.action.kind == .script {
                let lines = value.split(separator: "\n", omittingEmptySubsequences: false).count
                return keys + "   shell script, " + String(lines) + (lines == 1 ? " line, " : " lines, ") + String(value.count) + " characters:\n" + value
            }
            return keys + "   " + binding.action.kind.title + ": " + (value.isEmpty ? "(nothing chosen)" : value)
        }.joined(separator: "\n\n")
        if !screenshots.isEmpty {
            listing += (listing.isEmpty ? "" : "\n\n") + "Also sets " + String(screenshots.count) + " screenshot keys."
        }
        let alert = NSAlert()
        alert.alertStyle = scripts > 0 ? .warning : .informational
        alert.messageText = "Import " + String(incoming.count) + (incoming.count == 1 ? " shortcut?" : " shortcuts?")
        alert.informativeText = "All of the file is listed below. Each shortcut does what it says every time its keys are pressed."
            + (scripts > 0 ? " " + String(scripts) + (scripts == 1 ? " of them is a shell script" : " of them are shell scripts") + ", which can do anything you can do on this Mac. Read each one to its end, and import scripts only from a file you wrote or trust." : "")
        let scroll = NSTextView.scrollableTextView()
        scroll.frame = NSRect(x: 0, y: 0, width: 470, height: 230)
        scroll.borderType = .bezelBorder
        if let view = scroll.documentView as? NSTextView {
            view.isEditable = false
            view.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
            view.textContainerInset = NSSize(width: 6, height: 6)
            view.string = listing
        }
        alert.accessoryView = scroll
        if scripts > 0 {
            alert.addButton(withTitle: "Import Without Scripts")
            alert.addButton(withTitle: "Import Everything")
            alert.addButton(withTitle: "Cancel")
            switch alert.runModal() {
            case .alertFirstButtonReturn: incoming.removeAll { $0.action.kind == .script }
            case .alertSecondButtonReturn: break
            default: return
            }
        } else {
            alert.addButton(withTitle: "Import")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        var all = bindings
        var added = 0
        var changed = 0
        for var binding in incoming {
            // An action that is already here keeps its place and takes the keys of the file.
            if let index = all.firstIndex(where: { $0.action == binding.action }) {
                if let combo = binding.combo, all[index].combo != combo {
                    all[index].combo = combo
                    changed += 1
                }
                continue
            }
            binding.id = UUID().uuidString
            all.append(binding)
            added += 1
        }
        bindings = all
        for (name, combo) in screenshots {
            if let key = ShotKey(rawValue: name) { Screenshotter.shared.setCombo(combo, for: key) }
        }
        note = "Added " + String(added) + (changed > 0 ? ", changed the keys of " + String(changed) : "") + (screenshots.isEmpty ? "." : ", and set the screenshot keys.")
    }
}

/// What every key of these features can run into, in words for Settings.
@MainActor
enum KeyConflicts {
    private static var held: (at: Date, combos: Set<KeyCombo>) = (.distantPast, [])

    /// The system's shortcuts, read at most once a second: a pane asks for every key it shows.
    private static func systemHolds(_ combo: KeyCombo) -> Bool {
        if Date().timeIntervalSince(held.at) > 1 { held = (Date(), SystemShortcuts.held()) }
        return held.combos.contains(combo)
    }

    static func warnings(id: String, combo: KeyCombo) -> [String] {
        let center = HotkeyCenter.shared
        var out: [String] = []
        if systemHolds(combo) {
            out.append("macOS uses " + combo.display + " itself, so Perch leaves it alone. Switch that shortcut off in System Settings, Keyboard, Keyboard Shortcuts and Perch takes it within a few seconds.")
        } else if let other = center.owner(of: combo, except: id) {
            out.append("Perch already uses " + combo.display + " for " + other + ". Only one of the two will run.")
        } else if center.refused.contains(id) {
            out.append("Another app holds " + combo.display + ", so this shortcut cannot be taken.")
        }
        return out
    }
}

/// Starts the features of this group and keeps them in step with the system.
@MainActor
enum Phase13 {
    private static var timer: Timer?

    static func start() {
        HotkeyCenter.shared.enabled = true
        _ = SnippetStore.shared
        Launcher.shared.featureItems = { Features.launcherItems() }
        Launcher.shared.runFeature = { Features.run($0) }
        // Perch gave the edge tiling of macOS back when it last quit. It takes it again.
        let prefs = SystemPrefs.shared
        if prefs.windowRing, prefs.tilingTurnedOffSystem, SystemTiling.edgeDragOn { SystemTiling.setEdgeDrag(false) }
        applyAll()
        // Permissions and the system's own shortcuts can change while Perch runs.
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { _ in
            MainActor.assumeIsolated { sync() }
        }
        timer?.tolerance = 1
    }

    static func applyAll() {
        WindowRing.shared.apply()
        Launcher.shared.apply()
        SnippetExpander.shared.apply()
        Screenshotter.shared.apply()
        FinderCut.shared.apply()
        FinderNewFile.apply()
        CustomShortcuts.shared.apply()
    }

    private static func sync() {
        let prefs = SystemPrefs.shared
        guard Power.shared.awake else { return }
        guard prefs.windowRing || prefs.launcher || prefs.snippets || prefs.shots || prefs.finderCut || prefs.shortcuts else { return }
        HotkeyCenter.shared.refresh()
        Launcher.shared.apply()
        WindowRing.shared.apply()
        SnippetExpander.shared.apply()
        FinderCut.shared.apply()
        CustomShortcuts.shared.syncAvailability()
    }

    /// Gives every key and tap back. Called when Perch quits.
    static func stop() {
        timer?.invalidate()
        timer = nil
        HotkeyCenter.shared.enabled = false
        HotkeyCenter.shared.refresh()
        applyAll()
        WindowRing.shared.shutdown()
        // What Perch switched off in macOS works again while Perch is not running.
        if SystemPrefs.shared.tilingTurnedOffSystem { SystemTiling.setEdgeDrag(true) }
    }
}
