import SwiftUI

// The Desktop Lyrics pane of the settings window. The lyrics themselves are in DesktopLyrics.swift.

struct LyricsPane: View {
    @ObservedObject private var lyrics = DesktopLyrics.shared

    private func bind<Value>(_ path: WritableKeyPath<LyricSettings, Value>) -> Binding<Value> {
        Binding(get: { lyrics.settings[keyPath: path] }, set: { value in lyrics.change { $0[keyPath: path] = value } })
    }

    private func color(_ path: WritableKeyPath<LyricSettings, String>) -> Binding<Color> {
        Binding(
            get: { Color(hex: lyrics.settings[keyPath: path]) },
            set: { value in lyrics.change { $0[keyPath: path] = value.hexString.lowercased() } }
        )
    }

    private static func ms(_ value: Double) -> String {
        value.rounded() == 0 ? "0 ms" : String(format: "%+.0f ms", value)
    }

    private var songCaption: String {
        guard let track = lyrics.track else { return "Nothing playing" }
        let own = lyrics.settings.hasOwnOffset(track.key)
        return "“" + track.title + "”" + (own ? " · set by you" : "")
    }

    var body: some View {
        let settings = lyrics.settings
        SettingsForm {
            SettingsSection {
                FeatureToggle("lyrics")
                SettingsStatus(text: lyrics.statusLine, symbol: lyrics.statusSymbol)
                if lyrics.undertoneRunning {
                    SettingsRow("Undertone is open as well") {
                        Button("Quit Undertone") { lyrics.quitUndertone() }
                    }
                }
            }
            Group {
                SettingsSection("Look") {
                    ChoiceRow(title: "Style", selection: bind(\.style), options: LyricSettings.styles, label: LyricSettings.styleTitle)
                    ToggleRow(title: "Text effects", isOn: bind(\.effectsMode))
                    ToggleRow(title: "Pictures", isOn: bind(\.graphics))
                    ToggleRow(title: "Karaoke dot", isOn: bind(\.karaokeMode))
                    SliderRow(title: "Size", value: bind(\.size), range: 22...140)
                    SliderRow(title: "Movement", value: bind(\.effects), range: 0...100)
                    SliderRow(title: "Glow", value: bind(\.glow), range: 0...100)
                    SliderRow(title: "Opacity", value: bind(\.opacity), range: 20...100) { String(format: "%.0f%%", $0) }
                }
                SettingsSection("Color") {
                    ToggleRow(title: "Colors from the album art", isOn: bind(\.autoColor))
                    if !settings.autoColor {
                        ColorPicker("Words", selection: color(\.colors.lyric), supportsOpacity: false)
                        ColorPicker("Word being sung", selection: color(\.colors.highlight), supportsOpacity: false)
                        ColorPicker("Other lines", selection: color(\.colors.dim), supportsOpacity: false)
                    }
                }
                SettingsSection("Where and When") {
                    ChoiceRow(title: "Show the lyrics", selection: bind(\.showWhen), options: ["playing", "always"]) {
                        $0 == "always" ? "Also While Paused" : "While Music Plays"
                    }
                    ChoiceRow(title: "Displays", selection: bind(\.displays), options: ["primary", "all"]) {
                        $0 == "all" ? "Every Display" : "Main Display"
                    }
                }
                SettingsSection("Sync") {
                    SliderRow(title: "All songs", value: bind(\.globalOffsetMs), range: -2000...2000, display: Self.ms)
                    SettingsRow("This song", caption: songCaption) {
                        Button("Later") { lyrics.nudge(by: -50) }
                        Text(Self.ms(lyrics.track.map { settings.songOffsetMs($0.key) } ?? 0))
                            .monospacedDigit()
                            .foregroundStyle(Film.secondary)
                            .frame(width: 64)
                        Button("Earlier") { lyrics.nudge(by: 50) }
                        Button("Reset") { lyrics.resetSong() }
                            .disabled(lyrics.track.map { !settings.hasOwnOffset($0.key) } ?? true)
                    }
                    .disabled(lyrics.track == nil)
                }
                SettingsSection {
                    SettingsRow("Lyrics of this song") {
                        Button("Look Again") { lyrics.refetch() }.disabled(lyrics.track == nil)
                    }
                    SettingsRow("Look") {
                        Button("Reset Look") { lyrics.resetLook() }
                    }
                }
            }
            .disabled(!lyrics.enabled)
        }
    }
}
