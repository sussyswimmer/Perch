import AppKit
import SwiftUI

// The Screen Glow pane: the switch, a live copy of the glow, and its settings. The settings
// are Rimlight's own (GlowModel, saved by its engine); the rows are Perch's.

struct GlowPane: View {
    @ObservedObject private var glow = ScreenGlow.shared

    var body: some View {
        // With the snapshot aid the pane shows every section, switch on or not.
        let model = glow.model ?? (SystemPrefs.demo ? glow.demoModel : nil)
        VStack(spacing: 0) {
            if let model { GlowStage(model: model) }
            SettingsForm {
                SettingsSection {
                    FeatureToggle("glow")
                    if let problem = glow.problem {
                        SettingsStatus(text: problem, symbol: "exclamationmark.triangle")
                    }
                    if let model { GlowKeyRows(model: model) }
                }
                if let model { GlowRows(model: model) }
            }
        }
    }
}

/// The glow as it is now, drawn by the shader that draws it on the screen.
private struct GlowStage: View {
    let model: GlowModel

    var body: some View {
        GlowPreviewView(model: model)
            .frame(width: 284, height: 160)
            .overlay(Film.shape(Film.Radius.l).strokeBorder(Film.hairline, lineWidth: 1).allowsHitTesting(false))
            .frame(maxWidth: .infinity)
            .padding(.bottom, 6)
    }
}

/// The key that hides and shows the glow, and the way back when it is hidden.
private struct GlowKeyRows: View {
    @ObservedObject var model: GlowModel
    @ObservedObject private var glow = ScreenGlow.shared
    @ObservedObject private var keys = HotkeyCenter.shared

    var body: some View {
        SettingsRow("Show or hide the glow") {
            ShortcutRecorder(combo: glow.combo) { glow.setCombo($0) }
        }
        if let combo = glow.combo {
            ForEach(KeyConflicts.warnings(id: ScreenGlow.hotkeyID, combo: combo), id: \.self) {
                SettingsStatus(text: $0, symbol: "exclamationmark.triangle")
            }
        }
        if !model.settings.enabled {
            HStack(alignment: .top, spacing: 12) {
                SettingsStatus(text: "The glow is hidden now.", symbol: "eye.slash")
                Spacer(minLength: 12)
                Button("Show") { model.settings.enabled = true }
            }
        }
    }
}

private struct GlowRows: View {
    @ObservedObject var model: GlowModel
    @State private var displays: [GlowDisplayChoice] = []

    private var followsMusic: Bool { model.settings.animation == "MusicSync" }

    var body: some View {
        look
        colors
        motion
        screens
        power
    }

    // MARK: Look

    @ViewBuilder
    private var look: some View {
        SettingsSection("Look") {
            SegmentRow("Edge", selection: $model.settings.edgeStyle, options: ["Glow", "Line"]) {
                $0 == "Line" ? "Bright line" : "Soft glow"
            }
            SliderRow(title: "Thickness", value: whole(\.coreThicknessDip), range: 0...40, display: Self.points)
                .help(model.settings.edgeStyle == "Line" ? "How wide the bright line along the edges is." : "How wide the soft, bright part along the edges is. More keeps the light bright further in.")
            SliderRow(title: "Glow", value: $model.settings.glow, range: 0...1, display: Self.percent)
            SliderRow(title: "Brightness", value: $model.settings.brightness, range: 0.1...1, display: Self.percent)
            SliderRow(title: "Corner radius", value: whole(\.cornerRadiusDip), range: 0...40, display: Self.points)
            ToggleRow(
                title: "Cover the menu bar and Dock",
                isOn: $model.settings.coverTaskbar
            )
        }
        SettingsSection("Presets") {
            HStack(spacing: 18) {
                ForEach(model.presets) { preset in
                    Button { model.apply(preset: preset) } label: {
                        VStack(spacing: 4) {
                            // The preset's two colors side by side, as the glow uses them.
                            HStack(spacing: 0) {
                                Rectangle().fill(preset.primary)
                                Rectangle().fill(preset.secondary)
                            }
                            .frame(width: 30, height: 30)
                            .clipShape(Film.shape(Film.Radius.s))
                            .overlay(Film.shape(Film.Radius.s).strokeBorder(Film.hairline, lineWidth: 1))
                            Text(preset.name).font(.system(size: 11)).foregroundStyle(Film.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel(preset.name + " preset")
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: Colors

    /// One choice in place of Rimlight's two settings (the color mode, and "use my colors even
    /// when there is album art"), which together say the same thing.
    private var fromAlbum: Binding<Bool> {
        Binding(get: { model.usesAlbumColors }, set: { on in
            var settings = model.settings
            settings.colorMode = on ? "AlbumArt" : "Manual"
            if on { settings.overrideAlbumColor = false }
            model.settings = settings
        })
    }

    @ViewBuilder
    private var colors: some View {
        SettingsSection("Colors") {
            SegmentRow("Colors", selection: fromAlbum, options: [true, false]) {
                $0 ? "From the album art" : "My colors"
            }
            if model.usesAlbumColors { nowPlaying }
            ColorPicker("Primary", selection: color(\.primaryHex), supportsOpacity: false)
            ColorPicker("Secondary", selection: color(\.secondaryHex), supportsOpacity: false)
            SliderRow(title: "Share of the primary color", value: $model.settings.primaryRatio, range: 0.1...0.9, display: Self.percent)
        }
    }

    @ViewBuilder
    private var nowPlaying: some View {
        if let track = model.nowPlaying, let title = track.title {
            LabeledContent {
                if let pair = model.albumColors {
                    HStack(spacing: 6) {
                        Film.shape(Film.Radius.xs).fill(pair.0).frame(width: 16, height: 16).accessibilityLabel("Primary album color")
                        Film.shape(Film.Radius.xs).fill(pair.1).frame(width: 16, height: 16).accessibilityLabel("Secondary album color")
                    }
                }
            } label: {
                SettingsLabel(title: title, caption: [track.artist, track.app].compactMap { $0 }.joined(separator: " · "))
            }
        } else {
            SettingsStatus(text: "Nothing playing", symbol: "music.note")
        }
        if model.automationDenied {
            HStack(alignment: .top, spacing: 12) {
                SettingsStatus(text: "Needs Automation access to " + (model.nowPlaying?.app ?? "Music"), symbol: "exclamationmark.triangle")
                Spacer(minLength: 12)
                Button("Open Settings…") { GlowPrivacy.openAutomation() }
            }
        }
    }

    // MARK: Motion

    @ViewBuilder
    private var motion: some View {
        SettingsSection("Motion") {
            ChoiceRow(title: "Mode", selection: model.binding(\.animation), options: ["MusicSync", "IdleGlow", "Off"]) {
                switch $0 {
                case "MusicSync": return "Music Sync"
                case "IdleGlow": return "Idle Glow"
                default: return "Off"
                }
            }
            SegmentRow("Movement", selection: $model.settings.movement, options: ["Flow", "Pulse"]) { $0 }
            .disabled(!followsMusic)
            ChoiceRow(title: "When it is quiet", selection: $model.settings.whenSilent, options: ["IdleGlow", "Hide"]) {
                $0 == "Hide" ? "Hide the glow" : "Keep a soft glow"
            }
            .disabled(!followsMusic)
            SliderRow(title: "Sensitivity", value: $model.settings.sensitivity, range: 0.25...2, display: { String(format: "%.2f×", $0) })
            GlowMeterRows(meter: model.meter)
        }
    }

    // MARK: Displays

    @ViewBuilder
    private var screens: some View {
        SettingsSection("Displays") {
            ChoiceRow(title: "Show the glow on", selection: $model.settings.monitors, options: ["All", "PrimaryOnly", "Custom"]) {
                switch $0 {
                case "PrimaryOnly": return "The main display"
                case "Custom": return "The displays I choose"
                default: return "All displays"
                }
            }
            .onAppear { displays = GlowDisplayChoice.current() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
                displays = GlowDisplayChoice.current()
            }
            if model.settings.monitors == "Custom" {
                ForEach(displays) { display in
                    ToggleRow(title: display.name, isOn: chosen(display))
                }
            }
            ChoiceRow(title: "Frame rate limit", selection: $model.settings.fpsCap, options: [30, 60, 120, 0]) {
                $0 == 0 ? "The display's rate" : String($0) + " fps"
            }
        }
    }

    private func chosen(_ display: GlowDisplayChoice) -> Binding<Bool> {
        Binding(
            get: { model.settings.customMonitorIds.contains { $0.caseInsensitiveCompare(display.id) == .orderedSame } },
            set: { on in
                var ids = model.settings.customMonitorIds.filter { $0.caseInsensitiveCompare(display.id) != .orderedSame }
                if on { ids.append(display.id) }
                model.settings.customMonitorIds = ids
            })
    }

    // MARK: Power and recordings

    @ViewBuilder
    private var power: some View {
        SettingsSection("Power and Recordings") {
            ToggleRow(
                title: "Pause for full-screen videos and games",
                isOn: $model.settings.pauseInFullscreen
            )
            ChoiceRow(title: "On battery", selection: $model.settings.onBattery, options: ["Normal", "Reduce", "Pause"]) {
                switch $0 {
                case "Reduce": return "Save power (30 fps)"
                case "Pause": return "Pause the glow"
                default: return "Keep going"
                }
            }
            ToggleRow(title: "Hide the glow from screen recordings", isOn: $model.settings.hideFromScreenCapture)
        }
    }

    // MARK: Pieces

    private static let percent: (Double) -> String = { String(Int(($0 * 100).rounded())) + "%" }
    private static let points: (Double) -> String = { String(Int($0.rounded())) + " pt" }

    /// A slider that stops on whole points.
    private func whole(_ key: WritableKeyPath<GlowSettings, Double>) -> Binding<Double> {
        Binding(get: { model.settings[keyPath: key] }, set: { model.settings[keyPath: key] = $0.rounded() })
    }

    /// The settings file keeps a color as "#RRGGBB".
    private func color(_ key: WritableKeyPath<GlowSettings, String>) -> Binding<Color> {
        Binding(get: { Color(hex: model.settings[keyPath: key]) }, set: { model.settings[keyPath: key] = $0.hexString })
    }
}

/// The level the glow hears, and what to do when it hears nothing. These rows alone follow the
/// meter, which reads thirty times a second, and only while this pane is on screen.
private struct GlowMeterRows: View {
    @ObservedObject var meter: GlowMeter

    var body: some View {
        SettingsRow("Sound level") {
            GlowLevelMeter(level: meter.level, beat: meter.beat)
                .frame(width: 180, height: 8)
                .accessibilityLabel("Sound level")
                .accessibilityValue(String(Int(meter.level * 100)) + " percent")
        }
        .onAppear {
            meter.windowVisible = AppDelegate.shared?.settingsOnScreen ?? true
            meter.pageShown = true
        }
        .onDisappear { meter.pageShown = false }
        // A window that closes keeps its views, so the meter also follows the window itself.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { _ in
            meter.windowVisible = AppDelegate.shared?.settingsOnScreen ?? false
        }
        if meter.cantHear {
            HStack(alignment: .top, spacing: 12) {
                SettingsStatus(text: "Needs System Audio Recording", symbol: "exclamationmark.triangle")
                Spacer(minLength: 12)
                Button("Open Settings…") { GlowPrivacy.openAudio() }
            }
        }
    }
}

/// The loudness as a bar of white with round ends that brightens on each beat.
private struct GlowLevelMeter: View {
    let level: Double
    let beat: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Rectangle().fill(Film.hairline)
                Rectangle().fill(Color.white.opacity(0.55 + 0.45 * beat))
                    .frame(width: max(geometry.size.width * level, 0))
            }
            .clipShape(Capsule())
        }
    }
}

/// One display for the list of displays: its name and the id the settings keep.
private struct GlowDisplayChoice: Identifiable {
    let id: String
    let name: String

    @MainActor
    static func current() -> [GlowDisplayChoice] {
        NSScreen.screens.compactMap { screen in
            GlowOverlays.uuid(of: screen).map { GlowDisplayChoice(id: $0, name: screen.localizedName) }
        }
    }
}

/// The two places in System Settings the glow can send the user to.
@MainActor
enum GlowPrivacy {
    /// Privacy & Security, Screen & System Audio Recording: "System Audio Recording Only" lists Perch.
    static func openAudio() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Privacy & Security, Automation.
    static func openAutomation() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }
}
