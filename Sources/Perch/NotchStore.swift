import AppKit
import SwiftUI

// The notch panel's own settings and tiles. The panel shows the same tile views as the dock, at
// a larger height, so everything a tile needs (player, timer, weather) is the shared state the
// dock already uses.

enum NotchTab: String, CaseIterable, Identifiable {
    case home, live, calendar, shelf, clips, timer
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Widgets"
        case .live: return "Now"
        case .calendar: return "Calendar"
        case .shelf: return "Shelf"
        case .clips: return "Clipboard"
        case .timer: return "Timer"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .live: return "dot.radiowaves.left.and.right"
        case .calendar: return "calendar"
        case .shelf: return "tray.fill"
        case .clips: return "doc.on.clipboard.fill"
        case .timer: return "timer"
        }
    }
}

/// Settings of the notch panel, the notices and the music views.
@MainActor
final class NotchPrefs: ObservableObject {
    static let shared = NotchPrefs()

    @AppStorage("notch.enabled") var enabled: Bool = true
    /// False keeps the panel on the built-in display only.
    @AppStorage("notch.allScreens") var allScreens: Bool = true
    @AppStorage("notch.openOnHover") var openOnHover: Bool = true
    /// Size of the pill on a display without a notch.
    @AppStorage("notch.islandWidth") var islandWidth: Double = 180
    @AppStorage("notch.islandHeight") var islandHeight: Double = 26
    /// Dims the screen behind the open panel.
    @AppStorage("notch.dim") var dim: Bool = true
    /// "black", "glass", "tinted", "clear" or "image".
    @AppStorage("notch.material") var material: String = "black"

    @AppStorage("notch.showMusic") var showMusic: Bool = true
    @AppStorage("notch.showTimer") var showTimer: Bool = true
    @AppStorage("notch.showDaylight") var showDaylight: Bool = false
    /// The dots beside the pill while the camera or the microphone is in use.
    @AppStorage("notch.showCapture") var showCapture: Bool = true
    /// The mark beside the pill for running Claude Code sessions.
    @AppStorage("notch.showClaude") var showClaude: Bool = true
    /// The search field in the toolbar of the open panel.
    @AppStorage("notch.search") var search: Bool = true
    /// The tabs taken out of the open panel: their raw values with commas between.
    @AppStorage("notch.hiddenTabs") var hiddenTabs: String = ""

    @AppStorage("notch.noticePower") var noticePower: Bool = true
    @AppStorage("notch.noticeAudio") var noticeAudio: Bool = true
    /// Off until asked for: watching Downloads makes macOS ask for access to that folder.
    @AppStorage("notch.noticeDownloads") var noticeDownloads: Bool = false
    @AppStorage("notch.noticeVolume") var noticeVolume: Bool = false
    /// Meters for the brightness and keyboard-light keys. Needs the Accessibility permission.
    @AppStorage("notch.noticeKeys") var noticeKeys: Bool = false
    /// Notices for incoming messages. Needs Full Disk Access.
    @AppStorage("notch.noticeMessages") var noticeMessages: Bool = false
    /// The particles of the full-screen player follow the real sound. Needs Screen Recording.
    @AppStorage("music.realSound") var realSound: Bool = false

    /// Off until the user starts it in the Clipboard tab.
    @AppStorage("clips.enabled") var clipsEnabled: Bool = false
    @AppStorage("clips.screenshots") var clipsScreenshots: Bool = false
    /// Puts each screenshot macOS saves on the pasteboard too. Works without the history.
    @AppStorage("clips.copyScreenshots") var copyScreenshots: Bool = false
    /// Off by default: loading a preview opens the copied address, which can use up a one-time link.
    @AppStorage("clips.linkPreviews") var linkPreviews: Bool = false
    /// Control-Option-Command-T picks text off the screen.
    @AppStorage("textGrab.key") var grabKey: Bool = true
    /// Writes what played to the listening log.
    @AppStorage("music.log") var listeningLog: Bool = true

    @AppStorage("music.cardStyle") var cardStyle: String = MusicCardStyle.fullArt.rawValue
    @AppStorage("music.floatStyle") var floatStyle: String = MusicCardStyle.vinyl.rawValue
    @AppStorage("music.playerStyle") var playerStyle: String = PlayerStyle.vinyl.rawValue

    private init() {}

    /// The tabs of the open panel, in their order. Never empty: Widgets stays when nothing else does.
    var tabs: [NotchTab] {
        let hidden = Set(hiddenTabs.split(separator: ",").map(String.init))
        let left = NotchTab.allCases.filter { !hidden.contains($0.rawValue) }
        return left.isEmpty ? [.home] : left
    }

    func shows(_ tab: NotchTab) -> Bool { tabs.contains(tab) }

    /// The tab to draw when this one is asked for: itself, or the first one that is left.
    func shown(_ tab: NotchTab) -> NotchTab {
        let all = tabs
        return all.contains(tab) ? tab : all[0]
    }

    /// Takes a tab out of the panel or puts it back. The last tab cannot be taken out.
    func setTab(_ tab: NotchTab, shown: Bool) {
        var hidden = Set(NotchTab.allCases.filter { !shows($0) })
        if shown { hidden.remove(tab) } else { hidden.insert(tab) }
        guard hidden.count < NotchTab.allCases.count else { return }
        hiddenTabs = NotchTab.allCases.filter { hidden.contains($0) }.map(\.rawValue).joined(separator: ",")
    }
}

@MainActor
final class NotchStore: ObservableObject {
    static let shared = NotchStore()
    /// Height of the tiles in the open panel. The dock's tiles are drawn for 56 points and scale.
    static let tileHeight: CGFloat = 112

    @Published private(set) var tiles: [TileSpec]
    @Published var tab = NotchTab.home
    /// True while a panel is open, so its tiles get live data.
    @Published var visible = false
    /// True while the tiles can be dragged to a new place, resized, swapped and removed.
    @Published var editing = false
    /// False in snapshot runs.
    var persists = true

    /// Kinds that make no sense in the panel: the pinned-apps row and the dock's own utilities.
    static let excluded: Set<TileKind> = [.apps, .shelf, .shortcuts, .trash, .wallpaper]
    static var kinds: [TileKind] { TileKind.allCases.filter { !excluded.contains($0) } }

    private static var fileURL: URL { LayoutStore.directory.appendingPathComponent("notch.json") }

    private init() {
        if let data = try? Data(contentsOf: Self.fileURL), let saved = try? JSONDecoder().decode(TileList.self, from: data) {
            // A tile of a kind Perch no longer has becomes the nearest kept one or is left out (Migrations.swift).
            tiles = saved.tiles
            if saved.changed { Migrations.keepCopy(of: data, as: "notch-with-retired-tiles.json") }
        } else {
            // A first launch starts with no widgets in the panel; it shows "Add a widget".
            tiles = []
        }
    }

    func uses(_ kinds: Set<TileKind>) -> Bool {
        visible && tiles.contains { kinds.contains($0.kind) }
    }

    func has(_ id: String) -> Bool { tiles.contains { $0.id == id } }

    private func save() {
        guard persists else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(tiles) else { return }
        try? FileManager.default.createDirectory(at: LayoutStore.directory, withIntermediateDirectories: true)
        try? data.write(to: Self.fileURL, options: .atomic)
    }

    func set(_ new: [TileSpec]) {
        tiles = new
        save()
    }

    func add(_ kind: TileKind, size: TileSize? = nil, path: String? = nil, label: String? = nil) {
        tiles.append(TileSpec(kind, size, path: path, label: label))
        save()
    }

    func remove(_ id: String) {
        tiles.removeAll { $0.id == id }
        save()
    }

    func edit(_ id: String, _ change: (inout TileSpec) -> Void) {
        guard let index = tiles.firstIndex(where: { $0.id == id }) else { return }
        change(&tiles[index])
        save()
    }

    /// Puts another widget in the place of a tile.
    func replace(_ id: String, with kind: TileKind) {
        edit(id) { tile in
            tile.kind = kind
            tile.size = kind.defaultSize
            tile.path = nil
            tile.paths = nil
            tile.label = nil
        }
    }

    /// Live drag reorder: swaps the tile with its neighbor once it is dragged past most of it,
    /// and returns how far the tile's own slot moved.
    func reorderStep(_ id: String, offset: CGFloat, spacing: CGFloat, height: CGFloat) -> CGFloat {
        guard offset != 0, let index = tiles.firstIndex(where: { $0.id == id }) else { return 0 }
        let direction = offset > 0 ? 1 : -1
        let neighbor = index + direction
        guard tiles.indices.contains(neighbor) else { return 0 }
        let slot = tiles[neighbor].width(height) + spacing
        guard abs(offset) > slot * 0.55 else { return 0 }
        tiles.swapAt(index, neighbor)
        save()
        return CGFloat(direction) * slot
    }

    func move(_ id: String, by offset: Int) {
        guard let from = tiles.firstIndex(where: { $0.id == id }) else { return }
        let to = from + offset
        guard tiles.indices.contains(to) else { return }
        tiles.swapAt(from, to)
        save()
    }

    /// The colors of the panel: the film's black and white, whatever the material setting says
    /// (its storage is kept). Black panel, tiles in the grey of a raised card, white as the accent
    /// and every gauge in it. The radius gives a tile 16 pt corners and stands for the 30 pt corner
    /// of the open panel. The tiles' hairline edge is drawn by the Widgets tab, so there is none here.
    var look: Look {
        Look(palette: "Notch", barHex: "#000000", barOpacity: 1, blur: false, tileHex: "#262626",
             tileOpacity: 1, accentHex: "#FFFFFF", mono: true, radius: 15, border: 0)
    }
}

/// A ready-made set of widgets for the notch panel.
struct PanelPreset: Identifiable {
    let name: String
    let tiles: [TileSpec]
    var id: String { name }

    static let all: [PanelPreset] = [
        PanelPreset(name: "Everyday", tiles: [
            TileSpec(.music, .medium), TileSpec(.weather, .compact), TileSpec(.daysLeft, .compact),
            TileSpec(.gif, .compact, path: Stickers.path("cat")), TileSpec(.numeralClock, .compact, label: "round"),
        ]),
        PanelPreset(name: "Listening", tiles: [
            TileSpec(.music, .wide), TileSpec(.gif, .compact, path: Stickers.path("party")), TileSpec(.numeralClock, .compact),
        ]),
        PanelPreset(name: "Desk", tiles: [
            TileSpec(.numeralClock, .compact), TileSpec(.monthGrid, .compact), TileSpec(.events, .medium),
            TileSpec(.gif, .compact, path: Stickers.path("coffee")),
        ]),
        PanelPreset(name: "Weather Watch", tiles: [
            TileSpec(.weather, .wide), TileSpec(.monthGrid, .compact), TileSpec(.gif, .compact, path: Stickers.path("snowman")),
        ]),
        PanelPreset(name: "Machine Room", tiles: [
            TileSpec(.monitor, .wide), TileSpec(.network, .compact), TileSpec(.gif, .compact, path: Stickers.path("robot")),
        ]),
    ]

    /// Puts this set in the panel in place of what is there, after asking when there is something to lose.
    @MainActor
    func apply() {
        let store = NotchStore.shared
        if !store.tiles.isEmpty {
            let alert = NSAlert()
            alert.messageText = "Replace the panel’s widgets with “" + name + "”?"
            alert.addButton(withTitle: "Replace")
            alert.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        store.set(tiles.map { TileSpec($0.kind, $0.size, path: $0.path, paths: $0.paths, label: $0.label) })
    }
}
