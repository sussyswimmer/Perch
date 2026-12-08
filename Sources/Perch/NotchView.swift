import AppKit
import SwiftUI
import UniformTypeIdentifiers

// What the notch panel draws: the pill at rest with its live activities, a notice, and the open
// panel with its toolbar and tabs.

struct NotchRoot: View {
    @ObservedObject var surface: NotchSurface
    @ObservedObject private var notices = NoticeCenter.shared
    @ObservedObject private var prefs = NotchPrefs.shared
    @ObservedObject private var media = MediaController.shared
    @ObservedObject private var countdown = Countdown.shared
    @ObservedObject private var pomodoro = Pomodoro.shared
    @ObservedObject private var layout = LayoutStore.shared
    @ObservedObject private var live = LiveStatus.shared
    @ObservedObject private var daylight = Daylight.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let g = surface.geometry
        let notice = notices.current
        let display = surface.display(notice: notice)
        let activity = NotchActivity.current
        let rest = NotchLayout.size(display, g, activity, notice)
        let shift = NotchLayout.shift(display, g, activity)
        // The pill swells a little the moment the pointer arrives, before it opens.
        let nudged = display == .compact && surface.hovering && !reduceMotion
        let size = nudged ? CGSize(width: rest.width + 20, height: rest.height + (g.hasNotch ? 6 : 4)) : rest
        let look = NotchStore.shared.look
        let shape = Self.shape(display, g, size)
        // The panel opens many times a day, so it glides open without overshoot. Closing is quick and firm.
        let motion: Animation = reduceMotion ? .easeOut(duration: 0.12)
            : display == .expanded || display == .notice ? Motion.smooth
            : Motion.snappy
        ZStack {
            switch display {
            case .compact:
                CompactNotch(surface: surface, activity: activity).transition(.opacity)
            case .notice:
                if let notice {
                    NoticeView(notice: notice, accent: Color(hex: look.accentHex))
                        .padding(.top, g.hasNotch ? g.pill.height : 0)
                        .transition(Self.arrive)
                }
            case .expanded:
                NotchPanelContent(surface: surface, geometry: g)
                    .padding(.top, g.top)
                    .padding(.horizontal, NotchLayout.inset)
                    .padding(.bottom, NotchLayout.inset)
                    .transition(Self.arrive)
            }
        }
        .frame(width: size.width, height: size.height)
        // Room for the shoulders: where the open panel meets the top edge it flares outward.
        .padding(.horizontal, Self.ear(display, g))
        .background(NotchBackground(look: look, plain: display != .expanded))
        .clipShape(shape)
        // Open, the black shape gets the film's hairline edge. At rest it has none, like the hardware.
        .overlay(
            shape.stroke(Film.hairline, lineWidth: 1)
                .opacity(display == .compact ? 0 : 1)
                .allowsHitTesting(false)
        )
        .contentShape(shape)
        .environment(\.tile, TileStyle(h: NotchStore.tileHeight, look: look, refined: true))
        // At rest the two sides of the housing can differ in width, so the shape sits off the middle.
        .offset(x: shift)
        .padding(.top, g.gap)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            // The screen behind the open panel dims, so the panel stands out from what is under it.
            if prefs.dim {
                LinearGradient(colors: [.black.opacity(0.55), .black.opacity(0.28), .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .opacity(display == .expanded ? 1 : 0)
                    .allowsHitTesting(false)
            }
        }
        .animation(motion, value: display)
        .animation(motion, value: size)
        .animation(motion, value: shift)
    }

    /// The content arrives with the shape in one short fade, and leaves at once.
    private static let arrive = AnyTransition.asymmetric(
        insertion: .opacity.animation(Film.ease),
        removal: .opacity.animation(.easeOut(duration: 0.08))
    )

    /// How far the shoulders of the shape reach out at the top, under a camera housing.
    static func ear(_ display: NotchDisplay, _ g: NotchGeometry) -> CGFloat {
        g.hasNotch && display != .compact ? 12 : 0
    }

    static func shape(_ display: NotchDisplay, _ g: NotchGeometry, _ size: CGSize) -> AnyShape {
        let bottom: CGFloat
        switch display {
        case .compact: bottom = g.hasNotch ? min(11, size.height / 2) : size.height / 2
        case .notice: bottom = g.hasNotch ? 26 : size.height / 2
        case .expanded: bottom = 30
        }
        // Under a camera housing the top corners stay square, flush with the edge of the display.
        if g.hasNotch { return AnyShape(NotchOutline(bottom: bottom, ear: ear(display, g))) }
        let top = display == .expanded ? 30 : bottom
        return AnyShape(UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous))
    }
}

/// The outline of the panel under a camera housing: square against the top edge, round at the
/// bottom, and with shoulders that curve outward into the edge when it is open.
struct NotchOutline: Shape {
    var bottom: CGFloat
    var ear: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(bottom, ear) }
        set {
            bottom = newValue.first
            ear = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let e = max(min(ear, rect.width / 4), 0)
        let b = max(min(bottom, (rect.width - 2 * e) / 2, rect.height), 0)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX + e, y: rect.minY + e), control: CGPoint(x: rect.minX + e, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + e, y: rect.maxY - b))
        path.addQuadCurve(to: CGPoint(x: rect.minX + e + b, y: rect.maxY), control: CGPoint(x: rect.minX + e, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - e - b, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - e, y: rect.maxY - b), control: CGPoint(x: rect.maxX - e, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - e, y: rect.minY + e))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.maxX - e, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

/// The ground of the panel. Hanging from the top edge it is black, at rest and open, so it reads
/// as part of the hardware; as a window of its own it is the film's graphite. The material setting
/// (glass, tinted, clear, picture) no longer changes it; its storage is kept.
struct NotchBackground: View {
    let look: Look
    var plain = false
    /// True in the detached window.
    var detached = false

    var body: some View {
        detached ? Film.ground : Color.black
    }
}

// MARK: At rest

struct CompactNotch: View {
    let surface: NotchSurface
    let activity: NotchActivity
    @ObservedObject private var media = MediaController.shared
    @ObservedObject private var countdown = Countdown.shared
    @ObservedObject private var pomodoro = Pomodoro.shared
    @Environment(\.tile) private var t

    /// The timer is drawn in white, like everything on the pill.
    private var ink: Color { Film.ink }
    private var timerValue: (remaining: Double, progress: Double) {
        countdown.active ? (countdown.remaining, countdown.progress) : (pomodoro.remaining, pomodoro.progress)
    }

    var body: some View {
        let g = surface.geometry
        let side = max(g.pill.height - 10, 12)
        let wings = NotchLayout.wings(g, activity)
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                LiveChipsLeft(side: side)
                if activity.music { ArtView(side: side, radius: ArtView.corner(side)) }
                if activity.timer {
                    RingGauge(value: timerValue.progress, color: ink, width: 2.5, animated: false).frame(width: side, height: side)
                }
            }
            // Under a housing each side stands against it and is only as wide as what it shows.
            .padding(.trailing, g.hasNotch ? NotchLayout.wingGap : 0)
            .frame(width: g.hasNotch ? wings.left : nil, alignment: .trailing)
            .frame(maxWidth: g.hasNotch ? nil : .infinity, alignment: .leading)
            if g.hasNotch { Color.clear.frame(width: g.pill.width) }
            HStack(spacing: 6) {
                LiveChipsRight(side: side)
                if activity.timer {
                    let running = countdown.active ? countdown.running : pomodoro.running
                    mini(running ? "pause.fill" : "play.fill", running ? "Pause the timer" : "Go on with the timer") {
                        countdown.active ? countdown.toggle() : pomodoro.toggle()
                    }
                    mini("xmark", "Stop the timer") {
                        countdown.active ? countdown.cancel() : pomodoro.reset()
                    }
                    Text(Fmt.clock(timerValue.remaining.rounded(.up)))
                        .font(.system(size: min(13, g.pill.height * 0.48), weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(ink)
                        .fixedSize()
                }
                if activity.music {
                    // The bars stay white: the song's colour is kept for the artwork itself.
                    WaveBars(playing: media.now?.playing == true, color: .white).frame(width: 18, height: side * 0.8)
                }
            }
            .padding(.leading, g.hasNotch ? NotchLayout.wingGap : 0)
            .frame(width: g.hasNotch ? wings.right : nil, alignment: .leading)
            .frame(maxWidth: g.hasNotch ? nil : .infinity, alignment: .trailing)
        }
        .padding(.horizontal, g.hasNotch ? 0 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            // A focus session is shown in the Now tab.
            let tab: NotchTab? = FocusSession.shared.active ? .live : activity.timer && !activity.music ? .timer : nil
            NotchController.shared.expand(surface, tab: tab)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Perch panel")
        .accessibilityAddTraits(.isButton)
    }
}

extension CompactNotch {
    /// A small round button on the closed pill: a hairline ring.
    func mini(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 7.5, weight: .heavy))
                .foregroundStyle(Film.ink)
                .frame(width: 16, height: 16)
                .overlay(Circle().strokeBorder(Film.strong, lineWidth: 1))
                .contentShape(Circle().inset(by: -2))
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

// MARK: Open

/// The toolbar and the tab under it. Used by the panel and by the detached window.
struct NotchPanelContent: View {
    var surface: NotchSurface?
    /// The measurements of the display the panel hangs from. Nil in the detached window.
    var geometry: NotchGeometry?
    @ObservedObject private var store = NotchStore.shared
    @ObservedObject private var search = NotchSearch.shared
    @ObservedObject private var prefs = NotchPrefs.shared

    var body: some View {
        // Under a camera housing the toolbar sits in the band beside it.
        let housing = geometry?.hasNotch == true ? geometry?.pill.width : nil
        VStack(spacing: NotchLayout.barGap) {
            NotchToolbar(surface: surface, housing: housing).frame(height: geometry?.bar ?? NotchLayout.toolbar)
            Group {
                if !search.query.trimmingCharacters(in: .whitespaces).isEmpty {
                    SearchResults()
                } else {
                    // A tab that was switched off in Settings gives way to the first one left.
                    switch prefs.shown(store.tab) {
                    case .home: HomeTab()
                    case .live: LiveTab()
                    case .calendar: CalendarTab()
                    case .shelf: ShelfTab()
                    case .clips: ClipsTab()
                    case .timer: TimerTab()
                    }
                }
            }
            .frame(height: NotchStore.tileHeight)
        }
    }
}

struct NotchToolbar: View {
    var surface: NotchSurface?
    /// Width of the camera housing when the row sits in the band beside it. Nil for a row of its own.
    var housing: CGFloat?
    @ObservedObject private var store = NotchStore.shared
    @ObservedObject private var search = NotchSearch.shared
    @ObservedObject private var prefs = NotchPrefs.shared
    @Environment(\.tile) private var t

    /// The band beside the housing is as low as the menu bar, so the buttons are smaller there.
    private var side: CGFloat { housing == nil ? 26 : 22 }
    /// The corner of a key and of the search field, for their height.
    private var corner: CGFloat { side < 26 ? Film.Radius.s : Film.Radius.m }

    var body: some View {
        if let housing {
            // The tabs to the left of the housing, the search field and the window buttons to its right.
            HStack(spacing: 0) {
                HStack(spacing: 4) { tabs }
                    .frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(width: housing + 2 * NotchLayout.wingGap)
                HStack(spacing: 5) {
                    if prefs.search { field(width: nil).frame(maxWidth: 200) }
                    tools
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        } else {
            ZStack {
                HStack(spacing: 6) {
                    tabs
                    Spacer(minLength: 0)
                    tools
                }
                if prefs.search { field(width: 200) }
            }
        }
    }

    @ViewBuilder private var tabs: some View {
        ForEach(prefs.tabs) { tab in
            // The open tab shows its name beside its symbol, so the row of symbols is labeled.
            round(tab.symbol, tab.title, active: prefs.shown(store.tab) == tab && search.query.isEmpty, named: prefs.shown(store.tab) == tab && search.query.isEmpty) {
                search.query = ""
                store.tab = tab
            }
        }
        // This one belongs to the Widgets tab. It stands with the tabs, so nothing else moves when it comes and goes.
        if prefs.shown(store.tab) == .home, search.query.isEmpty {
            round("slider.horizontal.3", store.editing ? "Done rearranging" : "Rearrange, resize, swap or remove widgets", active: store.editing) {
                withAnimation(Motion.snappy) { store.editing.toggle() }
            }
            .padding(.leading, 6)
        }
    }

    @ViewBuilder private var tools: some View {
        if surface != nil {
            round("macwindow.on.rectangle", "Open as a window", active: false) { NotchController.shared.detach() }
        } else {
            round("xmark", "Close this window", active: false) { NotchController.shared.closeDetached() }
        }
        round("gearshape.fill", "Settings", active: false) {
            NotchController.shared.collapseAll()
            AppDelegate.shared?.showSettings(pane: .notch)
        }
    }

    /// The search field. With no width given it takes the room it is offered.
    private func field(width: CGFloat?) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .semibold)).foregroundStyle(Film.secondary)
            TextField("Search", text: $search.query, prompt: Text("Search apps and files").foregroundColor(Film.label))
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Film.ink)
                .onSubmit { search.submit() }
            if !search.query.isEmpty {
                Button { search.query = "" } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Film.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear the search")
            }
        }
        .padding(.horizontal, 8)
        .frame(width: width, height: side)
        .filmPane(Film.well, radius: corner)
    }

    private func round(_ symbol: String, _ label: String, active: Bool, named: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                if named { Text(label).lineLimit(1).fixedSize() }
            }
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, named ? 9 : 0)
            .frame(minWidth: (side * 1.18).rounded(), minHeight: side, maxHeight: side)
        }
        .buttonStyle(NotchKeyStyle(active: active, radius: corner))
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// A key of the toolbar. Plain type at rest, a faint rounded fill under the pointer, and the
/// film's selected fill with white type for the open tab.
private struct NotchKeyStyle: ButtonStyle {
    let active: Bool
    let radius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        NotchKeyBody(configuration: configuration, active: active, radius: radius)
    }
}

private struct NotchKeyBody: View {
    let configuration: ButtonStyleConfiguration
    let active: Bool
    let radius: CGFloat
    @State private var hover = false

    var body: some View {
        configuration.label
            .foregroundStyle(active || hover ? Film.ink : Film.secondary)
            .background(active || configuration.isPressed ? Film.selected : hover ? Film.hover : Color.clear, in: Film.shape(radius))
            .contentShape(Film.shape(radius))
            .onHover { hover = $0 }
            .animation(Film.ease, value: hover)
            .animation(Film.ease, value: configuration.isPressed)
    }
}

/// The Widgets tab: the panel's tiles in a row that scrolls sideways.
struct HomeTab: View {
    @ObservedObject private var store = NotchStore.shared
    @Environment(\.tile) private var t

    /// How much of the right edge fades when there are more tiles than fit.
    private static let fade: CGFloat = 36

    /// Width of all the tiles and the add button in one row.
    private var rowWidth: CGFloat {
        store.tiles.reduce(store.tiles.isEmpty ? 140 : 44) { $0 + $1.width(t.h) + 8 }
    }

    var body: some View {
        GeometryReader { proxy in
            // A tile cut by the right edge fades out there, so it reads as "more this way".
            let overflows = rowWidth > proxy.size.width + 0.5
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.tiles) { tile in
                        TileContent(spec: tile)
                            // Every tile, whatever draws it, gets the same hairline edge.
                            .overlay(Film.shape(t.radius).strokeBorder(Film.hairline, lineWidth: 1).allowsHitTesting(false))
                            .contextMenu { TileMenu(spec: tile) }
                            .modifier(PanelTileEditing(spec: tile))
                    }
                    addButton
                }
                // Room to scroll the last tile clear of the fade.
                .padding(.trailing, overflows ? Self.fade : 0)
            }
            .mask {
                HStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .leading, endPoint: .trailing)
                        .frame(width: overflows ? Self.fade : 0)
                }
            }
            .background {
                // With no widgets yet the row is an empty state: the film's lines, still, in the
                // right half, clear of the add button.
                if store.tiles.isEmpty {
                    LineField(shape: .rise, size: 0.5, x: 0.68, y: 0.62, lines: 5, light: .still)
                }
            }
        }
    }

    private var addButton: some View {
        return Button(action: showMenu) {
            VStack(spacing: 5) {
                Image(systemName: "plus").font(.system(size: 15, weight: .semibold))
                if store.tiles.isEmpty { Text("Add a widget").font(.system(size: 11, weight: .semibold)) }
            }
            .frame(width: store.tiles.isEmpty ? 140 : 44, height: t.h)
        }
        .buttonStyle(NotchAddStyle())
        .help("Add a widget to the panel")
        .accessibilityLabel("Add a widget")
    }

    private func showMenu() {
        let menu = NSMenu()
        // Ready-made sets first, so there is something to start from.
        let presets = NSMenuItem(title: "Presets", action: nil, keyEquivalent: "")
        let list = NSMenu()
        for preset in PanelPreset.all { list.addItem(ActionItem(preset.name) { preset.apply() }) }
        presets.submenu = list
        menu.addItem(presets)
        menu.addItem(.separator())
        for category in TileCategory.allCases {
            let kinds = NotchStore.kinds.filter { $0.category == category }
            guard !kinds.isEmpty else { continue }
            let item = NSMenuItem(title: category.title, action: nil, keyEquivalent: "")
            let sub = NSMenu()
            for kind in kinds {
                sub.addItem(ActionItem(kind.title) { Self.add(kind) })
            }
            item.submenu = sub
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    private static func add(_ kind: TileKind) {
        for detail in TilePrompt.details(for: kind) {
            NotchStore.shared.add(kind, path: detail.path, label: detail.label)
        }
    }
}

/// The add button of the Widgets tab: a pane with a tile's corner, brighter under the pointer.
private struct NotchAddStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        NotchAddBody(configuration: configuration)
    }
}

private struct NotchAddBody: View {
    let configuration: ButtonStyleConfiguration
    @State private var hover = false
    @Environment(\.tile) private var t

    var body: some View {
        let shape = Film.shape(t.radius)
        configuration.label
            .foregroundStyle(hover ? Film.ink : Film.secondary)
            // A solid card under the fill, so the lines of the empty state never show through.
            .background(configuration.isPressed ? Film.selected : hover ? Film.hover : Color.clear, in: shape)
            .background(Film.raised, in: shape)
            .overlay(shape.strokeBorder(hover ? Film.strong : Film.hairline, lineWidth: 1))
            .contentShape(shape)
            .onHover { hover = $0 }
            .animation(Film.ease, value: hover)
            .animation(Film.ease, value: configuration.isPressed)
    }
}

/// What a tile of the panel can do while the widgets are being rearranged: it gets an outline,
/// can be dragged to a new place, and shows buttons to remove it, change its size and swap it for
/// another. It does not wiggle: widgets on the Mac stay still while they are edited.
struct PanelTileEditing: ViewModifier {
    let spec: TileSpec
    @ObservedObject private var store = NotchStore.shared
    @Environment(\.tile) private var t
    @State private var pointer: CGFloat = 0
    @State private var consumed: CGFloat = 0
    @State private var dragging = false

    func body(content: Content) -> some View {
        let editing = store.editing
        content
            .allowsHitTesting(!editing)
            .overlay {
                if editing {
                    Film.shape(t.radius)
                        .strokeBorder(dragging ? Film.ink : Film.strong, lineWidth: 1)
                        .contentShape(Film.shape(t.radius))
                }
            }
            .overlay(alignment: .topLeading) {
                if editing {
                    knob("minus", "Remove " + spec.kind.title) { store.remove(spec.id) }.padding(6)
                }
            }
            .overlay(alignment: .topTrailing) {
                if editing {
                    HStack(spacing: 5) {
                        if spec.kind.sizes.count > 1 {
                            knob(nil, "Size: " + spec.size.title + ". Click for the next size.", text: spec.size.short) {
                                let sizes = spec.kind.sizes
                                let next = sizes[((sizes.firstIndex(of: spec.size) ?? 0) + 1) % sizes.count]
                                withAnimation(Motion.snappy) { store.edit(spec.id) { $0.size = next } }
                            }
                        }
                        knob("arrow.triangle.2.circlepath", "Swap for another widget", action: swap)
                    }
                    .padding(6)
                }
            }
            .offset(x: pointer - consumed)
            .zIndex(dragging ? 3 : 0)
            .animation(Film.ease, value: dragging)
            .gesture(editing ? drag : nil)
    }

    private func knob(_ symbol: String?, _ label: String, text: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 10, weight: .heavy))
                } else {
                    Text(text ?? "").font(.system(size: 11, weight: .bold))
                }
            }
            .foregroundStyle(Film.onInk)
            .frame(width: 22, height: 22)
            .background(Film.ink, in: Circle())
            .contentShape(Circle().inset(by: -3))
        }
        .buttonStyle(PressableStyle())
        .help(label)
        .accessibilityLabel(label)
        .transition(.opacity)
    }

    private func swap() {
        let menu = NSMenu()
        let id = spec.id
        for category in TileCategory.allCases {
            let kinds = NotchStore.kinds.filter { $0.category == category && $0 != .folder }
            guard !kinds.isEmpty else { continue }
            let item = NSMenuItem(title: category.title, action: nil, keyEquivalent: "")
            let sub = NSMenu()
            for kind in kinds {
                sub.addItem(ActionItem(kind.title, checked: kind == spec.kind) { NotchStore.shared.replace(id, with: kind) })
            }
            item.submenu = sub
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { value in
                dragging = true
                pointer = value.translation.width
                for _ in 0..<4 {
                    var step: CGFloat = 0
                    withAnimation(Motion.snappy) {
                        step = store.reorderStep(spec.id, offset: pointer - consumed, spacing: 8, height: t.h)
                        consumed += step
                    }
                    if step == 0 { break }
                }
            }
            .onEnded { _ in
                withAnimation(Motion.snappy) {
                    pointer = 0
                    consumed = 0
                }
                dragging = false
            }
    }
}

/// The open panel as a window of its own.
struct DetachedNotch: View {
    @ObservedObject private var layout = LayoutStore.shared
    @ObservedObject private var prefs = NotchPrefs.shared

    var body: some View {
        let look = NotchStore.shared.look
        let shape = Film.shape(Film.Radius.xl)
        NotchPanelContent(surface: nil)
            .padding(.horizontal, NotchLayout.inset)
            .padding(.top, 4)
            .padding(.bottom, NotchLayout.inset)
            .background(NotchBackground(look: look, detached: true))
            .clipShape(shape)
            .overlay(shape.strokeBorder(Film.hairline, lineWidth: 1).allowsHitTesting(false))
            .environment(\.tile, TileStyle(h: NotchStore.tileHeight, look: look, refined: true))
    }
}
