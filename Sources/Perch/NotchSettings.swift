import AppKit
import SwiftUI
import UniformTypeIdentifiers

// The settings pane of the notch panel, its notices, the clipboard history and the music views.

struct NotchPane: View {
    @ObservedObject private var prefs = NotchPrefs.shared
    @ObservedObject private var main = Prefs.shared
    @ObservedObject private var clips = ClipboardService.shared
    @ObservedObject private var messages = MessagesWatcher.shared

    private static let materials = ["black", "glass", "tinted", "clear", "image"]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSection("Panel", note: "A black panel at the top of the display. It grows out of the notch of a MacBook, and is a small pill on any other display.") {
                ToggleRow(title: "Show the panel", isOn: $prefs.enabled)
                ToggleRow(
                    title: "On every display",
                    caption: "Off keeps it on the built-in display.",
                    isOn: $prefs.allScreens
                )
                ToggleRow(
                    title: "Open when the pointer rests on it",
                    caption: "Off opens it with a click. Dragging files onto it always opens the shelf.",
                    isOn: $prefs.openOnHover
                )
                SliderRow(title: "Pill width", value: $prefs.islandWidth, range: 120...320, display: points)
                SliderRow(title: "Pill height", value: $prefs.islandHeight, range: 20...38, display: points)
                Text("The pill sizes apply to displays without a notch. On a MacBook the panel takes the size of the notch.").settingsCaption()
            }
            SettingsSection("Look", note: "The accent follows the palette of the dock.") {
                ChoiceRow(title: "Open panel", selection: $prefs.material, options: Self.materials, label: materialName)
                if prefs.material == "image" {
                    HStack(spacing: 8) {
                        Button("Choose Picture…", action: choosePicture)
                        Text(prefs.imagePath.isEmpty ? "No picture chosen" : (prefs.imagePath as NSString).lastPathComponent).settingsCaption()
                    }
                }
                ToggleRow(title: "Dim the screen behind the open panel", isOn: $prefs.dim)
                Text("At rest the pill is always black, so it reads as part of the display. Dark glass is Liquid Glass on macOS 26 and later.").settingsCaption()
            }
            SettingsSection("Live activities", note: "Shown beside the pill while the panel is closed.") {
                ToggleRow(title: "Music: artwork and moving bars while something plays", isOn: $prefs.showMusic)
                ToggleRow(title: "Timer and Pomodoro: a ring and the time left", isOn: $prefs.showTimer)
            }
            SettingsSection("Notices", note: "A short banner that drops in and leaves after a few seconds.") {
                ToggleRow(title: "Power", caption: "When the charger is connected, and at 20% battery.", isOn: $prefs.noticePower)
                ToggleRow(title: "Bluetooth headphones", caption: "When they become the sound output. macOS does not tell apps their battery level.", isOn: $prefs.noticeAudio)
                ToggleRow(
                    title: "Finished downloads",
                    caption: "Watches the Downloads folder. macOS asks once whether Perch may see that folder.",
                    isOn: $prefs.noticeDownloads
                )
                ToggleRow(
                    title: "Volume",
                    caption: "A 16-step meter when the volume changes. The system's own volume display still shows; Perch cannot turn it off.",
                    isOn: $prefs.noticeVolume
                )
                ToggleRow(
                    title: "Brightness and keyboard light",
                    caption: AX.trusted
                        ? "A meter when their keys are pressed. Perch only watches the keys; the system's own display still shows."
                        : "A meter when their keys are pressed. Needs the Accessibility permission (Permissions pane), then turn this off and on.",
                    isOn: $prefs.noticeKeys
                )
                ToggleRow(
                    title: "Messages",
                    caption: messages.problem ?? "A banner for a new message, with a field to answer in text. Perch reads the Messages database on this Mac, which needs Full Disk Access, and answers through Messages. Nothing leaves the Mac except your answer.",
                    isOn: $prefs.noticeMessages
                )
                if prefs.noticeMessages, messages.problem != nil {
                    Button("Open Full Disk Access…") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") { NSWorkspace.shared.open(url) }
                    }
                    .controlSize(.small)
                }
            }
            SettingsSection("Clipboard", note: "Kept on this Mac only, in Application Support, not encrypted.") {
                ToggleRow(
                    title: "Keep clipboard history",
                    caption: "Up to 500 clips. A copy that a password manager marks as secret is never read.",
                    isOn: $prefs.clipsEnabled
                )
                ToggleRow(
                    title: "Collect new screenshots",
                    caption: "Found through Spotlight. The pictures stay where macOS saved them.",
                    isOn: $prefs.clipsScreenshots
                )
                .disabled(!prefs.clipsEnabled)
                ToggleRow(
                    title: "Load a title and picture for copied links",
                    caption: "Off by default, because loading the page opens the link once. That can use up a one-time link, such as a sign-in or password reset link.",
                    isOn: $prefs.linkPreviews
                )
                .disabled(!prefs.clipsEnabled)
                excludedApps
                HStack(spacing: 8) {
                    Button("Clear History") { clips.clear() }
                    Text(String(clips.clips.count) + " clips kept. Starred clips and clips in folders stay.").settingsCaption()
                }
            }
            Phase12Settings()
            SettingsSection("Music", note: "Works with Spotify and Music.") {
                pick("Card in the panel", $prefs.cardStyle, MusicCardStyle.allCases.map { ($0.rawValue, $0.title) })
                pick("Floating player", $prefs.floatStyle, MusicCardStyle.allCases.map { ($0.rawValue, $0.title) })
                pick("Full-screen player", $prefs.playerStyle, PlayerStyle.allCases.map { ($0.rawValue, $0.title) })
                ToggleRow(
                    title: "Particles follow the real sound",
                    caption: "The Particles style of the full-screen player listens to what the Mac plays, only while it is on the screen. Needs Screen Recording; macOS shows its recording mark meanwhile. Off: a steady beat.",
                    isOn: $prefs.realSound
                )
                HStack(spacing: 8) {
                    Button("Open the Full-Screen Player") { PlayerWindow.shared.open() }
                    Button("Show the Floating Player") { FloatingPlayer.shared.show() }
                }
                Text("Right-click a music card to give that one card its own style. Lyrics come from LRCLIB; Perch sends it the title, artist, album and length of the track, and only while lyrics are showing.")
                    .settingsCaption()
            }
        }
        .onChange(of: prefs.enabled) { applyAll() }
        .onChange(of: prefs.allScreens) { NotchController.shared.rebuild() }
        .onChange(of: prefs.islandWidth) { NotchController.shared.rebuild() }
        .onChange(of: prefs.islandHeight) { NotchController.shared.rebuild() }
        .onChange(of: prefs.showMusic) { NotchController.shared.rebuild() }
        .onChange(of: prefs.noticePower) { NoticeCenter.shared.apply() }
        .onChange(of: prefs.noticeAudio) { NoticeCenter.shared.apply() }
        .onChange(of: prefs.noticeDownloads) { NoticeCenter.shared.apply() }
        .onChange(of: prefs.noticeVolume) { NoticeCenter.shared.apply() }
        .onChange(of: prefs.noticeKeys) { NoticeCenter.shared.apply() }
        .onChange(of: prefs.noticeMessages) { NoticeCenter.shared.apply() }
        .onChange(of: prefs.clipsEnabled) { ClipboardService.shared.apply() }
        .onChange(of: prefs.clipsScreenshots) { ClipboardService.shared.apply() }
    }

    private func applyAll() {
        NotchController.shared.apply()
        NoticeCenter.shared.apply()
        ClipboardService.shared.apply()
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

    private func pick(_ title: String, _ selection: Binding<String>, _ options: [(String, String)]) -> some View {
        HStack(spacing: 12) {
            Text(title).font(.system(size: 13))
            Spacer(minLength: 12)
            Picker(title, selection: selection) {
                ForEach(options, id: \.0) { option in
                    Text(option.1).tag(option.0)
                }
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    private var excludedApps: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Never keep copies made in").font(.system(size: 13))
            VStack(spacing: 0) {
                ForEach(clips.excluded, id: \.self) { id in
                    HStack(spacing: 8) {
                        Text(appName(id)).font(.system(size: 12))
                        Text(id).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 8)
                        Button { clips.excluded.removeAll { $0 == id } } label: {
                            Image(systemName: "minus.circle").font(.system(size: 12))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Remove " + appName(id) + " from the list")
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                }
            }
            .background(Color.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
            HStack(spacing: 8) {
                Button("Add App…", action: addExcluded)
                Button("Restore the List") { clips.excluded = ClipboardService.defaultExcluded }
            }
            .controlSize(.small)
        }
    }

    private func appName(_ id: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id.split(separator: ".").last.map(String.init) ?? id }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    private func addExcluded() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Exclude"
        if panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier, !clips.excluded.contains(id) {
            clips.excluded.append(id)
        }
    }

    private func choosePicture() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.prompt = "Use Picture"
        if panel.runModal() == .OK, let url = panel.url { prefs.imagePath = url.path }
    }
}
