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
        // Opening overshoots and settles, like something let go on a spring. Closing is quick and firm.
        let motion: Animation = reduceMotion ? .easeOut(duration: 0.12)
            : display == .expanded ? .spring(response: 0.46, dampingFraction: 0.56)
            : display == .notice ? .spring(response: 0.42, dampingFraction: 0.6)
            : nudged ? .spring(response: 0.26, dampingFraction: 0.42)
            : .spring(response: 0.32, dampingFraction: 0.8)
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
        // A thin light along the lower edge, the way glass catches it.
        .overlay(
            shape.stroke(LinearGradient(colors: [.white.opacity(0), .white.opacity(0.24)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                .opacity(display == .compact ? 0 : 1)
        )
        .contentShape(shape)
        .shadow(color: .black.opacity(display == .compact ? 0 : 0.35), radius: display == .compact ? 0 : 14, y: display == .compact ? 0 : 6)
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

    /// The content comes in a moment after the shape has started to grow, and leaves at once.
    private static let arrive = AnyTransition.asymmetric(
        insertion: .opacity.combined(with: .scale(scale: 0.88, anchor: .top)).animation(.spring(response: 0.44, dampingFraction: 0.6).delay(0.07)),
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

/// Black at rest, so the pill reads as part of the hardware. Open, it can be glass or a picture.
struct NotchBackground: View {
    let look: Look
    var plain = false
    @ObservedObject private var prefs = NotchPrefs.shared
    private static let pictures = NSCache<NSString, NSImage>()

    /// The chosen picture, read from disk once.
    private static func picture(_ path: String) -> NSImage? {
        if let cached = pictures.object(forKey: path as NSString) { return cached }
        guard !path.isEmpty, let image = NSImage(contentsOfFile: path) else { return nil }
        pictures.setObject(image, forKey: path as NSString)
        return image
    }

    var body: some View {
        if plain || prefs.material == "black" {
            Color.black
        } else if prefs.material == "image", let image = Self.picture(prefs.imagePath) {
            Color.black
                .overlay { Image(nsImage: image).resizable().aspectRatio(contentMode: .fill) }
                .overlay(Color.black.opacity(0.35))
                .clipped()
        } else if look.blur {
            ZStack {
                if Glass.usable {
                    Glass()
                } else {
                    VisualEffect(material: .hudWindow)
                }
                Color(hex: look.barHex).opacity(look.barOpacity)
            }
        } else {
            Color.black
        }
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

    private var orange: Color { t.look.mono ? t.accent : Color(hex: "#FF9F2E") }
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
                if activity.music { ArtView(side: side, radius: side * 0.28) }
                if activity.timer {
                    RingGauge(value: timerValue.progress, color: orange, width: 2.5, animated: false).frame(width: side, height: side)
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
                        .font(.system(size: min(13, g.pill.height * 0.48), weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(orange)
                        .fixedSize()
                }
                if activity.music {
                    WaveBars(playing: media.now?.playing == true, color: media.vivid ?? .white).frame(width: 18, height: side * 0.8)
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
    /// A small round button on the closed pill.
    func mini(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 7.5, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 16, height: 16)
                .background(Color.white.opacity(0.2), in: Circle())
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
    private static let key = RoundedRectangle(cornerRadius: 6, style: .continuous)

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
            round(tab.symbol, tab.title, active: prefs.shown(store.tab) == tab && search.query.isEmpty) {
                search.query = ""
                store.tab = tab
            }
        }
        // This one belongs to the Widgets tab. It stands with the tabs, so nothing else moves when it comes and goes.
        if prefs.shown(store.tab) == .home, search.query.isEmpty {
            round("slider.horizontal.3", store.editing ? "Done rearranging" : "Rearrange, resize, swap or remove widgets", active: store.editing) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { store.editing.toggle() }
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
            Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .semibold)).foregroundStyle(t.dim)
            TextField("Search", text: $search.query, prompt: Text("Search apps and files").foregroundColor(t.fg.opacity(0.45)))
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(t.fg)
                .onSubmit { search.submit() }
            if !search.query.isEmpty {
                Button { search.query = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(t.dim)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear the search")
            }
        }
        .padding(.horizontal, 8)
        .frame(width: width, height: side)
        .background(t.fg.opacity(0.09), in: Self.key)
    }

    private func round(_ symbol: String, _ label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(active ? Color.black : t.fg.opacity(0.85))
                .frame(width: (side * 1.18).rounded(), height: side)
                .background(active ? Color.white : t.fg.opacity(0.09), in: Self.key)
                .contentShape(Self.key)
        }
        .buttonStyle(PressableStyle())
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// The Widgets tab: the panel's tiles in a row that scrolls sideways.
struct HomeTab: View {
    @ObservedObject private var store = NotchStore.shared
    @Environment(\.tile) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false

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
                    ForEach(Array(store.tiles.enumerated()), id: \.element.id) { index, tile in
                        TileContent(spec: tile)
                            .contextMenu { TileMenu(spec: tile) }
                            .modifier(PanelTileEditing(spec: tile))
                            // The tiles pop in one after the other as the panel opens.
                            .scaleEffect(arrived || reduceMotion ? 1 : 0.8)
                            .opacity(arrived || reduceMotion ? 1 : 0)
                            .animation(.spring(response: 0.42, dampingFraction: 0.58).delay(0.1 + 0.05 * Double(min(index, 6))), value: arrived)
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
        }
        .onAppear { arrived = true }
    }

    private var addButton: some View {
        let shape = RoundedRectangle(cornerRadius: t.radius, style: .continuous)
        return Button(action: showMenu) {
            VStack(spacing: 5) {
                Image(systemName: "plus").font(.system(size: 15, weight: .semibold))
                if store.tiles.isEmpty { Text("Add a widget").font(.system(size: 11, weight: .semibold)) }
            }
            .foregroundStyle(t.dim)
            .frame(width: store.tiles.isEmpty ? 140 : 44, height: t.h)
            .background(shape.strokeBorder(t.fg.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
            .contentShape(shape)
        }
        .buttonStyle(PressableStyle())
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

/// What a tile of the panel can do while the widgets are being rearranged: it wiggles, can be
/// dragged to a new place, and shows buttons to remove it, change its size and swap it for another.
struct PanelTileEditing: ViewModifier {
    let spec: TileSpec
    @ObservedObject private var store = NotchStore.shared
    @Environment(\.tile) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var wiggle = false
    @State private var pointer: CGFloat = 0
    @State private var consumed: CGFloat = 0
    @State private var dragging = false

    func body(content: Content) -> some View {
        let editing = store.editing
        let angle = editing && !reduceMotion && !dragging ? (wiggle ? 0.8 : -0.8) / Double(max(1, spec.size.units)) : 0
        content
            .allowsHitTesting(!editing)
            .overlay {
                if editing { Color.black.opacity(0.18).clipShape(RoundedRectangle(cornerRadius: t.radius, style: .continuous)).contentShape(Rectangle()) }
            }
            .rotationEffect(.degrees(angle))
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
                                withAnimation(.spring(response: 0.34, dampingFraction: 0.7)) { store.edit(spec.id) { $0.size = next } }
                            }
                        }
                        knob("arrow.triangle.2.circlepath", "Swap for another widget", action: swap)
                    }
                    .padding(6)
                }
            }
            .scaleEffect(dragging ? 1.04 : 1)
            .offset(x: pointer - consumed)
            .zIndex(dragging ? 3 : 0)
            .animation(editing && !reduceMotion ? .easeInOut(duration: 0.14).repeatForever(autoreverses: true) : .easeOut(duration: 0.15), value: wiggle)
            .animation(.easeOut(duration: 0.14), value: dragging)
            .gesture(editing ? drag : nil)
            .onChange(of: editing) { _, now in wiggle = now }
            .onAppear { wiggle = editing }
    }

    private func knob(_ symbol: String?, _ label: String, text: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 10, weight: .heavy))
                } else {
                    Text(text ?? "").font(.system(size: 11, weight: .heavy, design: .rounded))
                }
            }
            .foregroundStyle(.black)
            .frame(width: 22, height: 22)
            .background(Color.white, in: Circle())
            .contentShape(Circle().inset(by: -3))
        }
        .buttonStyle(PressableStyle())
        .help(label)
        .accessibilityLabel(label)
        .transition(.scale.combined(with: .opacity))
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
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        step = store.reorderStep(spec.id, offset: pointer - consumed, spacing: 8, height: t.h)
                        consumed += step
                    }
                    if step == 0 { break }
                }
            }
            .onEnded { _ in
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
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
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        NotchPanelContent(surface: nil)
            .padding(.horizontal, NotchLayout.inset)
            .padding(.top, 4)
            .padding(.bottom, NotchLayout.inset)
            .background(NotchBackground(look: look))
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
            .environment(\.tile, TileStyle(h: NotchStore.tileHeight, look: look, refined: true))
    }
}
