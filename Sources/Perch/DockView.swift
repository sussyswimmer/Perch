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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// True while the pointer is over the dock. The Space switcher shows only then.
    @State private var pointerInside = false
    @State private var room: CGFloat = 0
    @ObservedObject private var cards = HoverCards.shared
    @State private var cardHost = CardHost(
        window: { DockController.shared.panel },
        screen: { NSScreen.screens.first?.frame ?? .zero }
    )

    var body: some View {
        let size = model.iconSize(preferred: prefs.iconSize, spacing: prefs.spacing)
        let tiles = store.visibleTiles(editing: ui.editing, playing: media.now != nil)
        // Too many tiles for the display reach past it on both sides, its window does not.
        let window = min(room, NSScreen.screens.first?.frame.width ?? room)
        var style = TileStyle(h: size, look: store.look, room: window)
        if prefs.showSpaces { style.numbersEnd = DockMetrics.numbersEnd(spaces: store.spaces.count) }
        return bar(tiles: tiles, size: size)
            // The strip sits in the room above the bar and takes the bar's width.
            .padding(.top, DockMetrics.stripHeight + DockMetrics.stripGap)
            .overlay(alignment: .top) { strip }
            .onHoverAlways { pointerInside = $0 }
            .environment(\.tile, style)
            .foregroundStyle(prefs.foreground)
            .animation(Motion.smooth, value: model.items)
            .animation(reduceMotion ? nil : Motion.smooth, value: tiles)
            .animation(.easeOut(duration: 0.15), value: ui.editing)
            .padding(.horizontal, 24)
            .padding(.top, max(0, DockMetrics.headroom(iconSize: size) - DockMetrics.stripHeight - DockMetrics.stripGap))
            .padding(.bottom, prefs.bottomGap)
            .tellsWidth($room)
    }

    private var strip: some View {
        HStack(spacing: 6) {
            if prefs.showSpaces {
                // Out of the way until the pointer is on the dock.
                SpaceSwitcher()
                    // A card grows where the switcher stands, so it steps aside for one.
                    .opacity(pointerInside && !cards.open || ui.editing ? 1 : 0)
                    .animation(Motion.release, value: pointerInside && !cards.open)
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

    /// The film's buttons, on the graphite ground so they read over any wallpaper: Done is the ink
    /// block, Add Widgets the hairline box.
    private func pill(_ title: String, symbol: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 9, weight: .heavy))
                Text(title).font(.system(size: 11, weight: .semibold))
            }
        }
        .buttonStyle(FilmButtonStyle(kind: filled ? .primary : .secondary, height: 21))
        .background(Film.ground, in: Film.shape(Film.Radius.s))
        .transition(.opacity)
    }

    private func bar(tiles: [TileSpec], size: CGFloat) -> some View {
        let lastApp = tiles.last { $0.kind == .app }?.id
        return HStack(spacing: prefs.spacing) {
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
                .modifier(HoverCardTile(spec: tile, look: store.look, host: cardHost))
                .modifier(TileEditing(spec: tile, h: size))
                .transition(.opacity)
                // Open apps that are not in the dock follow the last app, as in the system Dock.
                if tile.id == lastApp { openApps(size: size) }
            }
            if lastApp == nil { openApps(size: size) }
        }
        .dockSurface(size)
        .modifier(CardBar(host: cardHost, radius: CGFloat(store.look.radius) * size / 56))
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
            if DraggedApp.land() { return true }
            loadURLs(providers) { url in
                if !url.isFileURL {
                    // An address dragged from a browser becomes a link tile, unless no link tile opens it.
                    if LinkIcons.refusal(url.absoluteString) != nil {
                        NoticeCenter.shared.post(.info(symbol: "link", title: "Not added to the dock", detail: "A link does not open this address"), hold: 4)
                    } else if !store.tiles.contains(where: { $0.kind == .link && $0.path == url.absoluteString }) {
                        store.add(.link, path: url.absoluteString)
                    }
                } else if url.pathExtension == "app" {
                    store.placeApp(url.path)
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
    /// The padded dock background, for tiles of a given height.
    func dockSurface(_ h: CGFloat) -> some View {
        let look = LayoutStore.shared.look
        return padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 11)
            .background(BarSurface(look: look, radius: CGFloat(look.radius) * h / 56))
    }
}

/// The bar's background: a solid rounded pane of the look's color (graphite, the light ground, or
/// a color that deepens toward its foot) with a 1 px hairline edge. No blur, no glass, no shadow, no picture.
struct BarSurface: View {
    let look: Look
    /// The corner of the bar. Nil takes the look's own, which is drawn for tiles 56 pt tall.
    var radius: CGFloat?
    var preview = false
    /// Kept for callers; the film draws no shadows.
    var shadow = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: max(0, radius ?? CGFloat(look.radius)), style: .continuous)
        ZStack {
            // Solid, whatever an older layout saved for its opacity or picture.
            shape.fill(LinearGradient(colors: look.barColors, startPoint: .top, endPoint: .bottom))
            shape.strokeBorder(look.barEdge, lineWidth: 1)
        }
    }
}

extension Look {
    /// The bar from its top edge to its foot, as it is drawn.
    var barColors: [Color] {
        guard vivid == true else {
            let ground = Color(hex: barHex).greyed
            return [ground, ground]
        }
        return [Color(hex: barHex), Color(hex: barHex2 ?? barHex)]
    }

    var barEdge: Color {
        (barColors[0].luminance > 0.5 ? Color.black : Color.white).opacity(min(max(border, 0), 0.4))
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
        Rectangle()
            .fill(prefs.foreground.opacity(0.25))
            .frame(width: 1, height: size * 0.72)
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
                Rectangle()
                    .fill(prefs.foreground.opacity(0.25))
                    .frame(width: 1, height: size * 0.72)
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

    /// Settles without overshoot.
    static let settle = Animation.spring(response: 0.3, dampingFraction: 0.9)

    func body(content: Content) -> some View {
        let dragging = model.draggingID == item.id
        content
            .opacity(removing ? 0.4 : 1)
            .overlay(alignment: .top) {
                if removing { NameBubble(text: "Remove").offset(y: -30) }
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

        MovingIcon(path: item.path, image: model.icon(for: item.path), hovering: hovering)
            .frame(width: size, height: size)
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
            .frame(width: size, height: size)
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { frame = g.frame(in: .global) }
                    .onChange(of: g.frame(in: .global)) { _, new in frame = new }
            })
            .onHoverAlways { hoverChanged($0) }
            .overlay(alignment: .top) {
                if hovering && !(prefs.previews && running) {
                    TileName(text: model.name(for: item.path), lift: size * (scale - 1))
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
                withAnimation(reduceMotion ? nil : Film.ease) { bounce = now }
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
        let panelFrame = DockController.shared.place
        let lift = prefs.magnify ? size * (prefs.magnifyScale - 1) : 0
        let anchor = CGPoint(
            x: panelFrame.minX + frame.midX,
            y: panelFrame.maxY - frame.minY + DockMetrics.previewFoot(lift: lift)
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
        if MainActor.assumeIsolated({ DraggedApp.land() }) { return true }
        let target = item
        let model = model
        // As after a click on a file in an open folder: the app that opens it is in front, with the keys.
        MainActor.assumeIsolated { FolderOverlay.shared.close() }
        loadURLs(info.itemProviders(for: [.fileURL])) { url in
            model.open(files: [url], with: target)
        }
        return true
    }
}
