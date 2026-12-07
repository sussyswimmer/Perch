import AppKit
import SwiftUI

// The widget library: every tile that can go in the dock, and ready-made presets.

@MainActor
final class Library: NSObject, NSWindowDelegate {
    static let shared = Library()
    private(set) var window: NSWindow?

    func show(section: LibraryView.Section? = nil) {
        if let section { LibraryRouter.shared.section = section }
        if window == nil {
            let hosting = NSHostingController(rootView: LibraryView())
            hosting.sizingOptions = []
            let window = NSWindow(contentViewController: hosting)
            window.title = "Widget Library"
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            // The film's black ground, as in Settings, so the two windows read as one app.
            window.appearance = NSAppearance(named: .darkAqua)
            window.isOpaque = true
            window.backgroundColor = Film.groundNS
            window.isReleasedWhenClosed = false
            window.setContentSize(CGSize(width: 880, height: 580))
            window.center()
            window.delegate = self
            self.window = window
        }
        // The previews show live readings while the window is open.
        LayoutStore.shared.previewing = true
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        LayoutStore.shared.previewing = false
    }
}

@MainActor
final class LibraryRouter: ObservableObject {
    static let shared = LibraryRouter()
    @Published var section = LibraryView.Section.presets
    private init() {}
}

/// A scaled-down, inert copy of a dock bar: for the settings preview and the preset cards.
struct BarPreview: View {
    let tiles: [TileSpec]
    let look: Look
    let pinned: [String]
    var h: CGFloat = 40
    let maxWidth: CGFloat

    var body: some View {
        let apps = Array(pinned.filter { !$0.hasPrefix(DockModel.spacerPrefix) }.prefix(6))
        let spacing: CGFloat = 6
        // The width the row takes at full size, to fit it into the room there is.
        let pieces = tiles.reduce(into: (width: CGFloat(0), count: 0)) { total, tile in
            if tile.kind == .apps {
                total.width += CGFloat(apps.count) * h
                total.count += apps.count
            } else {
                total.width += tile.width(h)
                total.count += 1
            }
        }
        let natural = pieces.width + CGFloat(max(pieces.count - 1, 0)) * spacing + 16
        let scale = min(1, maxWidth / max(natural, 1))
        HStack(spacing: spacing) {
            ForEach(tiles) { tile in
                if tile.kind == .apps {
                    ForEach(apps, id: \.self) { path in
                        Image(nsImage: DockModel.shared.icon(for: path))
                            .resizable()
                            .interpolation(.high)
                            .modifier(IconTint())
                            .frame(width: h, height: h)
                    }
                } else {
                    TileContent(spec: tile)
                }
            }
        }
        .environment(\.tile, TileStyle(h: h, look: look, preview: true))
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(BarSurface(look: look, radius: CGFloat(look.radius) * h / 56, preview: true))
        .fixedSize()
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: natural * scale, height: (h + 14) * scale, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct LibraryView: View {
    enum Section: Hashable {
        case presets, all
        case category(TileCategory)
    }

    @ObservedObject private var router = LibraryRouter.shared
    @ObservedObject private var store = LayoutStore.shared
    @State private var query = ""
    @State private var applied: String?
    @FocusState private var searching: Bool

    private static let sidebarWidth: CGFloat = 196
    private static let contentWidth: CGFloat = 880 - 196 - 1 - 48

    /// One fixed tile per kind for the previews, so their views keep their state between redraws.
    private static let samples: [TileKind: TileSpec] = Dictionary(uniqueKeysWithValues: TileKind.allCases.map { kind in
        (kind, TileSpec(kind, kind.sizes.contains(.wide) && kind != .cpu && kind != .daysLeft && kind != .dotClock ? .wide : nil))
    })

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(Film.hairline).frame(width: 1)
            detail
        }
        .frame(minWidth: 880, maxWidth: .infinity, minHeight: 580, maxHeight: .infinity)
        .background(Film.ground)
        .buttonStyle(FilmButtonStyle())
        .tint(.white)
        .environment(\.colorScheme, .dark)
        .background(
            Button("Close Window") { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut("w", modifiers: .command)
                .opacity(0)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        )
        .ignoresSafeArea()
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Film.secondary)
                TextField("Search", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($searching)
            }
            .padding(.horizontal, 9)
            .frame(height: 30)
            .overlay(Rectangle().strokeBorder(searching ? Film.secondary : Film.hairline, lineWidth: 1).allowsHitTesting(false))
            .animation(Film.ease, value: searching)
            .padding(.bottom, 12)
            row(.presets, "Presets", "square.stack.3d.up")
            row(.all, "All Widgets", "square.grid.2x2")
            ForEach(TileCategory.allCases) { category in
                row(.category(category), category.title, category.symbol)
            }
            Spacer(minLength: 0)
            Button(DockUI.shared.editing ? "Done Editing" : "Edit Dock") { DockUI.shared.editing.toggle() }
                .buttonStyle(FilmButtonStyle(height: 24))
                .padding(.horizontal, 4)
        }
        .padding(.horizontal, 12)
        .padding(.top, 52)
        .padding(.bottom, 16)
        .frame(width: Self.sidebarWidth, alignment: .leading)
        .frame(maxHeight: .infinity)
    }

    private func row(_ section: Section, _ title: String, _ symbol: String) -> some View {
        let selected = router.section == section && query.isEmpty
        return Button {
            query = ""
            router.section = section
        } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 13)).frame(width: 18)
                Text(title).font(.system(size: 13, weight: selected ? .semibold : .regular))
                Spacer(minLength: 0)
            }
            .foregroundStyle(selected ? Film.ink : Film.secondary)
            .padding(.horizontal, 8)
            .frame(height: 30)
            .background(selected ? Film.selected : Color.clear)
            .overlay(alignment: .leading) {
                if selected { Rectangle().fill(Color.white).frame(width: 2) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Detail

    private var heading: (title: String, summary: String) {
        if !query.isEmpty { return ("Results", "Widgets and presets that match “" + query + "”.") }
        switch router.section {
        case .presets: return ("Presets", "A ready-made set of tiles and colors for this Space. Your apps, folders and groups stay.")
        case .all: return ("All Widgets", "Add any tile to the dock. Right-click a tile in the dock to resize or remove it.")
        case .category(let category): return (category.title, "Add any tile to the dock. Right-click a tile in the dock to resize or remove it.")
        }
    }

    private var kinds: [TileKind] {
        // Apps and gaps are added in Settings, Apps.
        let all = TileKind.library
        if !query.isEmpty {
            return all.filter { $0.title.localizedCaseInsensitiveContains(query) || $0.blurb.localizedCaseInsensitiveContains(query) || $0.category.title.localizedCaseInsensitiveContains(query) }
        }
        switch router.section {
        case .presets: return []
        case .all: return all
        case .category(let category): return all.filter { $0.category == category }
        }
    }

    private var presets: [Preset] {
        if !query.isEmpty {
            return Preset.all.filter { $0.name.localizedCaseInsensitiveContains(query) || $0.summary.localizedCaseInsensitiveContains(query) }
        }
        switch router.section {
        case .presets: return Preset.all
        case .all: return []
        case .category(let category): return Preset.all.filter { $0.categories.contains(category) }
        }
    }

    /// The title under the film's lines, as in Settings: they come level from the left edge,
    /// over the title, and fall away off the bottom at the right. The light follows the pointer.
    private var detail: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                LineField(shape: .rise, size: 0.62, x: 0.72, y: 0.34, lines: 6, light: .pointer, rest: 0.13, mirror: true)
                Text(heading.title)
                    .filmHeading(28)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
            }
            .frame(height: 118)
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if kinds.isEmpty, presets.isEmpty {
                    Text("No results")
                        .font(.system(size: 13))
                        .foregroundStyle(Film.secondary)
                }
                if !kinds.isEmpty {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], alignment: .leading, spacing: 12) {
                        ForEach(kinds) { kind in
                            WidgetCard(kind: kind, sample: Self.samples[kind] ?? TileSpec(kind), look: store.look)
                        }
                    }
                    .padding(.bottom, 24)
                }
                if !presets.isEmpty {
                    if !kinds.isEmpty {
                        FilmLabel("Presets with these").padding(.bottom, 10)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(presets) { preset in
                            PresetCard(preset: preset, width: Self.contentWidth, applied: applied == preset.name && store.beforePreset != nil) {
                                store.apply(preset)
                                applied = preset.name
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct PresetCard: View {
    let preset: Preset
    let width: CGFloat
    let applied: Bool
    let apply: () -> Void
    @ObservedObject private var store = LayoutStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(preset.name).font(.system(size: 14, weight: .semibold))
                Text(preset.palette).font(.system(size: 11)).foregroundStyle(Film.secondary)
                Spacer(minLength: 8)
                if applied {
                    Button("Undo") { store.undoPreset() }
                        .buttonStyle(FilmButtonStyle(height: 24))
                        .accessibilityLabel("Undo " + preset.name)
                    Label("In the dock", systemImage: "checkmark").font(.system(size: 11, weight: .medium)).foregroundStyle(Film.secondary)
                } else {
                    Button("Use Preset", action: apply)
                        .buttonStyle(FilmButtonStyle(height: 24))
                        .accessibilityLabel("Use the preset " + preset.name)
                }
            }
            BarPreview(tiles: store.presetTiles(preset), look: Palette.named(preset.palette).look, pinned: [], h: 42, maxWidth: width - 28)
            Text(preset.summary).font(.system(size: 11)).foregroundStyle(Film.secondary).lineLimit(1)
        }
        .padding(14)
        .frame(width: width, alignment: .leading)
        .filmPane()
    }
}

private struct WidgetCard: View {
    let kind: TileKind
    let sample: TileSpec
    let look: Look
    @ObservedObject private var store = LayoutStore.shared

    var body: some View {
        let taken = TileKind.single.contains(kind) && store.has(kind)
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                // The bar in this Space's own look, with its own corners.
                BarSurface(look: look, radius: CGFloat(look.radius) * 50 / 56, preview: true, shadow: false)
                if kind == .apps {
                    Image(systemName: "square.grid.3x1.below.line.grid.1x2")
                        .font(.system(size: 22))
                        .foregroundStyle(TileStyle(look: look).fg.opacity(0.8))
                } else {
                    TileContent(spec: sample)
                        .environment(\.tile, TileStyle(h: 50, look: look, preview: true))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(height: 74)
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.title).font(.system(size: 13, weight: .semibold))
            }
            HStack(spacing: 6) {
                if taken {
                    Label("In the dock", systemImage: "checkmark").font(.system(size: 11, weight: .medium)).foregroundStyle(Film.secondary)
                } else if kind.sizes.count == 1 {
                    Button("Add to Dock") { add(kind.sizes[0]) }
                        .accessibilityLabel("Add " + kind.title + " to the dock")
                } else {
                    Text("Add").font(.system(size: 11)).foregroundStyle(Film.secondary)
                    ForEach(kind.sizes) { size in
                        Button(size.title) { add(size) }
                            .accessibilityLabel("Add " + kind.title + ", " + size.title.lowercased())
                    }
                }
                Spacer(minLength: 0)
            }
            .buttonStyle(FilmButtonStyle(height: 22))
            .frame(height: 22)
        }
        .padding(12)
        .filmPane()
    }

    private func add(_ size: TileSize) {
        // A folder, an app and a link ask for what they point at first.
        for detail in TilePrompt.details(for: kind) {
            store.add(kind, size: size, path: detail.path, label: detail.label)
        }
    }
}
