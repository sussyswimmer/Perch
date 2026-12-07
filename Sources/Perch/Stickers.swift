import AppKit
import SwiftUI

// Animated stickers that come with Perch for the GIF tile, and ready-made sets of widgets for the
// notch panel, so there is something to start from. The stickers are Noto Emoji Animation by
// Google (CC BY 4.0), made smaller; see Resources/Stickers/CREDITS.txt.

enum Stickers {
    static let all: [(id: String, title: String)] = [
        ("fire", "Fire"), ("party", "Party Popper"), ("rocket", "Rocket"), ("eyes", "Eyes"), ("heart", "Heart"),
        ("coffee", "Coffee"), ("snowman", "Snowman"), ("cat", "Cat"), ("dino", "Dinosaur"), ("unicorn", "Unicorn"),
        ("robot", "Robot"), ("ghost", "Ghost"), ("rainbow", "Rainbow"),
    ]

    /// A GIF tile's path that names a sticker instead of a file.
    static let prefix = "sticker:"

    static func path(_ id: String) -> String { prefix + id }

    static func isSticker(_ path: String?) -> Bool { path?.hasPrefix(prefix) == true }

    static func title(_ path: String) -> String? {
        guard isSticker(path) else { return nil }
        let id = String(path.dropFirst(prefix.count))
        return all.first { $0.id == id }?.title
    }

    /// The file to read for a GIF tile's path: the sticker inside the app, or the user's own file.
    static func resolve(_ path: String) -> String {
        guard isSticker(path) else { return path }
        let id = String(path.dropFirst(prefix.count))
        return Bundle.main.resourceURL?.appendingPathComponent("Stickers").appendingPathComponent(id + ".gif").path ?? path
    }

    static func random() -> String { path(all.randomElement()?.id ?? "fire") }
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
