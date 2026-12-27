import AppKit
import SwiftUI

// A dock on every display. The main display shows the current Space, as before. Each other
// display shows a Space of its own, so its tiles, apps and colors can differ. No two displays
// show the same Space at once: a tile exists once on the screen, and so does its popover.

/// A display as the docks see it: the name it keeps, its place, and whether it is the main one.
/// What opens over a dock remembers its display this way. The place alone would not do, because the
/// next main display takes the place of one that is gone.
struct DisplaySpot: Equatable {
    var key: String?
    var frame: CGRect
    var main: Bool

    /// The displays there are now, the main one first.
    @MainActor
    static var all: [DisplaySpot] {
        NSScreen.screens.enumerated().map { DisplaySpot(key: SecondaryDocks.key(for: $1), frame: $1.frame, main: $0 == 0) }
    }

    /// This display as it is now, or nil when it is gone. For what hangs on a dock, a display that
    /// became the main one, or no longer is it, counts as gone too: it has another dock now.
    func now(among displays: [DisplaySpot], dock: Bool) -> DisplaySpot? {
        guard let same = displays.first(where: { key == nil ? $0.frame == frame : $0.key == key }),
              !dock || same.main == main
        else { return nil }
        return same
    }

    /// Where something on this display is once the display is `new`. A dock stands in the middle of
    /// the foot of its display and a notch panel in the middle of its top, and both keep that place.
    func carry(_ rect: CGRect, to new: DisplaySpot, foot: Bool) -> CGRect {
        rect.offsetBy(dx: new.frame.midX - frame.midX, dy: foot ? new.frame.minY - frame.minY : new.frame.maxY - frame.maxY)
    }
}

/// What a bar is made of, as far as its width goes. Every tile is a multiple of the tile height
/// wide, so that width is a simple sum. The docks of all displays are sized by this one rule.
@MainActor
struct BarLoad {
    private var units: CGFloat = 0
    private var fixed: CGFloat = 0
    private var pieces = 0

    /// A tile of the bar. The old row of pinned apps is as wide as the items in it.
    mutating func add(_ tile: TileSpec, row: [DockItem]) {
        guard tile.kind == .apps else {
            // A gap is narrower than its size says (TileSpec.width).
            units += tile.kind == .spacer ? tile.width(100) / 100 : tile.size.units
            pieces += 1
            return
        }
        if row.isEmpty {
            fixed += DockModel.emptyAppsWidth
            pieces += 1
        }
        for item in row {
            switch item.kind {
            case .app: units += 1
            case .spacer: units += item.spacer.fraction
            case .divider: fixed += 5.5
            }
            pieces += 1
        }
    }

    /// Open apps that are not in the dock, behind a thin line.
    mutating func add(open count: Int) {
        guard count > 0 else { return }
        fixed += 5.5
        units += CGFloat(count)
        pieces += count + 1
    }

    /// The tile height (and icon size) that keeps the bar inside a display this wide.
    func iconSize(preferred: Double, spacing: Double, screenWidth: CGFloat) -> CGFloat {
        // Screen margins, the bar's own padding, and the gaps between the pieces.
        let room = screenWidth - 48 - 20 - 12 - fixed - CGFloat(spacing) * CGFloat(max(pieces - 1, 0))
        return max(24, min(CGFloat(preferred), (room / max(units, 1)).rounded(.down)))
    }
}

extension DockUI {
    /// For a dock or a panel that goes, with the views its popovers hang on. A popover that stayed
    /// marked as open would keep every other dock from hiding, and nobody could close it.
    func closePopovers() {
        popover = nil
        Shelf.shared.popoverOpen = false
    }
}

@MainActor
final class SecondaryDocks: ObservableObject {
    static let shared = SecondaryDocks()

    private final class Dock {
        let key: String
        let panel: DockPanel
        var screenFrame: CGRect
        var size = CGSize(width: 400, height: 110)
        var hidden = false
        var lastInside = Date()

        @MainActor
        init(key: String, screenFrame: CGRect) {
            self.key = key
            self.screenFrame = screenFrame
            panel = DockPanel(
                contentRect: NSRect(x: 0, y: 0, width: 400, height: 110),
                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
            )
            panel.isFloatingPanel = true
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)))
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = false
            panel.hidesOnDeactivate = false
            panel.isMovable = false
            panel.isReleasedWhenClosed = false
            panel.becomesKeyOnlyIfNeeded = true
        }

        var frame: NSRect {
            let width = min(size.width, screenFrame.width)
            return NSRect(
                x: screenFrame.midX - width / 2, y: hidden ? screenFrame.minY - size.height : screenFrame.minY,
                width: width, height: size.height
            )
        }
    }

    private var docks: [String: Dock] = [:]
    private var timer: Timer?
    /// The menu that is open, and the display it was opened on.
    private var menu: (open: NSMenu, spot: DisplaySpot)?

    private init() {
        let center = NotificationCenter.default
        center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.closeLostMenu()
                self?.apply()
            }
        }
        center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] note in
            let open = note.object as? NSMenu
            MainActor.assumeIsolated {
                // Opened by a click, so the pointer is on its display.
                let mouse = NSEvent.mouseLocation
                guard let open, let spot = DisplaySpot.all.first(where: { $0.frame.contains(mouse) }) else { return }
                self?.menu = (open, spot)
            }
        }
        center.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.menu = nil }
        }
    }

    /// Closes a menu whose display is gone.
    private func closeLostMenu() {
        guard let menu, menu.spot.now(among: DisplaySpot.all, dock: false) == nil else { return }
        menu.open.cancelTracking()
        self.menu = nil
    }

    /// A name for a display that stays the same when it is unplugged and connected again.
    static func key(for screen: NSScreen) -> String? {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue()
        else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }

    /// Shows a dock on every display but the main one, or takes them away, to match the settings.
    func apply() {
        let prefs = Prefs.shared
        let store = LayoutStore.shared
        var wanted: [String: NSScreen] = [:]
        if prefs.dockEnabled, prefs.perDisplay {
            for screen in NSScreen.screens.dropFirst() {
                if let key = Self.key(for: screen) { wanted[key] = screen }
            }
        }
        for (key, dock) in docks where wanted[key] == nil {
            // What is open over it goes with it.
            FolderOverlay.shared.dockGone(key)
            DockUI.shared.closePopovers()
            dock.panel.orderOut(nil)
            dock.panel.contentView = nil
            docks[key] = nil
        }
        for (key, screen) in wanted {
            store.ensureSpace(forDisplay: key)
            let dock = docks[key] ?? make(key: key, screen: screen)
            if dock.screenFrame != screen.frame {
                dock.screenFrame = screen.frame
                // Its tiles are as large as the display lets them be.
                objectWillChange.send()
            }
            dock.panel.setFrame(dock.frame, display: true)
            dock.panel.orderFrontRegardless()
        }
        store.showSpaces(onDisplays: Set(wanted.keys))
        HoverCards.shared.followDock()
        if docks.isEmpty {
            timer?.invalidate()
            timer = nil
        } else if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
        }
    }

    private func make(key: String, screen: NSScreen) -> Dock {
        let dock = Dock(key: key, screenFrame: screen.frame)
        // Before its view is made, which asks how wide the display is.
        docks[key] = dock
        let host = SizingHostingView(rootView: SecondaryDockView(displayKey: key).fixedSize())
        host.sizingOptions = [.intrinsicContentSize]
        host.onIdealSize = { [weak self, weak dock] size in
            guard let dock, size.width > 1, size.height > 1, size != dock.size else { return }
            dock.size = size
            dock.panel.setFrame(dock.frame, display: true)
            _ = self
        }
        dock.panel.contentView = host
        return dock
    }

    func panel(for key: String) -> NSWindow? { docks[key]?.panel }
    func screenFrame(for key: String) -> CGRect { docks[key]?.screenFrame ?? .zero }

    /// The tile height of the dock on a display: the size that is set, or as much of it as that
    /// display has room for.
    func iconSize(for key: String) -> CGFloat {
        let prefs = Prefs.shared
        let width = docks[key]?.screenFrame.width ?? NSScreen.screens.first?.frame.width ?? 1440
        guard let space = LayoutStore.shared.space(onDisplay: key) else { return CGFloat(prefs.iconSize) }
        var load = BarLoad()
        for tile in space.tiles { load.add(tile, row: StaticAppsRow.items(space.pinned)) }
        return load.iconSize(preferred: prefs.iconSize, spacing: prefs.spacing, screenWidth: width)
    }

    /// The same as DockController.barHeight, for the dock on another display. Zero without one there.
    func barHeight(on screen: NSScreen) -> CGFloat {
        guard let key = Self.key(for: screen), let dock = docks[key] else { return 0 }
        return max(dock.size.height - DockMetrics.nameRoom(iconSize: iconSize(for: key)), 0)
    }

    /// Auto-hide, the same way the main dock does it.
    private func tick() {
        let prefs = Prefs.shared
        let mouse = NSEvent.mouseLocation
        for dock in docks.values {
            HoverTracker.TrackingView.check(dock.panel, shown: !dock.hidden && abs(dock.panel.frame.minY - dock.frame.minY) < 1)
            guard prefs.autohide else {
                if dock.hidden { set(dock, hidden: false) }
                continue
            }
            let frame = dock.frame
            if dock.hidden {
                if mouse.y <= dock.screenFrame.minY + 2, mouse.y >= dock.screenFrame.minY, mouse.x >= frame.minX, mouse.x <= frame.maxX {
                    dock.lastInside = Date()
                    set(dock, hidden: false)
                }
                continue
            }
            let headroom = DockMetrics.nameRoom(iconSize: iconSize(for: dock.key))
            let bar = NSRect(x: frame.minX, y: dock.screenFrame.minY, width: frame.width, height: max(frame.height - headroom, 20))
            if DockUI.shared.popover != nil || Shelf.shared.popoverOpen || HoverCards.shared.open || FolderOverlay.shared.isOpen || bar.insetBy(dx: -16, dy: -16).contains(mouse) {
                dock.lastInside = Date()
            } else if Date().timeIntervalSince(dock.lastInside) > prefs.hideDelay {
                set(dock, hidden: true)
            }
        }
    }

    private func set(_ dock: Dock, hidden: Bool) {
        dock.hidden = hidden
        // A hidden dock must not take clicks from a display arranged below this one.
        dock.panel.ignoresMouseEvents = hidden
        NSAnimationContext.runAnimationGroup { context in
            context.duration = hidden ? 0.16 : 0.2
            context.timingFunction = CAMediaTimingFunction(name: hidden ? .easeIn : .easeOut)
            dock.panel.animator().setFrame(dock.frame, display: true)
            dock.panel.animator().alphaValue = hidden ? 0 : 1
        }
    }
}

/// The dock of a display that is not the main one.
struct SecondaryDockView: View {
    let displayKey: String
    @ObservedObject private var store = LayoutStore.shared
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var docks = SecondaryDocks.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cardHost: CardHost
    @State private var room: CGFloat = 0

    init(displayKey: String) {
        self.displayKey = displayKey
        _cardHost = State(initialValue: CardHost(
            window: { SecondaryDocks.shared.panel(for: displayKey) },
            screen: { SecondaryDocks.shared.screenFrame(for: displayKey) }
        ))
    }

    var body: some View {
        if let space = store.space(onDisplay: displayKey) {
            let size = docks.iconSize(for: displayKey)
            let look = space.look
            HStack(spacing: prefs.spacing) {
                if space.tiles.isEmpty {
                    Text("Right-click here to add widgets")
                        .font(.system(size: 12, weight: .medium))
                        .opacity(0.7)
                        .padding(.horizontal, 8)
                        .frame(height: size)
                }
                ForEach(space.tiles) { tile in
                    if tile.kind == .apps {
                        StaticAppsRow(pinned: space.pinned, size: size)
                    } else {
                        TileContent(spec: tile).contextMenu { TileMenu(spec: tile) }
                            .modifier(HoverCardTile(spec: tile, look: look, host: cardHost))
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 11)
            .background(BarSurface(look: look, radius: CGFloat(look.radius) * size / 56))
            .modifier(CardBar(host: cardHost, radius: CGFloat(look.radius) * size / 56))
            .environment(\.tile, TileStyle(h: size, look: look, room: min(room, docks.screenFrame(for: displayKey).width)))
            .foregroundStyle(Prefs.foreground(tint: Color(hex: look.barHex), opacity: look.barOpacity, blur: look.blur))
            .contextMenu { menu(space) }
            .takesDraggedApp(into: space)
            .animation(reduceMotion ? nil : Motion.smooth, value: space.tiles)
            .padding(.horizontal, 24)
            .padding(.top, DockMetrics.nameRoom(iconSize: size))
            .padding(.bottom, prefs.bottomGap)
            .tellsWidth($room)
        }
    }

    @ViewBuilder
    private func menu(_ space: DockSpace) -> some View {
        Menu("Add Widget") {
            ForEach(TileCategory.allCases) { category in
                let kinds = TileKind.library.filter { $0.category == category && $0 != .folder }
                Menu(category.title) {
                    ForEach(kinds) { kind in
                        Button(kind.title) { store.add(kind, toSpace: space.id) }
                    }
                }
            }
        }
        Menu("Show Another Space Here") {
            ForEach(Array(store.spaces.enumerated()), id: \.element.id) { index, other in
                Button("Space " + String(index + 1) + (other.id == space.id ? " (here now)" : other.id == store.space.id ? " (on the main display)" : "")) {
                    store.show(spaceID: other.id, onDisplay: displayKey)
                }
                .disabled(other.id == space.id)
            }
        }
        Button("Edit This Space on the Main Display") {
            if let index = store.spaces.firstIndex(where: { $0.id == space.id }) { store.select(index) }
        }
        Divider()
        Button("Perch Settings…") { AppDelegate.shared?.showSettings() }
    }
}

/// The pinned apps of a Space that is not on the main display: icons that open their app. To
/// reorder or pin apps, bring the Space to the main display.
struct StaticAppsRow: View {
    let pinned: [String]
    let size: CGFloat
    @ObservedObject private var prefs = Prefs.shared

    /// What the row holds, for the size of the bar.
    @MainActor
    static func items(_ pinned: [String]) -> [DockItem] {
        pinned.map { entry in
            guard let style = DockModel.spacerStyle(of: entry) else { return DockItem(id: entry, kind: .app, path: entry, pinned: true) }
            return DockItem(id: entry, kind: .spacer, path: "", pinned: true, spacer: style)
        }
    }

    var body: some View {
        HStack(spacing: prefs.spacing) {
            ForEach(Self.items(pinned)) { item in
                if item.kind == .spacer {
                    Color.clear.frame(width: item.spacer.width(iconSize: size), height: size)
                } else {
                    StaticAppIcon(path: item.path, size: size)
                }
            }
        }
    }
}

private struct StaticAppIcon: View {
    let path: String
    let size: CGFloat
    @ObservedObject private var model = DockModel.shared
    @ObservedObject private var prefs = Prefs.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        let item = DockItem(id: path, kind: .app, path: path, pinned: false)
        let running = model.isRunning(item)
        MovingIcon(path: path, image: model.icon(for: path), hovering: hovering)
            .frame(width: size, height: size)
            .scaleEffect(hovering && prefs.magnify && !reduceMotion ? min(prefs.magnifyScale, 1.2) : 1, anchor: .bottom)
            .animation(Motion.release, value: hovering)
            .overlay(alignment: .bottom) {
                if prefs.indicators && running {
                    Circle().fill(Color.white.opacity(0.7)).frame(width: 4, height: 4).offset(y: 7)
                }
            }
            .contentShape(Rectangle())
            .onHoverAlways { hovering = $0 }
            .onTapGesture { model.open(path: path) }
            .contextMenu {
                Button(running ? "Show" : "Open") { model.open(path: path) }
                if running { Button("Quit") { model.quit(path: path) } }
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
            }
            .help(model.name(for: path))
            .accessibilityLabel(model.name(for: path))
            .accessibilityAddTraits(.isButton)
    }
}
