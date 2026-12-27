import AppKit
import SwiftUI

// A dock on every display. The main display shows the current Space, as before. Each other
// display shows a Space of its own, so its tiles, apps and colors can differ. No two displays
// show the same Space at once: a tile exists once on the screen, and so does its popover.

@MainActor
final class SecondaryDocks {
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

    private init() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.apply() }
        }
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
            dock.panel.orderOut(nil)
            dock.panel.contentView = nil
            docks[key] = nil
        }
        for (key, screen) in wanted {
            store.ensureSpace(forDisplay: key)
            let dock = docks[key] ?? make(key: key, screen: screen)
            dock.screenFrame = screen.frame
            docks[key] = dock
            dock.panel.setFrame(dock.frame, display: true)
            dock.panel.orderFrontRegardless()
        }
        store.showSpaces(onDisplays: Set(wanted.keys))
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

    /// Auto-hide, the same way the main dock does it.
    private func tick() {
        let prefs = Prefs.shared
        let mouse = NSEvent.mouseLocation
        for dock in docks.values {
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
            let bar = NSRect(x: frame.minX, y: dock.screenFrame.minY, width: frame.width, height: max(frame.height - 30, 20))
            if DockUI.shared.popover != nil || HoverCards.shared.open || FolderOverlay.shared.isOpen || bar.insetBy(dx: -16, dy: -16).contains(mouse) {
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cardHost: CardHost

    init(displayKey: String) {
        self.displayKey = displayKey
        _cardHost = State(initialValue: CardHost(
            window: { SecondaryDocks.shared.panel(for: displayKey) },
            screen: { SecondaryDocks.shared.screenFrame(for: displayKey) }
        ))
    }

    var body: some View {
        if let space = store.space(onDisplay: displayKey) {
            let size = CGFloat(prefs.iconSize)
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
            .environment(\.tile, TileStyle(h: size, look: look))
            .foregroundStyle(Prefs.foreground(tint: Color(hex: look.barHex), opacity: look.barOpacity, blur: look.blur))
            .contextMenu { menu(space) }
            .takesDraggedApp(into: space)
            .animation(reduceMotion ? nil : Motion.smooth, value: space.tiles)
            .padding(.horizontal, 24)
            .padding(.top, 30)
            .padding(.bottom, prefs.bottomGap)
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

    var body: some View {
        HStack(spacing: prefs.spacing) {
            ForEach(pinned, id: \.self) { entry in
                if entry.hasPrefix(DockModel.spacerPrefix) {
                    Color.clear.frame(width: size * 0.3, height: size)
                } else {
                    StaticAppIcon(path: entry, size: size)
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
