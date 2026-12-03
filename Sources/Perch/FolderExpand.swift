import AppKit
import CoreImage
import SwiftUI
import UniformTypeIdentifiers

// Opening a folder: the tile grows into a large glass panel over the blurred, dimmed wallpaper,
// and its small icons fly to their places in a grid. Closing plays the same in reverse. One
// component for the dock and the notch panel: Active Apps, app groups and Finder folders.

/// Tells where a view is on the screen, for the start of the animation.
final class ScreenAnchor {
    fileprivate weak var view: NSView?

    @MainActor
    var rect: CGRect? {
        guard let view, let window = view.window else { return nil }
        return window.convertToScreen(view.convert(view.bounds, to: nil))
    }
}

struct AnchorView: NSViewRepresentable {
    let anchor: ScreenAnchor

    final class Probe: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> Probe {
        let view = Probe()
        anchor.view = view
        return view
    }

    func updateNSView(_ view: Probe, context: Context) {
        anchor.view = view
    }
}

final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: MainActor.assumeIsolated { FolderOverlay.shared.close() }
        case 123: MainActor.assumeIsolated { FolderOverlay.shared.step(-1) }
        case 124: MainActor.assumeIsolated { FolderOverlay.shared.step(1) }
        default: super.keyDown(with: event)
        }
    }

    override func cancelOperation(_ sender: Any?) {
        MainActor.assumeIsolated { FolderOverlay.shared.close() }
    }
}

@MainActor
final class FolderOverlay: ObservableObject {
    static let shared = FolderOverlay()

    enum Source: Equatable {
        case activeApps
        case group(String)
        case folder(URL, newestFirst: Bool)
    }

    struct Request: Equatable {
        /// The tile that opened it. A second click on that tile closes the folder.
        var id: String
        var source: Source
        /// The tile on the screen.
        var origin: CGRect
        /// True for a tile in the dock: the panel then sits just above the dock.
        var aboveDock: Bool
        var radius: CGFloat
    }

    @Published private(set) var request: Request?
    /// Drives the animation: true is the open panel, false the tile.
    @Published private(set) var shown = false
    @Published var page = 0
    @Published private(set) var backdrop: NSImage?
    var pageCount = 1
    /// Called when a Finder folder has been read, so its tile can start to watch it.
    var onLoaded: (() -> Void)?
    private(set) var screenFrame = CGRect.zero
    private var panel: OverlayPanel?
    private var token = 0
    private var backdropURL: URL?

    private init() {}

    var isOpen: Bool { shown }

    func toggle(_ request: Request, onLoaded: (() -> Void)? = nil) {
        if shown, self.request?.id == request.id {
            close()
        } else {
            open(request, onLoaded: onLoaded)
        }
    }

    func open(_ request: Request, onLoaded: (() -> Void)? = nil) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(request.origin) }) ?? NSScreen.main else { return }
        token += 1
        self.onLoaded = onLoaded
        screenFrame = screen.frame
        page = 0
        pageCount = 1
        shown = false
        self.request = request
        prepareBackdrop(for: screen)
        if panel == nil {
            let panel = OverlayPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            // Just under the dock, so the dock stays in front and the folder grows out from behind it.
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) - 1)
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = false
            panel.hidesOnDeactivate = false
            panel.isMovable = false
            let host = NSHostingView(rootView: FolderOverlayView())
            host.sizingOptions = []
            panel.contentView = host
            self.panel = panel
        }
        panel?.setFrame(screen.frame, display: true)
        panel?.orderFrontRegardless()
        panel?.makeKey()
        // One turn of the run loop later, so the first frame is drawn at the tile. A close that
        // came in between wins.
        let mine = token
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if self.token == mine, self.request == request { self.shown = true }
            }
        }
    }

    func close() {
        guard request != nil else { return }
        shown = false
        token += 1
        let mine = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.34) {
            MainActor.assumeIsolated {
                guard self.token == mine else { return }
                self.panel?.orderOut(nil)
                self.request = nil
                self.onLoaded = nil
            }
        }
    }

    func step(_ offset: Int) {
        page = min(max(page + offset, 0), max(pageCount - 1, 0))
    }

    /// An open folder without a window, for the snapshot development aid.
    func showDemo(_ request: Request, screen: CGRect) {
        screenFrame = screen
        self.request = request
        shown = true
    }

    /// A rectangle of the screen in the coordinates of the overlay (origin at the top left).
    func local(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX - screenFrame.minX, y: screenFrame.maxY - rect.maxY, width: rect.width, height: rect.height)
    }

    // MARK: Backdrop

    /// Blurs the desktop picture ahead of time, so opening a folder is instant.
    func warm() {
        if let screen = NSScreen.main { prepareBackdrop(for: screen) }
    }

    private func prepareBackdrop(for screen: NSScreen) {
        guard let url = NSWorkspace.shared.desktopImageURL(for: screen) else {
            backdropURL = nil
            backdrop = nil
            return
        }
        guard url != backdropURL else { return }
        backdropURL = url
        backdrop = nil
        Task.detached(priority: .userInitiated) {
            let image = Self.blurred(url)
            await MainActor.run {
                if self.backdropURL == url { self.backdrop = image }
            }
        }
    }

    nonisolated private static func blurred(_ url: URL) -> NSImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1100,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        let image = CIImage(cgImage: small)
        // About 30 points on the display, at the size of this copy.
        let soft = image.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 22]).cropped(to: image.extent)
        guard let out = CIContext().createCGImage(soft, from: image.extent) else { return nil }
        return NSImage(cgImage: out, size: .zero)
    }
}

// MARK: Views

struct FolderOverlayView: View {
    @ObservedObject private var overlay = FolderOverlay.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                backdrop
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .opacity(overlay.shown ? 1 : 0)
                    .contentShape(Rectangle())
                    .onTapGesture { overlay.close() }
                    .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                        // An app dragged out of a group and let go outside the panel leaves the group.
                        guard case .group(let id) = overlay.request?.source else { return false }
                        loadURLs(providers) { url in
                            LayoutStore.shared.edit(id) { $0.paths?.removeAll { $0 == url.path } }
                        }
                        return true
                    }
                if let request = overlay.request {
                    FolderSheet(request: request, bounds: geometry.size, open: overlay.shown).id(request.id)
                }
            }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .animation(
            reduceMotion ? .easeOut(duration: 0.18) : .spring(response: overlay.shown ? 0.35 : 0.3, dampingFraction: 0.82),
            value: overlay.shown
        )
    }

    @ViewBuilder
    private var backdrop: some View {
        ZStack {
            if let image = overlay.backdrop {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                // A wallpaper that cannot be read as a picture (a video one): blur what is behind instead.
                VisualEffect(material: .fullScreenUI)
            }
            Color.black.opacity(0.25)
        }
        .clipped()
    }
}

private struct FolderSheet: View {
    let request: FolderOverlay.Request
    let bounds: CGSize
    let open: Bool
    @ObservedObject private var overlay = FolderOverlay.shared
    @ObservedObject private var model = DockModel.shared
    @ObservedObject private var store = LayoutStore.shared
    @ObservedObject private var notch = NotchStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var name = ""
    @State private var files: [URL] = []
    @State private var loading = true
    @State private var unreadable = false
    @State private var targeted = false

    private static let cell: CGFloat = 104
    private static let icon: CGFloat = 64
    private static let perPage = 18
    private static let header: CGFloat = 58
    private static let inset: CGFloat = 22

    private var groupTile: TileSpec? {
        guard case .group(let id) = request.source else { return nil }
        return store.tiles.first { $0.id == id } ?? notch.tiles.first { $0.id == id }
    }

    private var folderURL: URL? {
        if case .folder(let url, _) = request.source { return url }
        return nil
    }

    private var paths: [String] {
        switch request.source {
        case .activeApps: return model.unpinnedRunning.map(\.path)
        case .group: return groupTile?.paths ?? []
        case .folder: return []
        }
    }

    private var title: String {
        switch request.source {
        case .activeApps: return "Active Apps"
        case .group: return groupTile.map { store.groupName($0) } ?? "App Group"
        case .folder(let url, _): return FileManager.default.displayName(atPath: url.path)
        }
    }

    var body: some View {
        let apps = paths
        let isFolder = folderURL != nil
        let count = isFolder ? files.count : apps.count
        let columns = isFolder ? 6 : min(max(count, 3), 6)
        let pages = max(1, Int(ceil(Double(count) / Double(Self.perPage))))
        let page = min(overlay.page, pages - 1)
        let rows = isFolder ? 3 : max(1, Int(ceil(Double(min(max(count, 1), Self.perPage)) / Double(columns))))
        let size = CGSize(
            width: CGFloat(columns) * Self.cell + Self.inset * 2,
            height: Self.header + CGFloat(rows) * Self.cell + (pages > 1 ? 26 : 0) + 16
        )
        let origin = overlay.local(request.origin)
        let target = targetRect(size, from: origin)
        let rect = open || reduceMotion ? target : origin
        let shape = RoundedRectangle(cornerRadius: open || reduceMotion ? 30 : request.radius, style: .continuous)

        ZStack(alignment: .topLeading) {
            // The glass panel. The wallpaper behind it is already blurred, so a tint is enough.
            shape
                .fill(Color.black.opacity(Glass.usable ? 0.2 : 0.34))
                .background {
                    if Glass.usable {
                        Glass(radius: open || reduceMotion ? 30 : request.radius)
                    } else {
                        shape.fill(Color.white.opacity(0.1))
                    }
                }
                .overlay(shape.strokeBorder(Color.white.opacity(targeted ? 0.6 : 0.2), lineWidth: targeted ? 2 : 1))
                .shadow(color: .black.opacity(0.35), radius: 24, y: 10)
                .frame(width: rect.width, height: rect.height)
                .contentShape(shape)
                .onTapGesture {}
                .onDrop(of: [.fileURL], isTargeted: $targeted, perform: dropped)
                .position(x: rect.midX, y: rect.midY)
                .opacity(open || !reduceMotion ? 1 : 0)

            head
                .frame(width: target.width - Self.inset * 2, height: 30)
                .position(x: target.midX, y: target.minY + 14 + 15)
                .opacity(open ? 1 : 0)

            if isFolder {
                fileGrid(page: page)
                    .frame(width: target.width - Self.inset * 2, height: CGFloat(rows) * Self.cell, alignment: .topLeading)
                    .position(x: target.midX, y: target.minY + Self.header + CGFloat(rows) * Self.cell / 2)
                    .opacity(open ? 1 : 0)
                    .scaleEffect(open || reduceMotion ? 1 : 0.86)
            } else if apps.isEmpty {
                Text(emptyText)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .frame(width: target.width - Self.inset * 2, height: Self.cell)
                    .position(x: target.midX, y: target.minY + Self.header + Self.cell / 2)
                    .opacity(open ? 1 : 0)
            } else {
                ForEach(Array(apps.enumerated()), id: \.element) { index, path in
                    let visible = index / Self.perPage == page
                    let flies = open && visible
                    let slot = flies || reduceMotion ? gridSlot(index % Self.perPage, columns: columns, in: target) : miniSlot(index, of: apps.count, in: origin)
                    OverlayAppCell(path: path, side: slot.width, labeled: flies, request: request)
                        .position(x: slot.midX, y: slot.midY + 10)
                        .opacity(reduceMotion ? (flies ? 1 : 0) : (flies || (!open && index < 9) ? 1 : 0))
                        .allowsHitTesting(flies)
                }
            }

            if pages > 1 {
                HStack(spacing: 7) {
                    ForEach(0..<pages, id: \.self) { index in
                        Button { overlay.page = index } label: {
                            Circle().fill(Color.white.opacity(index == page ? 0.95 : 0.35)).frame(width: 7, height: 7)
                                .frame(width: 14, height: 18).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Page " + String(index + 1))
                    }
                }
                .position(x: target.midX, y: target.maxY - 22)
                .opacity(open ? 1 : 0)
            }
        }
        .frame(width: bounds.width, height: bounds.height, alignment: .topLeading)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.86), value: page)
        .onAppear {
            name = title
            overlay.pageCount = pages
            if let folderURL { load(folderURL) }
        }
        .onChange(of: pages) { _, new in overlay.pageCount = new }
        .onChange(of: open) { _, now in if !now { commitName() } }
        // Another folder opened in its place: keep a name that was being typed.
        .onDisappear { commitName() }
    }

    private var emptyText: String {
        if case .activeApps = request.source {
            return "Every open app is already pinned.\nApps you open that are not in the dock show up here."
        }
        return "Drag apps from Finder into this panel,\nor right-click a pinned app and choose Move to Group."
    }

    // MARK: Layout

    private func targetRect(_ size: CGSize, from origin: CGRect) -> CGRect {
        guard request.aboveDock else {
            return CGRect(x: (bounds.width - size.width) / 2, y: max((bounds.height - size.height) / 2, 40), width: size.width, height: size.height)
        }
        let x = min(max(origin.midX - size.width / 2, 16), max(bounds.width - size.width - 16, 16))
        return CGRect(x: x, y: max(origin.minY - 22 - size.height, 40), width: size.width, height: size.height)
    }

    /// Where the icon with this number on the page sits in the open panel.
    private func gridSlot(_ index: Int, columns: Int, in target: CGRect) -> CGRect {
        let column = index % columns
        let row = index / columns
        return CGRect(
            x: target.minX + Self.inset + CGFloat(column) * Self.cell + (Self.cell - Self.icon) / 2,
            y: target.minY + Self.header + CGFloat(row) * Self.cell + 4,
            width: Self.icon, height: Self.icon
        )
    }

    /// Where the same icon sits on the tile, laid out as IconCluster draws it.
    private func miniSlot(_ index: Int, of count: Int, in origin: CGRect) -> CGRect {
        let shown = min(count, 9)
        let perRow = shown <= 1 ? 1 : shown <= 4 ? 2 : 3
        let u = origin.height / 56
        let gap = 2 * u
        let side = (origin.height - 14 * u - gap * CGFloat(perRow - 1)) / CGFloat(perRow)
        guard index < 9 else {
            return CGRect(x: origin.midX - side / 2, y: origin.midY - side / 2 - 10, width: side, height: side)
        }
        let rows = Int(ceil(Double(shown) / Double(perRow)))
        let width = CGFloat(perRow) * side + gap * CGFloat(perRow - 1)
        let height = CGFloat(rows) * side + gap * CGFloat(rows - 1)
        return CGRect(
            x: origin.midX - width / 2 + CGFloat(index % perRow) * (side + gap),
            y: origin.midY - height / 2 + CGFloat(index / perRow) * (side + gap) - 10,
            width: side, height: side
        )
    }

    // MARK: Header

    @ViewBuilder
    private var head: some View {
        if case .group = request.source {
            TextField("Group name", text: $name)
                .textFieldStyle(.plain)
                .font(.system(size: 20, weight: .bold))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .onSubmit(commitName)
                .help("Click to rename the group")
        } else {
            HStack {
                Text(title).font(.system(size: 20, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                if let folderURL {
                    Spacer(minLength: 8)
                    Button("Open in Finder") {
                        overlay.close()
                        NSWorkspace.shared.open(folderURL)
                    }
                    .controlSize(.small)
                }
            }
            .frame(maxWidth: .infinity, alignment: folderURL == nil ? .center : .leading)
        }
    }

    private func commitName() {
        guard case .group(let id) = request.source, let tile = groupTile else { return }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard trimmed != store.groupName(tile) else { return }
        LayoutStore.shared.edit(id) { $0.label = trimmed.isEmpty ? nil : trimmed }
    }

    private func dropped(_ providers: [NSItemProvider]) -> Bool {
        guard case .group(let id) = request.source else { return false }
        loadURLs(providers) { url in
            guard url.pathExtension == "app" else { return }
            LayoutStore.shared.edit(id) { tile in
                var apps = tile.paths ?? []
                if !apps.contains(url.path), apps.count < 9 { apps.append(url.path) }
                tile.paths = apps
            }
        }
        return true
    }

    // MARK: Finder folders

    @ViewBuilder
    private func fileGrid(page: Int) -> some View {
        if loading {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if unreadable {
            Text("Perch cannot read this folder. Allow it under Privacy & Security, Files and Folders, in System Settings.")
                .font(.system(size: 13)).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if files.isEmpty {
            Text("This folder is empty.").font(.system(size: 13)).foregroundStyle(.white.opacity(0.7))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(Self.cell), spacing: 0), count: 6), spacing: 0) {
                ForEach(files.dropFirst(page * Self.perPage).prefix(Self.perPage), id: \.self) { file in
                    FileCell(url: file, reload: { if let folderURL { load(folderURL) } })
                        .frame(width: Self.cell, height: Self.cell)
                }
            }
        }
    }

    private func load(_ folder: URL) {
        var newest = false
        if case .folder(_, let newestFirst) = request.source { newest = newestFirst }
        Task.detached(priority: .userInitiated) {
            let found = FolderFiles.list(folder, newestFirst: newest, limit: 180)
            await MainActor.run {
                files = found ?? []
                unreadable = found == nil
                loading = false
                if found != nil { overlay.onLoaded?() }
            }
        }
    }
}

/// Reads the visible contents of a folder.
enum FolderFiles {
    static func list(_ folder: URL, newestFirst: Bool, limit: Int) -> [URL]? {
        let keys: [URLResourceKey] = [.addedToDirectoryDateKey, .contentModificationDateKey]
        guard var sorted = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else {
            return nil
        }
        if newestFirst {
            func date(_ file: URL) -> Date {
                let values = try? file.resourceValues(forKeys: Set(keys))
                return values?.addedToDirectoryDate ?? values?.contentModificationDate ?? .distantPast
            }
            sorted = sorted.map { ($0, date($0)) }.sorted { $0.1 > $1.1 }.map(\.0)
        } else {
            sorted.sort { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        }
        return Array(sorted.prefix(limit))
    }
}

/// One app in an open folder: its icon, and its name once the folder is open.
private struct OverlayAppCell: View {
    let path: String
    let side: CGFloat
    let labeled: Bool
    let request: FolderOverlay.Request
    @ObservedObject private var model = DockModel.shared
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: model.icon(for: path))
                .resizable()
                .interpolation(.high)
                .modifier(IconTint())
                .frame(width: side, height: side)
                .scaleEffect(hovering && labeled ? 1.08 : 1)
                .animation(.spring(response: 0.24, dampingFraction: 0.7), value: hovering)
            Text(model.name(for: path))
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(width: 96, height: 14)
                .opacity(labeled ? 1 : 0)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture {
            FolderOverlay.shared.close()
            model.open(path: path)
        }
        .onDrag { NSItemProvider(object: URL(fileURLWithPath: path) as NSURL) }
        .contextMenu { menu }
        .accessibilityLabel(model.name(for: path))
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var menu: some View {
        Button("Open") {
            FolderOverlay.shared.close()
            model.open(path: path)
        }
        switch request.source {
        case .activeApps:
            Button("Keep in Dock") { LayoutStore.shared.keepApp(path) }
            Button("Hide") { NSRunningApplication.runningApplications(withBundleIdentifier: Bundle(path: path)?.bundleIdentifier ?? "").forEach { $0.hide() } }
            Button("Quit") { model.quit(path: path) }
        case .group(let id):
            Button("Move Back to the Dock") {
                LayoutStore.shared.edit(id) { $0.paths?.removeAll { $0 == path } }
                LayoutStore.shared.keepApp(path)
            }
            Button("Remove from Group") { LayoutStore.shared.edit(id) { $0.paths?.removeAll { $0 == path } } }
        case .folder:
            EmptyView()
        }
        Divider()
        Button("Choose Icon…") {
            FolderOverlay.shared.close()
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.png, .jpeg]
            panel.message = "Choose a PNG or JPEG for " + model.name(for: path)
            panel.prompt = "Use as Icon"
            NSApp.activate(ignoringOtherApps: true)
            if panel.runModal() == .OK, let url = panel.url { model.setCustomIcon(url, for: path) }
        }
        if model.customIcons[path] != nil {
            Button("Use the App's Own Icon") { model.clearCustomIcon(for: path) }
        }
        Button("Show in Finder") {
            FolderOverlay.shared.close()
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        }
    }
}
