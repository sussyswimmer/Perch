import AppKit
import Carbon.HIToolbox
import SwiftUI

/// A key that opens and closes the notch panel, so the panel does not need the pointer.
/// Default ⌃⌥N. Saved as `notch.key` (a KeyCombo) and `notch.keyOff` when switched off.
@MainActor
final class NotchKey: ObservableObject {
    static let shared = NotchKey()
    static let id = "notch.toggle"
    static let defaultCombo = KeyCombo(kVK_ANSI_N, KeyCombo.control | KeyCombo.option)

    @Published private(set) var combo: KeyCombo?

    private init() {
        combo = Self.savedCombo()
    }

    func setCombo(_ combo: KeyCombo?) {
        let defaults = UserDefaults.standard
        defaults.set(combo == nil, forKey: "notch.keyOff")
        if let combo, let data = try? JSONEncoder().encode(combo) { defaults.set(data, forKey: "notch.key") }
        self.combo = combo
        apply(running: true)
    }

    /// The key belongs to the panel: with the panel switched off it goes back to every app.
    func apply(running: Bool) {
        guard running else {
            HotkeyCenter.shared.clear(Self.id)
            return
        }
        HotkeyCenter.shared.set(Self.id, combo, title: "Open the notch panel") {
            NotchController.shared.toggleFromKey()
        }
    }

    private static func savedCombo() -> KeyCombo? {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "notch.keyOff") { return nil }
        return defaults.data(forKey: "notch.key").flatMap { try? JSONDecoder().decode(KeyCombo.self, from: $0) } ?? defaultCombo
    }
}

/// The row in Settings > Panel that records the key.
struct NotchKeyRow: View {
    @ObservedObject private var key = NotchKey.shared
    @ObservedObject private var hotkeys = HotkeyCenter.shared

    var body: some View {
        SettingsRow("Open and close with the keyboard") {
            ShortcutRecorder(combo: key.combo) { key.setCombo($0) }
        }
        if hotkeys.blocked.contains(NotchKey.id) {
            Label("macOS uses this key for a shortcut of its own.", systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(Film.ink)
        }
    }
}
