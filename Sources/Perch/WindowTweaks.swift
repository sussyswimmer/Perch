import AppKit
import ApplicationServices
import SwiftUI

// Fixes for windows: an app quits when its last window closes, the green button fills the
// screen without making a Space, and a click on the dock icon of the app in front minimizes or
// goes round its windows. Each has its own switch. All of them need Accessibility.

/// Windows of an app, as Accessibility lists them.
enum AppWindows {
    static func list(_ pid: pid_t) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.4)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &ref) == .success, let windows = ref as? [AXUIElement] else { return [] }
        return windows
    }

    static func text(_ element: AXUIElement, _ attribute: String) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &ref) == .success else { return nil }
        return ref as? String
    }

    static func element(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &ref) == .success, let value = ref, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    static func minimized(_ window: AXUIElement) -> Bool {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &ref) == .success else { return false }
        return (ref as? Bool) ?? false
    }

    static func setMinimized(_ window: AXUIElement, _ on: Bool) {
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, on ? kCFBooleanTrue : kCFBooleanFalse)
    }

    /// The windows a person thinks of as windows: not sheets, panels of tools or pop-ups. The ones in
    /// the Dock are among them.
    static func standard(_ pid: pid_t) -> [AXUIElement] {
        list(pid).filter { isOpen($0) || isInDock($0) }
    }

    /// The standard windows that are not in the Dock. A hidden app has none.
    static func open(_ pid: pid_t) -> [AXUIElement] { list(pid).filter(isOpen) }

    /// The windows somebody put into the Dock.
    static func inDock(_ pid: pid_t) -> [AXUIElement] { list(pid).filter(isInDock) }

    private static func isOpen(_ window: AXUIElement) -> Bool {
        text(window, kAXSubroleAttribute) == kAXStandardWindowSubrole && !minimized(window)
    }

    private static func isInDock(_ window: AXUIElement) -> Bool {
        minimized(window) && canBeInDock(role: text(window, kAXRoleAttribute), subrole: text(window, kAXSubroleAttribute))
    }

    /// The kind of a window in the Dock says little: macOS calls every one a dialog as long as it is there.
    /// So only what nobody can put there is left out: sheets, panels of tools and messages of macOS.
    static func canBeInDock(role: String?, subrole: String?) -> Bool {
        guard role == kAXWindowRole else { return false }
        return ![kAXFloatingWindowSubrole, kAXSystemFloatingWindowSubrole, kAXSystemDialogSubrole].contains(subrole)
    }

    /// The windows in the Dock of an app that has no other window: none is open here, and none is on
    /// another Space, where macOS goes when the app comes forward. None for a hidden app: which of its
    /// windows are open does not show until it is back.
    static func allInDock(_ app: NSRunningApplication) -> [AXUIElement] {
        guard !app.isHidden else { return [] }
        let all = list(app.processIdentifier)
        let away = all.filter(isInDock)
        guard !away.isEmpty, !all.contains(where: isOpen) else { return [] }
        let numbers = all.compactMap(AX.number(of:))
        // Without its number a window in the Dock cannot be told from one on another Space.
        guard numbers.count == all.count else { return away }
        return SpaceLookup.hasWindow(app.processIdentifier, besides: Set(numbers)) ? [] : away
    }
}

/// Which Spaces of macOS a window is on, looked up by name as in the window switcher. A window
/// on another Space is not in the Accessibility list, and an app with one must not be quit.
private enum SpaceLookup {
    private typealias Connection = @convention(c) () -> Int32
    private typealias Copy = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?
    private static let connection: Connection? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGSMainConnectionID").map { unsafeBitCast($0, to: Connection.self) }
    private static let copy: Copy? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGSCopySpacesForWindows").map { unsafeBitCast($0, to: Copy.self) }

    static var known: Bool { connection != nil && copy != nil }

    static func count(_ id: CGWindowID) -> Int {
        guard let connection, let copy else { return 0 }
        guard let spaces = copy(connection(), 7, [NSNumber(value: id)] as CFArray)?.takeRetainedValue() else { return 0 }
        return CFArrayGetCount(spaces)
    }

    /// True when the app has a window of ordinary size on some Space, this one or another. With windows
    /// that are known already, only another one counts, and not a helper without a title.
    static func hasWindow(_ pid: pid_t, besides known: Set<CGWindowID> = []) -> Bool {
        guard let all = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return true }
        // Titles can be read only with Screen Recording.
        let titled = !known.isEmpty && CGPreflightScreenCaptureAccess()
        for info in all {
            guard (info[kCGWindowOwnerPID as String] as? pid_t) == pid, (info[kCGWindowLayer as String] as? Int) == 0,
                  let id = info[kCGWindowNumber as String] as? CGWindowID, !known.contains(id),
                  let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
                  (bounds["Width"] ?? 0) > 120, (bounds["Height"] ?? 0) > 80,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0
            else { continue }
            if titled, (info[kCGWindowName as String] as? String ?? "").isEmpty { continue }
            if count(id) > 0 { return true }
        }
        return false
    }
}

// MARK: Quit when the last window closes

private func quitOnCloseEvent(observer: AXObserver, element: AXUIElement, notification: CFString, refcon: UnsafeMutableRawPointer?) {
    let pid = pid_t(Int(bitPattern: refcon))
    let created = (notification as String) == kAXWindowCreatedNotification
    MainActor.assumeIsolated { QuitOnClose.shared.changed(pid, element: element, created: created) }
}

@MainActor
final class QuitOnClose {
    static let shared = QuitOnClose()
    /// Apps that are meant to stay open without a window, whatever the list in Settings says.
    static let never: Set<String> = [
        "com.apple.finder", "com.apple.Music", "com.apple.mail", "com.apple.MobileSMS", "com.apple.iCal", "com.apple.FaceTime",
        "com.spotify.client", "com.apple.Terminal", "com.apple.dt.Xcode", "com.apple.systempreferences", "com.apple.ActivityMonitor",
    ]

    private var observers: [pid_t: AXObserver] = [:]
    private var tokens: [NSObjectProtocol] = []
    private var hadWindow = Set<pid_t>()
    private var pending = Set<pid_t>()

    private init() {}

    func apply() {
        // Without the Spaces lookup a window on another Space cannot be told from none, so the
        // feature stays off on a macOS that does not have it.
        let wanted = ToolPrefs.shared.quitOnClose && Tools.running && AX.trusted && SpaceLookup.known
        if wanted {
            if tokens.isEmpty {
                let center = NSWorkspace.shared.notificationCenter
                tokens.append(center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { note in
                    guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                    // An app needs a moment before it answers Accessibility.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { MainActor.assumeIsolated { QuitOnClose.shared.watch(app) } }
                })
                tokens.append(center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { note in
                    guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                    MainActor.assumeIsolated { QuitOnClose.shared.forget(app.processIdentifier) }
                })
            }
            // The list of apps to leave alone may have changed: drop the ones on it now.
            for pid in Array(observers.keys) {
                if let app = NSRunningApplication(processIdentifier: pid), !eligible(app) { forget(pid) }
            }
            NSWorkspace.shared.runningApplications.forEach(watch)
        } else if !tokens.isEmpty {
            tokens.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
            tokens = []
            Array(observers.keys).forEach(forget)
        }
    }

    private func eligible(_ app: NSRunningApplication) -> Bool {
        guard app.activationPolicy == .regular, app.processIdentifier != ProcessInfo.processInfo.processIdentifier, !app.isTerminated else { return false }
        guard let id = app.bundleIdentifier else { return false }
        return !Self.never.contains(id) && !ToolPrefs.shared.leaveAloneIDs.contains(id)
    }

    fileprivate func watch(_ app: NSRunningApplication) {
        let pid = app.processIdentifier
        guard !tokens.isEmpty, observers[pid] == nil, eligible(app) else { return }
        var made: AXObserver?
        guard AXObserverCreate(pid, quitOnCloseEvent, &made) == .success, let observer = made else { return }
        let refcon = UnsafeMutableRawPointer(bitPattern: Int(pid))
        let element = AXUIElementCreateApplication(pid)
        AXObserverAddNotification(observer, element, kAXWindowCreatedNotification as CFString, refcon)
        AXObserverAddNotification(observer, element, kAXUIElementDestroyedNotification as CFString, refcon)
        let windows = AppWindows.standard(pid)
        for window in windows { AXObserverAddNotification(observer, window, kAXUIElementDestroyedNotification as CFString, refcon) }
        if !windows.isEmpty { hadWindow.insert(pid) }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        observers[pid] = observer
    }

    fileprivate func forget(_ pid: pid_t) {
        if let observer = observers.removeValue(forKey: pid) {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
        hadWindow.remove(pid)
        pending.remove(pid)
    }

    fileprivate func changed(_ pid: pid_t, element: AXUIElement, created: Bool) {
        guard let observer = observers[pid] else { return }
        if created {
            hadWindow.insert(pid)
            AXObserverAddNotification(observer, element, kAXUIElementDestroyedNotification as CFString, UnsafeMutableRawPointer(bitPattern: Int(pid)))
            return
        }
        guard !pending.contains(pid) else { return }
        pending.insert(pid)
        // After the closing animation, and after a window that replaces the closed one has opened.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            MainActor.assumeIsolated { QuitOnClose.shared.check(pid) }
        }
    }

    private func check(_ pid: pid_t) {
        pending.remove(pid)
        guard observers[pid] != nil, hadWindow.contains(pid), let app = NSRunningApplication(processIdentifier: pid), eligible(app), !app.isHidden else { return }
        guard AppWindows.list(pid).isEmpty, !SpaceLookup.hasWindow(pid) else { return }
        // The ordinary Quit: an app with unsaved work still asks about it.
        app.terminate()
    }
}

// MARK: The green button

/// A click on the green button makes the window fill the screen, and a second click puts it
/// back, also when a tile or the ring filled the screen. Holding ⌥ leaves the click to macOS, and so
/// does a window that is in full screen, or one that fills the screen without Perch having done it.
final class GreenButton: @unchecked Sendable {
    static let shared = GreenButton()
    private var tap: KeyTap?
    /// The release of a click that was taken. Only the tap's thread uses it.
    private var takeRelease = false
    @MainActor private var before: [CFHashCode: CGRect] = [:]

    private init() {}

    @MainActor
    func apply() {
        let wanted = ToolPrefs.shared.maximize && Tools.running && AX.trusted
        if wanted {
            if tap == nil {
                tap = KeyTap(name: "perch.green", events: [.leftMouseDown, .leftMouseUp]) { [unowned self] type, event in self.handle(type, event) }
            }
            tap?.start()
        } else {
            tap?.stop()
            tap = nil
        }
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if Synthetic.isOurs(event) { return false }
        if type == .leftMouseUp {
            let taken = takeRelease
            takeRelease = false
            return taken
        }
        takeRelease = false
        guard !event.flags.contains(.maskAlternate) else { return false }
        let point = event.location
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.12)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success, let element = hit else { return false }
        let subrole = AppWindows.text(element, kAXSubroleAttribute)
        guard subrole == "AXFullScreenButton" || subrole == kAXZoomButtonSubrole else { return false }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        guard pid != ProcessInfo.processInfo.processIdentifier, let window = AppWindows.element(element, kAXWindowAttribute), !AXWindow.isFullScreen(window) else { return false }
        takeRelease = true
        DispatchQueue.main.async { MainActor.assumeIsolated { GreenButton.shared.toggle(window, button: element) } }
        return true
    }

    @MainActor
    private func toggle(_ window: AXUIElement, button: AXUIElement) {
        guard let frame = AXWindow.frame(window) else { return }
        let screens = NSScreen.screens
        let screen = screens.max { a, b in
            AXWindow.flip(a.frame).intersection(frame).width * AXWindow.flip(a.frame).intersection(frame).height
                < AXWindow.flip(b.frame).intersection(frame).width * AXWindow.flip(b.frame).intersection(frame).height
        } ?? NSScreen.main
        guard let screen else { return }
        // The room for windows on that screen, above Perch's dock, in Accessibility coordinates.
        // The same frame as the tiling's Maximize, gap included, so the two never disagree.
        let room = WindowMover.shared.area(of: screen)
        let area = WindowAction.maximize.frame(in: room, gap: CGFloat(SystemPrefs.shared.tilingGap)) ?? room
        let key = CFHash(window)
        func fills(_ frame: CGRect) -> Bool {
            abs(frame.minX - area.minX) < 6 && abs(frame.minY - area.minY) < 6 && abs(frame.width - area.width) < 6 && abs(frame.height - area.height) < 6
        }
        if fills(frame) {
            let mover = WindowMover.shared
            let old = before.removeValue(forKey: key)
            if mover.isPlaced(window, at: frame), let own = mover.initialFrame(window), !fills(own) {
                // A tile, the ring or a drag to an edge did it, and they know the size before.
                mover.perform(.restore, on: window)
            } else if let old {
                AXWindow.setFrame(window, mover.reachable(old, home: screen))
            } else {
                // There is no size to go back to. The button does what it does without Perch.
                AXUIElementPerformAction(button, kAXPressAction as CFString)
                return
            }
        } else {
            before[key] = frame
            AXWindow.setFrame(window, area)
        }
        AX.raise(window)
    }
}

// MARK: Clicks on the dock

@MainActor
enum DockClicks {
    /// A click on the icon of an open app in Perch's dock. True when the click was used up, so
    /// the dock does not also open the app.
    static func handle(_ app: NSRunningApplication) -> Bool {
        let prefs = ToolPrefs.shared
        guard prefs.dockMinimize || prefs.dockCycle, AX.trusted, !app.isTerminated else { return false }
        if let id = app.bundleIdentifier, prefs.leaveAloneIDs.contains(id) { return false }
        guard app.isActive else {
            // Coming back to an app whose windows were all put away: they come back with it.
            if prefs.dockMinimize { AppWindows.allInDock(app).forEach { AppWindows.setMinimized($0, false) } }
            return false
        }
        let open = AppWindows.open(app.processIdentifier)
        if prefs.dockCycle, open.count > 1, let last = open.last {
            // The list runs front to back, so the last one is the one that waited longest.
            AX.raise(last)
            return true
        }
        guard prefs.dockMinimize else { return false }
        if open.isEmpty {
            let away = AppWindows.allInDock(app)
            away.forEach { AppWindows.setMinimized($0, false) }
            return !away.isEmpty
        }
        open.forEach { AppWindows.setMinimized($0, true) }
        return true
    }
}
