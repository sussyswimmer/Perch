import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The dock: one bar of tiles, with the Space switcher and the edit controls above it.
struct DockView: View {
    @EnvironmentObject var prefs: Prefs
    @EnvironmentObject var model: DockModel
    @EnvironmentObject var shelf: Shelf
    @EnvironmentObject var media: MediaController
    @ObservedObject private var store = LayoutStore.shared
    @ObservedObject private var ui = DockUI.shared
    @ObservedObject private var drawer = DrawerStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// True while the pointer is over the dock. The Space switcher shows only then.
    @State private var pointerInside = false

    var body: some View {
        let size = model.iconSize(preferred: prefs.iconSize, spacing: prefs.spacing)
        let tiles = store.visibleTiles(editing: ui.editing, playing: media.now != nil)
        stack(tiles: tiles, size: size)
            // The strip sits in the room above the bar and takes the bar's width.
            .padding(.top, DockMetrics.stripHeight + DockMetrics.stripGap)
            .overlay(alignment: .top) { strip }
            .onHoverAlways { pointerInside = $0 }
            .environment(\.tile, TileStyle(h: size, look: store.look))
            .foregroundStyle(prefs.foreground)
            .animation(Motion.smooth, value: model.items)
            .animation(reduceMotion ? nil : Motion.smooth, value: tiles)
            .animation(.easeOut(duration: 0.15), value: ui.editing)
            .padding(.horizontal, 24)
            .padding(.top, max(0, DockMetrics.headroom(iconSize: size) - DockMetrics.stripHeight - DockMetrics.stripGap))
            .padding(.bottom, prefs.bottomGap)
    }

    /// The bar, and the drawer above it when it is open, as wide as the bar.
    private func stack(tiles: [TileSpec], size: CGFloat) -> some View {
        DrawerStack(gap: 6) {
            if drawer.enabled && drawer.open {
                DockDrawer(h: size)
                    .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.offset(y: 14).combined(with: .opacity))
            }
            bar(tiles: tiles, size: size)
        }
    }

    private var strip: some View {
        HStack(spacing: 6) {
            if prefs.showSpaces {
                // Out of the way until the pointer is on the dock.
                SpaceSwitcher()
                    .opacity(pointerInside || ui.editing ? 1 : 0)
                    .animation(Motion.release, value: pointerInside)
            }
            Spacer(minLength: 12)
            if ui.editing {
                pill("Add Widgets", symbol: "plus", filled: false) { Library.shared.show(section: .all) }
                pill("Done", symbol: "checkmark", filled: true) { ui.editing = false }
            }
        }
        .frame(height: DockMetrics.stripHeight)
        .padding(.horizontal, 8)
    }

    private func pill(_ title: String, symbol: String, filled: Bool, action: @escaping () -> Void) -> some View {
        let accent = Color(hex: store.look.accentHex)
        return Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 9, weight: .heavy))
                Text(title).font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(filled ? (accent.luminance > 0.55 ? Color.black : Color.white) : Color.white)
            .padding(.horizontal, 9)
            .frame(height: 21)
            .background(filled ? accent : Color.black.opacity(0.52), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(filled ? 0 : 0.18), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .transition(.opacity)
    }

    private func bar(tiles: [TileSpec], size: CGFloat) -> some View {
        let lastApp = tiles.last { $0.kind == .app }?.id
        return HStack(spacing: prefs.spacing) {
            if drawer.enabled { DrawerButton(size: size) }
            if tiles.isEmpty {
                Text("Right-click here to add widgets")
                    .font(.system(size: 12, weight: .medium))
                    .opacity(0.7)
                    .padding(.horizontal, 8)
                    .frame(height: size)
            }
            ForEach(tiles) { tile in
                Group {
                    if tile.kind == .apps {
                        appsRow(size: size)
                    } else {
                        TileContent(spec: tile).contextMenu { TileMenu(spec: tile) }
                    }
                }
                .modifier(TileEditing(spec: tile, h: size))
                .transition(.scale(scale: 0.86).combined(with: .opacity))
                // Open apps that are not in the dock follow the last app, as in the system Dock.
                if tile.id == lastApp { openApps(size: size) }
            }
            if lastApp == nil { openApps(size: size) }
        }
        .dockSurface()
        .contextMenu {
            Button(ui.editing ? "Done Editing" : "Edit Dock") { ui.editing.toggle() }
            Button("Add Widgets…") { Library.shared.show(section: .all) }
            Button("Presets…") { Library.shared.show(section: .presets) }
            Divider()
            Button("Add App…") { AppDelegate.shared?.showSettings(pane: .layout) }
            if !model.unpinnedRunning.isEmpty {
                Menu("Add Open App") {
                    ForEach(model.unpinnedRunning) { item in
                        Button(model.name(for: item.path)) { store.keepApp(item.path) }
                    }
                }
            }
            Button("Add Spacer") { store.addSpacer(after: nil) }
            Button("Add Link…") {
                for link in TilePrompt.details(for: .link) { store.add(.link, path: link.path, label: link.label) }
            }
            Button("Perch Settings…") { AppDelegate.shared?.showSettings() }
            Divider()
            Button("Quit Perch") { NSApp.terminate(nil) }
        }
        .onDrop(of: [.fileURL, .url], isTargeted: nil) { providers in
            loadURLs(providers) { url in
                if !url.isFileURL {
                    // An address dragged from a browser becomes a link tile.
                    if !store.tiles.contains(where: { $0.kind == .link && $0.path == url.absoluteString }) {
                        store.add(.link, path: url.absoluteString)
                    }
                } else if url.pathExtension == "app" {
                    store.keepApp(url.path)
                } else if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    // A folder from Finder becomes a folder tile.
                    if !store.tiles.contains(where: { $0.kind == .folder && $0.path == url.path }) {
                        store.add(.folder, path: url.path)
                    }
                } else if store.has(.shelf) {
                    shelf.add(url)
                }
            }
            return true
        }
    }

    /// Open apps that are not in the dock, behind a thin line. Only without an Active Apps tile,
    /// which holds them otherwise.
    @ViewBuilder
    private func openApps(size: CGFloat) -> some View {
        let open = model.looseRunning
        if !open.isEmpty {
            DockDivider(size: size)
            ForEach(open) { item in AppTile(item: item, size: size) }
        }
    }

    /// The row of pinned apps of layouts saved before 0.6: bare icons in a row, one tile as far as
    /// the layout is concerned. Saved layouts are turned into app tiles when they are read.
    private func appsRow(size: CGFloat) -> some View {
        HStack(spacing: prefs.spacing) {
            if model.items.isEmpty {
                Text("Drop an app here")
                    .font(.system(size: 12, weight: .medium))
                    .opacity(0.7)
                    .frame(width: DockModel.emptyAppsWidth, height: size)
            }
            ForEach(model.items) { item in
                switch item.kind {
                case .app: AppTile(item: item, size: size)
                case .spacer: SpacerTile(item: item, size: size)
                case .divider: DockDivider(size: size)
                }
            }
        }
    }
}

extension View {
    /// The padded dock background.
    func dockSurface() -> some View {
        padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 11)
            .background(BarSurface(look: LayoutStore.shared.look))
    }
}

/// Draws app icons in one color, the accent, when that style is on.
struct IconTint: ViewModifier {
    @ObservedObject private var prefs = Prefs.shared

    func body(content: Content) -> some View {
        if prefs.tintIcons {
            content.saturation(0).contrast(1.15).colorMultiply(prefs.accent)
        } else {
            content
        }
    }
}

/// The bar's background: blur, tint and a hairline that is brighter along the top edge.
struct BarSurface: View {
    let look: Look
    var radius: CGFloat?
    /// True where there is no desktop behind the bar to blur.
    var preview = false
    var shadow = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius ?? CGFloat(look.radius), style: .continuous)
        ZStack {
            if look.blur {
                if preview {
                    shape.fill(Color.black.opacity(0.3))
                } else if Glass.usable {
                    Glass(radius: radius ?? CGFloat(look.radius))
                } else {
                    VisualEffect(material: .hudWindow).clipShape(shape)
                }
            }
            if let name = look.barImage, let image = BarPicture.image(name) {
                Color.clear
                    .overlay { Image(nsImage: image).resizable().aspectRatio(contentMode: .fill) }
                    .clipShape(shape)
            }
            shape.fill(Color(hex: look.barHex).opacity(look.barOpacity))
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(min(1, look.border * 1.5)), Color.white.opacity(look.border * 0.45)],
                    startPoint: .top, endPoint: .bottom
                ),
                lineWidth: 1
            )
        }
        .shadow(color: .black.opacity(shadow && Prefs.shared.shadow ? 0.28 : 0), radius: 10, y: 3)
    }
}

/// The picture behind the bar. Perch keeps its own copy, so the original can move or go.
@MainActor
enum BarPicture {
    private static let cache = NSCache<NSString, NSImage>()
    private static var folder: URL { LayoutStore.directory.appendingPathComponent("Bar", isDirectory: true) }

    private static var missing = Set<String>()

    static func image(_ name: String) -> NSImage? {
        if let cached = cache.object(forKey: name as NSString) { return cached }
        guard !missing.contains(name) else { return nil }
        guard let image = NSImage(contentsOf: folder.appendingPathComponent(name)) else {
            missing.insert(name)
            return nil
        }
        cache.setObject(image, forKey: name as NSString)
        return image
    }

    /// Copies a picture into Perch's folder and returns its name there.
    static func adopt(_ chosen: URL) -> String? {
        // The file itself, not a link to it, so the copy does not depend on the original.
        let url = chosen.resolvingSymlinksInPath()
        guard NSImage(contentsOf: url) != nil else { return nil }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = UUID().uuidString + "." + (url.pathExtension.isEmpty ? "png" : url.pathExtension)
        guard (try? FileManager.default.copyItem(at: url, to: folder.appendingPathComponent(name))) != nil else { return nil }
        return name
    }

    static func discard(_ name: String) {
        cache.removeObject(forKey: name as NSString)
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
    }
}

extension LayoutStore {
    /// The tiles the bar shows now. The music tile can step aside while nothing plays.
    func visibleTiles(editing: Bool, playing: Bool) -> [TileSpec] {
        guard !editing, !playing, Prefs.shared.mediaHideIdle else { return tiles }
        return tiles.filter { $0.kind != .music }
    }

    /// Moves an app into an app group, or into a new group in the app's place.
    func group(_ path: String, into id: String?) {
        let solo = tiles.first { $0.kind == .app && $0.path == path }?.id
        if let id {
            // A full group takes no more apps, and the app keeps its own tile.
            if let group = spaces.flatMap({ $0.tiles }).first(where: { $0.id == id }),
               let apps = group.paths, apps.count >= 9, !apps.contains(path) { return }
            edit(id) { tile in
                var apps = tile.paths ?? []
                if !apps.contains(path) { apps.append(path) }
                tile.paths = apps
            }
            if let solo { remove(solo) }
        } else {
            update { space in
                let made = TileSpec(.appGroup, paths: [path])
                if let solo, let at = space.tiles.firstIndex(where: { $0.id == solo }) {
                    space.tiles[at] = made
                } else {
                    let at = space.tiles.firstIndex { $0.kind == .apps }.map { $0 + 1 } ?? space.tiles.count
                    space.tiles.insert(made, at: at)
                }
            }
        }
        DockModel.shared.unpin(path)
    }

    func groupName(_ group: TileSpec) -> String {
        if let label = group.label { return label }
        let names = (group.paths ?? []).prefix(2).map { DockModel.shared.name(for: $0) }
        return names.isEmpty ? "Empty Group" : names.joined(separator: ", ") + ((group.paths?.count ?? 0) > 2 ? "…" : "")
    }
}

struct DockDivider: View {
    let size: CGFloat
    @EnvironmentObject var prefs: Prefs

    var body: some View {
        RoundedRectangle(cornerRadius: 1)
            .fill(prefs.foreground.opacity(0.25))
            .frame(width: 1.5, height: size * 0.72)
            .padding(.horizontal, 2)
    }
}

struct SpacerTile: View {
    let item: DockItem
    let size: CGFloat
    @EnvironmentObject var model: DockModel
    @EnvironmentObject var prefs: Prefs

    var body: some View {
        ZStack {
            Color.clear
            if item.spacer == .line {
                RoundedRectangle(cornerRadius: 1)
                    .fill(prefs.foreground.opacity(0.25))
                    .frame(width: 1.5, height: size * 0.72)
            }
        }
        .frame(width: item.spacer.width(iconSize: size), height: size)
        .contentShape(Rectangle())
        .accessibilityLabel("Spacer")
        .contextMenu {
            Picker("Spacer Size", selection: Binding(
                get: { item.spacer },
                set: { style in _ = model.setSpacerStyle(item.id, style) }
            )) {
                ForEach(SpacerStyle.allCases) { style in
                    Text(style.title).tag(style)
                }
            }
            .pickerStyle(.inline)
            Divider()
            Button("Move Left") { model.move(item.id, by: -1) }
            Button("Move Right") { model.move(item.id, by: 1) }
            Button("Remove Spacer") { model.unpin(item.id) }
        }
        .modifier(DockDrag(item: item, size: size))
    }
}

/// Drag to reorder. The tile follows the pointer, its neighbors step aside as it passes them,
/// and letting go well above the dock removes it.
struct DockDrag: ViewModifier {
    let item: DockItem
    let size: CGFloat
    /// Keeps the tile above its neighbors while it is not being dragged (a magnified icon).
    var raised = false
    var onBegin: () -> Void = {}
    @EnvironmentObject private var model: DockModel
    @EnvironmentObject private var prefs: Prefs
    /// How far the pointer has moved. Follows the pointer exactly, so it is never animated.
    @State private var pointer: CGFloat = 0
    /// How far the tile's own slot has moved through swaps. Animated together with the swap,
    /// so the two cancel out and the tile stays under the pointer.
    @State private var consumed: CGFloat = 0
    @State private var removing = false

    static let settle = Animation.spring(response: 0.3, dampingFraction: 0.85)

    func body(content: Content) -> some View {
        let dragging = model.draggingID == item.id
        content
            .opacity(removing ? 0.4 : 1)
            .scaleEffect(dragging ? 1.08 : 1)
            .overlay(alignment: .top) {
                if removing {
                    Text("Remove")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.78), in: Capsule())
                        .fixedSize()
                        .offset(y: -30)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .offset(x: -consumed)
            .offset(x: pointer, y: dragging ? -6 : 0)
            .zIndex(dragging ? 2 : raised ? 1 : 0)
            .animation(.easeOut(duration: 0.14), value: dragging)
            .animation(.easeOut(duration: 0.12), value: removing)
            .gesture(drag)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { value in
                guard item.pinned else { return }
                if model.draggingID != item.id {
                    model.draggingID = item.id
                    onBegin()
                }
                pointer = value.translation.width
                removing = -value.translation.height > size * 1.5
                // A fast drag can pass more than one neighbor between two events.
                for _ in 0..<4 {
                    let offset = pointer - consumed
                    var step: CGFloat = 0
                    withAnimation(Self.settle) {
                        step = model.reorderStep(item.id, offset: offset, iconSize: size, spacing: prefs.spacing)
                        consumed += step
                    }
                    if step == 0 { break }
                }
            }
            .onEnded { _ in
                guard model.draggingID == item.id else { return }
                let remove = removing
                withAnimation(Self.settle) {
                    pointer = 0
                    consumed = 0
                    removing = false
                }
                model.draggingID = nil
                if remove { model.unpin(item.id) }
            }
    }
}

struct AppTile: View {
    let item: DockItem
    let size: CGFloat
    @EnvironmentObject var prefs: Prefs
    @EnvironmentObject var model: DockModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    @State private var bounce = false
    @State private var hops = 0
    @State private var frame: CGRect = .zero

    var body: some View {
        let running = model.isRunning(item)
        let launching = model.launching.contains(item.id)
        let scale = hovering && prefs.magnify ? prefs.magnifyScale : 1

        Image(nsImage: model.icon(for: item.path))
            .resizable()
            .interpolation(.high)
            .modifier(IconTint())
            .frame(width: size, height: size)
            .scaleEffect(scale, anchor: .bottom)
            // With Reduce Motion on, a launching app fades in and out instead of bouncing.
            .offset(y: bounce && !reduceMotion ? -size * 0.28 : 0)
            .opacity(bounce && reduceMotion ? 0.45 : 1)
            // A click answers with one quick hop: up fast, then a springy landing.
            .phaseAnimator([false, true], trigger: hops) { icon, up in
                icon.offset(y: up && !reduceMotion ? -size * 0.22 : 0)
            } animation: { up in
                up ? Motion.press : Motion.release
            }
            .animation(reduceMotion ? nil : Motion.release, value: hovering)
            .frame(width: size, height: size)
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { frame = g.frame(in: .global) }
                    .onChange(of: g.frame(in: .global)) { _, new in frame = new }
            })
            .onHoverAlways { hoverChanged($0) }
            .overlay(alignment: .top) {
                if hovering && !(prefs.previews && running) {
                    Text(model.name(for: item.path))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.78), in: Capsule())
                        .fixedSize()
                        .offset(y: -(size * (scale - 1)) - 30)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .overlay(alignment: .bottom) {
                if prefs.indicators && running {
                    Circle()
                        .fill(prefs.foreground.opacity(model.isFrontmost(item) ? 0.95 : 0.55))
                        .frame(width: 4, height: 4)
                        .offset(y: 7)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                hops += 1
                model.open(item)
            }
            .accessibilityLabel(model.name(for: item.path))
            .accessibilityAddTraits(.isButton)
            .onDrop(of: [.fileURL], delegate: TileDrop(item: item, model: model))
            .contextMenu { menu(running: running) }
            .modifier(DockDrag(item: item, size: size, raised: hovering) {
                // The pointer stays on the icon during a drag, so end the hover state here.
                hovering = false
                PreviewController.shared.close()
            })
            .onDisappear {
                if hovering { PreviewController.shared.iconExited(id: item.id) }
            }
            .onChange(of: launching) { _, now in
                if now {
                    withAnimation(.easeInOut(duration: reduceMotion ? 0.6 : 0.34).repeatForever(autoreverses: true)) {
                        bounce = true
                    }
                } else {
                    withAnimation(.easeOut(duration: 0.2)) { bounce = false }
                }
            }
    }

    @ViewBuilder
    private func menu(running: Bool) -> some View {
        Button(running ? "Show" : "Open") { model.open(item) }
        if running {
            Button("Hide") { model.hide(item) }
            Button("Quit") { model.quit(item) }
        }
        Divider()
        if item.pinned {
            Button("Move Left") { model.move(item.id, by: -1) }
            Button("Move Right") { model.move(item.id, by: 1) }
            Menu("Add Spacer After") {
                ForEach(SpacerStyle.allCases) { style in
                    Button(style.title) { model.addSpacer(after: item.id, style: style) }
                }
            }
            Menu("Move to Group") {
                Button("New Group") { LayoutStore.shared.group(item.path, into: nil) }
                ForEach(LayoutStore.shared.tiles.filter { $0.kind == .appGroup }) { group in
                    Button(LayoutStore.shared.groupName(group)) { LayoutStore.shared.group(item.path, into: group.id) }
                }
            }
            Button("Remove from Dock") { model.unpin(item.id) }
        } else {
            Button("Keep in Dock") { LayoutStore.shared.keepApp(item.path) }
        }
        Divider()
        if IconStudio.shared.enabled {
            Button("Customize Icon…") { IconPicker.shared.open(item.path) }
            if IconStudio.shared.isCustom(item.path) {
                Button("Reset Icon") { IconStudio.shared.reset(IconTarget(path: item.path)) }
            }
        }
        Button("Show in Finder") { model.revealInFinder(item) }
    }

    private func hoverChanged(_ inside: Bool) {
        // Icons the pointer crosses during a drag stay as they are.
        if inside, model.draggingID != nil { return }
        hovering = inside
        DockExtras.hover(item, inside)
        let previews = PreviewController.shared
        guard inside else {
            previews.iconExited(id: item.id)
            return
        }
        let panelFrame = DockController.shared.panel.frame
        let lift = prefs.magnify ? size * (prefs.magnifyScale - 1) : 0
        let anchor = CGPoint(
            x: panelFrame.minX + frame.midX,
            y: panelFrame.maxY - frame.minY + lift + 10
        )
        previews.iconEntered(
            id: item.id,
            app: model.runningApp(for: item),
            name: model.name(for: item.path),
            icon: model.icon(for: item.path),
            anchor: anchor
        )
    }
}

/// Opens files dragged from Finder with the app they are dropped on.
struct TileDrop: DropDelegate {
    let item: DockItem
    let model: DockModel

    func validateDrop(info: DropInfo) -> Bool { item.kind == .app }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .copy)
    }

    func performDrop(info: DropInfo) -> Bool {
        guard item.kind == .app else { return false }
        let target = item
        let model = model
        loadURLs(info.itemProviders(for: [.fileURL])) { url in
            model.open(files: [url], with: target)
        }
        return true
    }
}
