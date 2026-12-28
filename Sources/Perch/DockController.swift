import AppKit
import SwiftUI

final class DockPanel: NSPanel {
    /// False for the moment in which an open folder goes away: macOS would hand its keys to the dock or the notch.
    static var takesKeys = true
    override var canBecomeKey: Bool { Self.takesKeys }
    override var canBecomeMain: Bool { false }
}

/// Owns the dock window: sizing to content, placement at the screen bottom, and auto-hide.
@MainActor
final class DockController {
    static let shared = DockController()

    let panel: DockPanel
    private var contentSize = CGSize(width: 400, height: 110)
    private var hidden = false
    /// The display the dock is on: the main one.
    private var spot = DisplaySpot.all.first
    private var lastInside = Date()
    private var lastNearPreview = Date()
    private var timer: Timer?

    private init() {
        panel = DockPanel(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 110),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)))
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.becomesKeyOnlyIfNeeded = true

        let root = DockView()
            .environmentObject(Prefs.shared)
            .environmentObject(DockModel.shared)
            .environmentObject(Shelf.shared)
            .environmentObject(MediaController.shared)
            .fixedSize()
        let host = SizingHostingView(rootView: root)
        host.sizingOptions = [.intrinsicContentSize]
        host.onIdealSize = { [weak self] size in self?.contentSizeChanged(size) }
        panel.contentView = host

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.displaysChanged() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func show() {
        if let host = panel.contentView {
            host.layoutSubtreeIfNeeded()
            let ideal = host.intrinsicContentSize
            if ideal.width > 1, ideal.height > 1 { contentSize = ideal }
        }
        layout()
        panel.orderFrontRegardless()
    }

    /// Takes the dock off the screen, for the switch that turns Perch's dock off.
    func hide() {
        letGo()
        panel.orderOut(nil)
    }

    /// Ends what is open over the dock, for a dock that goes or comes up on another display. Each
    /// of these keeps the docks from hiding, and where it was nobody can close it any more.
    private func letGo() {
        PreviewController.shared.close()
        HoverCards.shared.close()
        FolderOverlay.shared.dockGone(nil)
        DockUI.shared.closePopovers()
        DockUI.shared.editing = false
    }

    private func displaysChanged() {
        let displays = DisplaySpot.all
        if let spot {
            if let now = spot.now(among: displays, dock: true) {
                PreviewController.shared.follow(from: spot, to: now)
            } else {
                letGo()
            }
        }
        spot = displays.first
        // The tiles are as large as the display lets them be (DockModel.iconSize).
        DockModel.shared.objectWillChange.send()
        layout()
        HoverCards.shared.followDock()
    }

    /// How much of the bottom of the main display the bar itself takes, for window tiling. Zero
    /// while the dock is off, away, or hides by itself.
    var reservedHeight: CGFloat { Prefs.shared.autohide || hidden ? 0 : barHeight }

    /// How far the bar reaches above the foot of the main display when it is up, also while it
    /// hides by itself: what floats over the dock keeps clear of the place it comes back to. Zero
    /// without a dock.
    var barHeight: CGFloat {
        guard Prefs.shared.dockEnabled, panel.isVisible else { return 0 }
        let iconSize = DockModel.shared.iconSize(preferred: Prefs.shared.iconSize, spacing: Prefs.shared.spacing)
        return max(panel.frame.height - DockMetrics.headroom(iconSize: iconSize), 0)
    }

    private func contentSizeChanged(_ size: CGSize) {
        guard size.width > 1, size.height > 1, size != contentSize else { return }
        contentSize = size
        layout()
    }

    /// Where the dock stands when it is up. Its window may still be on the way there.
    var place: NSRect {
        let screen = NSScreen.screens.first?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let width = min(contentSize.width, screen.width)
        return NSRect(x: screen.midX - width / 2, y: screen.minY, width: width, height: contentSize.height)
    }

    private func targetFrame() -> NSRect {
        hidden ? place.offsetBy(dx: 0, dy: -contentSize.height) : place
    }

    private func layout() {
        panel.setFrame(targetFrame(), display: true)
    }

    private func setHidden(_ value: Bool) {
        guard value != hidden else { return }
        hidden = value
        DockUI.shared.hidden = value
        if value {
            PreviewController.shared.close()
            HoverCards.shared.dockLeft(panel)
        }
        NSAnimationContext.runAnimationGroup { context in
            // Leaving is quicker than arriving, and each eases toward its resting place.
            context.duration = value ? 0.16 : 0.2
            context.timingFunction = CAMediaTimingFunction(name: value ? .easeIn : .easeOut)
            panel.animator().setFrame(targetFrame(), display: true)
            panel.animator().alphaValue = value ? 0 : 1
        }
    }

    private func tick() {
        let model = DockModel.shared
        if model.draggingID != nil, NSEvent.pressedMouseButtons == 0 {
            model.draggingID = nil
        }
        if DockUI.shared.draggingTile != nil, NSEvent.pressedMouseButtons == 0 {
            DockUI.shared.draggingTile = nil
        }
        let mouse = NSEvent.mouseLocation
        HoverTracker.TrackingView.check(panel, shown: !hidden && abs(panel.frame.minY - place.minY) < 1)
        if let pictures = PreviewController.shared.panel, pictures.isVisible { HoverTracker.TrackingView.check(pictures) }
        // Safety net: close a preview the pointer has left, even if a mouse-exit was never delivered.
        if let previewFrame = PreviewController.shared.visibleFrame {
            let near = panel.frame.insetBy(dx: -16, dy: -16).contains(mouse)
                || previewFrame.insetBy(dx: -16, dy: -16).contains(mouse)
            if near {
                lastNearPreview = Date()
            } else if Date().timeIntervalSince(lastNearPreview) > 0.6 {
                PreviewController.shared.close()
            }
        } else {
            lastNearPreview = Date()
        }
        let onCard = HoverCards.shared.tick(mouse)
        guard Prefs.shared.autohide else {
            if hidden { setHidden(false) }
            return
        }
        let screen = NSScreen.screens.first?.frame ?? .zero
        let frame = targetFrame()
        if hidden {
            if mouse.y <= screen.minY + 2, mouse.y >= screen.minY, mouse.x >= frame.minX, mouse.x <= frame.maxX {
                lastInside = Date()
                setHidden(false)
            }
            return
        }
        let iconSize = model.iconSize(preferred: Prefs.shared.iconSize, spacing: Prefs.shared.spacing)
        let headroom = DockMetrics.headroom(iconSize: iconSize)
        // The Space numbers belong to it: the dock must not leave from under a click on one.
        let strip = Prefs.shared.showSpaces ? DockMetrics.stripGap + DockMetrics.stripHeight : 0
        let bar = NSRect(x: frame.minX, y: screen.minY, width: frame.width, height: max(frame.height - headroom, 20) + strip)
        // A preview holds the dock open only while the pointer is on it or on its way to it.
        let onPreview = PreviewController.shared.visibleFrame?.insetBy(dx: -16, dy: -16).contains(mouse) ?? false
        let ui = DockUI.shared
        let hold = onPreview || onCard || Shelf.shared.popoverOpen || model.draggingID != nil
            || ui.popover != nil || ui.editing || ui.draggingTile != nil || FolderOverlay.shared.isOpen
        if hold || bar.insetBy(dx: -16, dy: -16).contains(mouse) {
            lastInside = Date()
        } else if Date().timeIntervalSince(lastInside) > Prefs.shared.hideDelay {
            setHidden(true)
        }
    }
}
