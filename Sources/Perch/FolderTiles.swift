import AppKit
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

    var body: some View {
        let shown = Array(paths.prefix(9))
        let perRow = shown.count <= 1 ? 1 : shown.count <= 4 ? 2 : 3
        let gap = 2 * t.u
        let side = (t.h - 14 * t.u - gap * CGFloat(perRow - 1)) / CGFloat(perRow)
        VStack(alignment: .leading, spacing: gap) {
            ForEach(0..<Int(ceil(Double(shown.count) / Double(perRow))), id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(shown.dropFirst(row * perRow).prefix(perRow), id: \.self) { path in
                        Image(nsImage: DockModel.shared.icon(for: path))
                            .resizable()
                            .interpolation(.high)
                            .modifier(IconTint())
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
        background(AnchorView(anchor: anchor))
            .onTapGesture {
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
            }
    }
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
        .scaleEffect(targeted ? 1.08 : 1)
        .animation(.spring(response: 0.24, dampingFraction: 0.7), value: targeted)
        .opensFolder(spec, .group(spec.id), anchor: anchor, radius: t.radius)
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            loadURLs(providers) { url in
                guard url.pathExtension == "app" else { return }
                store.edit(spec.id) { tile in
                    var apps = tile.paths ?? []
                    if !apps.contains(url.path), apps.count < 9 { apps.append(url.path) }
                    tile.paths = apps
                }
            }
            return true
        }
        .accessibilityLabel((spec.label ?? "App group") + ", " + String(paths.count) + " apps")
        .accessibilityAddTraits(.isButton)
        .help(spec.label ?? "App Group")
    }
}

// MARK: Folders

/// Counts files that arrive in a folder while its tile is in the dock.
@MainActor
final class FolderWatch: ObservableObject {
    @Published var fresh = 0
    private var source: DispatchSourceFileSystemObject?

    /// Starts watching. Called only after the user has opened the folder once, so Perch never
    /// asks for access to a folder nobody clicked.
    func start(_ url: URL) {
        guard source == nil else { return }
        let descriptor = open(url.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.fresh += 1 }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
    }

    deinit { source?.cancel() }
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
        let folder = url
        TileShell(spec.size) {
            if spec.kind == .downloads, !(icons.enabled && icons.isCustom(url.path)) {
                DotGlyph(rows: DotGlyph.arrowDown, color: t.look.mono ? t.accent : t.signal(.down))
                    .padding(14 * t.u)
                    // The arrow dips when the pointer arrives and when a file lands.
                    .offset(y: hovering && !reduceMotion ? 2 * t.u : 0)
                    .animation(.spring(response: 0.26, dampingFraction: 0.5), value: hovering)
                    .phaseAnimator([false, true], trigger: watch.fresh) { glyph, down in
                        glyph.offset(y: down && !reduceMotion ? 4 * t.u : 0)
                    } animation: { down in
                        down ? .easeOut(duration: 0.12) : .spring(response: 0.3, dampingFraction: 0.45)
                    }
            } else {
                Image(nsImage: PerchIcon.image(for: url.path))
                    .resizable()
                    .interpolation(.high)
                    .padding(6 * t.u)
                    .scaleEffect(hovering && !reduceMotion ? 1.06 : 1)
                    .animation(.spring(response: 0.26, dampingFraction: 0.6), value: hovering)
            }
        }
        .overlay(alignment: .topTrailing) {
            if watch.fresh > 0 {
                Circle()
                    .fill(t.look.mono ? t.accent : Color(hex: "#FF5A4F"))
                    .frame(width: 7 * t.u, height: 7 * t.u)
                    .padding(5 * t.u)
                    .accessibilityLabel("New files")
            }
        }
        .onHoverAlways { hovering = $0 }
        .opensFolder(
            spec, .folder(url, newestFirst: spec.kind == .downloads), anchor: anchor, radius: t.radius,
            before: { watch.fresh = 0 }, onLoaded: { [watch] in watch.start(folder) }
        )
        .contextMenu {
            Button("Open in Finder") { NSWorkspace.shared.open(url) }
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
            Image(nsImage: thumbnail ?? NSWorkspace.shared.icon(forFile: url.path))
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
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(hovering ? 0.12 : 0)))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture {
            FolderOverlay.shared.close()
            NSWorkspace.shared.open(url)
        }
        .onDrag { NSItemProvider(object: url as NSURL) }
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
