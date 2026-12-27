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
    @AppStorage("magnify") var magnify: Bool = true
    @AppStorage("magnifyScale") var magnifyScale: Double = 1.3
    @AppStorage("bottomGap") var bottomGap: Double = 8
    @AppStorage("indicators") var indicators: Bool = true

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
    /// A widget of the dock grows into a card with more to read while the pointer rests on it.
    @AppStorage("hoverCards") var hoverCards: Bool = true
    /// Perch answers ⌘ Tab with pictures of the open windows, in place of the system's row of icons.
    @AppStorage("switcher") var switcher: Bool = true
    /// The icon in the menu bar. With it off, opening Perch again brings up Settings.
    @AppStorage("menuBarIcon") var menuBarIcon: Bool = true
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

    var tileOpacity: Double {
        get { look.tileOpacity }
        set { setLook { $0.tileOpacity = newValue } }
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
    /// How far the strip reaches above a tile, which starts 8 points below the top of the bar.
    static let stripTop: CGFloat = 8 + stripGap + stripHeight
    /// A name is this tall, and its top this far above its tile, more where the icon grows.
    static let nameHeight: CGFloat = 23
    static let nameRise: CGFloat = 30

    /// Transparent space above the bar for the magnified icon, its name label, and the strip.
    @MainActor
    static func headroom(iconSize: CGFloat) -> CGFloat {
        max(lift(iconSize: iconSize) + 36, Prefs.shared.showSpaces ? stripTop + 3 + nameHeight - 8 + 2 : 0)
    }

    /// The same for a dock without a strip: the magnified icon and its name.
    @MainActor
    static func nameRoom(iconSize: CGFloat) -> CGFloat { lift(iconSize: iconSize) + nameRise - 8 + 2 }

    /// How far the icon under the pointer grows out of its tile.
    @MainActor
    private static func lift(iconSize: CGFloat) -> CGFloat {
        let p = Prefs.shared
        return p.magnify ? iconSize * (p.magnifyScale - 1) : 0
    }

    /// Where the Space numbers and the plus after them end, from the left edge of the dock's window.
    static func numbersEnd(spaces: Int) -> CGFloat { 24 + 8 + CGFloat(spaces + 1) * 21 + CGFloat(spaces) * 4 }

    /// How far above a tile the top of its name stands. Over an icon that has grown by `lift` it is
    /// that much higher, and where it would lie on the Space numbers it is above them.
    static func nameTop(lift: CGFloat, middle: CGFloat, width: CGFloat, numbersEnd: CGFloat) -> CGFloat {
        let plain = nameRise + lift
        guard numbersEnd > 0, middle - width / 2 < numbersEnd + 4 else { return plain }
        return max(plain, stripTop + 3 + nameHeight)
    }

    /// How far to the side a name moves so that it is whole at the ends of a dock's window, which is
    /// `room` wide. On a full dock these are the edges of the screen.
    static func nameShift(middle: CGFloat, width: CGFloat, room: CGFloat) -> CGFloat {
        let side = width / 2 + 2
        guard room > side * 2 else { return 0 }
        return min(max(middle, side), room - side) - middle
    }

    /// How far above a tile the previews of its windows start: over the icon, and over the Space
    /// numbers, so that these can be read and clicked.
    @MainActor
    static func previewFoot(lift: CGFloat) -> CGFloat {
        max(lift + 10, Prefs.shared.showSpaces ? stripTop + 6 : 0)
    }
}
