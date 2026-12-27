import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Symbol tile used by the utility entries (shortcuts, shelf).
struct GlyphTile: View {
    let symbol: String
    var badge: Int = 0
    var highlighted = false
    @Environment(\.tile) private var t

    var body: some View {
        let size = t.h
        TileShell(.compact) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.36, weight: .medium))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(t.fg.opacity(highlighted ? 0.2 : 0))
        }
        .overlay(alignment: .topTrailing) {
            if badge > 0 {
                Text("\(badge)")
                    .font(.system(size: max(9, size * 0.2), weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(t.isLight ? Color.white : Color.black)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(t.fg, in: Capsule())
                    .offset(x: 4, y: -4)
            }
        }
        .contentShape(Rectangle())
    }
}

enum ShortcutsRunner {
    static func list() -> [String] {
        runProcess("/usr/bin/shortcuts", ["list"]).output
            .split(separator: "\n")
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    static func run(_ name: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            runProcess("/usr/bin/shortcuts", ["run", name])
        }
    }
}

struct ShortcutsTile: View {
    let spec: TileSpec
    @ObservedObject private var prefs = Prefs.shared

    var body: some View {
        GlyphTile(symbol: "bolt.fill")
            .onTapGesture { showMenu() }
            .help("Shortcuts")
    }

    private func showMenu() {
        let menu = NSMenu()
        if prefs.shortcutNames.isEmpty {
            let empty = NSMenuItem(title: "No shortcuts chosen", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        }
        for name in prefs.shortcutNames {
            menu.addItem(ActionItem(name) { ShortcutsRunner.run(name) })
        }
        menu.addItem(.separator())
        menu.addItem(ActionItem("Choose Shortcuts…") { AppDelegate.shared?.showSettings(pane: .layout) })
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}

struct TrashTile: View {
    let spec: TileSpec
    @Environment(\.tile) private var t
    @State private var targeted = false
    @State private var full = false

    private var trashURL: URL {
        FileManager.default.urls(for: .trashDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/.Trash")
    }

    var body: some View {
        let size = t.h
        Image(nsImage: NSImage(named: full ? NSImage.trashFullName : NSImage.trashEmptyName) ?? NSImage())
            .resizable()
            .frame(width: size, height: size)
            // A file held over it: an outline with a tile's corners, nothing grows.
            .overlay {
                if targeted { Film.shape(t.radius).strokeBorder(t.fg.opacity(0.6), lineWidth: 1).allowsHitTesting(false) }
            }
            .animation(Film.ease, value: targeted)
            .contentShape(Rectangle())
            .onTapGesture { NSWorkspace.shared.open(trashURL) }
            .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                // An app out of a group only leaves the group, and one out of Active Apps goes back: the
                // app stays on the Mac. A file out of an open folder or off the shelf is the file itself.
                if let app = DraggedApp.current { return app.leave() }
                loadURLs(providers) { url in
                    NSWorkspace.shared.recycle([url]) { _, _ in
                        Task { @MainActor in refresh() }
                    }
                }
                return true
            }
            .contextMenu {
                Button("Open Trash") { NSWorkspace.shared.open(trashURL) }
                Button("Empty Trash…") { emptyTrash() }
                Divider()
                TileMenu(spec: spec)
            }
            .onAppear { refresh() }
            .help("Trash")
    }

    private func refresh() {
        // Reading the Trash needs Full Disk Access; without it the tile shows the empty icon.
        let contents = try? FileManager.default.contentsOfDirectory(atPath: trashURL.path)
        full = contents?.contains { !$0.hasPrefix(".") } ?? false
    }

    private func emptyTrash() {
        let alert = NSAlert()
        alert.messageText = "Empty the Trash?"
        alert.informativeText = "Items in the Trash are deleted permanently."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Empty Trash")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        MediaController.scriptQueue.async {
            _ = MediaController.runScript("tell application \"Finder\" to empty trash")
            Task { @MainActor in refresh() }
        }
    }
}
