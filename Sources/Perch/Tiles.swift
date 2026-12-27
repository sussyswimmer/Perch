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

/// Knows whether the Trash holds something, whoever put it there or emptied it. macOS tells when a
/// folder changes, so nothing runs in between. The Trash is more than one folder: Finder keeps one for
/// this Mac, one for iCloud Drive and one on each drive. macOS lets Perch read them only with Full Disk
/// Access and does not ask for it; without it the Trash is taken for empty.
@MainActor
final class TrashWatch: ObservableObject {
    static let shared = TrashWatch()
    @Published private(set) var full = false
    private var watches: [String: FolderEvents] = [:]
    /// The folders that hold something.
    private var holding = Set<String>()
    /// A drive that sleeps can take seconds to answer.
    private let queue = DispatchQueue(label: "perch.trash", qos: .utility)

    private init() {
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { TrashWatch.shared.find() }
            }
        }
    }

    nonisolated static var home: URL {
        FileManager.default.urls(for: .trashDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/.Trash")
    }

    /// A Trash tile is on show. The first one starts the watching.
    func start() {
        if watches.isEmpty { find() }
    }

    /// A file went to the Trash and is there now. That can be a folder made for it just then.
    func took(_ file: URL) {
        if watches[file.deletingLastPathComponent().path] == nil { find() }
    }

    /// Finds the folders there are now and looks into the ones that are new.
    private func find() {
        queue.async {
            var places = [Self.home.path]
            // The Mac's own Trash opens only with Full Disk Access. Without that, macOS could ask about
            // iCloud Drive or a drive, so they are left alone.
            if (try? FileManager.default.contentsOfDirectory(atPath: Self.home.path)) != nil { places += Self.others() }
            let found = Set(places.filter { FileManager.default.fileExists(atPath: $0) })
            DispatchQueue.main.async {
                MainActor.assumeIsolated { TrashWatch.shared.follow(found) }
            }
        }
    }

    /// The Trash of iCloud Drive and of the drives. One on the network has none that Finder uses.
    nonisolated private static func others() -> [String] {
        let manager = FileManager.default
        let keys: [URLResourceKey] = [.volumeIsLocalKey]
        let drives = (manager.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? [])
            .filter { (try? $0.resourceValues(forKeys: Set(keys)))?.volumeIsLocal == true }
        let cloud = manager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
        return (drives + [cloud]).compactMap {
            try? manager.url(for: .trashDirectory, in: .userDomainMask, appropriateFor: $0, create: false).path
        }
    }

    private func follow(_ found: Set<String>) {
        watches = watches.filter { found.contains($0.key) }
        holding.formIntersection(found)
        for place in found where watches[place] == nil { look(in: place) }
        show()
    }

    private func look(in place: String) {
        if watches[place]?.ended != false {
            watches[place] = FolderEvents(place) { [weak self] in self?.look(in: place) }
        }
        queue.async {
            let names = try? FileManager.default.contentsOfDirectory(atPath: place)
            let holds = names?.contains { !$0.hasPrefix(".") } ?? false
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let trash = TrashWatch.shared
                    // Gone or shut: found again once it is there.
                    if names == nil { trash.watches[place] = nil }
                    if holds { trash.holding.insert(place) } else { trash.holding.remove(place) }
                    trash.show()
                }
            }
        }
    }

    private func show() {
        if full == holding.isEmpty { full.toggle() }
    }
}

struct TrashTile: View {
    let spec: TileSpec
    @ObservedObject private var trash = TrashWatch.shared
    @Environment(\.tile) private var t
    @State private var targeted = false

    var body: some View {
        let size = t.h
        Image(nsImage: NSImage(named: trash.full ? NSImage.trashFullName : NSImage.trashEmptyName) ?? NSImage())
            .resizable()
            .frame(width: size, height: size)
            // A file held over it: an outline with a tile's corners, nothing grows.
            .overlay {
                if targeted { Film.shape(t.radius).strokeBorder(t.fg.opacity(0.6), lineWidth: 1).allowsHitTesting(false) }
            }
            .animation(Film.ease, value: targeted)
            .contentShape(Rectangle())
            .onTapGesture { NSWorkspace.shared.open(TrashWatch.home) }
            .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                // An app out of a group only leaves the group, and one out of Active Apps goes back: the
                // app stays on the Mac. A file out of an open folder or off the shelf is the file itself.
                if let app = DraggedApp.current { return app.leave() }
                ProofTrace.keysNow("dropped on the Trash")
                let board = (NSPasteboard(name: .drag).readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []).map { ($0 as NSURL).filePathURL ?? $0 }
                ProofTrace.say("DROP board \(board.map(\.path)) types \(providers.map(\.registeredTypeIdentifiers))")
                loadURLs(providers) { loaded in
                    let url = ProofTrace.board ? board.first ?? loaded : loaded
                    ProofTrace.say("DROP loaded \(loaded.absoluteString) path \(loaded.path) takes \(url.path)")
                    NSWorkspace.shared.recycle([url]) { moved, error in
                        Task { @MainActor in
                            ProofTrace.say("DROP moved \(moved) error \(String(describing: error)) still there \(board.map { FileManager.default.fileExists(atPath: $0.path) })")
                            ProofTrace.keysNow("recycled")
                            if ProofTrace.keys == 1 { FolderOverlay.shared.takeKeys("recycled") }
                            for (file, place) in moved {
                                Shelf.shared.remove(file.path)
                                TrashWatch.shared.took(place)
                            }
                        }
                    }
                }
                return true
            }
            .contextMenu {
                Button("Open Trash") { NSWorkspace.shared.open(TrashWatch.home) }
                Button("Empty Trash…") { emptyTrash() }
                Divider()
                TileMenu(spec: spec)
            }
            .onAppear { trash.start() }
            .help("Trash")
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
        }
    }
}
