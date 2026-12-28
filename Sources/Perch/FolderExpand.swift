import AppKit
import SwiftUI
import UniformTypeIdentifiers

// Opening a folder: the tile grows into a large rounded pane over a graphite veil, and its small
// icons move to their places in a grid. Closing plays the same in reverse. One component for the
// dock and the notch panel: Active Apps, app groups and Finder folders.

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

    /// How far the pointer may slip between down and up and still click. macOS 26 gives up a tap
    /// after less than 5 points and makes it a drag, so the click on an app would be lost.
    private static let slip: CGFloat = 12.5
    /// Where the button went down, for as long as the pointer has not left that place.
    private var pressed: NSPoint?

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            pressed = event.locationInWindow
        case .leftMouseDragged:
            if let pressed {
                if Self.near(pressed, event.locationInWindow) { return }
                self.pressed = nil
            }
        case .leftMouseUp:
            let down = pressed
            pressed = nil
            if let down, down != event.locationInWindow, Self.near(down, event.locationInWindow),
               let still = NSEvent.mouseEvent(
                   with: .leftMouseUp, location: down, modifierFlags: event.modifierFlags, timestamp: event.timestamp,
                   windowNumber: event.windowNumber, context: nil, eventNumber: event.eventNumber,
                   clickCount: event.clickCount, pressure: event.pressure
               ) {
                super.sendEvent(still)
                return
            }
        default:
            break
        }
        super.sendEvent(event)
    }

    private static func near(_ a: NSPoint, _ b: NSPoint) -> Bool {
        hypot(a.x - b.x, a.y - b.y) <= slip
    }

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
    /// The display the folder is open on.
    private var spot: DisplaySpot?
    private var panel: OverlayPanel?
    private var token = 0
    /// The last click on a tile that opened or closed its folder.
    private var lastToggle: (id: String, at: Date) = ("", .distantPast)
    private var backdropURL: URL?

    private init() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.displaysChanged() }
        }
    }

    var isOpen: Bool { shown }

    /// An open folder goes along when its display changes size or place, and closes with its display.
    private func displaysChanged() {
        guard let request, let spot else { return }
        guard let now = spot.now(among: DisplaySpot.all, dock: request.aboveDock) else {
            close(atOnce: true)
            return
        }
        self.spot = now
        guard now.frame != spot.frame else { return }
        screenFrame = now.frame
        self.request?.origin = spot.carry(request.origin, to: now, foot: request.aboveDock)
        panel?.setFrame(now.frame, display: true)
    }

    /// The dock on a display is gone, or with nil the one on the main display. A folder that was
    /// opened from it goes too.
    func dockGone(_ key: String?) {
        guard let request, request.aboveDock, let spot, key == nil ? spot.main : !spot.main && spot.key == key else { return }
        close(atOnce: true)
    }

    func toggle(_ request: Request, onLoaded: (() -> Void)? = nil) {
        // The second half of a double click would undo the first: the folder would only flash.
        let now = Date()
        if lastToggle.id == request.id, now.timeIntervalSince(lastToggle.at) < NSEvent.doubleClickInterval { return }
        if shown, self.request?.id == request.id {
            close()
        } else {
            open(request, onLoaded: onLoaded)
        }
        // After close(), which forgets the last click.
        lastToggle = (request.id, now)
    }

    func open(_ request: Request, onLoaded: (() -> Void)? = nil) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(request.origin) }) ?? NSScreen.main else { return }
        HoverCards.shared.close()
        token += 1
        self.onLoaded = onLoaded
        screenFrame = screen.frame
        spot = DisplaySpot.all.first { $0.frame == screen.frame }
        page = 0
        pageCount = 1
        shown = false
        EdgeProbe.began(request.id)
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
            // Another app can take the keys while a folder is open, such as one still launching.
            // The next click must count all the same.
            let host = FirstClickHostingView(rootView: FolderOverlayView())
            host.sizingOptions = []
            panel.contentView = host
            self.panel = panel
            EdgeProbe.occlusion(panel)
        }
        panel?.setFrame(screen.frame, display: true)
        panel?.orderFrontRegardless()
        panel?.makeKey()
        // One turn of the run loop later, so the first frame is drawn at the tile. A close that
        // came in between wins.
        let mine = token
        if let panel { EdgeProbe.watch(panel) }
        if EdgeProbe.variant == 5 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                MainActor.assumeIsolated {
                    if self.token == mine { self.shown = true }
                }
            }
            return
        }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if self.token == mine { self.shown = true }
                if let panel = self.panel { EdgeProbe.help(panel) }
            }
        }
    }

    /// Closes the folder. At once is without the way back into the tile, for when that is gone.
    func close(atOnce: Bool = false) {
        guard request != nil else { return }
        // Closed by a click elsewhere or a key: the next click on the tile opens it at once.
        lastToggle = ("", .distantPast)
        shown = false
        token += 1
        if atOnce {
            putAway()
            return
        }
        let mine = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.34) {
            MainActor.assumeIsolated {
                if self.token == mine { self.putAway() }
            }
        }
    }

    /// A drag leaves the keys with the app in front, although the folder can still count itself as the
    /// one that has them. Once the button is up the folder asks for them anew, so Escape closes it.
    func dragBegan() {
        let mine = token
        Task { [weak self] in
            while NSEvent.pressedMouseButtons != 0 { try? await Task.sleep(nanoseconds: 30_000_000) }
            // What was dragged lands a moment after the button is let go.
            for pause: UInt64 in [0, 100] {
                try? await Task.sleep(nanoseconds: pause * 1_000_000)
                guard let self, self.token == mine, NSEvent.pressedMouseButtons == 0 else { return }
                self.takeKeys()
            }
        }
    }

    /// What is dragged was let go on something of Perch's own. macOS then shows how it lands, and holds
    /// Perch up for more than half a second: long enough to press Escape. So an open folder takes the
    /// keys before that, as soon as the drop has been answered.
    nonisolated static func dropped() {
        DispatchQueue.main.async { MainActor.assumeIsolated { shared.takeKeys() } }
    }

    private func takeKeys() {
        guard shown, let panel else { return }
        if panel.isKeyWindow { panel.resignKey() }
        panel.makeKey()
    }

    private func putAway() {
        panel?.orderOut(nil)
        request = nil
        onLoaded = nil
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

    /// The film puts a graphite veil behind an open folder, not the blurred wallpaper, so there is
    /// nothing to prepare. Kept for the callers that warm it up ahead of time.
    func warm() {}

    private func prepareBackdrop(for screen: NSScreen) {
        backdropURL = nil
        backdrop = nil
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
                    .opacity(overlay.shown ? 1 : unseen)
                    .contentShape(Rectangle())
                    .onTapGesture { overlay.close() }
                    .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                        FolderOverlay.dropped()
                        // An app dragged out of a group and let go outside the panel leaves the group.
                        guard case .group(let id) = overlay.request?.source else { return false }
                        loadURLs(providers) { url in
                            LayoutStore.shared.edit(id) { $0.paths?.removeAll { $0 == url.path } }
                        }
                        return true
                    }
                EdgeTick(value: overlay.shown ? 1 : 0).fill(Color.clear).frame(width: 1, height: 1)
                if let request = overlay.request {
                    FolderSheet(request: request, bounds: geometry.size, open: overlay.shown).id(request.id)
                }
            }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .animation(
            growth,
            value: overlay.shown
        )
    }

    private var unseen: Double { EdgeProbe.variant == 4 ? 0.03 : 0 }

    private var growth: Animation? {
        if reduceMotion || EdgeProbe.variant == 1 { return .easeOut(duration: 0.18) }
        if EdgeProbe.variant == 8, overlay.shown { return nil }
        if EdgeProbe.variant == 6 { return .easeOut(duration: 0.3) }
        return Motion.smooth
    }

    /// A graphite veil over the desktop. No blur.
    private var backdrop: some View {
        Film.ground.opacity(0.85)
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
    @Environment(\.accessibilityReduceMotion) private var lessMotion
    private var reduceMotion: Bool { lessMotion || EdgeProbe.variant == 1 }
    /// A group name being typed. Nil while the text is untouched, so the field follows the group.
    @State private var name: String?
    @State private var files: [URL] = []
    /// How many files the folder has beyond the ones shown.
    @State private var more = 0
    @State private var loading = true
    /// Why the folder cannot be shown, when it cannot.
    @State private var trouble: FolderState?
    @State private var targeted = false

    private static let cell: CGFloat = 104
    private static let icon: CGFloat = 64
    private static let perPage = 18
    private static let header: CGFloat = 58
    private static let inset: CGFloat = 22

    private var groupTile: TileSpec? {
        guard case .group(let id) = request.source else { return nil }
        return store.tile(id) ?? notch.tiles.first { $0.id == id }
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
        let count = isFolder ? files.count + (more > 0 ? 1 : 0) : apps.count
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
        let scaled = EdgeProbe.variant == 7
        let wide: CGFloat = scaled ? target.width : rect.width
        let high: CGFloat = scaled ? target.height : rect.height
        let across: CGFloat = scaled ? rect.width / target.width : 1
        let down: CGFloat = scaled ? rect.height / target.height : 1
        // The tile's corner grows into the corner of a floating panel.
        let shape = Film.shape(open || reduceMotion ? Film.Radius.xl : request.radius)

        ZStack(alignment: .topLeading) {
            // The pane: a card on the veil, a hairline edge that brightens while apps are held over it.
            shape
                .fill(Film.raised)
                .overlay(shape.strokeBorder(targeted ? Film.strong : Film.hairline, lineWidth: 1))
                .frame(width: wide, height: high)
                .scaleEffect(x: across, y: down)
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
            } else if apps.isEmpty {
                Text(emptyText)
                    .font(.system(size: 13))
                    .foregroundStyle(Film.secondary)
                    .multilineTextAlignment(.center)
                    .frame(width: target.width - Self.inset * 2, height: Self.cell)
                    .position(x: target.midX, y: target.minY + Self.header + Self.cell / 2)
                    .opacity(open ? 1 : 0)
            } else {
                ForEach(Array(apps.enumerated()), id: \.element) { index, path in
                    let visible = index / Self.perPage == page
                    let flies = open && visible
                    let slot = flies || reduceMotion ? gridSlot(index % Self.perPage, columns: columns, in: target) : miniSlot(index, of: apps.count, in: origin)
                    let side: CGFloat = scaled ? Self.icon : slot.width
                    let part: CGFloat = scaled ? slot.width / Self.icon : 1
                    OverlayAppCell(path: path, side: side, labeled: flies, request: request)
                        .scaleEffect(part)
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
        .animation(reduceMotion ? nil : Motion.smooth, value: page)
        .onAppear {
            overlay.pageCount = pages
            if let folderURL { load(folderURL) }
        }
        .onChange(of: pages) { _, new in overlay.pageCount = new }
        .onReceive(FolderWatch.changed) { path in
            if let folderURL, folderURL.path == path { load(folderURL) }
        }
        .onChange(of: open) { _, now in if !now { commitName() } }
        // Another folder opened in its place: keep a name that was being typed.
        .onDisappear { commitName() }
    }

    private var emptyText: String {
        if case .activeApps = request.source {
            return "Every open app is in the dock"
        }
        return "Drag apps here"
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
            TextField("Group name", text: Binding(get: { name ?? title }, set: { name = $0 == title ? nil : $0 }))
                .textFieldStyle(.plain)
                .filmHeading(20)
                .multilineTextAlignment(.center)
                .foregroundStyle(Film.ink)
                .onSubmit(commitName)
                .help("Click to rename the group")
        } else {
            HStack {
                Text(title).filmHeading(20).foregroundStyle(Film.ink).lineLimit(1)
                // Finder finds a folder that is gone no better than Perch does.
                if folderURL != nil, trouble == nil || trouble == .shut {
                    Spacer(minLength: 8)
                    Button("Open in Finder", action: openInFinder)
                        .buttonStyle(FilmButtonStyle(kind: .secondary))
                        // Gone at once when the folder is, not faded out while it opens.
                        .transition(.identity)
                }
            }
            .frame(maxWidth: .infinity, alignment: folderURL == nil ? .center : .leading)
        }
    }

    private func commitName() {
        guard let typed = name, case .group(let id) = request.source, let tile = groupTile else { return }
        name = nil
        let trimmed = typed.trimmingCharacters(in: .whitespaces)
        guard trimmed != store.groupName(tile) else { return }
        LayoutStore.shared.edit(id) { $0.label = trimmed.isEmpty ? nil : trimmed }
    }

    private func dropped(_ providers: [NSItemProvider]) -> Bool {
        FolderOverlay.dropped()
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
        if loading, EdgeProbe.variant == 10 {
            Color.clear
        } else if loading {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let trouble {
            FolderTrouble(state: trouble, tile: request.id)
        } else if files.isEmpty {
            // The empty state: the film's rise line with light drifting along it, run out to both
            // edges of the pane, and the one line of status below it in the clear.
            VStack(spacing: 18) {
                LineField(shape: .rise, size: 0.42, x: 0.56, y: 0.6, lines: 5, light: .drift)
                    .padding(.horizontal, -Self.inset)
                    .frame(maxHeight: .infinity)
                Text("This folder is empty.").font(.system(size: 13)).foregroundStyle(Film.secondary)
                    .padding(.bottom, 28)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(Self.cell), spacing: 0), count: 6), spacing: 0) {
                ForEach(files.dropFirst(page * Self.perPage).prefix(Self.perPage), id: \.self) { file in
                    FileCell(url: file, reload: { if let folderURL { load(folderURL) } })
                        .frame(width: Self.cell, height: Self.cell)
                }
                // The place after the last file.
                if more > 0, page == files.count / Self.perPage {
                    MoreCell(count: more) { openInFinder() }
                        .frame(width: Self.cell, height: Self.cell)
                }
            }
        }
    }

    private func openInFinder() {
        guard let folderURL else { return }
        overlay.close()
        NSWorkspace.shared.open(folderURL)
    }

    private func load(_ folder: URL) {
        var newest = false
        if case .folder(_, let newestFirst) = request.source { newest = newestFirst }
        Task.detached(priority: .userInitiated) {
            let found = FolderFiles.list(folder, newestFirst: newest, limit: 180)
            let why = found == nil ? FolderState(folder.path) : nil
            if EdgeProbe.variant == 10 { try? await Task.sleep(nanoseconds: 500_000_000) }
            await MainActor.run {
                files = found?.files ?? []
                more = found?.more ?? 0
                trouble = why
                loading = false
                if found != nil { overlay.onLoaded?() }
            }
        }
    }
}

/// Reads the visible contents of a folder: the first files, and how many there are besides.
enum FolderFiles {
    static func list(_ folder: URL, newestFirst: Bool, limit: Int) -> (files: [URL], more: Int)? {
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
        let places = shown(of: sorted.count, limit: limit)
        return (Array(sorted.prefix(places)), sorted.count - places)
    }

    /// How many of so many files have a place. With more than there are places, the last place is
    /// for the number of the others (MoreCell).
    static func shown(of count: Int, limit: Int) -> Int {
        count > limit ? limit - 1 : count
    }
}

/// The last place in the pane of a large folder: how many files are not shown, and the way to them.
private struct MoreCell: View {
    let count: Int
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: PerchIcon.image(for: "/System/Library/CoreServices/Finder.app"))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 60, height: 60)
            Text(count.formatted() + " more\nOpen in Finder")
                .font(.system(size: 10.5))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(height: 27, alignment: .top)
        }
        .frame(width: 92)
        .padding(.vertical, 4)
        .background(hovering ? Film.hover : Color.clear, in: Film.shape(Film.Radius.m))
        .foregroundStyle(hovering ? Film.ink : Film.secondary)
        .animation(Film.ease, value: hovering)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(perform: open)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count.formatted() + " more, open in Finder")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, open)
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
            MovingIcon(path: path, image: EdgeProbe.variant == 10 ? EdgeProbe.flat(model.icon(for: path)) : model.icon(for: path), hovering: hovering)
                .frame(width: side, height: side)
            Text(model.name(for: path))
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(hovering && labeled ? Film.ink : Film.secondary)
                .lineLimit(1)
                .frame(width: 96, height: 14)
                .opacity(labeled ? 1 : 0)
        }
        // Under the pointer: a rounded fill, nothing grows.
        .background {
            if labeled { Film.shape(Film.Radius.m).fill(Film.hover).opacity(hovering ? 1 : 0).padding(-6) }
        }
        .animation(Film.ease, value: hovering)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture {
            FolderOverlay.shared.close()
            model.open(path: path)
        }
        .onDrag { DraggedApp.begin(path, from: request.source) }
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
            Button("Move Back to the Dock") { LayoutStore.shared.ungroup(path, from: id) }
            Button("Remove from Group") { LayoutStore.shared.edit(id) { $0.paths?.removeAll { $0 == path } } }
        case .folder:
            EmptyView()
        }
        Divider()
        if IconStudio.shared.enabled {
            Button("Customize Icon…") {
                FolderOverlay.shared.close()
                IconPicker.shared.open(path)
            }
            if IconStudio.shared.isCustom(path) {
                Button("Reset Icon") { IconStudio.shared.reset(IconTarget(path: path)) }
            }
        }
        Button("Show in Finder") {
            FolderOverlay.shared.close()
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        }
    }
}
