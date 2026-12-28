import AppKit
import SwiftUI

// The notch panel: a black shape that hangs from the top of each display. On a MacBook with a
// notch it grows out of the notch; on any other display it is a small pill under the top edge.
// It has three states: at rest (with the live activities beside it), a short notice, and open.

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // ⌘V and the other editing keys, even while Perch is not the active app (EditMenu).
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        EditMenu.perform(event) || super.performKeyEquivalent(with: event)
    }
}

/// What the panel looks like at one moment.
enum NotchDisplay: Equatable {
    case compact, notice, expanded
}

/// The measurements of one display's panel.
struct NotchGeometry: Equatable {
    /// True on a display with a camera housing.
    var hasNotch = false
    /// The housing itself, or the pill at rest on a display without one.
    var pill = CGSize(width: 180, height: 26)
    /// Gap between the top of the display and the pill. Zero under a housing.
    var gap: CGFloat = 4
    var screenWidth: CGFloat = 1440

    /// Room the open panel keeps free above its toolbar. Under a housing there is none: the
    /// toolbar sits in the band beside the housing, where the menu bar is.
    var top: CGFloat { hasNotch ? 0 : 8 }
    /// Height of the toolbar row of the open panel.
    var bar: CGFloat { hasNotch ? max(pill.height, 30) : NotchLayout.toolbar }
    var expanded: CGSize {
        CGSize(
            width: min(screenWidth - 40, NotchLayout.width),
            height: top + bar + NotchLayout.barGap + NotchStore.tileHeight + NotchLayout.inset
        )
    }
    /// The window is this big at all times; the shape is drawn inside it.
    /// It spans the display and reaches below the panel, for the dimming behind an open panel.
    var canvas: CGSize { CGSize(width: max(screenWidth, expanded.width + 60), height: expanded.height + gap + 190) }
}

/// What runs beside the pill while the panel is closed.
struct NotchActivity: Equatable {
    /// A track is loaded, playing or paused. The pill dims a paused one.
    var music = false
    var timer = false
    /// True while the timer shows a hundred minutes or more, which takes one more digit.
    var longTimer = false

    /// Room for the other live things: Claude Code, a recording, a focus session, a sleep timer.
    var extraLeft: CGFloat = 0
    var extraRight: CGFloat = 0

    var isEmpty: Bool { !music && !timer && extraLeft == 0 && extraRight == 0 }
    var left: CGFloat { (music ? 26 : 0) + (timer ? 24 : 0) + extraLeft }
    var right: CGFloat { (music ? 26 : 0) + (timer ? 90 : 0) + extraRight }

    @MainActor
    static var current: NotchActivity {
        let prefs = NotchPrefs.shared
        return NotchActivity(
            music: prefs.showMusic && MediaController.shared.now != nil,
            timer: prefs.showTimer && (Countdown.shared.active || Pomodoro.shared.running),
            longTimer: (Countdown.shared.active ? Countdown.shared.remaining : Pomodoro.shared.remaining) >= 6000,
            extraLeft: LiveStatus.shared.leftWidth,
            extraRight: LiveStatus.shared.rightWidth
        )
    }
}

enum NotchLayout {
    /// Height of the toolbar where it has a row of its own: no housing, or the detached window.
    static let toolbar: CGFloat = 36
    /// Width of the open panel.
    static let width: CGFloat = 780
    /// Space between what the open panel holds and its edge.
    static let inset: CGFloat = 12
    /// Space between the toolbar row and the tiles under it.
    static let barGap: CGFloat = 4
    /// Space between the housing and the first thing beside it, at rest.
    static let wingGap: CGFloat = 8
    /// Black to the left of the artwork, at rest under a housing.
    static let artEdge: CGFloat = 6

    /// The side of the artwork at rest: the height of the band less 4 above and below.
    static func artSide(_ g: NotchGeometry) -> CGFloat { max(g.pill.height - 8, 12) }

    /// How far the shape at rest reaches out on each side of the housing. Each side is only as
    /// wide as what it shows, so nothing floats in a stretch of empty black.
    static func wings(_ g: NotchGeometry, _ activity: NotchActivity) -> (left: CGFloat, right: CGFloat) {
        // Every item is counted with the space that follows it.
        let item = max(g.pill.height - 10, 12) + 6
        let left = activity.extraLeft + (activity.music ? artSide(g) + 6 : 0) + (activity.timer ? item : 0)
        let right = activity.extraRight + (activity.music ? 24 : 0) + (activity.timer ? (activity.longTimer ? 99 : 90) : 0)
        // The space after the last item gives way to the gap at the housing, then comes the outer edge.
        let edge = activity.music && activity.extraLeft == 0 ? artEdge : 10
        return (left > 0 ? left - 6 + wingGap + edge : 0, right > 0 ? right + 12 : 0)
    }

    /// How far the shape sits to the right of the middle of the display. Only at rest under a
    /// housing, when its two sides differ.
    static func shift(_ display: NotchDisplay, _ g: NotchGeometry, _ activity: NotchActivity) -> CGFloat {
        guard display == .compact, g.hasNotch else { return 0 }
        let sides = wings(g, activity)
        return (sides.right - sides.left) / 2
    }

    static func size(_ display: NotchDisplay, _ g: NotchGeometry, _ activity: NotchActivity, _ notice: Notice?) -> CGSize {
        switch display {
        case .expanded:
            return g.expanded
        case .notice:
            let width: CGFloat = notice?.isSlim == true ? 280 : 320
            return CGSize(width: max(width, g.pill.width + 80), height: (g.hasNotch ? g.pill.height : 0) + 58)
        case .compact:
            if g.hasNotch {
                let sides = wings(g, activity)
                return CGSize(width: g.pill.width + sides.left + sides.right, height: g.pill.height)
            }
            return CGSize(width: max(g.pill.width, activity.isEmpty ? 0 : activity.left + activity.right + 40), height: g.pill.height)
        }
    }
}

/// The panel of one display.
@MainActor
final class NotchSurface: ObservableObject {
    let screenID: CGDirectDisplayID
    let panel: NotchPanel
    @Published var expanded = false
    /// True while the pointer rests on the closed pill. A pill that opens on a click only swells a
    /// little to answer it.
    @Published var hovering = false
    @Published var geometry: NotchGeometry
    fileprivate var screenFrame: CGRect
    fileprivate var hoverSince: Date?
    fileprivate var outsideSince: Date?
    /// The shape on the screen as last worked out. Pointer events are checked against this copy,
    /// so a moving pointer costs one comparison per panel.
    fileprivate var hitRect = CGRect.zero
    /// Whether the pointer was on the panel at the last look.
    fileprivate var pointerInside = false
    /// True until the pointer has left once: after Escape, and for a pointer that came to a notice.
    /// Resting there does not open the panel then. A click does.
    fileprivate var waitsForLeave = false

    fileprivate init(screenID: CGDirectDisplayID, geometry: NotchGeometry, screenFrame: CGRect) {
        self.screenID = screenID
        self.geometry = geometry
        self.screenFrame = screenFrame
        panel = NotchPanel(
            contentRect: NSRect(origin: .zero, size: geometry.canvas),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.ignoresMouseEvents = true
        let host = NSHostingView(rootView: NotchRoot(surface: self))
        host.sizingOptions = []
        panel.contentView = host
    }

    func display(notice: Notice?) -> NotchDisplay {
        expanded ? .expanded : notice != nil ? .notice : .compact
    }

    /// The black shape in screen coordinates, as it is now.
    fileprivate var shapeRect: CGRect {
        let notice = NoticeCenter.shared.current
        let display = display(notice: notice)
        let activity = NotchActivity.current
        let size = NotchLayout.size(display, geometry, activity, notice)
        let shift = NotchLayout.shift(display, geometry, activity)
        return CGRect(x: screenFrame.midX - size.width / 2 + shift, y: screenFrame.maxY - geometry.gap - size.height, width: size.width, height: size.height)
    }

    /// Where the pointer counts as on the panel. Open, there is a little room to spare around it.
    /// Closed, the top edge of the display counts, so a pointer pushed against it still opens the panel.
    fileprivate var hoverZone: CGRect {
        expanded ? hitRect.insetBy(dx: -14, dy: -14)
            : CGRect(x: hitRect.minX, y: hitRect.minY, width: hitRect.width, height: hitRect.height + geometry.gap + 2)
    }

    /// Puts the panel on the screen for the first time.
    fileprivate func fadeIn() {
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            panel.animator().alphaValue = 1
        }
    }

    fileprivate func place() {
        let canvas = geometry.canvas
        panel.setFrame(
            NSRect(x: screenFrame.midX - canvas.width / 2, y: screenFrame.maxY - canvas.height, width: canvas.width, height: canvas.height),
            display: true
        )
    }
}

@MainActor
final class NotchController: ObservableObject {
    static let shared = NotchController()
    /// Seconds the pointer is away from the open panel before it closes.
    private static let closeDelay = 0.25

    @Published private(set) var surfaces: [NotchSurface] = []
    /// True while something else owns the screen (the full-screen player).
    var suspended = false {
        didSet {
            guard suspended != oldValue else { return }
            for surface in surfaces { suspended ? surface.panel.orderOut(nil) : surface.panel.orderFrontRegardless() }
        }
    }
    /// Keeps an open panel open whatever the pointer does, for the development aid that measures it.
    var pinnedOpen = false
    /// The panel opened from the keyboard. It stays open until the key comes again, Escape, or the
    /// pointer has been on it and left.
    private weak var heldByKey: NotchSurface?
    private var running = false
    private var timer: Timer?
    private var monitors: [Any] = []
    /// Hears Escape while a panel is open. A panel the pointer opened is not the key window: the app
    /// in front keeps the keys, and gets this one too. Works with Accessibility only.
    private var escapeMonitor: Any?
    private let dragBoard = NSPasteboard(name: .drag)
    private var dragCountAtRest = NSPasteboard(name: .drag).changeCount
    private var lastTick = Date.distantPast
    private var detached: NSPanel?

    private init() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }
    }

    /// Follows the settings: shows the panels, or takes them away.
    func apply() {
        NotchPrefs.shared.enabled ? start() : stop()
    }

    private func start() {
        if !running {
            running = true
            // The pointer drives everything: its moves are watched, and each state that has to
            // last a moment (resting on the pill, being away from the open panel) asks for one
            // later look. The timer is a slow safety net (four looks a second).
            timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
            timer?.tolerance = 0.08
            if let global = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { [weak self] _ in
                MainActor.assumeIsolated { self?.pointerMoved() }
            }) { monitors.append(global) }
            if let local = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .keyDown], handler: { [weak self] event in
                MainActor.assumeIsolated { self?.local(event) ?? event }
            }) { monitors.append(local) }
        }
        NotchKey.shared.apply(running: true)
        rebuild()
    }

    /// Opens the panel on the display with the pointer, or closes whatever is open. For the key.
    func toggleFromKey() {
        if let open = surfaces.first(where: { $0.expanded }) {
            collapse(open)
            open.waitsForLeave = true
            return
        }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        let number = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        guard let surface = surfaces.first(where: { $0.screenID == number }) ?? surfaces.first else { return }
        expand(surface)
        heldByKey = surface
        // Key, so that Escape works without a click.
        surface.panel.makeKeyAndOrderFront(nil)
    }

    private func stop() {
        guard running else { return }
        running = false
        NotchKey.shared.apply(running: false)
        timer?.invalidate()
        timer = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        surfaces.forEach { $0.panel.orderOut(nil) }
        surfaces = []
        watchEscape()
        NotchStore.shared.visible = false
        MediaController.shared.hold("notch", false)
    }

    static func geometry(for screen: NSScreen) -> NotchGeometry {
        let prefs = NotchPrefs.shared
        var g = NotchGeometry()
        g.screenWidth = screen.frame.width
        if screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            g.hasNotch = true
            g.pill = CGSize(width: max(screen.frame.width - left.width - right.width, 120), height: screen.safeAreaInsets.top)
            g.gap = 0
        } else {
            let bar = screen.frame.maxY - screen.visibleFrame.maxY
            g.pill = CGSize(width: prefs.islandWidth, height: prefs.islandHeight)
            g.gap = bar > g.pill.height ? ((bar - g.pill.height) / 2).rounded() : 4
        }
        return g
    }

    func rebuild() {
        guard running else { return }
        let prefs = NotchPrefs.shared
        var screens = NSScreen.screens
        if !prefs.allScreens {
            let builtIn = screens.filter { $0.safeAreaInsets.top > 0 }
            screens = builtIn.isEmpty ? Array(screens.prefix(1)) : builtIn
        }
        var kept: [NotchSurface] = []
        for screen in screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { continue }
            let geometry = Self.geometry(for: screen)
            let known = surfaces.first { $0.screenID == number }
            let surface = known ?? NotchSurface(screenID: number, geometry: geometry, screenFrame: screen.frame)
            surface.screenFrame = screen.frame
            if surface.geometry != geometry { surface.geometry = geometry }
            surface.place()
            if !suspended { known == nil ? surface.fadeIn() : surface.panel.orderFrontRegardless() }
            kept.append(surface)
        }
        // A panel whose display is gone is taken apart: the view holds the surface and the
        // surface holds the panel, so it would otherwise stay alive and keep redrawing.
        for old in surfaces where !kept.contains(where: { $0 === old }) {
            if old.expanded { DockUI.shared.closePopovers() }
            old.expanded = false
            old.panel.orderOut(nil)
            old.panel.contentView = nil
        }
        surfaces = kept
        watchEscape()
        if !surfaces.contains(where: { $0.expanded }), detached?.isVisible != true { NotchStore.shared.visible = false }
        refreshShapes()
        MediaController.shared.hold("notch", prefs.showMusic)
    }

    /// A panel that is never put on the screen, for the snapshot development aid.
    func previewSurface(hasNotch: Bool) -> NotchSurface {
        var geometry = NotchGeometry()
        geometry.hasNotch = hasNotch
        geometry.pill = hasNotch ? CGSize(width: 200, height: 34) : CGSize(width: 180, height: 26)
        geometry.gap = hasNotch ? 0 : 4
        return NotchSurface(screenID: 0, geometry: geometry, screenFrame: CGRect(x: 0, y: 0, width: 1440, height: 900))
    }

    // MARK: Pointer

    private func refreshShapes() {
        for surface in surfaces { surface.hitRect = surface.shapeRect }
    }

    /// Lets clicks through everywhere but on the shape itself.
    private func aim() {
        let mouse = NSEvent.mouseLocation
        for surface in surfaces {
            let inside = surface.hitRect.insetBy(dx: -1, dy: -3).contains(mouse)
            if surface.panel.ignoresMouseEvents == inside { surface.panel.ignoresMouseEvents = !inside }
        }
    }

    private func local(_ event: NSEvent) -> NSEvent? {
        if event.type == .keyDown {
            guard event.keyCode == 53 else { return event }
            let window = NSApp.keyWindow
            let kind = window.map { String(describing: type(of: $0)) } ?? "none"
            let first = window?.firstResponder.map { String(describing: type(of: $0)) } ?? "none"
            let open = surfaces.contains { $0.expanded }
            EdgeProbe.write("ESCAPE key window \(kind), responder \(first), active \(NSApp.isActive), free \(Self.keysAreFree), open \(open)")
            return escape(where: { $0.panel.isKeyWindow }) ? nil : event
        }
        pointerMoved()
        return event
    }

    /// Escape closes whatever is open, the topmost thing first. False when there was nothing.
    private func escape(where fits: (NotchSurface) -> Bool) -> Bool {
        if PlayerWindow.shared.isOpen { PlayerWindow.shared.close(); return true }
        if FolderOverlay.shared.isOpen { FolderOverlay.shared.close(); return true }
        if DockUI.shared.popover != nil { DockUI.shared.popover = nil; return true }
        guard let open = surfaces.first(where: { $0.expanded && (fits($0) || Self.keysAreFree) }) else { return false }
        collapse(open)
        // The pointer mostly rests where the panel was, and would open it again.
        open.waitsForLeave = true
        return true
    }

    /// True while no window of Perch's has a use for Escape. Perch can still be the app with the keyboard
    /// then, as right after Settings was closed, and no other app hears the key. A card over the dock
    /// counts only while somebody types into it.
    private static var keysAreFree: Bool {
        guard let window = NSApp.keyWindow else { return true }
        return window is DockPanel && !(window.firstResponder is NSText)
    }

    /// Listens for Escape in other apps while a panel is open, and at no other time. Without
    /// Accessibility no key arrives, and macOS may ask for a permission nobody needs here.
    private func watchEscape() {
        let open = surfaces.contains { $0.expanded }
        if open, escapeMonitor == nil, AX.trusted {
            escapeMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard event.keyCode == 53, event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]) else { return }
                MainActor.assumeIsolated { _ = self?.escape(where: { _ in true }) }
            }
        } else if !open, let escapeMonitor {
            NSEvent.removeMonitor(escapeMonitor)
            self.escapeMonitor = nil
        }
    }

    private func pointerMoved() {
        // The pointer leaving the shape must give the clicks back to what is under it at once.
        aim()
        // Crossing the edge is looked at right away, because both delays are counted from it.
        let mouse = NSEvent.mouseLocation
        let crossed = surfaces.contains { $0.hoverZone.contains(mouse) != $0.pointerInside }
        if crossed || Date().timeIntervalSince(lastTick) > 0.04 { tick() }
    }

    /// Looks again after a state has had time to last, a hair late so that the time is up by then.
    private func lookAgain(after delay: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay + 0.005) { [weak self] in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    /// True while a drag of files is under way.
    private var draggingFiles: Bool {
        let board = dragBoard
        guard NSEvent.pressedMouseButtons & 1 != 0 else {
            dragCountAtRest = board.changeCount
            return false
        }
        return board.changeCount != dragCountAtRest && board.types?.contains(.fileURL) == true
    }

    private func tick() {
        lastTick = Date()
        guard !suspended else { return }
        refreshShapes()
        aim()
        let mouse = NSEvent.mouseLocation
        let now = Date()
        let files = draggingFiles
        let toClick = NoticeCenter.shared.current?.answersClick == true
        for surface in surfaces {
            let inside = surface.hoverZone.contains(mouse)
            surface.pointerInside = inside
            if surface.expanded {
                // Once the pointer comes to a panel the key opened, the pointer is in charge of it.
                if inside, heldByKey === surface { heldByKey = nil }
                if inside || holdsOpen(surface) {
                    surface.outsideSince = nil
                } else if let since = surface.outsideSince {
                    if now.timeIntervalSince(since) >= Self.closeDelay { collapse(surface) }
                } else {
                    surface.outsideSince = now
                    lookAgain(after: Self.closeDelay)
                }
            } else {
                guard inside else {
                    surface.hoverSince = nil
                    surface.waitsForLeave = false
                    if surface.hovering { surface.hovering = false }
                    continue
                }
                if !surface.hovering { surface.hovering = true }
                // The pointer that comes to a notice is there to click it.
                if toClick { surface.waitsForLeave = true }
                // With a timer's buttons on the pill, the pointer gets time to reach them.
                let wait = NotchActivity.current.timer ? 0.55 : NotchPrefs.shared.openDelay
                // Files open the Shelf, unless that tab was switched off in Settings.
                if files, NotchPrefs.shared.shows(.shelf) {
                    expand(surface, tab: .shelf)
                } else if surface.waitsForLeave {
                    surface.hoverSince = nil
                } else if NotchPrefs.shared.openOnHover, NSEvent.pressedMouseButtons == 0 {
                    let since = surface.hoverSince ?? now
                    if now.timeIntervalSince(since) >= wait {
                        expand(surface)
                    } else if surface.hoverSince == nil {
                        surface.hoverSince = now
                        lookAgain(after: wait)
                    }
                }
            }
        }
    }

    /// Things that keep an open panel open while the pointer is elsewhere.
    private func holdsOpen(_ surface: NotchSurface) -> Bool {
        if pinnedOpen || heldByKey === surface || DockUI.shared.popover != nil || NSEvent.pressedMouseButtons != 0 { return true }
        // A menu or an alert opened from the panel: the pointer is on it, not on the panel.
        if RunLoop.current.currentMode == .eventTracking || NSApp.modalWindow != nil { return true }
        if !(surface.panel.childWindows ?? []).isEmpty { return true }
        return FolderOverlay.shared.isOpen
    }

    func expand(_ surface: NotchSurface, tab: NotchTab? = nil) {
        if let tab { NotchStore.shared.tab = tab }
        guard !surface.expanded else { return }
        surface.hoverSince = nil
        surface.outsideSince = nil
        surface.hovering = false
        surface.waitsForLeave = false
        NotchStore.shared.visible = true
        Wallpaper.shared.load()
        surface.expanded = true
        watchEscape()
        refreshShapes()
        aim()
    }

    func collapse(_ surface: NotchSurface) {
        guard surface.expanded else { return }
        if heldByKey === surface { heldByKey = nil }
        surface.expanded = false
        watchEscape()
        surface.hoverSince = nil
        NotchStore.shared.editing = false
        surface.panel.makeFirstResponder(nil)
        if !surfaces.contains(where: { $0.expanded }), detached?.isVisible != true { NotchStore.shared.visible = false }
        refreshShapes()
        aim()
    }

    /// Brings a window back when the place it remembers is on a display that is no longer there.
    static func keepOnScreen(_ window: NSWindow) {
        guard !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(window.frame) }) else { return }
        window.center()
    }

    func collapseAll() {
        surfaces.forEach(collapse)
    }

    // MARK: Detached window

    /// The open panel as a window of its own that stays where it is put.
    func detach() {
        collapseAll()
        if detached == nil {
            let size = CGSize(
                width: NotchLayout.width,
                height: 4 + NotchLayout.toolbar + NotchLayout.barGap + NotchStore.tileHeight + NotchLayout.inset
            )
            let panel = NotchPanel(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
            )
            panel.isFloatingPanel = true
            panel.level = .floating
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = true
            panel.isMovableByWindowBackground = true
            panel.hidesOnDeactivate = false
            panel.becomesKeyOnlyIfNeeded = true
            let host = NSHostingView(rootView: DetachedNotch().frame(width: size.width, height: size.height))
            host.sizingOptions = []
            panel.contentView = host
            panel.center()
            panel.setFrameAutosaveName("PerchDetachedNotch")
            // The remembered frame can be from an older, wider layout: keep the place, not the size.
            panel.setContentSize(size)
            Self.keepOnScreen(panel)
            detached = panel
        }
        NotchStore.shared.visible = true
        detached?.orderFrontRegardless()
    }

    /// Shows the detached window on one tab, or puts it away when it already shows that tab.
    func toggleDetached(tab: NotchTab) {
        if detached?.isVisible == true, NotchStore.shared.tab == tab {
            closeDetached()
            return
        }
        NotchStore.shared.tab = tab
        detach()
    }

    func closeDetached() {
        detached?.orderOut(nil)
        if !surfaces.contains(where: { $0.expanded }) { NotchStore.shared.visible = false }
    }
}
