import AppKit
import Combine
import SwiftUI

// Widgets that open under the pointer. Resting on a widget of the dock makes the bar itself swell
// upward around it: one outline runs along the top of the bar, up one side of the card, over it and
// down the other, with a hollow shoulder where the two meet. The card has a window of its own above
// the dock, so the dock never changes size, and it is drawn in the bar's own colors.

/// The cards there are, and the widgets that open them.
enum HoverCardKind: Equatable {
    case clock, calendar, weather, music, system

    init?(_ kind: TileKind) {
        switch kind {
        case .dotClock, .digitalClock, .numeralClock, .timeConverter: self = .clock
        case .date, .monthGrid, .events: self = .calendar
        case .weather: self = .weather
        case .music: self = .music
        case .monitor, .cpu, .ram, .network, .disk, .battery, .topMemory, .topCPU: self = .system
        default: return nil
        }
    }

    var size: CGSize {
        switch self {
        case .clock: return CGSize(width: 604, height: 292)
        case .calendar: return CGSize(width: 404, height: 214)
        case .weather: return CGSize(width: 328, height: 280)
        case .music: return CGSize(width: 288, height: 284)
        case .system: return CGSize(width: 428, height: 318)
        }
    }
}

/// Where a card stands, in the card window: the top line of the bar is at `line`.
struct CardPlace: Equatable {
    var bar: CGRect
    var tile: CGRect
    var barRadius: CGFloat
    var room: CGFloat

    static let shoulder: CGFloat = 20
    static let corner: CGFloat = 22

    struct Fit: Equatable {
        var x: CGFloat
        /// The side of the card runs straight into the side of the bar.
        var flushLeft = false
        var flushRight = false
        /// The bar is too short to grow a card, so the card floats over it.
        var floating = false
    }

    func fit(_ width: CGFloat) -> Fit {
        // A shoulder needs a flat stretch of the bar's top edge to land on.
        let need = Self.shoulder + barRadius
        let centered = tile.midX - width / 2
        guard bar.width >= width + need else {
            return Fit(x: min(max(centered, 8), max(room - width - 8, 8)), floating: true)
        }
        if centered < bar.minX + need { return Fit(x: bar.minX, flushLeft: true) }
        if centered + width > bar.maxX - need { return Fit(x: bar.maxX - width, flushRight: true) }
        return Fit(x: centered)
    }
}

/// The dock a hovered tile is in: its window, its display and its bar.
@MainActor
final class CardHost {
    /// The bar in its window, y down from the top.
    var bar = CGRect.zero
    var barRadius: CGFloat = 24
    let window: () -> NSWindow?
    let screen: () -> CGRect

    init(window: @escaping () -> NSWindow?, screen: @escaping () -> CGRect) {
        self.window = window
        self.screen = screen
    }
}

@MainActor
final class HoverCards: ObservableObject {
    static let shared = HoverCards()

    struct Card: Equatable {
        var spec: TileSpec
        var kind: HoverCardKind
        var look: Look
        var place: CardPlace
    }

    @Published private(set) var card: Card?
    /// False while the card shrinks back into the bar.
    @Published private(set) var open = false
    /// True while text is being typed into the card, which then stays.
    var typing = false
    /// Where the pointer is on the open card, y down from the top of the card window. Nil elsewhere.
    let pointer = CurrentValueSubject<CGPoint?, Never>(nil)
    /// The name of the one popover a card itself opens.
    static let volume = "card.volume"

    /// Room above the bar for the tallest card.
    static let headroom: CGFloat = 340

    private var panel: DockPanel?
    private var hovered: String?
    /// The dock the pointer came to last.
    private var hoveredHost: CardHost?
    /// The dock and the tile the card stands over, to follow them when the bar changes.
    private var host: CardHost?
    private var tile = CGRect.zero
    private var moveTask: Task<Void, Never>?
    /// The tile the pointer is on whose card has to wait, as while another card is in use.
    private var waiting: Arrival?
    private var showTask: Task<Void, Never>?
    private var hideTask: Task<Void, Never>?
    private var generation = 0
    private var lastNear = Date()

    private struct Arrival {
        let spec: TileSpec
        let kind: HoverCardKind
        let tile: CGRect
        let look: Look
        let host: CardHost
    }

    private init() {}

    // MARK: The pointer

    func entered(_ spec: TileSpec, tile: CGRect, look: Look, host: CardHost) {
        hovered = spec.id
        hoveredHost = host
        waiting = nil
        hideTask?.cancel()
        showTask?.cancel()
        let ui = DockUI.shared
        guard Prefs.shared.hoverCards, !ui.editing, ui.draggingTile == nil, let kind = HoverCardKind(spec.kind) else {
            close()
            return
        }
        if open, card?.spec.id == spec.id { return }
        if kind == .music, MediaController.shared.now == nil {
            // It has no card now, so it is like a tile that never has one.
            hovered = nil
            scheduleHide()
            return
        }
        begin(Arrival(spec: spec, kind: kind, tile: tile, look: look, host: host))
    }

    /// Shows a tile's card after a moment. A card in use stays, whatever the pointer crosses, and
    /// the new one waits for it.
    private func begin(_ arrival: Arrival) {
        guard !blocked else {
            waiting = arrival
            return
        }
        // Long enough that a pointer on its way elsewhere opens nothing, and that crossing a
        // neighbor on the way up to an open card does not change it.
        let pause: UInt64 = open ? 170_000_000 : 240_000_000
        showTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: pause)
            guard !Task.isCancelled, let self, self.hovered == arrival.spec.id else { return }
            let ui = DockUI.shared
            guard !ui.editing, ui.draggingTile == nil else { return }
            if self.blocked {
                self.waiting = arrival
            } else {
                self.show(arrival.spec, kind: arrival.kind, tile: arrival.tile, look: arrival.look, host: arrival.host)
            }
        }
    }

    /// No card may open now.
    private var blocked: Bool {
        // A card would lie over an open folder, and in the pictures Swoop works from.
        if FolderOverlay.shared.isOpen || Shelf.shared.popoverOpen || Swoop.shared.working { return true }
        return typing || DockUI.shared.popover != nil || NSEvent.pressedMouseButtons != 0
    }

    func exited(_ id: String) {
        guard hovered == id else { return }
        hovered = nil
        waiting = nil
        showTask?.cancel()
        scheduleHide()
    }

    /// A tile has left its bar. Its card goes with it.
    func gone(_ id: String, _ host: CardHost) {
        exited(id)
        if open, card?.spec.id == id, self.host === host { close() }
    }

    /// The bar has taken other colors, such as those of the next song. The open card takes them too.
    func recolor(_ id: String, _ look: Look, _ host: CardHost) {
        guard open, self.host === host, let card, card.spec.id == id, card.look != look else { return }
        withAnimation(Self.motion) { self.card?.look = look }
    }

    func cardHover(_ inside: Bool) {
        if inside {
            showTask?.cancel()
            hideTask?.cancel()
        } else if hovered == nil {
            scheduleHide()
        }
    }

    /// Tells the card where the pointer is. A view inside the card may never hear that the pointer
    /// moved over it, so one view as large as the window reports here, and so does the dock's timer.
    func point(_ mouse: CGPoint) {
        var spot: CGPoint?
        if open, let panel, onCard(mouse) {
            spot = CGPoint(x: mouse.x - panel.frame.minX, y: panel.frame.maxY - mouse.y)
        }
        if spot != pointer.value { pointer.send(spot) }
    }

    /// Whether a point of the screen is on the open card, or on the strip between it and the tiles.
    private func onCard(_ mouse: CGPoint) -> Bool {
        guard let card, let panel else { return false }
        let fit = card.place.fit(card.kind.size.width)
        let line = panel.frame.maxY - Self.headroom
        return CGRect(
            x: panel.frame.minX + fit.x, y: line - 8, width: card.kind.size.width, height: card.kind.size.height + (fit.floating ? 16 : 8)
        ).contains(mouse)
    }

    private func scheduleHide() {
        hideTask?.cancel()
        guard open else { return }
        hideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 280_000_000)
            // The tile may report that the pointer left after the card has reported that it came.
            guard !Task.isCancelled, let self, !self.held, !self.onCard(NSEvent.mouseLocation) else { return }
            self.close()
        }
    }

    /// Something in the card is in use, so it stays although the pointer left.
    private var held: Bool { typing || DockUI.shared.popover == Self.volume || NSEvent.pressedMouseButtons != 0 }

    /// Called several times a second by the dock: closes a card the pointer has left even if that
    /// was never reported, and answers whether the dock must stay on the screen.
    @discardableResult
    func tick(_ mouse: CGPoint) -> Bool {
        if let arrival = waiting, !blocked {
            waiting = nil
            if hovered == arrival.spec.id { begin(arrival) }
        }
        guard open, let card, let panel else { return false }
        point(mouse)
        let place = card.place
        let x = place.fit(card.kind.size.width).x
        let area = CGRect(x: panel.frame.minX + x, y: panel.frame.maxY - Self.headroom, width: card.kind.size.width, height: card.kind.size.height)
        let bar = CGRect(x: panel.frame.minX + place.bar.minX, y: panel.frame.maxY - Self.headroom - place.bar.height, width: place.bar.width, height: place.bar.height)
        if held || area.insetBy(dx: -14, dy: -14).contains(mouse) || (hovered == card.spec.id && bar.insetBy(dx: -8, dy: -8).contains(mouse)) {
            lastNear = Date()
        } else if Date().timeIntervalSince(lastNear) > 0.6 {
            close()
        }
        return true
    }

    // MARK: Showing

    private func show(_ spec: TileSpec, kind: HoverCardKind, tile: CGRect, look: Look, host: CardHost) {
        guard let window = host.window(), window.isVisible, host.bar.width > 1 else { return }
        generation += 1
        lastNear = Date()
        PreviewController.shared.close()
        if card?.spec.id != spec.id { typing = false }
        self.host = host
        self.tile = tile
        let (place, frame) = Self.stand(host, window: window, tile: tile)
        let panel = panel ?? make()
        self.panel = panel
        panel.setFrame(frame, display: true)
        let next = Card(spec: spec, kind: kind, look: look, place: place)
        if open, card != nil {
            // From one widget to the next the card slides and changes size.
            withAnimation(Self.motion) { card = next }
        } else {
            card = next
            panel.orderFrontRegardless()
            // One turn of the run loop later, so the card is seen growing from nothing.
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard self.card == next else { return }
                    withAnimation(Self.motion) { self.open = true }
                }
            }
            return
        }
        panel.orderFrontRegardless()
    }

    /// Where a card stands over a tile, and the frame of the window it is drawn in.
    private static func stand(_ host: CardHost, window: NSWindow, tile: CGRect) -> (CardPlace, NSRect) {
        let screen = host.screen()
        // The bar's top line on the screen, y up. Both dock windows count y down from their top.
        let line = window.frame.maxY - host.bar.minY
        let dx = window.frame.minX - screen.minX
        let place = CardPlace(
            bar: CGRect(x: host.bar.minX + dx, y: headroom, width: host.bar.width, height: host.bar.height),
            tile: CGRect(x: tile.minX + dx, y: headroom + tile.minY - host.bar.minY, width: tile.width, height: tile.height),
            barRadius: host.barRadius, room: screen.width
        )
        // The window reaches a little way down over the bar, for the corner of a card at its end.
        let drop = (host.bar.height / 2).rounded()
        return (place, NSRect(x: screen.minX, y: line - drop, width: screen.width, height: headroom + drop))
    }

    /// Called when a bar, or a tile in it, has moved or changed size. The open card goes along.
    func moved(_ host: CardHost, tile: (id: String, frame: CGRect)? = nil) {
        guard card != nil, self.host === host else { return }
        if let tile {
            guard tile.id == card?.spec.id else { return }
            self.tile = tile.frame
        }
        moveTask?.cancel()
        moveTask = Task { [weak self] in
            // The dock's window takes its new size after its content has.
            try? await Task.sleep(nanoseconds: 60_000_000)
            guard !Task.isCancelled, let self, self.open, let card = self.card, let window = host.window(), host.bar.width > 1 else { return }
            let (place, frame) = Self.stand(host, window: window, tile: self.tile)
            if self.panel?.frame != frame { self.panel?.setFrame(frame, display: true) }
            if place != card.place { withAnimation(Self.motion) { self.card?.place = place } }
        }
    }

    /// The displays have changed. The card goes along with its dock, or closes when that dock is gone.
    func followDock() {
        guard card != nil, let host else { return }
        if host.window() == nil { close() } else { moved(host) }
    }

    /// A dock has hidden. A card that is about to come over the dock of another display still comes.
    func dockLeft(_ window: NSWindow) {
        if let hoveredHost, hoveredHost.window() !== window { return }
        close()
    }

    func close() {
        showTask?.cancel()
        hideTask?.cancel()
        typing = false
        waiting = nil
        // Its popover hangs on a view in the card, which is about to go.
        if DockUI.shared.popover == Self.volume { DockUI.shared.popover = nil }
        guard card != nil else { return }
        generation += 1
        let gen = generation
        moveTask?.cancel()
        if panel?.isKeyWindow == true { panel?.resignKey() }
        withAnimation(Self.leaving) { open = false }
        if pointer.value != nil { pointer.send(nil) }
        after(0.24) {
            guard gen == self.generation else { return }
            self.card = nil
            self.panel?.orderOut(nil)
        }
    }

    private static var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    static var motion: Animation { still ? .easeOut(duration: 0.12) : .spring(response: 0.38, dampingFraction: 0.82) }
    private static var leaving: Animation { .easeOut(duration: still ? 0.12 : 0.18) }

    private func make() -> DockPanel {
        let panel = DockPanel(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 400),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        let host = SizingHostingView(rootView: HoverCardsRoot())
        host.sizingOptions = []
        panel.contentView = host
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.typing = false
                if self.hovered == nil { self.scheduleHide() }
            }
        }
        return panel
    }
}

private struct HoverCardsRoot: View {
    @ObservedObject private var cards = HoverCards.shared

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.background(PointerTracker { HoverCards.shared.point(NSEvent.mouseLocation) })
            if let card = cards.card {
                HoverCardView(card: card, open: cards.open)
            }
        }
        .ignoresSafeArea()
    }
}

/// Says that the pointer has come, moved or left, also while another app is in front.
private struct PointerTracker: NSViewRepresentable {
    let onMove: () -> Void

    func makeNSView(context: Context) -> Tracker {
        let view = Tracker()
        view.onMove = onMove
        return view
    }

    func updateNSView(_ view: Tracker, context: Context) { view.onMove = onMove }

    final class Tracker: NSView {
        var onMove: (() -> Void)?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil
            ))
        }

        override func mouseEntered(with event: NSEvent) { onMove?() }
        override func mouseMoved(with event: NSEvent) { onMove?() }
        override func mouseExited(with event: NSEvent) { onMove?() }
    }
}

// MARK: The shape

/// The outline of a card on the bar's top line. Filled, it also covers the bar's own hairline
/// between the shoulders, and the notch a rounded end of the bar leaves under a card that stands
/// at that end.
struct CardShape: Shape {
    var x: CGFloat
    var width: CGFloat
    var height: CGFloat
    /// 1 has a hollow shoulder on that side, 0 runs straight down into the side of the bar.
    var left: CGFloat
    var right: CGFloat
    let floating: Bool
    let bar: CGRect
    let barRadius: CGFloat
    /// True gives the open line around the card, for the hairline.
    var edge = false

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>>> {
        get { .init(.init(x, width), .init(height, .init(left, right))) }
        set {
            x = newValue.first.first
            width = newValue.first.second
            height = newValue.second.first
            left = newValue.second.second.first
            right = newValue.second.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let h = max(height, 0)
        guard h > 0.5 else { return Path() }
        let inset: CGFloat = edge ? 0.5 : 0
        let line = bar.minY
        if floating {
            let lift: CGFloat = 8
            let r = max(min(CardPlace.corner, h / 2) - inset, 0)
            return Path(roundedRect: CGRect(x: x, y: line - lift - h, width: width, height: h).insetBy(dx: inset, dy: inset), cornerRadius: r, style: .continuous)
        }
        let minX = x + inset, maxX = x + width - inset
        let top = line - h + inset
        let base = line + inset
        let corner = min(CardPlace.corner, h / 2) - inset
        let drop = min(barRadius * 1.6, bar.height / 2)
        let a = min(CardPlace.shoulder, h / 2) * min(max(left, 0), 1)
        let b = min(CardPlace.shoulder, h / 2) * min(max(right, 0), 1)
        let flushLeft = left < 0.01, flushRight = right < 0.01

        var path = Path()
        if flushLeft {
            path.move(to: CGPoint(x: minX, y: line + (edge ? drop : 1)))
        } else {
            path.move(to: CGPoint(x: minX - a, y: base))
            path.addArc(tangent1End: CGPoint(x: minX, y: base), tangent2End: CGPoint(x: minX, y: base - a), radius: a)
        }
        path.addArc(tangent1End: CGPoint(x: minX, y: top), tangent2End: CGPoint(x: minX + corner, y: top), radius: corner)
        path.addArc(tangent1End: CGPoint(x: maxX, y: top), tangent2End: CGPoint(x: maxX, y: top + corner), radius: corner)
        if flushRight {
            path.addLine(to: CGPoint(x: maxX, y: line + (edge ? drop : 1)))
        } else {
            path.addArc(tangent1End: CGPoint(x: maxX, y: base), tangent2End: CGPoint(x: maxX + b, y: base), radius: b)
        }
        if edge { return path }
        if !flushRight { path.addLine(to: CGPoint(x: maxX + b, y: line + 1)) }
        if !flushLeft { path.addLine(to: CGPoint(x: minX - a, y: line + 1)) }
        path.closeSubpath()
        if flushLeft || flushRight {
            // What the bar's rounded end leaves open, with the hairline that runs around it.
            let inside = Path(roundedRect: bar.insetBy(dx: 1, dy: 1), cornerRadius: max(barRadius - 1, 0), style: .continuous)
            if flushLeft {
                path.addPath(Path(CGRect(x: bar.minX, y: line + 1, width: drop, height: drop - 1)).subtracting(inside))
            }
            if flushRight {
                path.addPath(Path(CGRect(x: bar.maxX - drop, y: line + 1, width: drop, height: drop - 1)).subtracting(inside))
            }
        }
        return path
    }
}

/// The card in its window: the grown bar, and the content that comes into view as it grows.
struct HoverCardView: View {
    let card: HoverCards.Card
    let open: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The card's own style: the bar's colors, with every gauge and sign allowed its color.
    private var style: TileStyle {
        var look = card.look
        look.barHex = look.barColors[0].hexString
        // The card is one solid pane, so its ink answers to the bar alone, however strong the tiles are.
        look.barOpacity = 1
        look.blur = false
        look.tileOpacity = 0
        look.vivid = true
        var style = TileStyle(h: 56, look: look)
        if CardInk.deep(style) { style.dimness = 0.76 }
        return style
    }

    var body: some View {
        let size = card.kind.size
        let place = card.place
        let fit = place.fit(size.width)
        let grown = open || reduceMotion
        let shape = CardShape(
            x: fit.x, width: size.width, height: grown ? size.height : 0,
            left: fit.flushLeft ? 0 : 1, right: fit.flushRight ? 0 : 1,
            floating: fit.floating, bar: place.bar, barRadius: place.barRadius
        )
        var edge = shape
        edge.edge = true
        let line = place.bar.minY - (fit.floating ? 8 : 0)
        // A card that grows out of the bar is square where it meets it.
        let foot = fit.floating ? CardPlace.corner : 0
        return GeometryReader { room in
            // The gradient of the bar goes on through the card's foot; above the bar it holds its first color.
            let start = place.bar.minY / max(room.size.height, 1)
            let end = place.bar.maxY / max(room.size.height, 1)
            ZStack(alignment: .topLeading) {
                shape.fill(LinearGradient(
                    colors: card.look.barColors, startPoint: UnitPoint(x: 0.5, y: start), endPoint: UnitPoint(x: 0.5, y: end)
                ))
                .allowsHitTesting(false)
                ZStack(alignment: .topLeading) {
                    HoverCardContent(spec: card.spec, kind: card.kind)
                        .frame(width: size.width, height: size.height)
                        .id(card.spec.id)
                        .transition(.opacity)
                }
                .frame(width: size.width, height: size.height)
                // On macOS 26 a click between the words of a card went to the window behind. The fill above
                // takes no clicks, so this pane does: nothing of it is clear, and it is not seen, as it
                // has the color the fill has there.
                .background(card.look.barColors[0], in: UnevenRoundedRectangle(
                    topLeadingRadius: CardPlace.corner, bottomLeadingRadius: foot, bottomTrailingRadius: foot, topTrailingRadius: CardPlace.corner,
                    style: .continuous
                ))
                .background {
                    // The pointer may cross the strip between the card and the widget.
                    Color.clear.onHoverAlways { HoverCards.shared.cardHover($0) }.padding(.bottom, fit.floating ? -16 : -8)
                }
                .opacity(open ? 1 : 0)
                .blur(radius: open || reduceMotion ? 0 : 6)
                .offset(x: fit.x, y: line - size.height)
                .frame(width: room.size.width, height: room.size.height, alignment: .topLeading)
                .mask(shape)
                edge.stroke(card.look.barEdge, lineWidth: 1).allowsHitTesting(false)
            }
        }
        .opacity(reduceMotion && !open ? 0 : 1)
        .environment(\.tile, style)
        .environment(\.colorScheme, style.isLight ? .light : .dark)
        .foregroundStyle(style.fg)
    }
}

private struct HoverCardContent: View {
    let spec: TileSpec
    let kind: HoverCardKind

    var body: some View {
        switch kind {
        case .clock: WorldClockCard(spec: spec)
        case .calendar: CalendarCard()
        case .weather: WeatherCard()
        case .music: MusicHoverCard()
        case .system: SystemCard(start: spec.kind)
        }
    }
}

// MARK: Hooks in the dock

/// Opens a widget's card while the pointer rests on it.
struct HoverCardTile: ViewModifier {
    let spec: TileSpec
    let look: Look
    let host: CardHost
    @State private var frame = CGRect.zero

    func body(content: Content) -> some View {
        if HoverCardKind(spec.kind) != nil {
            content
                .background(GeometryReader { g in
                    Color.clear
                        .onAppear { frame = g.frame(in: .global) }
                        .onChange(of: g.frame(in: .global)) { _, new in
                            frame = new
                            HoverCards.shared.moved(host, tile: (spec.id, new))
                        }
                })
                .onHoverAlways { inside in
                    if inside {
                        HoverCards.shared.entered(spec, tile: frame, look: look, host: host)
                    } else {
                        HoverCards.shared.exited(spec.id)
                    }
                }
                .onChange(of: look) { _, new in HoverCards.shared.recolor(spec.id, new, host) }
                .onDisappear { HoverCards.shared.gone(spec.id, host) }
        } else {
            content
        }
    }
}

/// Tells a dock's card host where its bar is.
struct CardBar: ViewModifier {
    let host: CardHost
    let radius: CGFloat

    func body(content: Content) -> some View {
        content.background(GeometryReader { g in
            Color.clear
                .onAppear { set(g.frame(in: .global)) }
                .onChange(of: g.frame(in: .global)) { _, new in set(new) }
                .onChange(of: radius) { host.barRadius = radius }
        })
    }

    private func set(_ frame: CGRect) {
        host.bar = frame
        host.barRadius = radius
        HoverCards.shared.moved(host)
    }
}

/// A card over a made-up dock, for the snapshots.
struct HoverCardDemo: View {
    let kind: TileKind?
    let look: Look
    /// Where the widget stands among the others.
    let slot: Int
    let short: Bool

    var body: some View {
        var tiles = short ? [] : [TileSpec(.digitalClock), TileSpec(.weather), TileSpec(.network), TileSpec(.disk), TileSpec(.daysLeft)].filter { $0.kind != kind }
        if let kind { tiles.insert(TileSpec(kind), at: min(slot, tiles.count)) }
        let style = TileStyle(h: 56, look: look)
        return GeometryReader { room in
            HStack(spacing: 8) {
                ForEach(tiles) { spec in
                    TileContent(spec: spec).anchorPreference(key: Spots.self, value: .bounds) { [spec.id: $0] }
                }
            }
            .padding(12)
            .fixedSize()
            .environment(\.tile, style)
            .background(BarSurface(look: look, radius: CGFloat(look.radius)))
            .transformAnchorPreference(key: Spots.self, value: .bounds) { $0["bar"] = $1 }
            .frame(width: room.size.width, height: room.size.height - 10, alignment: .bottom)
        }
        .overlayPreferenceValue(Spots.self) { spots in
            GeometryReader { room in
                if let kind, let spec = tiles.first(where: { $0.kind == kind }), let card = HoverCardKind(kind),
                   let bar = spots["bar"], let tile = spots[spec.id] {
                    let foot = room[bar]
                    HoverCardView(
                        card: HoverCards.Card(
                            spec: spec, kind: card, look: look,
                            place: CardPlace(bar: foot, tile: room[tile], barRadius: CGFloat(look.radius), room: room.size.width)
                        ),
                        open: true
                    )
                    .frame(height: foot.minY + (foot.height / 2).rounded())
                }
            }
        }
    }

    private struct Spots: PreferenceKey {
        static let defaultValue: [String: Anchor<CGRect>] = [:]
        static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
            value.merge(nextValue()) { $1 }
        }
    }
}
