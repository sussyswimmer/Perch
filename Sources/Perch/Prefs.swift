import SwiftUI

enum ClockFormat: String, CaseIterable, Identifiable {
    case system, twelve, twentyFour
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "System"
        case .twelve: return "12-hour"
        case .twentyFour: return "24-hour"
        }
    }
}

/// Settings that hold for the whole app. The colors of the bar belong to the current Space and
/// live in the layout file; the properties for them here read and write that Space.
@MainActor
final class Prefs: ObservableObject {
    static let shared = Prefs()

    // Appearance
    @AppStorage("iconSize") var iconSize: Double = 52
    @AppStorage("spacing") var spacing: Double = 8
    /// Kept for older settings. The film's bar has no shadow, so it does nothing now.
    @AppStorage("shadow") var shadow: Bool = true
    /// Kept for older settings. The film draws no glass or blur (Glass.swift), so it does nothing now.
    @AppStorage("liquidGlass") var liquidGlass: Bool = false
    @AppStorage("magnify") var magnify: Bool = true
    @AppStorage("magnifyScale") var magnifyScale: Double = 1.3
    @AppStorage("bottomGap") var bottomGap: Double = 8
    @AppStorage("indicators") var indicators: Bool = true
    /// Draws every app icon in the accent, which in the film is the ink: grey icons.
    @AppStorage("tintIcons") var tintIcons: Bool = false

    // Behavior
    /// The one switch for the whole dock. Off puts the system Dock back and hides Perch.
    @AppStorage("dockEnabled") var dockEnabled: Bool = true
    @AppStorage("autohide") var autohide: Bool = false
    /// A dock on every display, each with a Space of its own.
    @AppStorage("perDisplay") var perDisplay: Bool = true
    /// Seconds Perch waits after the pointer leaves before it slides away.
    @AppStorage("hideDelay") var hideDelay: Double = 0.3
    /// On by default: a second dock under Perch is never what anyone wants.
    @AppStorage("hideNativeDock") var hideNativeDock: Bool = true
    /// Shows open apps that are not in the dock in the bar itself. Only used without an Active Apps tile.
    // Off: the dock holds only what was put in it. Open apps are a switch away (Behavior, Open apps).
    @AppStorage("showRunning") var showRunning: Bool = false
    @AppStorage("previews") var previews: Bool = true
    /// Perch answers ⌘ Tab with pictures of the open windows, in place of the system's row of icons.
    @AppStorage("switcher") var switcher: Bool = true
    /// The icon in the menu bar. With it off, opening Perch again brings up Settings.
    @AppStorage("menuBarIcon") var menuBarIcon: Bool = true
    /// The short title card with the bird when Perch opens (Opening.swift).
    /// Off: the opening plays once, on the first run. A utility should open at once after that.
    @AppStorage("openingAnimation") var openingAnimation: Bool = false
    /// Adds up how long each app is in front, for the Screen Time tile.
    @AppStorage("screenTime.enabled") var screenTime: Bool = true

    // Spaces
    @AppStorage("showSpaces") var showSpaces: Bool = true
    @AppStorage("spaceKeys") var spaceKeys: SpaceKeys = .controlCommand

    // Tiles
    @AppStorage("clockFormat") var clockFormat: ClockFormat = .system
    @AppStorage("analogSeconds") var analogSeconds: Bool = true
    @AppStorage("mediaHideIdle") var mediaHideIdle: Bool = false
    @AppStorage("musicTint") var musicTint: Bool = true
    @AppStorage("musicStyle") private var musicStyleRaw: String = ""
    /// How the music tile of the dock is drawn: "plain", "tint" (the artwork's color) or "dark".
    var musicStyle: String {
        get { musicStyleRaw.isEmpty ? (musicTint ? "tint" : "plain") : musicStyleRaw }
        set { musicStyleRaw = newValue }
    }
    /// Empty means the city this Mac's time zone is named after.
    @AppStorage("weatherCity") var weatherCity: String = ""
    /// "auto", "metric" or "imperial".
    @AppStorage("weatherUnits") var weatherUnits: String = "auto"
    /// Off until asked for: macOS then asks whether Perch may know where the Mac is.
    @AppStorage("weatherUseLocation") var weatherUseLocation: Bool = false
    @AppStorage("wallpaperBackdrop") var wallpaperBackdrop: Bool = false

    // Clean up
    /// Paths the cleanup always skips, with everything below them, one on a line.
    @AppStorage("cleanup.ignore") var cleanupIgnore: String = ""

    var cleanupIgnored: [String] {
        cleanupIgnore.split(separator: "\n")
            .map { NSString(string: $0.trimmingCharacters(in: .whitespaces)).expandingTildeInPath }
            .filter { $0.hasPrefix("/") }
    }

    /// Adds a path to the list, written with ~ when it is in the home folder.
    func skip(_ url: URL) {
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        var path = url.standardizedFileURL.path
        if path.hasPrefix(home + "/") { path = "~" + path.dropFirst(home.count) }
        guard !cleanupIgnore.split(separator: "\n").contains(where: { $0.trimmingCharacters(in: .whitespaces) == path }) else { return }
        cleanupIgnore = cleanupIgnore.isEmpty ? path : cleanupIgnore.trimmingCharacters(in: .newlines) + "\n" + path
    }

    @Published var shortcutNames: [String] {
        didSet { UserDefaults.standard.set(shortcutNames, forKey: "shortcutNames") }
    }

    private init() {
        shortcutNames = UserDefaults.standard.stringArray(forKey: "shortcutNames") ?? []
    }

    // MARK: The look of the current Space

    private var look: Look { LayoutStore.shared.look }

    private func setLook(_ change: (inout Look) -> Void) {
        LayoutStore.shared.setLook(change)
    }

    var tintHex: String {
        get { look.barHex }
        set { setLook { $0.barHex = newValue } }
    }

    var tint: Color {
        get { Color(hex: look.barHex) }
        set { tintHex = newValue.hexString }
    }

    var opacity: Double {
        get { look.barOpacity }
        set { setLook { $0.barOpacity = newValue } }
    }

    var blur: Bool {
        get { look.blur }
        set { setLook { $0.blur = newValue } }
    }

    var cornerRadius: Double {
        get { look.radius }
        set { setLook { $0.radius = newValue } }
    }

    var borderOpacity: Double {
        get { look.border }
        set { setLook { $0.border = newValue } }
    }

    var tileColor: Color {
        get { Color(hex: look.tileHex) }
        set { setLook { $0.tileHex = newValue.hexString } }
    }

    var tileOpacity: Double {
        get { look.tileOpacity }
        set { setLook { $0.tileOpacity = newValue } }
    }

    /// The ink of the current Space: white on the film's dark bar, black on the light one. A color
    /// chosen here is taken as its grey.
    var accent: Color {
        get { Color(hex: look.accentHex).greyed }
        set { setLook { $0.accentHex = newValue.greyed.hexString } }
    }

    var monoGauges: Bool {
        get { look.mono }
        set { setLook { $0.mono = newValue } }
    }

    /// Text and glyph color that stays readable on the bar itself (not on a tile).
    var foreground: Color { Prefs.foreground(tint: tint, opacity: opacity, blur: blur) }

    nonisolated static func foreground(tint: Color, opacity: Double, blur: Bool) -> Color {
        let base = blur ? 0.18 : 0.5
        let effective = tint.luminance * opacity + base * (1 - opacity)
        return effective > 0.6 ? .black : .white
    }
}

enum DockMetrics {
    /// Height of the row above the bar that holds the Space switcher and the edit buttons.
    static let stripHeight: CGFloat = 22
    static let stripGap: CGFloat = 6

    /// Transparent space above the bar for the magnified icon, its name label, and the strip.
    @MainActor
    static func headroom(iconSize: CGFloat) -> CGFloat {
        let p = Prefs.shared
        return (p.magnify ? iconSize * (p.magnifyScale - 1) : 0) + 36
    }
}
