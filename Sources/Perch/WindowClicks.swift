import AppKit
import ApplicationServices
import Carbon.HIToolbox

// More for windows, on one mouse tap shared by everything that reads a click on a window button
// or the pointer moving: the yellow button hides the app, the red button hides or does nothing in
// chosen apps, and moving and sizing a window with keys held. Holding ⌥ always gives a button its
// usual click. Next to them: minimized windows come back with their app, the window commands, and
// the clicks on Perch's dock.

final class WindowClicks: @unchecked Sendable {
    static let shared = WindowClicks()

    struct Config: Equatable {
        var yellowHides = false
        var redHides: Set<String> = []
        var redBlocked: Set<String> = []
        var leaveAlone: Set<String> = []
        /// The modifier bits that move a window, or 0 when that is off.
        var dragFlags: UInt64 = 0
        var dragRaise = true

        var buttons: Bool { yellowHides || !redHides.isEmpty || !redBlocked.isEmpty }
        var any: Bool { buttons || dragFlags != 0 }

        var events: [CGEventType] {
            var list: [CGEventType] = []
            if buttons { list += [.leftMouseDown, .leftMouseUp] }
            if dragFlags != 0 { list += [.mouseMoved, .flagsChanged] }
            return list
        }
    }

    private static let modifierMask = CGEventFlags.maskCommand.rawValue | CGEventFlags.maskAlternate.rawValue | CGEventFlags.maskControl.rawValue | CGEventFlags.maskShift.rawValue

    private let lock = NSLock()
    private var config = Config()
    private var tap: KeyTap?
    private var tapEvents: [CGEventType] = []
    // Tap thread only.
    private var takeRelease = false

    // The window being moved. The tap thread writes the pointer; the drag queue moves the window.
    private let dragQueue = DispatchQueue(label: "perch.window-drag", qos: .userInteractive)
    private var dragging = false
    private var dragWindow: AXUIElement?
    private var dragStart = CGPoint.zero
    private var dragFrame = CGRect.zero
    private var dragCorner = (left: false, top: false)
    private var latest = CGPoint.zero
    private var latestResize = false
    private var queued = false
    // The drag queue only.
    private var dragResizing = false

    private init() {}

    @MainActor
    func apply() {
        let prefs = ToolPrefs.shared
        var made = Config()
        made.yellowHides = prefs.yellowHides
        made.redHides = prefs.redHides ? Set(ToolPrefs.list(prefs.redHidesApps)) : []
        made.redBlocked = prefs.redBlocked ? Set(ToolPrefs.list(prefs.redBlockedApps)) : []
        made.leaveAlone = prefs.leaveAloneIDs
        made.dragFlags = prefs.modifierDrag ? KeyCombo(0, UInt32(truncatingIfNeeded: prefs.dragMods)).flags.rawValue & Self.modifierMask & ~CGEventFlags.maskShift.rawValue : 0
        made.dragRaise = prefs.dragRaise
        let wanted = made.any && Tools.running && AX.trusted
        lock.withLock { config = wanted ? made : Config() }
        if wanted {
            if tap == nil || tapEvents != made.events {
                tap?.stop()
                tapEvents = made.events
                let new = KeyTap(name: "perch.window-clicks", events: made.events) { [unowned self] type, event in self.handle(type, event) }
                new.reset = { [unowned self] in
                    self.takeRelease = false
                    self.endDrag()
                }
                tap = new
            }
            tap?.start()
        } else {
            tap?.stop()
            tap = nil
            tapEvents = []
            endDrag()
        }
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if Synthetic.isOurs(event) { return false }
        let now = lock.withLock { config }
        switch type {
        case .leftMouseDown: return press(event, now)
        case .leftMouseUp:
            let taken = takeRelease
            takeRelease = false
            return taken
        case .mouseMoved, .flagsChanged: return moved(event, now)
        default: return false
        }
    }

    // MARK: Window buttons

    private func press(_ event: CGEvent, _ now: Config) -> Bool {
        takeRelease = false
        guard now.buttons else { return false }
        let point = event.location
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.12)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success, let element = hit else { return false }
        let subrole = AppWindows.text(element, kAXSubroleAttribute)
        guard subrole == kAXMinimizeButtonSubrole || subrole == kAXCloseButtonSubrole else { return false }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        guard pid != ProcessInfo.processInfo.processIdentifier, let app = NSRunningApplication(processIdentifier: pid) else { return false }
        let id = app.bundleIdentifier ?? ""
        guard !now.leaveAlone.contains(id) else { return false }
        let option = event.flags.contains(.maskAlternate)

        if subrole == kAXMinimizeButtonSubrole {
            guard now.yellowHides else { return false }
            if option {
                // ⌥ minimizes this one window, as a plain click did before.
                event.flags.remove(.maskAlternate)
                return false
            }
            takeRelease = true
            DispatchQueue.main.async { app.hide() }
            return true
        }

        if now.redBlocked.contains(id) {
            if option {
                event.flags.remove(.maskAlternate)
                return false
            }
            takeRelease = true
            return true
        }
        if now.redHides.contains(id), !option, AppWindows.standard(pid).count <= 1 {
            takeRelease = true
            DispatchQueue.main.async { app.hide() }
            return true
        }
        if option, now.redHides.contains(id) { event.flags.remove(.maskAlternate) }
        return false
    }

    // MARK: Moving windows with keys held

    private func moved(_ event: CGEvent, _ now: Config) -> Bool {
        guard now.dragFlags != 0 else { return false }
        let held = event.flags.rawValue & Self.modifierMask
        let base = held & ~CGEventFlags.maskShift.rawValue
        guard base == now.dragFlags else {
            if lock.withLock({ dragging }) { endDrag() }
            return false
        }
        guard event.type == .mouseMoved else { return false }
        let point = event.location
        let resize = held & CGEventFlags.maskShift.rawValue != 0
        let start: Bool = lock.withLock {
            latest = point
            latestResize = resize
            if queued { return false }
            queued = true
            return true
        }
        if start {
            dragQueue.async { [self] in step(raise: now.dragRaise) }
        }
        return false
    }

    /// Moves the window to where the pointer is now. Runs on the drag queue.
    private func step(raise: Bool) {
        let (point, resize): (CGPoint, Bool) = lock.withLock {
            queued = false
            return (latest, latestResize)
        }
        if !lock.withLock({ dragging }) || dragWindow == nil {
            guard let window = AXWindow.at(point), let frame = AXWindow.frame(window), !AXWindow.isFullScreen(window) else { return }
            dragWindow = window
            anchor(frame, at: point, resize: resize)
            lock.withLock { dragging = true }
            if raise { AX.raise(window) }
            return
        }
        guard let window = dragWindow else { return }
        if resize != dragResizing {
            // ⇧ went down or up: moving and sizing each start again from where the window is.
            if let frame = AXWindow.frame(window) { anchor(frame, at: point, resize: resize) }
            return
        }
        let dx = point.x - dragStart.x
        let dy = point.y - dragStart.y
        if resize {
            var frame = dragFrame
            if dragCorner.left {
                frame.origin.x += dx
                frame.size.width -= dx
            } else {
                frame.size.width += dx
            }
            if dragCorner.top {
                frame.origin.y += dy
                frame.size.height -= dy
            } else {
                frame.size.height += dy
            }
            guard frame.width > 120, frame.height > 80 else { return }
            AXWindow.setFrame(window, frame)
        } else {
            _ = AXWindow.setOrigin(window, CGPoint(x: dragFrame.minX + dx, y: dragFrame.minY + dy))
        }
    }

    private func anchor(_ frame: CGRect, at point: CGPoint, resize: Bool) {
        dragFrame = frame
        dragStart = point
        dragCorner = (left: point.x < frame.midX, top: point.y < frame.midY)
        dragResizing = resize
    }

    private func endDrag() {
        dragQueue.async { [self] in
            lock.withLock { dragging = false }
            dragWindow = nil
        }
    }
}

// MARK: Minimized windows, and the window commands

@MainActor
enum WindowExtras {
    static func apply() {
        let prefs = ToolPrefs.shared
        FrontApp.shared.watch("unminimize", prefs.unminimizeOnActivate && Tools.running) { app, _ in
            guard AX.trusted, let id = app.bundleIdentifier, !ToolPrefs.shared.leaveAloneIDs.contains(id) else { return }
            // An app needs a moment after it comes forward before its windows answer.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                MainActor.assumeIsolated { restore(app) }
            }
        }
    }

    /// Brings back the minimized windows of an app that has no other window showing.
    private static func restore(_ app: NSRunningApplication) {
        let windows = AppWindows.standard(app.processIdentifier)
        let minimized = windows.filter(AppWindows.minimized)
        guard !minimized.isEmpty, minimized.count == windows.count else { return }
        if ToolPrefs.shared.unminimizeAll {
            minimized.forEach { AppWindows.setMinimized($0, false) }
        } else if let first = minimized.first {
            AX.raise(first)
        }
    }

    private static func needsAccess() -> Bool {
        guard AX.trusted else {
            PermissionAsk.accessibility("To reach the windows of other apps, Perch needs Accessibility, and macOS allows that only with Accessibility.")
            return true
        }
        return false
    }

    static let commands: [QuickCommand] = [
        QuickCommand(id: "hideall", title: "Hide All Apps", symbol: "eye.slash", keywords: ["hide", "all", "apps", "clear"]) {
            for app in Tweaks.openApps() { app.hide() }
        },
        QuickCommand(id: "isolate", title: "Isolate Window", symbol: "macwindow", keywords: ["isolate", "window", "focus", "hide", "others"]) {
            guard !needsAccess(), let front = NSWorkspace.shared.frontmostApplication else { return }
            for app in Tweaks.openApps() where app.processIdentifier != front.processIdentifier { app.hide() }
            let focused = AXWindow.focused()
            for window in AppWindows.standard(front.processIdentifier) where focused.map({ !CFEqual($0, window) }) ?? true {
                AppWindows.setMinimized(window, true)
            }
        },
        QuickCommand(id: "minimizeall", title: "Minimize All Windows", symbol: "dock.arrow.down.rectangle", keywords: ["minimize", "all", "windows"]) {
            guard !needsAccess() else { return }
            for app in Tweaks.openApps() { AppWindows.standard(app.processIdentifier).forEach { AppWindows.setMinimized($0, true) } }
        },
        QuickCommand(id: "minimizeothers", title: "Minimize All Except Front", symbol: "rectangle.on.rectangle", keywords: ["minimize", "others", "except", "front"]) {
            guard !needsAccess() else { return }
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            let focused = AXWindow.focused()
            for app in Tweaks.openApps() {
                for window in AppWindows.standard(app.processIdentifier) {
                    if app.processIdentifier == front, let focused, CFEqual(focused, window) { continue }
                    AppWindows.setMinimized(window, true)
                }
            }
        },
        QuickCommand(id: "minimizeappothers", title: "Minimize Other Windows of This App", symbol: "macwindow.on.rectangle", keywords: ["minimize", "other", "windows", "app"]) {
            guard !needsAccess(), let front = NSWorkspace.shared.frontmostApplication, let focused = AXWindow.focused() else { return }
            for window in AppWindows.standard(front.processIdentifier) where !CFEqual(focused, window) { AppWindows.setMinimized(window, true) }
        },
        QuickCommand(id: "unminimizeall", title: "Unminimize All Windows", symbol: "macwindow.badge.plus", keywords: ["unminimize", "restore", "all", "windows"]) {
            guard !needsAccess() else { return }
            for app in Tweaks.openApps() { AppWindows.standard(app.processIdentifier).filter(AppWindows.minimized).forEach { AppWindows.setMinimized($0, false) } }
        },
    ]
}

// MARK: Clicks on Perch's dock

@MainActor
enum DockExtras {
    private static var hovered: DockItem?
    private static var monitor: Any?

    /// The dock tells which app tile the pointer is on, for the middle button.
    static func hover(_ item: DockItem, _ inside: Bool) {
        if inside { hovered = item } else if hovered?.id == item.id { hovered = nil }
        let wanted = ToolPrefs.shared.dockMiddle && Tools.running
        if wanted, monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .otherMouseDown) { event in
                guard event.buttonNumber == 2, let item = DockExtras.hovered else { return event }
                return DockExtras.middle(item) ? nil : event
            }
        } else if !wanted, let old = monitor {
            NSEvent.removeMonitor(old)
            monitor = nil
        }
    }

    private static func middle(_ item: DockItem) -> Bool {
        guard ToolPrefs.shared.dockMiddle, item.kind == .app, let app = DockModel.shared.runningApp(for: item) else { return false }
        switch ToolPrefs.shared.dockMiddleAction {
        case "quit":
            app.terminate()
        case "cycle":
            let open = AppWindows.standard(app.processIdentifier).filter { !AppWindows.minimized($0) }
            if let last = open.last {
                AX.raise(last)
                AX.bringToFront(pid: app.processIdentifier)
            }
        default:
            let windows = AppWindows.standard(app.processIdentifier)
            let open = windows.filter { !AppWindows.minimized($0) }
            if open.isEmpty { windows.forEach { AppWindows.setMinimized($0, false) } } else { open.forEach { AppWindows.setMinimized($0, true) } }
        }
        return true
    }

    /// A click on an app tile with a modifier held, or on Finder's tile. True when used up.
    static func click(_ item: DockItem, app: NSRunningApplication?) -> Bool {
        let prefs = ToolPrefs.shared
        guard Tools.running else { return false }
        if prefs.dockFinderAlt, !prefs.dockFinderApp.isEmpty, Bundle(url: item.url)?.bundleIdentifier == FinderKeys.finder {
            let other = URL(fileURLWithPath: prefs.dockFinderApp)
            if FileManager.default.fileExists(atPath: other.path) {
                NSWorkspace.shared.openApplication(at: other, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
                return true
            }
        }
        if prefs.dockShiftNew, NSEvent.modifierFlags.contains(.shift), let app, AX.trusted {
            AX.bringToFront(pid: app.processIdentifier)
            let n = CGKeyCode(KeyNames.code(for: "n") ?? UInt32(kVK_ANSI_N))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else { return }
                Synthetic.press(n, flags: .maskCommand)
            }
            return true
        }
        return false
    }

    /// ⌥-click on a folder tile. True when the folder was shown in Finder instead of opened.
    static func revealFolder(_ url: URL) -> Bool {
        guard ToolPrefs.shared.dockFolderReveal, NSEvent.modifierFlags.contains(.option) else { return false }
        NSWorkspace.shared.activateFileViewerSelecting([url])
        return true
    }
}
