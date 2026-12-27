import AppKit
import SwiftUI
import UniformTypeIdentifiers

// Tiles that stand on their own in the bar: one app, a gap, a link. They go anywhere among the
// widgets. Apps and gaps are added and arranged in Settings, Apps.

/// Asks for what a new tile needs before it can be added: a folder, apps, or an address.
@MainActor
enum TilePrompt {
    /// One entry per tile to add. Empty when the user cancelled.
    static func details(for kind: TileKind) -> [(path: String?, label: String?)] {
        switch kind {
        case .folder:
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.prompt = "Add Folder"
            NSApp.activate(ignoringOtherApps: true)
            return panel.runModal() == .OK ? panel.urls.map { ($0.path, nil) } : []
        case .app:
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.application]
            panel.allowsMultipleSelection = true
            panel.directoryURL = URL(fileURLWithPath: "/Applications")
            panel.prompt = "Add"
            panel.message = "Choose one or more apps"
            NSApp.activate(ignoringOtherApps: true)
            return panel.runModal() == .OK ? panel.urls.map { ($0.path, nil) } : []
        case .link:
            guard let link = askLink(name: "", address: "") else { return [] }
            return [(link.address, link.name)]
        default:
            return [(nil, nil)]
        }
    }

    /// A small dialog with a name and an address.
    static func askLink(name: String, address: String) -> (name: String?, address: String)? {
        let alert = NSAlert()
        alert.messageText = address.isEmpty ? "New link" : "Edit link"
        alert.informativeText = "The address opens in your browser, or in the app it belongs to, with one click. The name is optional."
        let addressField = NSTextField(frame: NSRect(x: 0, y: 30, width: 300, height: 24))
        addressField.placeholderString = "example.com/page"
        addressField.stringValue = address
        let nameField = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        nameField.placeholderString = "Name"
        nameField.stringValue = name
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 54))
        box.addSubview(addressField)
        box.addSubview(nameField)
        alert.accessoryView = box
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = addressField
        NotchController.shared.collapseAll()
        NSApp.activate(ignoringOtherApps: true)
        while alert.runModal() == .alertFirstButtonReturn {
            let typed = addressField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            // An address a tile would not open is said here, and what was typed stays to be put right.
            if let reason = LinkIcons.refusal(typed) {
                alert.informativeText = reason
                continue
            }
            let label = nameField.stringValue.trimmingCharacters(in: .whitespaces)
            return (label.isEmpty ? nil : label, typed)
        }
        return nil
    }
}

extension SpacerStyle {
    /// The size and label of a spacer tile in this style.
    var tileShape: (size: TileSize, label: String?) {
        switch self {
        case .small: return (.compact, nil)
        case .medium: return (.medium, nil)
        case .large: return (.wide, nil)
        case .line: return (.compact, "line")
        }
    }

    init(tile: TileSpec) {
        if tile.label == "line" {
            self = .line
        } else {
            self = tile.size == .compact ? .small : tile.size == .wide ? .large : .medium
        }
    }
}

extension TileSpec {
    mutating func setSpacerStyle(_ style: SpacerStyle) {
        size = style.tileShape.size
        label = style.tileShape.label
    }
}

extension LayoutStore {
    /// Apps and gaps as tiles of their own, in the order given: app paths, and the spacer entries
    /// of the old row of pinned apps.
    static func soloTiles(_ entries: [String]) -> [TileSpec] {
        entries.map { entry in
            guard let style = DockModel.spacerStyle(of: entry) else { return TileSpec(.app, path: entry) }
            var tile = TileSpec(.spacer)
            tile.setSpacerStyle(style)
            return tile
        }
    }

    /// True when two paths are the same app: the same path, or the same bundle id.
    private static func same(_ a: String, _ b: String) -> Bool {
        guard a != b else { return true }
        let model = DockModel.shared
        guard let id = model.bundleID(for: a) else { return false }
        return model.bundleID(for: b) == id
    }

    /// The tile of an app in the current Space or in another one, found by its path or its bundle id.
    func appTile(for path: String, in other: DockSpace? = nil) -> TileSpec? {
        (other ?? space).tiles.first { $0.kind == .app && $0.path.map { Self.same($0, path) } == true }
    }

    /// True when the app has a tile of its own or is in an app group of the current Space.
    func hasApp(_ path: String) -> Bool {
        appTile(for: path) != nil
            || tiles.contains { $0.kind == .appGroup && ($0.paths ?? []).contains { Self.same($0, path) } }
    }

    /// Adds an app to the dock as a tile of its own, after the other apps, unless it is there already.
    func keepApp(_ path: String) {
        if !hasApp(path) { placeApp(path) }
    }

    /// Takes an app out of the dock: its own tile, and its place in any app group.
    func removeApp(_ path: String) {
        update { space in
            space.tiles.removeAll { $0.kind == .app && $0.path.map { Self.same($0, path) } == true }
            for index in space.tiles.indices where space.tiles[index].kind == .appGroup {
                space.tiles[index].paths?.removeAll { Self.same($0, path) }
            }
        }
    }

    /// Adds a gap after a tile, or after the last app. Returns the new tile's id.
    @discardableResult
    func addSpacer(after id: String?, style: SpacerStyle = .medium) -> String? {
        var spec = TileSpec(.spacer)
        spec.setSpacerStyle(style)
        if let id, tiles.contains(where: { $0.id == id }) {
            update { space in
                guard let at = space.tiles.firstIndex(where: { $0.id == id }) else { return }
                space.tiles.insert(spec, at: at + 1)
            }
            return spec.id
        }
        return add(.spacer, size: spec.size, label: spec.label)?.id
    }

    /// Reorders the apps and gaps among themselves, as the list in Settings shows them. The
    /// widgets between them keep their places.
    func moveAppTiles(fromOffsets source: IndexSet, toOffset destination: Int) {
        update { space in
            let slots = space.tiles.indices.filter { TileKind.appsAndGaps.contains(space.tiles[$0].kind) }
            var order = slots.map { space.tiles[$0] }
            order.move(fromOffsets: source, toOffset: destination)
            for (slot, tile) in zip(slots, order) { space.tiles[slot] = tile }
        }
    }

    /// Puts the apps of the system Dock in place of the apps and gaps of this Space.
    func copySystemDockApps() {
        let made = Self.soloTiles(DockModel.importSystemDock())
        update { space in
            let utilities: Set<TileKind> = [.activeApps, .downloads, .shelf, .shortcuts, .trash]
            let at = space.tiles.firstIndex { TileKind.appsAndGaps.contains($0.kind) }
                ?? space.tiles.firstIndex { utilities.contains($0.kind) }
                ?? space.tiles.count
            space.tiles.removeAll { TileKind.appsAndGaps.contains($0.kind) }
            space.tiles.insert(contentsOf: made, at: min(at, space.tiles.count))
        }
    }
}

/// An app on its way out of an app group or out of Active Apps. What is dragged there is its place in
/// the dock, not the app on the disk: let go on the Trash it only leaves its group, and on the bar it
/// gets a tile. The drag carries the app's file all the same, for other apps to take.
@MainActor
struct DraggedApp {
    let path: String
    /// The group it is in. Nil for Active Apps, which only shows what is open.
    let group: String?
    /// Which press of the mouse button the drag began with, and which content of the drag pasteboard it is.
    private let press: UInt32
    private var board: Int?

    private static var last: DraggedApp?

    /// Notes where the drag begins, and gives what it carries.
    static func begin(_ path: String, from source: FolderOverlay.Source) -> NSItemProvider {
        var group: String?
        if case .group(let id) = source { group = id }
        last = DraggedApp(path: path, group: group, press: presses)
        FolderOverlay.shared.dragBegan()
        // The pasteboard is filled once this has returned.
        DispatchQueue.main.async { MainActor.assumeIsolated { last?.board = NSPasteboard(name: .drag).changeCount } }
        return NSItemProvider(object: URL(fileURLWithPath: path) as NSURL)
    }

    /// The app that is let go now, when its drag began in Perch. A drag is one press of the button and
    /// fills the pasteboard once, so one that left Perch and came back still counts, and one from Finder,
    /// even of the same app, never does. Either will do: a click right after the drag is a press more.
    static var current: DraggedApp? {
        guard let last else { return nil }
        // A count of nought means macOS gives none, and says nothing about the drag.
        let held = last.press > 0 && last.press == presses
        return held || last.board == NSPasteboard(name: .drag).changeCount ? last : nil
    }

    /// How often the button went down since the Mac started, by the count of macOS.
    private static var presses: UInt32 {
        CGEventSource.counterForEventType(.combinedSessionState, eventType: .leftMouseDown)
    }

    /// Takes the app that is let go now out of its group and gives it a tile, after the one given or
    /// after the other apps. False when the drag began somewhere else.
    static func land(after tile: String? = nil) -> Bool {
        guard let app = current else { return false }
        app.leave()
        LayoutStore.shared.placeApp(app.path, after: tile)
        return true
    }

    /// Takes the app out of its group. False when it is in none.
    @discardableResult
    func leave() -> Bool {
        FolderOverlay.dropped()
        guard let group else { return false }
        LayoutStore.shared.edit(group) { $0.paths?.removeAll { $0 == path } }
        return true
    }
}

/// The bar of a display that is not the main one takes an app out of a group or out of Active Apps,
/// and nothing from Finder.
private struct DraggedAppDrop: DropDelegate {
    let space: DockSpace

    func validateDrop(info: DropInfo) -> Bool { MainActor.assumeIsolated { DraggedApp.current != nil } }

    func performDrop(info: DropInfo) -> Bool {
        // After the apps there, as on the main display.
        let last = space.tiles.last { $0.kind == .app } ?? space.tiles.last
        return MainActor.assumeIsolated { DraggedApp.land(after: last?.id) }
    }
}

extension View {
    func takesDraggedApp(into space: DockSpace) -> some View {
        onDrop(of: [.fileURL], delegate: DraggedAppDrop(space: space))
    }
}

/// The apps on this Mac, for the list in Settings, Apps.
@MainActor
final class InstalledApps: ObservableObject {
    static let shared = InstalledApps()

    struct Entry: Identifiable, Hashable {
        let path: String
        let name: String
        var id: String { path }
    }

    @Published private(set) var apps: [Entry] = []
    private(set) var loading = false
    private var loaded: Date?

    private init() {}

    /// Reads the app folders, again once the list is more than a minute old.
    func load() {
        guard !loading, loaded.map({ Date().timeIntervalSince($0) > 60 }) ?? true else { return }
        loading = true
        Task.detached(priority: .userInitiated) {
            let found = InstalledApps.scan()
            await MainActor.run {
                let list = InstalledApps.shared
                list.apps = found
                list.loading = false
                list.loaded = Date()
            }
        }
    }

    func matching(_ query: String) -> [Entry] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return apps }
        return apps.filter { $0.name.localizedCaseInsensitiveContains(text) }
    }

    nonisolated private static func scan() -> [Entry] {
        let manager = FileManager.default
        var folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities", "/Applications/Utilities", NSHomeDirectory() + "/Applications", "/System/Library/CoreServices/Applications"]
        // One level down, for the folders some apps install into.
        for name in (try? manager.contentsOfDirectory(atPath: "/Applications")) ?? [] where !name.hasSuffix(".app") && !name.hasPrefix(".") {
            folders.append("/Applications/" + name)
        }
        var out: [Entry] = []
        var seen = Set<String>()
        func add(_ path: String) {
            guard seen.insert(path).inserted else { return }
            let name = manager.displayName(atPath: path)
            out.append(Entry(path: path, name: name.hasSuffix(".app") ? String(name.dropLast(4)) : name))
        }
        for folder in folders {
            for name in (try? manager.contentsOfDirectory(atPath: folder)) ?? [] where name.hasSuffix(".app") { add(folder + "/" + name) }
        }
        add("/System/Library/CoreServices/Finder.app")
        return out.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

// MARK: One app

/// An app in the dock. It acts like an icon of the system Dock: a click opens the app, it bounces
/// while the app starts, shows the app's windows under the pointer, and can be dragged to a new
/// place or up and off the bar (TileEditing).
struct SoloAppTile: View {
    let spec: TileSpec
    @ObservedObject private var model = DockModel.shared
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var ui = DockUI.shared
    @Environment(\.tile) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    @State private var previewing = false
    @State private var bounce = false
    @State private var hops = 0
    @State private var frame: CGRect = .zero

    var body: some View {
        if let path = spec.path {
            icon(path)
        } else {
            TileShell(.compact) {
                VStack(spacing: 2 * t.u) {
                    Image(systemName: "plus").font(.system(size: 12 * t.u, weight: .semibold))
                    Text("Choose app").font(t.text(7.5))
                }
                .foregroundStyle(t.dim)
            }
            .onTapGesture {
                if let first = TilePrompt.details(for: .app).first?.path { LayoutStore.shared.edit(spec.id) { $0.path = first } }
            }
            .contextMenu { TileMenu(spec: spec) }
        }
    }

    private func icon(_ path: String) -> some View {
        let item = DockItem(id: path, kind: .app, path: path, pinned: false)
        let running = model.isRunning(item)
        let launching = model.launching.contains(path)
        let inDock = t.h < 100 && !t.preview
        // Only the dock's own magnification, where it is turned on. Nothing else grows.
        let scale = hovering && !reduceMotion && inDock && prefs.magnify ? prefs.magnifyScale : 1
        return MovingIcon(path: path, image: model.icon(for: path), hovering: hovering)
            .frame(width: t.h, height: t.h)
            .scaleEffect(scale, anchor: .bottom)
            // A launching app rests dimmed until it is up: no bounce, no loop.
            .opacity(bounce ? 0.45 : 1)
            // A click answers with a short dim, in and out, with nothing moving.
            .phaseAnimator([false, true], trigger: hops) { icon, down in
                icon.opacity(down ? 0.6 : 1)
            } animation: { down in
                down ? Motion.press : Motion.release
            }
            .animation(reduceMotion ? nil : Motion.release, value: hovering)
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { frame = g.frame(in: .global) }
                    .onChange(of: g.frame(in: .global)) { _, new in frame = new }
            })
            .overlay(alignment: .top) {
                if hovering && inDock && !previewing && ui.draggingTile == nil {
                    TileName(text: model.name(for: path), lift: t.h * (scale - 1))
                }
            }
            .overlay(alignment: .bottom) {
                if prefs.indicators && running {
                    Circle().fill(t.fg.opacity(model.isFrontmost(item) ? 0.95 : 0.55)).frame(width: 4, height: 4).offset(y: 7)
                }
            }
            .contentShape(Rectangle())
            .onHoverAlways { hoverChanged($0, item: item, inDock: inDock) }
            .onTapGesture {
                hops += 1
                model.open(path: path)
            }
            .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                // An app out of a group is not opened with this one. It gets a tile beside it.
                if DraggedApp.land(after: spec.id) { return true }
                loadURLs(providers) { model.open(files: [$0], with: item) }
                return true
            }
            .contextMenu { menu(path: path, item: item, running: running) }
            .onDisappear {
                if hovering { PreviewController.shared.iconExited(id: item.id) }
            }
            // A tile that appears while its app starts (a Space switch) bounces too.
            .onAppear { setBounce(launching) }
            .onChange(of: launching) { _, now in setBounce(now) }
            .accessibilityLabel(model.name(for: path))
            .accessibilityAddTraits(.isButton)
    }

    private func setBounce(_ on: Bool) {
        guard on != bounce else { return }
        withAnimation(reduceMotion ? nil : Film.ease) { bounce = on }
    }

    @ViewBuilder
    private func menu(path: String, item: DockItem, running: Bool) -> some View {
        let store = LayoutStore.shared
        Button(running ? "Show" : "Open") { model.open(path: path) }
        if running {
            Button("Hide") { model.hide(item) }
            Button("Quit") { model.quit(path: path) }
        }
        Divider()
        if store.tiles.contains(where: { $0.id == spec.id }) {
            Menu("Add Spacer After") {
                ForEach(SpacerStyle.allCases) { style in
                    Button(style.title) { store.addSpacer(after: spec.id, style: style) }
                }
            }
            Menu("Move to Group") {
                Button("New Group") { store.group(path, into: nil) }
                ForEach(store.tiles.filter { $0.kind == .appGroup }) { group in
                    Button(store.groupName(group)) { store.group(path, into: group.id) }
                }
            }
            Divider()
        }
        if IconStudio.shared.enabled {
            Button("Customize Icon…") { IconPicker.shared.open(path) }
            if IconStudio.shared.isCustom(path) {
                Button("Reset Icon") { IconStudio.shared.reset(IconTarget(path: path)) }
            }
        }
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
        Divider()
        TileMenu(spec: spec)
    }

    private func hoverChanged(_ inside: Bool, item: DockItem, inDock: Bool) {
        // Icons the pointer crosses while a tile is dragged stay as they are.
        if inside, ui.draggingTile != nil || model.draggingID != nil { return }
        hovering = inside
        let previews = PreviewController.shared
        guard inside else {
            previews.iconExited(id: item.id)
            previewing = false
            return
        }
        // Window previews open over the main dock, where the icon's place on screen is known. The dock
        // may still be on its way up to the pointer.
        let place = DockController.shared.place
        let mouse = NSEvent.mouseLocation, now = DockController.shared.panel.frame
        ProofTrace.say("BLOCK inDock \(inDock) frame \(now) \(now.contains(mouse)) place \(place) \(place.contains(mouse)) mouse \(mouse)")
        guard inDock, DockController.shared.panel.isVisible, (ProofTrace.old ? now : place).contains(mouse) else { return }
        let lift = prefs.magnify ? t.h * (prefs.magnifyScale - 1) : 0
        previews.iconEntered(
            id: item.id,
            app: model.runningApp(for: item),
            name: model.name(for: item.path),
            icon: model.icon(for: item.path),
            anchor: CGPoint(x: place.minX + frame.midX, y: place.maxY - frame.minY + DockMetrics.previewFoot(lift: lift))
        )
        previewing = prefs.previews && model.isRunning(item)
    }
}

/// The name that floats over an icon while the pointer is on it: white type in a small rounded
/// pane with a hairline edge.
struct NameBubble: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Film.ink)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .filmPane(Film.lifted, radius: Film.Radius.s)
            .fixedSize()
            .allowsHitTesting(false)
            .transition(.opacity)
    }
}

/// The name of a tile of the bar, over the tile. It stands clear of the icon, which may have grown
/// by `lift`, and of the Space numbers, and at the ends of the dock it moves in to stay whole.
struct TileName: View {
    let text: String
    var lift: CGFloat = 0
    @Environment(\.tile) private var t

    var body: some View {
        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        let width = (text as NSString).size(withAttributes: [.font: font]).width + 18
        GeometryReader { g in
            let middle = g.frame(in: .global).midX
            let shift = DockMetrics.nameShift(middle: middle, width: width, room: t.room)
            NameBubble(text: text)
                .frame(width: g.size.width)
                .offset(x: shift, y: -DockMetrics.nameTop(lift: lift, middle: middle + shift, width: width, numbersEnd: t.numbersEnd))
        }
        .allowsHitTesting(false)
        .transition(.opacity)
    }
}

// MARK: A gap

struct SpacerBlock: View {
    let spec: TileSpec
    @ObservedObject private var ui = DockUI.shared
    @ObservedObject private var panel = NotchStore.shared
    @Environment(\.tile) private var t

    var body: some View {
        let editing = ui.editing || panel.editing || t.preview
        ZStack {
            Color.clear
            if spec.label == "line" {
                Rectangle().fill(t.fg.opacity(0.28)).frame(width: 1, height: t.h * 0.72)
            }
            if editing {
                // A gap cannot be seen, so while the bar is being arranged it gets an outline.
                Film.shape(min(t.radius, Film.Radius.s))
                    .strokeBorder(t.fg.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .frame(width: spec.width(t.h), height: t.h)
        .contentShape(Rectangle())
        .contextMenu {
            Button(spec.label == "line" ? "Without a Line" : "With a Line") {
                let line = spec.label == "line"
                LayoutStore.shared.edit(spec.id) { $0.label = line ? nil : "line" }
            }
            Divider()
            TileMenu(spec: spec)
        }
        .accessibilityLabel("Spacer")
    }
}

// MARK: A link

/// The pictures of sites, for link tiles. Each is fetched once from the site itself and kept.
@MainActor
final class LinkIcons: ObservableObject {
    static let shared = LinkIcons()
    @Published private var images: [String: NSImage] = [:]
    private var asked = Set<String>()

    private static var folder: URL { LayoutStore.directory.appendingPathComponent("Links", isDirectory: true) }

    /// Schemes a link tile never opens: they run or mount things, or reach into another machine.
    nonisolated private static let refused: Set<String> = ["file", "ssh", "sftp", "telnet", "vnc", "smb", "afp", "nfs", "ftp", "javascript", "data"]

    /// A typed address as a URL. An address without "://" is a web address: https, or http for
    /// this Mac itself ("localhost:3000"). Nil for an address a link tile must not open.
    nonisolated static func url(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()
        // "file:/etc/hosts" is no web address either; "nas:8080" is.
        let parts = lower.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        if parts.count > 1, refused.contains(String(parts[0])), parts[1].first?.isNumber != true { return nil }
        var made: URL?
        if trimmed.contains("://") || lower.hasPrefix("mailto:") || lower.hasPrefix("tel:") {
            made = URL(string: trimmed)
        } else {
            let local = lower.hasPrefix("localhost") || lower.hasPrefix("127.0.0.1")
            made = URL(string: (local ? "http://" : "https://") + trimmed)
        }
        guard let url = made, let scheme = url.scheme?.lowercased(), !scheme.isEmpty, !refused.contains(scheme) else { return nil }
        if ["http", "https"].contains(scheme), url.host?.isEmpty != false { return nil }
        return url
    }

    /// Why a link tile cannot have an address, for the person who typed it. Nil when it can.
    nonisolated static func refusal(_ text: String) -> String? {
        guard url(text) == nil else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let scheme = trimmed.split(separator: ":", maxSplits: 1).first.map { $0.lowercased() } ?? ""
        if refused.contains(scheme) { return "A link does not open " + scheme + ": addresses. Type a web address, such as example.com/page." }
        return "This is not an address Perch can open. Type a web address, such as example.com/page, or one that opens an app, with :// in it."
    }

    private static func fileName(_ host: String) -> String {
        String(host.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "." || $0 == "-" }) + ".icon"
    }

    func image(for url: URL) -> NSImage? {
        guard let host = url.host, ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        if let known = images[host] { return known }
        guard asked.insert(host).inserted else { return nil }
        let file = Self.folder.appendingPathComponent(Self.fileName(host))
        if let saved = NSImage(contentsOf: file) {
            // Not during a view update: this is called from one.
            DispatchQueue.main.async { MainActor.assumeIsolated { self.images[host] = saved } }
            return saved
        }
        Task {
            for path in ["/apple-touch-icon.png", "/favicon.ico"] {
                guard let source = URL(string: "https://" + host + path) else { continue }
                var request = URLRequest(url: source)
                request.timeoutInterval = 8
                guard let (data, response) = try? await URLSession.shared.data(for: request),
                      (response as? HTTPURLResponse)?.statusCode == 200, data.count < 1_500_000, let image = NSImage(data: data)
                else { continue }
                try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
                try? data.write(to: file, options: .atomic)
                self.images[host] = image
                return
            }
        }
        return nil
    }
}

struct LinkTile: View {
    let spec: TileSpec
    @ObservedObject private var icons = LinkIcons.shared
    @ObservedObject private var prefs = Prefs.shared
    @Environment(\.tile) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    @State private var hops = 0

    private var url: URL? { spec.path.flatMap { LinkIcons.url($0) } }
    private var name: String {
        if let label = spec.label, !label.isEmpty { return label }
        let host = url?.host ?? spec.path ?? "Link"
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    var body: some View {
        let shape = Film.shape(Film.corner(t.h * 0.84))
        let picture = url.flatMap { icons.image(for: $0) }
        let inDock = t.h < 100 && !t.preview
        ZStack {
            if let picture {
                // A large picture fills the tile like an app icon; a small one sits on a plate.
                if picture.size.width >= 96 {
                    Image(nsImage: picture).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                } else {
                    Color.white.opacity(0.92)
                    Image(nsImage: picture).resizable().interpolation(.high).aspectRatio(contentMode: .fit).padding(t.h * 0.2)
                }
            } else {
                t.fill
                if url == nil {
                    Image(systemName: "link.badge.plus").font(.system(size: t.h * 0.34, weight: .medium)).foregroundStyle(t.dim)
                } else {
                    Text(String(name.first { $0.isLetter || $0.isNumber } ?? "#").uppercased())
                        .font(.system(size: t.h * 0.44, weight: .bold))
                        .foregroundStyle(t.fg)
                }
            }
        }
        .frame(width: t.h * 0.84, height: t.h * 0.84)
        .clipShape(shape)
        .overlay(shape.strokeBorder(t.edge, lineWidth: 1))
        .overlay(alignment: .bottomTrailing) {
            // The mark of a link, so it is not taken for an app.
            Image(systemName: "arrow.up.right")
                .font(.system(size: t.h * 0.13, weight: .heavy))
                .foregroundStyle(Film.ink)
                .frame(width: t.h * 0.26, height: t.h * 0.26)
                .background(Film.lifted, in: Circle())
                .overlay(Circle().strokeBorder(Film.hairline, lineWidth: 1))
                .offset(x: t.h * 0.05, y: t.h * 0.05)
        }
        .frame(width: t.h, height: t.h)
        // Only the dock's own magnification, where it is turned on.
        .scaleEffect(hovering && !reduceMotion && inDock && prefs.magnify ? prefs.magnifyScale : 1, anchor: .bottom)
        // A click answers with a short dim, in and out, with nothing moving.
        .phaseAnimator([false, true], trigger: hops) { icon, down in
            icon.opacity(down ? 0.6 : 1)
        } animation: { down in
            down ? Motion.press : Motion.release
        }
        .animation(reduceMotion ? nil : Motion.release, value: hovering)
        .overlay(alignment: .top) {
            if hovering && inDock { TileName(text: name) }
        }
        .contentShape(Rectangle())
        .onHoverAlways { hovering = $0 }
        .onTapGesture(perform: open)
        .contextMenu {
            Button("Open", action: open).disabled(url == nil)
            Button("Edit Link…", action: edit)
            if let url {
                Button("Copy Address") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(url.absoluteString, forType: .string)
                }
            }
            Divider()
            TileMenu(spec: spec)
        }
        .help(url?.absoluteString ?? "Click to set the address")
        .accessibilityLabel("Link: " + name)
        .accessibilityAddTraits(.isButton)
    }

    private func open() {
        guard let url else {
            edit()
            return
        }
        hops += 1
        NSWorkspace.shared.open(url)
        NotchController.shared.collapseAll()
    }

    private func edit() {
        guard let link = TilePrompt.askLink(name: spec.label ?? "", address: spec.path ?? "") else { return }
        LayoutStore.shared.edit(spec.id) { tile in
            tile.path = link.address
            tile.label = link.name
        }
    }
}
