import AppKit
import SwiftUI
import UniformTypeIdentifiers

// The settings of the tweaks added from section 3 of the brief: sections that go into the panes
// they belong to, and the Apps & System pane.

/// Apps by name, for lists kept as bundle IDs.
@MainActor
enum AppNames {
    static func name(_ id: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    static func icon(_ id: String) -> NSImage? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { NSWorkspace.shared.icon(forFile: $0.path) }
    }

    /// Asks for an app in Applications. Its bundle ID, or nil.
    static func choose() -> String? {
        chooseURL().flatMap { Bundle(url: $0)?.bundleIdentifier }
    }

    static func chooseURL() -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Choose"
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func chooseFolder(_ current: String) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        if !current.isEmpty { panel.directoryURL = URL(fileURLWithPath: (current as NSString).expandingTildeInPath) }
        panel.prompt = "Choose"
        return panel.runModal() == .OK ? panel.url?.path : nil
    }

    static func short(_ path: String) -> String {
        path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }
}

/// A row with the app's icon and name, and a button that takes it off its list.
private struct AppLine: View {
    let id: String
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            if let icon = AppNames.icon(id) {
                Image(nsImage: icon).resizable().frame(width: 18, height: 18)
            }
            Text(AppNames.name(id))
            Spacer(minLength: 8)
            Button(action: remove) { Image(systemName: "minus").font(.system(size: 12, weight: .medium)) }
                .buttonStyle(PaneIconStyle(side: 24))
                .accessibilityLabel("Remove " + AppNames.name(id))
        }
    }
}

/// A list of apps kept as bundle IDs, one on a line.
struct AppListRows: View {
    let title: String
    @Binding var text: String

    private var ids: [String] { ToolPrefs.list(text) }

    var body: some View {
        ForEach(ids, id: \.self) { id in
            AppLine(id: id) {
                text = ids.filter { $0 != id }.joined(separator: "\n")
                Tools.applyAll()
            }
        }
        SettingsRow(title) {
            Button("Add App…") {
                guard let id = AppNames.choose(), !ids.contains(id) else { return }
                text = (ids + [id]).joined(separator: "\n")
                Tools.applyAll()
            }
        }
    }
}

/// A folder and a button that chooses another.
private struct FolderRow: View {
    let title: String
    @Binding var path: String

    var body: some View {
        SettingsRow(title, caption: path.isEmpty ? "None chosen" : AppNames.short(path)) {
            Button("Choose…") {
                if let chosen = AppNames.chooseFolder(path) {
                    path = chosen
                    Tools.applyAll()
                }
            }
        }
    }
}

// MARK: Finder

struct FinderTweakSettings: View {
    @ObservedObject private var prefs = ToolPrefs.shared

    private static let terminals = ["com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "dev.warp.Warp-Stable"]

    var body: some View {
        SettingsSection("Keys in Finder") {
            FeatureToggle("tool.returnOpens")
            FeatureToggle("tool.renameKey")
            if prefs.renameKey { ToolKeyRow(id: "rename", title: "Key that renames") }
            FeatureToggle("tool.deleteTrash")
            FeatureToggle("tool.deleteBack")
            FeatureToggle("tool.escUp")
            FeatureToggle("tool.pasteAsFile")
            FeatureToggle("tool.reopenTab")
            FeatureToggle("tool.quitCloses")
            FeatureToggle("tool.middleClick")
        }
        SettingsSection("Finder Windows") {
            FeatureToggle("tool.finderNewWindow")
            FeatureToggle("tool.fitColumns")
            if prefs.finderFitColumns {
                ToggleRow(title: "Fit them whenever a folder opens", isOn: $prefs.finderFitAuto)
                    .onChange(of: prefs.finderFitAuto) { _, _ in Tools.applyAll() }
                ToolKeyRow(id: "fitColumns", title: "Key that fits the columns")
            }
            FeatureToggle("tool.sidebarSpacers")
            if prefs.finderSidebarSpacers {
                SliderRow(title: "Gaps", value: $prefs.finderSpacerCount, range: 1...6)
                    .onChange(of: prefs.finderSpacerCount) { _, _ in Tools.applyAll() }
            }
        }
        SettingsSection("Finder on a Key") {
            FeatureToggle("tool.finderVisor")
            if prefs.finderVisor { ToolKeyRow(id: "finderVisor", title: "Key for Finder") }
            FeatureToggle("tool.terminalVisor")
            if prefs.terminalVisor {
                ChoiceRow(title: "Terminal", selection: $prefs.terminalApp, options: Self.terminals) { AppNames.name($0) }
                ToolKeyRow(id: "terminalVisor", title: "Key for the terminal")
            }
            FeatureToggle("tool.invert")
            if prefs.finderInvert { ToolKeyRow(id: "invert", title: "Key that inverts the selection") }
            FeatureToggle("tool.moveCopy")
            if prefs.finderMoveCopy {
                ToolKeyRow(id: "moveTo", title: "Key that moves to a folder")
                ToolKeyRow(id: "copyTo", title: "Key that copies to a folder")
            }
        }
    }
}

// MARK: Windows

struct WindowTweakSettings: View {
    @ObservedObject private var prefs = ToolPrefs.shared

    private static let mods: [Int] = [
        Int(KeyCombo.control | KeyCombo.option),
        Int(KeyCombo.control | KeyCombo.command),
        Int(KeyCombo.option | KeyCombo.command),
        Int(KeyCombo.control | KeyCombo.option | KeyCombo.command),
    ]

    private static func modsTitle(_ value: Int) -> String {
        let bits = UInt32(truncatingIfNeeded: value)
        var text = ""
        if bits & KeyCombo.control != 0 { text += "⌃" }
        if bits & KeyCombo.option != 0 { text += "⌥" }
        if bits & KeyCombo.command != 0 { text += "⌘" }
        return text
    }

    var body: some View {
        SettingsSection("Window Buttons") {
            FeatureToggle("tool.yellowHides")
            FeatureToggle("tool.redHides")
            if prefs.redHides { AppListRows(title: "Apps that hide", text: $prefs.redHidesApps) }
            FeatureToggle("tool.redBlocked")
            if prefs.redBlocked { AppListRows(title: "Apps that stay open", text: $prefs.redBlockedApps) }
            FeatureToggle("tool.poof")
        }
        SettingsSection("Moving Windows") {
            FeatureToggle("tool.modifierDrag")
            if prefs.modifierDrag {
                ChoiceRow(title: "Keys to hold", selection: $prefs.dragMods, options: Self.mods, label: Self.modsTitle)
                    .onChange(of: prefs.dragMods) { _, _ in Tools.applyAll() }
                ToggleRow(title: "Bring the window forward", isOn: $prefs.dragRaise)
                    .onChange(of: prefs.dragRaise) { _, _ in Tools.applyAll() }
                SettingsStatus(text: "Add ⇧ to change the size", symbol: "arrow.up.left.and.arrow.down.right")
            }
            FeatureToggle("tool.unminimize")
            if prefs.unminimizeOnActivate {
                ChoiceRow(title: "Bring back", selection: $prefs.unminimizeAll, options: [true, false]) { $0 ? "Every window" : "The first window" }
            }
            FeatureToggle("tool.missionControlKeys")
        }
    }
}

/// Clicks on Perch's own dock, for the Behavior pane.
struct DockClickSettings: View {
    @ObservedObject private var prefs = ToolPrefs.shared

    var body: some View {
        SettingsSection("Clicks") {
            FeatureToggle("tool.dockMiddle")
            if prefs.dockMiddle {
                ChoiceRow(title: "Middle click", selection: $prefs.dockMiddleAction, options: ["quit", "minimize", "cycle"]) {
                    ["quit": "Quits the app", "minimize": "Minimizes or restores", "cycle": "Goes to the next window"][$0] ?? $0
                }
            }
            FeatureToggle("tool.dockShiftNew")
            FeatureToggle("tool.dockFolderReveal")
            FeatureToggle("tool.dockFinderAlt")
            if prefs.dockFinderAlt {
                SettingsRow("Opens", caption: prefs.dockFinderApp.isEmpty ? "None chosen" : FileManager.default.displayName(atPath: prefs.dockFinderApp)) {
                    Button("Choose…") {
                        if let url = AppNames.chooseURL() { prefs.dockFinderApp = url.path }
                    }
                }
            }
        }
    }
}

// MARK: Mouse, trackpad and keyboard

struct QuitKeyToggles: View {
    var body: some View {
        FeatureToggle("tool.quitDoubleTap")
        FeatureToggle("tool.quitShift")
    }
}

struct InputTweakSettings: View {
    @ObservedObject private var prefs = ToolPrefs.shared
    @State private var combos = KeyExtras.soundCombos
    @State private var tick = 0

    private static let sounds: [String] = {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: "/System/Library/Sounds")) ?? []
        let found = names.map { ($0 as NSString).deletingPathExtension }.sorted()
        return found.isEmpty ? ["Tink"] : found
    }()

    var body: some View {
        SettingsSection("More for the Keyboard") {
            FeatureToggle("tool.capsNoDelay")
            if CapsDelay.restartNeeded, !prefs.capsNoDelay {
                SettingsStatus(text: "Caps Lock waits again after a restart", symbol: "arrow.clockwise")
            }
            FeatureToggle("tool.shortcutSounds")
            if prefs.shortcutSounds {
                ChoiceRow(title: "Sound", selection: $prefs.shortcutSoundName, options: Self.sounds) { $0 }
                    .onChange(of: prefs.shortcutSoundName) { _, name in
                        NSSound(named: NSSound.Name(name))?.play()
                        Tools.applyAll()
                    }
                ForEach(combos, id: \.self) { combo in
                    SettingsRow(combo.display) {
                        Button {
                            combos.removeAll { $0 == combo }
                            KeyExtras.soundCombos = combos
                        } label: { Image(systemName: "minus").font(.system(size: 12, weight: .medium)) }
                        .buttonStyle(PaneIconStyle(side: 24))
                        .accessibilityLabel("Remove " + combo.display)
                    }
                }
                SettingsRow("Add a combination") {
                    ShortcutRecorder(combo: nil) { combo in
                        if let combo, !combos.contains(combo) {
                            combos.append(combo)
                            KeyExtras.soundCombos = combos
                        }
                        tick += 1
                    }
                    .id(tick)
                }
            }
            FeatureToggle("tool.fineSteps")
            if prefs.fineSteps {
                ChoiceRow(title: "Step", selection: $prefs.fineStep, options: [0.25, 0.5]) { $0 == 0.25 ? "A quarter" : "A half" }
            }
            FeatureToggle("tool.keyboardLightKeys")
            if prefs.keyboardLightKeys {
                ToolKeyRow(id: "lightUp", title: "Key for a brighter light")
                ToolKeyRow(id: "lightDown", title: "Key for a dimmer light")
            }
        }
        SettingsSection("Pointer") {
            FeatureToggle("tool.centerOnWake")
            FeatureToggle("tool.autoHidePointer")
            if prefs.autoHidePointer {
                SliderRow(title: "Hide after", value: $prefs.autoHideAfter, range: 1...10, display: { String(Int($0)) + " s" })
                ToolKeyRow(id: "hidePointer", title: "Key that hides it now")
            }
        }
        SettingsSection("Trackpad") {
            FeatureToggle("tool.trackpadMiddle")
            if prefs.trackpadMiddle {
                ChoiceRow(title: "Fingers", selection: $prefs.middleFingers, options: [3.0, 4.0, 5.0]) { String(Int($0)) }
                    .onChange(of: prefs.middleFingers) { _, _ in Tools.applyAll() }
            }
            FeatureToggle("tool.trackpadEdges")
            if prefs.trackpadEdges {
                SettingsStatus(text: "Left edge: brightness. Right edge: volume.", symbol: "rectangle.lefthalf.inset.filled")
            }
        }
    }
}

// MARK: Sound

struct SoundTweakSettings: View {
    @ObservedObject private var prefs = ToolPrefs.shared

    var body: some View {
        SettingsSection("Media Keys") {
            FeatureToggle("tool.mediaKeysTarget")
            if prefs.mediaKeysTarget {
                ChoiceRow(title: "Player", selection: $prefs.mediaApp, options: ["music", "spotify"]) { $0 == "spotify" ? "Spotify" : "Music" }
            }
        }
        SettingsSection("More for Sound") {
            FeatureToggle("tool.inputKey")
            if prefs.inputKey { ToolKeyRow(id: "input", title: "Key for the next input") }
            FeatureToggle("tool.muteWhileTyping")
            if prefs.muteWhileTyping {
                SliderRow(title: "Back on after", value: $prefs.muteTypingDelay, range: 0.3...3, display: { String(format: "%.1f s", $0) })
            }
            FeatureToggle("tool.volumeCapOnWake")
            if prefs.volumeCapOnWake {
                SliderRow(title: "Highest volume", value: $prefs.volumeCapLevel, range: 5...100, display: { String(Int($0)) + "%" })
            }
            FeatureToggle("tool.muteQuickLook")
        }
    }
}

// MARK: Screenshots

struct ShotTweakSettings: View {
    @ObservedObject private var prefs = ToolPrefs.shared

    var body: some View {
        SettingsSection("More") {
            FeatureToggle("tool.shotsAutoEdit")
            FeatureToggle("tool.shotsPointer")
            FeatureToggle("tool.shotsArchive")
            if prefs.shotsArchive {
                SliderRow(title: "Older than", value: $prefs.shotsArchiveDays, range: 1...90, display: { String(Int($0)) + " days" })            }
            ChoiceRow(title: "Open Latest Screenshot opens it in", selection: $prefs.shotsOpenLatest, options: ["editor", "quicklook", "app"]) {
                ["editor": "The editor", "quicklook": "Quick Look", "app": "Its app"][$0] ?? $0
            }
        }
    }
}

// MARK: Clipboard and files

struct FileTweakSettings: View {
    @ObservedObject private var prefs = ToolPrefs.shared

    var body: some View {
        SettingsSection("AirDrop") {
            FeatureToggle("tool.airdropMove")
            if prefs.airdropMove { FolderRow(title: "Move to", path: $prefs.airdropFolder) }
            FeatureToggle("tool.airdropNoFinder")
            FeatureToggle("tool.airdropTarget")
            if prefs.airdropTarget {
                SettingsRow("Device name") {
                    TextField("", text: $prefs.airdropDevice)
                        .textFieldStyle(PaneFieldStyle())
                        .frame(width: 180)
                        .onSubmit { Tools.applyAll() }
                        .accessibilityLabel("AirDrop device name")
                }
            }
        }
        SettingsSection("Downloads") {
            FeatureToggle("tool.downloadsArchive")
            if prefs.downloadsArchive {
                SliderRow(title: "Older than", value: $prefs.downloadsDays, range: 1...120, display: { String(Int($0)) + " days" })
            }
            FeatureToggle("tool.downloadsLowercase")
            FeatureToggle("tool.icsAutoOpen")
            if prefs.icsAutoOpen { ToggleRow(title: "Without their alarms", isOn: $prefs.icsStripAlarms) }
        }
    }
}

/// Keys of the tools that read the screen, for the Tools on a Key section.
struct ScreenKeyRows: View {
    @ObservedObject private var prefs = ToolPrefs.shared

    var body: some View {
        FeatureToggle("tool.translateKey")
        if prefs.translateKey { ToolKeyRow(id: "translate", title: "Key for Capture and Translate") }
        FeatureToggle("tool.qrKey")
        if prefs.qrKey { ToolKeyRow(id: "qr", title: "Key for scanning a code") }
    }
}

// MARK: Apps & System

struct AppsSystemPane: View {
    @ObservedObject private var prefs = ToolPrefs.shared
    @State private var rules = AppTweaks.rules

    /// The colors macOS keeps for the iMac and MacBook Air, by the number of their enclosure.
    private static let accents: [Int] = [3, 4, 5, 6, 7, 8]
    private static let accentNames = [3: "Yellow", 4: "Green", 5: "Blue", 6: "Pink", 7: "Purple", 8: "Orange"]
    private static let languages = ["en", "de", "es", "fr", "it", "ja", "ko", "nl", "pt", "ru", "sv", "vi", "zh-Hans", "zh-Hant"]

    var body: some View {
        SettingsForm {
            SettingsSection("Apps Left Unused") {
                FeatureToggle("tool.autoQuit")
                if prefs.autoQuit {
                    ForEach($rules) { $rule in
                        HStack(spacing: 8) {
                            if let icon = AppNames.icon(rule.bundle) {
                                Image(nsImage: icon).resizable().frame(width: 18, height: 18)
                            }
                            Text(rule.name)
                            Spacer(minLength: 8)
                            Picker("", selection: $rule.hide) {
                                Text("Quit").tag(false)
                                Text("Hide").tag(true)
                            }
                            .labelsHidden()
                            .filmMenu(height: 24)
                            Stepper(value: $rule.minutes, in: 5...480, step: 5) {
                                Text(String(Int(rule.minutes)) + " min").monospacedDigit()
                            }
                            .fixedSize()
                            Button { rules.removeAll { $0.id == rule.id } } label: { Image(systemName: "minus").font(.system(size: 12, weight: .medium)) }
                                .buttonStyle(PaneIconStyle(side: 24))
                                .accessibilityLabel("Remove " + rule.name)
                        }
                    }
                    SettingsRow("Add an app") {
                        Button("Add App…") {
                            guard let id = AppNames.choose(), !rules.contains(where: { $0.bundle == id }) else { return }
                            rules.append(AutoQuitRule(bundle: id, name: AppNames.name(id)))
                        }
                    }
                }
            }
            .onChange(of: rules) { _, now in AppTweaks.rules = now }
            SettingsSection("Quit All Apps") {
                AppListRows(title: "Apps that stay open", text: $prefs.quitExclude)
            }
            SettingsSection("Disk Images") {
                FeatureToggle("tool.dmgLicense")
            }
            SettingsSection("Notifications") {
                FeatureToggle("tool.hideShortcutsBanners")
            }
            SettingsSection("System") {
                FeatureToggle("tool.accentColors")
                if prefs.accentColors {
                    ChoiceRow(title: "Colors of", selection: $prefs.accentSet, options: Self.accents) { Self.accentNames[$0] ?? String($0) }
                        .onChange(of: prefs.accentSet) { _, _ in Tools.applyAll() }
                    SettingsStatus(text: "Apps show them after they reopen", symbol: "arrow.clockwise")
                }
                FeatureToggle("tool.noTextClippings")
            }
            SettingsSection("Apple Apps") {
                FeatureToggle("tool.safariDeleteNav")
                FeatureToggle("tool.textEditBlank")
                FeatureToggle("tool.mapsLanguage")
                if prefs.mapsLanguage {
                    ChoiceRow(title: "Language", selection: $prefs.mapsLanguageCode, options: Self.languages) {
                        Locale.current.localizedString(forIdentifier: $0) ?? $0
                    }
                    .onChange(of: prefs.mapsLanguageCode) { _, _ in Tools.applyAll() }
                }
            }
        }
    }
}
