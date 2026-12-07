import AppKit
import SwiftUI
import UniformTypeIdentifiers

// The settings panes of the notch panel: the panel itself, its notices, the clipboard history,
// music and the focus session.

/// The name of an app from its bundle identifier, for lists of apps in Settings.
func appDisplayName(bundleID id: String) -> String {
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id.split(separator: ".").last.map(String.init) ?? id }
    return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
}

/// One app in a list of apps: its icon and name, and a button that takes it off the list. An app
/// that is not on this Mac shows by its identifier.
struct AppListRow: View {
    let id: String
    let onRemove: () -> Void

    var body: some View {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
        let name = url == nil ? id : appDisplayName(bundleID: id)
        HStack(spacing: 8) {
            Group {
                if let url {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
                } else {
                    Image(systemName: "app.dashed").foregroundStyle(.secondary)
                }
            }
            .frame(width: 20, height: 20)
            .accessibilityHidden(true)
            Text(name)
                .foregroundStyle(url == nil ? Color.secondary : Color.primary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            Button(action: onRemove) {
                Image(systemName: "minus.circle")
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Remove " + name + " from the list")
            .accessibilityLabel("Remove " + name + " from the list")
        }
    }
}

// MARK: Notch

struct NotchPane: View {
    @ObservedObject private var prefs = NotchPrefs.shared

    private static let materials = ["black", "glass", "tinted", "clear", "image"]

    var body: some View {
        SettingsForm {
            SettingsSection {
                ToggleRow(title: "Show the panel", isOn: $prefs.enabled)
                ToggleRow(
                    title: "On every display",
                    isOn: $prefs.allScreens
                )
                ToggleRow(
                    title: "Open when the pointer rests on it",
                    isOn: $prefs.openOnHover
                )
                NotchKeyRow()
            }
            SettingsSection("Pill") {
                SliderRow(title: "Width", value: $prefs.islandWidth, range: 120...320, display: points)
                SliderRow(title: "Height", value: $prefs.islandHeight, range: 20...38, display: points)
            }
            SettingsSection("Look") {
                ChoiceRow(title: "Open panel", selection: $prefs.material, options: Self.materials, label: materialName)
                if prefs.material == "image" {
                    SettingsRow("Picture", caption: prefs.imagePath.isEmpty ? "No picture chosen" : (prefs.imagePath as NSString).lastPathComponent) {
                        Button("Choose Picture…", action: choosePicture)
                    }
                }
                ToggleRow(title: "Dim the screen behind the open panel", isOn: $prefs.dim)
            }
            SettingsSection("Tabs") {
                ForEach(NotchTab.allCases) { FeatureToggle("notch.tab." + $0.rawValue) }
                FeatureToggle("notch.search")
            }
            SettingsSection("Live activities") {
                ToggleRow(title: "Music", isOn: $prefs.showMusic)
                ToggleRow(title: "Timer and Pomodoro", isOn: $prefs.showTimer)
                ToggleRow(title: "Daylight", isOn: $prefs.showDaylight)
                FeatureToggle("notch.capture")
                FeatureToggle("notch.claude")
            }
            ClaudeCodeSettings()
        }
        .onChange(of: prefs.enabled) { FeatureEffects.notch() }
        .onChange(of: prefs.allScreens) { NotchController.shared.rebuild() }
        .onChange(of: prefs.islandWidth) { NotchController.shared.rebuild() }
        .onChange(of: prefs.islandHeight) { NotchController.shared.rebuild() }
        .onChange(of: prefs.showMusic) { NotchController.shared.rebuild() }
    }

    private func points(_ value: Double) -> String { String(Int(value.rounded())) + " pt" }

    private func materialName(_ key: String) -> String {
        switch key {
        case "glass": return "Dark glass"
        case "tinted": return "Tinted glass"
        case "clear": return "Clear glass"
        case "image": return "Picture"
        default: return "Black"
        }
    }

    private func choosePicture() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.prompt = "Use Picture"
        if panel.runModal() == .OK, let url = panel.url { prefs.imagePath = url.path }
    }
}

// MARK: Notices

struct NoticesPane: View {
    @ObservedObject private var prefs = NotchPrefs.shared
    @ObservedObject private var messages = MessagesWatcher.shared

    var body: some View {
        SettingsForm {
            SettingsSection {
                ToggleRow(title: "Power", isOn: $prefs.noticePower)
                ToggleRow(title: "Bluetooth headphones", isOn: $prefs.noticeAudio)
                ToggleRow(
                    title: "Finished downloads",
                    isOn: $prefs.noticeDownloads
                )
            }
            SettingsSection("Keys") {
                ToggleRow(
                    title: "Volume",
                    isOn: $prefs.noticeVolume
                )
                ToggleRow(
                    title: "Brightness and keyboard light",
                    caption: AX.trusted ? nil : "Needs Accessibility",
                    isOn: $prefs.noticeKeys
                )
            }
            SettingsSection("Messages") {
                ToggleRow(
                    title: "New messages",
                    caption: messages.problem,
                    isOn: $prefs.noticeMessages
                )
                if prefs.noticeMessages, messages.problem != nil {
                    SettingsRow("Full Disk Access") {
                        Button("Open Full Disk Access…") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") { NSWorkspace.shared.open(url) }
                        }
                    }
                }
            }
        }
        .onChange(of: prefs.noticePower) { NoticeCenter.shared.apply() }
        .onChange(of: prefs.noticeAudio) { NoticeCenter.shared.apply() }
        .onChange(of: prefs.noticeDownloads) { NoticeCenter.shared.apply() }
        .onChange(of: prefs.noticeVolume) { NoticeCenter.shared.apply() }
        .onChange(of: prefs.noticeKeys) { NoticeCenter.shared.apply() }
        .onChange(of: prefs.noticeMessages) { NoticeCenter.shared.apply() }
    }
}

// MARK: Clipboard

struct ClipboardPane: View {
    @ObservedObject private var prefs = NotchPrefs.shared
    @ObservedObject private var clips = ClipboardService.shared

    var body: some View {
        SettingsForm {
            SettingsSection {
                ToggleRow(
                    title: "Keep clipboard history",
                    isOn: $prefs.clipsEnabled
                )
                ToggleRow(
                    title: "Collect new screenshots",
                    isOn: $prefs.clipsScreenshots
                )
                .disabled(!prefs.clipsEnabled)
                ToggleRow(
                    title: "Copy new screenshots",
                    isOn: $prefs.copyScreenshots
                )
                if let problem = clips.screenshotProblem {
                    HStack(alignment: .top, spacing: 12) {
                        SettingsStatus(text: problem, symbol: "exclamationmark.circle")
                        Spacer(minLength: 12)
                        Button("Open Files and Folders…") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders") { NSWorkspace.shared.open(url) }
                        }
                    }
                }
                ToggleRow(
                    title: "Load a title and picture for copied links",
                    isOn: $prefs.linkPreviews
                )
                .disabled(!prefs.clipsEnabled)
            }
            SettingsSection("Apps left out") {
                ForEach(installed, id: \.self) { id in
                    AppListRow(id: id) { clips.excluded.removeAll { $0 == id } }
                }
                if !absent.isEmpty {
                    DisclosureGroup(String(absent.count) + " more that are not on this Mac") {
                        ForEach(absent, id: \.self) { id in
                            AppListRow(id: id) { clips.excluded.removeAll { $0 == id } }
                        }
                    }
                }
                HStack(spacing: 8) {
                    Button("Add App…", action: addExcluded)
                    Button("Restore the List") { clips.excluded = ClipboardService.defaultExcluded }
                    Spacer(minLength: 0)
                }
            }
            SettingsSection("History") {
                SettingsRow(String(clips.clips.count) + " clips kept") {
                    Button("Clear History") { clips.clear() }
                }
            }
            ScreenTextSettings()
        }
        .onChange(of: prefs.clipsEnabled) { ClipboardService.shared.apply() }
        .onChange(of: prefs.clipsScreenshots) { ClipboardService.shared.apply() }
        .onChange(of: prefs.copyScreenshots) { ClipboardService.shared.apply() }
    }

    /// The apps on the list that are on this Mac. The others fold away under one row.
    private var installed: [String] { clips.excluded.filter { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil } }
    private var absent: [String] { clips.excluded.filter { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) == nil } }

    private func addExcluded() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Exclude"
        if panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier, !clips.excluded.contains(id) {
            clips.excluded.append(id)
        }
    }
}

// MARK: Music

struct MusicPane: View {
    @ObservedObject private var prefs = NotchPrefs.shared
    @ObservedObject private var main = Prefs.shared

    var body: some View {
        SettingsForm {
            SettingsSection("Tile in the dock") {
                ToggleRow(
                    title: "Hide the tile when nothing is playing",
                    isOn: $main.mediaHideIdle
                )
                ChoiceRow(
                    title: "Style",
                    selection: Binding(get: { main.musicStyle }, set: { main.musicStyle = $0 }),
                    options: ["plain", "tint", "dark"],
                    label: { $0 == "plain" ? "Plain" : $0 == "tint" ? "Artwork color" : "Dark" }
                )
            }
            SettingsSection("Cards and players") {
                pick("Card in the panel", $prefs.cardStyle, MusicCardStyle.allCases.map { ($0.rawValue, $0.title) })
                pick("Floating player", $prefs.floatStyle, MusicCardStyle.allCases.map { ($0.rawValue, $0.title) })
                pick("Full-screen player", $prefs.playerStyle, PlayerStyle.allCases.map { ($0.rawValue, $0.title) })
                ToggleRow(
                    title: "Particles follow the real sound",
                    isOn: $prefs.realSound
                )
                HStack(spacing: 8) {
                    Button("Open the Full-Screen Player") { PlayerWindow.shared.open() }
                    Button("Show the Floating Player") { FloatingPlayer.shared.show() }
                    Spacer(minLength: 0)
                }
            }
            LockScreenMusicSettings()
            SongColorSettings()
            SettingsSection("Listening log") {
                FeatureToggle("music.log")
            }
            SpotifyQueueSettings()
            SettingsSection("Permission") {
                SettingsRow("Control of Spotify and Music") {
                    Button("Check Permission…") { SettingsRouter.shared.pane = .permissions }
                }
            }
        }
    }

    private func pick(_ title: String, _ selection: Binding<String>, _ options: [(String, String)]) -> some View {
        PickerRow(title, selection: selection) {
            ForEach(options, id: \.0) { option in
                Text(option.1).tag(option.0)
            }
        }
    }
}

// MARK: Focus

struct FocusPane: View {
    var body: some View {
        SettingsForm { FocusSettings() }
    }
}

// MARK: Carrier

struct CarrierPane: View {
    var body: some View {
        SettingsForm { CarrierSettings() }
    }
}
