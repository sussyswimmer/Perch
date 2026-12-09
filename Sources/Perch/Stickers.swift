import AppKit
import SwiftUI

// Animated stickers that come with Perch for the GIF tile. The stickers are Noto Emoji Animation
// by Google (CC BY 4.0), made smaller; see Resources/Stickers/CREDITS.txt. The notch panel's
// ready-made sets of widgets are PanelPreset, in NotchStore.swift.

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
