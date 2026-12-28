import AppKit
import Combine
import Quartz
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

// Tiles that hold other things: the open apps that are not in the dock, groups of apps, and folders.
// A click opens them through FolderOverlay (FolderExpand.swift).

/// Up to nine small icons in a grid, as the face of a tile.
struct IconCluster: View {
    let paths: [String]
    @Environment(\.tile) private var t
    // Seen here, so a new icon shows at once and not only when the apps of the tile change.
    @ObservedObject private var model = DockModel.shared

    var body: some View {
        let shown = Array(paths.prefix(9))
        let perRow = shown.count <= 1 ? 1 : shown.count <= 4 ? 2 : 3
        let gap = 2 * t.u
        let side = (t.h - 14 * t.u - gap * CGFloat(perRow - 1)) / CGFloat(perRow)
        VStack(alignment: .leading, spacing: gap) {
            ForEach(0..<Int(ceil(Double(shown.count) / Double(perRow))), id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(shown.dropFirst(row * perRow).prefix(perRow), id: \.self) { path in
                        Image(nsImage: model.icon(for: path))
                            .resizable()
                            .interpolation(.high)
                            .frame(width: side, height: side)
                    }
                }
            }
        }
    }
}

extension View {
    /// Opens a folder from a tile: the tile's place on the screen is where the panel grows from.
    @MainActor
    func opensFolder(_ spec: TileSpec, _ source: FolderOverlay.Source, anchor: ScreenAnchor, radius: CGFloat,
                     before: @escaping () -> Void = {}, onLoaded: (() -> Void)? = nil) -> some View {
        // A button and not a tap: on macOS 26 a tap is lost as soon as the pointer slips 5 points.
        Button {
            if case .folder(let url, _) = source, DockExtras.revealFolder(url) { return }
            before()
            guard let origin = anchor.rect else { return }
            FolderOverlay.shared.toggle(
                FolderOverlay.Request(
                    id: spec.id, source: source, origin: origin,
                    aboveDock: !NotchStore.shared.has(spec.id), radius: radius
                ),
                onLoaded: onLoaded
            )
        } label: {
            background(AnchorView(anchor: anchor)).contentShape(Rectangle())
        }
        .buttonStyle(StillButtonStyle())
        // The pictures of bars and the edit modes take the mouse from their tiles, not the Tab key.
        .focusable(false)
    }
}

/// A button that looks the same while it is pressed.
private struct StillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

struct ActiveAppsTile: View {
    let spec: TileSpec
    @ObservedObject private var model = DockModel.shared
    @Environment(\.tile) private var t
    @State private var anchor = ScreenAnchor()

    var body: some View {
        let paths = model.unpinnedRunning.map(\.path)
        TileShell(spec.size) {
            if paths.isEmpty {
                DotGlyph(rows: DotGlyph.grid, color: t.dim).padding(16 * t.u)
            } else {
                IconCluster(paths: paths)
            }
        }
        .opensFolder(spec, .activeApps, anchor: anchor, radius: t.radius)
        .accessibilityLabel("Active apps, " + String(paths.count))
        .accessibilityAddTraits(.isButton)
        .help(paths.isEmpty ? "Active Apps: every open app is in the dock" : "Active Apps")
    }
}

struct AppGroupTile: View {
    let spec: TileSpec
    @ObservedObject private var store = LayoutStore.shared
    @Environment(\.tile) private var t
    @State private var targeted = false
    @State private var anchor = ScreenAnchor()

    var body: some View {
        let paths = spec.paths ?? []
        TileShell(spec.size) {
            if paths.isEmpty {
                VStack(spacing: 2 * t.u) {
                    Image(systemName: "plus").font(.system(size: 12 * t.u, weight: .semibold))
                    Text("Drop apps").font(t.text(7.5))
                }
                .foregroundStyle(t.dim)
            } else {
                IconCluster(paths: paths)
            }
        }
        // Apps held over it: a brighter edge, nothing grows.
        .overlay(dropEdge)
        .opensFolder(spec, .group(spec.id), anchor: anchor, radius: t.radius)
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            let dragged = DraggedApp.current
            loadURLs(providers) { url in
                guard url.pathExtension == "app" else { return }
                var taken = false
                store.edit(spec.id) { tile in
                    var apps = tile.paths ?? []
                    if !apps.contains(url.path), apps.count < 9 { apps.append(url.path) }
                    tile.paths = apps
                    taken = apps.contains(url.path)
                }
                // Out of another group it moves here. A full group leaves it where it was.
                if taken, dragged?.group != spec.id { dragged?.leave() }
            }
            return true
        }
        .accessibilityLabel((spec.label ?? "App group") + ", " + String(paths.count) + " apps")
        .accessibilityAddTraits(.isButton)
        .help(spec.label ?? "App Group")
    }

    private var dropEdge: some View {
        Film.shape(t.radius)
            .strokeBorder(t.fg.opacity(0.6), lineWidth: 1)
            .opacity(targeted ? 1 : 0)
            .animation(Film.ease, value: targeted)
            .allowsHitTesting(false)
    }
}

// MARK: Folders

/// Tells when something in a folder comes, goes or gets another name, and when the folder itself does.
/// macOS says so, so nothing runs in between. A burst of changes is told once.
@MainActor
final class FolderEvents {
    private let source: DispatchSourceFileSystemObject
    private var waiting = false
    /// True once the folder moved, was deleted or lost its drive. What is at its path then is another one.
    private(set) var ended = false

    init?(_ path: String, changed: @escaping @MainActor () -> Void) {
        let descriptor = open(path, O_EVTONLY)
        guard descriptor >= 0 else { return nil }
        source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: [.write, .delete, .rename, .revoke], queue: .main
        )
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                if !self.source.data.isDisjoint(with: [.delete, .rename, .revoke]) { self.ended = true }
                guard !self.waiting else { return }
                self.waiting = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    MainActor.assumeIsolated {
                        self.waiting = false
                        changed()
                    }
                }
            }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
    }

    deinit { source.cancel() }
}

/// Which files came to a folder since it was last open. A file is known by its name and by its number
/// on the disk, so one that got another name, was saved again or went away is no news.
struct FolderNews {
    private var names = Set<String>()
    private var numbers = Set<UInt64>()
    /// The numbers of the files that came.
    private(set) var fresh = Set<UInt64>()

    /// The files in a folder by name, each with its number. Without the hidden ones, and without
    /// downloads that are still arriving. Nil when the folder cannot be read.
    static func files(in folder: String) -> [String: UInt64]? {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder) else { return nil }
        var out: [String: UInt64] = [:]
        for name in names where !name.hasPrefix(".") && !Arrivals.isPartial(name) {
            var info = stat()
            if lstat(folder + "/" + name, &info) == 0 { out[name] = UInt64(info.st_ino) }
        }
        return out
    }

    /// The folder is open: everything in it is known.
    mutating func see(_ files: [String: UInt64]) {
        names = Set(files.keys)
        numbers = Set(files.values)
        fresh = []
    }

    /// Something in the folder changed. True when a file came.
    mutating func look(_ files: [String: UInt64]) -> Bool {
        let before = fresh
        let known = files.filter { names.contains($0.key) || numbers.contains($0.value) }
        names = Set(known.keys)
        numbers = Set(known.values)
        fresh = Set(files.values).subtracting(numbers)
        return !fresh.isSubset(of: before)
    }
}

/// Knows whether files came to a folder since it was last open, while its tile is in the dock.
@MainActor
final class FolderWatch: ObservableObject {
    /// The path of a folder that changed while it is open, for the panel that shows it.
    static let changed = PassthroughSubject<String, Never>()
    private static let queue = DispatchQueue(label: "perch.folders", qos: .userInitiated)

    /// True while the folder holds files that came since it was last open.
    @Published private(set) var fresh = false
    /// Goes up each time a file lands.
    @Published private(set) var landed = 0
    private var news = FolderNews()
    private var events: FolderEvents?

    /// The user opens the folder and sees what came.
    func opened() { fresh = false }

    /// The open folder shows its files. Watching starts only here, so Perch never asks for access to
    /// a folder nobody clicked.
    func shown(_ path: String) {
        if events?.ended != false { watch(path) }
        read(path) { [weak self] files in
            guard let self, let files else { return }
            self.news.see(files)
            self.fresh = false
        }
    }

    private func watch(_ path: String) {
        events = FolderEvents(path) { [weak self] in self?.look(path) }
    }

    private func look(_ path: String) {
        // Another folder took its place, or none did: that one is watched when it is opened.
        if events?.ended == true { watch(path) }
        read(path) { [weak self] files in
            guard let self else { return }
            // What comes while the folder is open is seen at once.
            if FolderOverlay.shared.shows(path) {
                Self.changed.send(path)
                return
            }
            if let files, self.news.look(files) { self.landed += 1 }
            self.fresh = files != nil && !self.news.fresh.isEmpty
        }
    }

    private func read(_ path: String, then: @escaping @MainActor ([String: UInt64]?) -> Void) {
        Self.queue.async {
            let files = FolderNews.files(in: path)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { then(files) }
            }
        }
    }
}

extension FolderOverlay {
    /// True while this folder is open.
    func shows(_ path: String) -> Bool {
        guard isOpen, case .folder(let url, _) = request?.source else { return false }
        return url.path == path
    }
}

/// Why a folder cannot be shown.
enum FolderState: Equatable {
    /// It is there, and macOS does not let Perch in.
    case shut
    case gone
    /// It is on a drive or a server that is not connected: its name.
    case away(String)

    /// Goes along a path, through its links, to the first part that is missing.
    init(_ path: String, volumes: String = "/Volumes") {
        func device(_ path: String) -> dev_t? {
            var info = stat()
            return stat(path, &info) == 0 ? info.st_dev : nil
        }
        var folder = true
        var parts = path.split(separator: "/").map(String.init)
        var at = ""
        var links = 0
        while !parts.isEmpty {
            let part = parts.removeFirst()
            if part == "." { continue }
            if part == ".." {
                at = at.split(separator: "/").dropLast().map { "/" + $0 }.joined()
                continue
            }
            let next = at + "/" + part
            var info = stat()
            guard lstat(next, &info) == 0 else {
                let missing = errno == ENOENT || errno == ENOTDIR
                self = missing ? .gone : .shut
                // A drive that is not connected has no folder in Volumes, or only an empty one left behind.
                guard missing, next.hasPrefix(volumes + "/") else { return }
                let drive = String(next.dropFirst(volumes.count + 1).split(separator: "/")[0])
                let there = device(volumes + "/" + drive)
                if there == nil || there == device(volumes) { self = .away(drive) }
                return
            }
            if info.st_mode & S_IFMT == S_IFLNK, links < 32, let target = try? FileManager.default.destinationOfSymbolicLink(atPath: next) {
                links += 1
                parts = target.split(separator: "/").map(String.init) + parts
                if target.hasPrefix("/") { at = "" }
            } else {
                at = next
                folder = info.st_mode & S_IFMT == S_IFDIR
            }
        }
        self = folder ? .shut : .gone
    }

    var words: String {
        switch self {
        case .shut: return "No access to this folder"
        case .gone: return "This folder was moved or deleted"
        case .away(let drive): return "“" + drive + "” is not connected"
        }
    }
}

/// What an open folder says in place of its files when it cannot be read.
struct FolderTrouble: View {
    let state: FolderState
    /// The tile it was opened from.
    let tile: String

    var body: some View {
        VStack(spacing: 14) {
            Text(state.words)
                .font(.system(size: 13)).foregroundStyle(Film.secondary).multilineTextAlignment(.center)
            if state == .gone {
                Button(NotchStore.shared.has(tile) ? "Remove from Panel" : "Remove from Dock") {
                    FolderOverlay.shared.close()
                    LayoutStore.shared.remove(tile)
                }
                .buttonStyle(FilmButtonStyle(kind: .secondary))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct FolderTile: View {
    let spec: TileSpec
    @StateObject private var watch = FolderWatch()
    @ObservedObject private var icons = IconStudio.shared
    @Environment(\.tile) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    @State private var anchor = ScreenAnchor()

    private var url: URL {
        if spec.kind == .folder, let path = spec.path { return URL(fileURLWithPath: path) }
        return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Downloads")
    }

    var body: some View {
        let name = FileManager.default.displayName(atPath: url.path)
        let folder = url.path
        let there = FileManager.default.fileExists(atPath: folder)
        // One that is gone keeps the picture of a folder: macOS has a blank sheet for what it cannot find.
        let picture = there || DockModel.shared.customKey(for: folder) != nil ? PerchIcon.image(for: folder) : NSWorkspace.shared.icon(for: .folder)
        // Downloads is drawn like the Trash beside it: the system's own icon, with no box.
        TileShell(spec.size, bare: spec.kind == .downloads) {
            if spec.kind == .downloads {
                MovingIcon(path: folder, image: picture, hovering: hovering)
                    .frame(width: t.h, height: t.h)
                    // The icon dips when a file lands.
                    .phaseAnimator([false, true], trigger: watch.landed) { icon, down in
                        icon.offset(y: down && !reduceMotion ? 3 * t.u : 0)
                    } animation: { down in
                        down ? Motion.press : Motion.release
                    }
            } else {
                MovingIcon(path: folder, image: picture, hovering: hovering)
                    .padding(6 * t.u)
            }
        }
        .overlay(alignment: .topTrailing) {
            if watch.fresh {
                Circle()
                    .fill(t.fg)
                    .frame(width: 7 * t.u, height: 7 * t.u)
                    .padding(5 * t.u)
            }
        }
        .onHoverAlways { hovering = $0 }
        .opensFolder(
            spec, .folder(url, newestFirst: spec.kind == .downloads), anchor: anchor, radius: t.radius,
            before: { watch.opened() }, onLoaded: { [watch] in watch.shown(folder) }
        )
        .contextMenu {
            if there { Button("Open in Finder") { NSWorkspace.shared.open(url) } }
            if icons.enabled {
                Button("Customize Icon…") { IconPicker.shared.open(url.path) }
                if icons.isCustom(url.path) {
                    Button("Reset Icon") { icons.reset(IconTarget(path: url.path)) }
                }
            }
            Divider()
            TileMenu(spec: spec)
        }
        .accessibilityLabel(name)
        .accessibilityValue(watch.fresh ? "New files" : "")
        .accessibilityAddTraits(.isButton)
        .help(name)
    }
}

/// One file in an open folder: a thumbnail and the name.
struct FileCell: View {
    let url: URL
    let reload: () -> Void
    @State private var thumbnail: NSImage?
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: CalendarIcon.isCalendar(url.path) ? PerchIcon.image(for: url.path) : thumbnail ?? NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 60, height: 60)
            Text(url.lastPathComponent)
                .font(.system(size: 10.5))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .truncationMode(.middle)
                .frame(height: 27, alignment: .top)
        }
        .frame(width: 92)
        .padding(.vertical, 4)
        .background(hovering ? Film.hover : Color.clear, in: Film.shape(Film.Radius.m))
        .foregroundStyle(hovering ? Film.ink : Film.secondary)
        .animation(Film.ease, value: hovering)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture {
            FolderOverlay.shared.close()
            NSWorkspace.shared.open(url)
        }
        .onDrag {
            FolderOverlay.shared.dragBegan()
            return NSItemProvider(object: url as NSURL)
        }
        .contextMenu {
            Button("Open") {
                FolderOverlay.shared.close()
                NSWorkspace.shared.open(url)
            }
            Button("Show in Finder") {
                FolderOverlay.shared.close()
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            Button("Quick Look") { QuickLook.shared.show(url) }
            if IconStudio.shared.enabled, Self.takesIcon(url) {
                Button("Customize Icon…") {
                    FolderOverlay.shared.close()
                    IconPicker.shared.open(url.path)
                }
            }
            Divider()
            Button("Copy File") { copy([url as NSURL]) }
            Button("Copy Name") { copy([url.lastPathComponent as NSString]) }
            Button("Copy Path") { copy([url.path as NSString]) }
            Divider()
            Button("Move to Trash") {
                // The Trash, never a permanent delete: the file can be put back from there.
                NSWorkspace.shared.recycle([url]) { _, _ in
                    Task { @MainActor in reload() }
                }
            }
        }
        .accessibilityLabel(url.lastPathComponent)
        .accessibilityAddTraits(.isButton)
        .task(id: url) {
            let request = QLThumbnailGenerator.Request(
                fileAt: url, size: CGSize(width: 60, height: 60),
                scale: NSScreen.main?.backingScaleFactor ?? 2, representationTypes: .thumbnail
            )
            if let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) {
                thumbnail = representation.nsImage
            }
        }
    }

    /// A plain folder or an app: not a package such as a photo library, whose look is its own.
    private static func takesIcon(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return values?.isDirectory == true && (values?.isPackage != true || url.pathExtension == "app")
    }

    private func copy(_ objects: [NSPasteboardWriting]) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects(objects)
    }
}

/// Shows one file in the system Quick Look panel.
@MainActor
final class QuickLook: NSObject, QLPreviewPanelDataSource {
    static let shared = QuickLook()
    private var url: URL?

    func show(_ url: URL) {
        self.url = url
        // The preview opens under Perch's own panels, so they step aside.
        DockUI.shared.popover = nil
        FolderOverlay.shared.close()
        NotchController.shared.collapseAll()
        NSApp.activate(ignoringOtherApps: true)
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = self
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { 1 }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        MainActor.assumeIsolated { (url ?? URL(fileURLWithPath: "/")) as NSURL }
    }
}
