import AppKit
import ApplicationServices
import ScreenCaptureKit
import SwiftUI

struct WindowThumb: Identifiable {
    let id: CGWindowID
    let title: String
    let frame: CGRect
    var image: CGImage?
    var failed = false
}

/// Accessibility helpers for focusing and closing one specific window of another app.
enum AX {
    /// macOS answers this from memory, and may go on saying yes after the permission was taken
    /// away. TapGuard looks closer while it has a tap to lose, and knows when not to ask.
    static var trusted: Bool { TapGuard.shared.allowed }

    static func prompt() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        // Taken off the list while Perch runs, it still counts as allowed here and macOS asks
        // nothing. Then the list itself opens.
        if AXIsProcessTrustedWithOptions(options), !trusted,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private static func position(_ element: AXUIElement) -> CGPoint? {
        var ref: CFTypeRef?
        guard
            AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &ref) == .success,
            let value = ref, CFGetTypeID(value) == AXValueGetTypeID()
        else { return nil }
        var point = CGPoint.zero
        AXValueGetValue(value as! AXValue, .cgPoint, &point)
        return point
    }

    /// The window server's number for a window that Accessibility describes. The function is
    /// looked up by name, because no kit declares it.
    private typealias NumberLookup = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
    private static let numberLookup: NumberLookup? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_AXUIElementGetWindow")
        .map { unsafeBitCast($0, to: NumberLookup.self) }

    static func number(of window: AXUIElement) -> CGWindowID? {
        guard let numberLookup else { return nil }
        var id = CGWindowID(0)
        guard numberLookup(window, &id) == .success, id != 0 else { return nil }
        return id
    }

    /// The windows of an app that Accessibility lists: the ones on the Space in view.
    static func windows(pid: pid_t) -> [AXUIElement] {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXWindowsAttribute as CFString, &ref) == .success
        else { return [] }
        return ref as? [AXUIElement] ?? []
    }

    /// One window of an app. With the window's number the answer is exact. Place and title are
    /// the way without it, and they cannot tell apart two windows that fill the same place, such
    /// as two profiles of a browser: the first one listed wins, and that is the one in front
    /// already. A browser also gives Accessibility a longer title than it gives the window server.
    static func window(pid: pid_t, id: CGWindowID? = nil, title: String, frame: CGRect) -> AXUIElement? {
        var windows = windows(pid: pid)
        if let id {
            let numbers = windows.map(number(of:))
            if let index = numbers.firstIndex(of: id) { return windows[index] }
            // Only a window that gave no number can still be the one. When every window gave
            // one, the window asked for is not on this Space, and a guess would be another window.
            windows = zip(windows, numbers).filter { $0.1 == nil }.map(\.0)
        }
        func near(_ element: AXUIElement) -> Bool {
            guard let p = position(element) else { return false }
            return abs(p.x - frame.minX) < 4 && abs(p.y - frame.minY) < 4
        }
        func sameTitle(_ element: AXUIElement) -> Bool {
            axString(element, kAXTitleAttribute as String) == title
        }
        return windows.first { sameTitle($0) && near($0) }
            ?? windows.first(where: near)
            ?? windows.first(where: sameTitle)
    }

    static func raise(_ window: AXUIElement) {
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
    }

    /// Makes the app frontmost. Works from a background app, unlike NSRunningApplication.activate.
    static func bringToFront(pid: pid_t) {
        AXUIElementSetAttributeValue(
            AXUIElementCreateApplication(pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue
        )
    }

    static func close(_ window: AXUIElement) {
        var ref: CFTypeRef?
        guard
            AXUIElementCopyAttributeValue(window, kAXCloseButtonAttribute as CFString, &ref) == .success,
            let button = ref, CFGetTypeID(button) == AXUIElementGetTypeID()
        else { return }
        AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString)
    }
}

/// Takes the pictures of single windows, for the pane over the dock and for the window switcher.
///
/// macOS has no picture of a window that is out of sight. It keeps the request until the window is back, and if
/// Perch has quit by then, it asks about the screen once for every request it kept: a pile of the same question.
/// So such a window is left out, and no window is asked for while macOS still owes a picture of it.
actor WindowPictures {
    private static let shared = WindowPictures()

    /// The windows macOS still owes a picture of.
    private var owed: Set<CGWindowID> = []

    nonisolated static func take(_ window: SCWindow, _ config: SCStreamConfiguration) async -> CGImage? {
        let id = window.windowID
        guard !outOfSight(window), await shared.ask(id) else { return nil }
        let image = try? await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: config
        )
        await shared.came(id)
        return image
    }

    /// Waits a moment for the picture under way: a letter typed in the switcher asks for all of them again.
    private func ask(_ id: CGWindowID) async -> Bool {
        let last = Date().addingTimeInterval(1)
        while owed.contains(id), Date() < last, !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return !Task.isCancelled && owed.insert(id).inserted
    }

    private func came(_ id: CGWindowID) { owed.remove(id) }

    /// Of a hidden app, a tab behind another, or in the Dock. A window on another desktop is not: its picture
    /// comes at once. Without Accessibility nobody says what is in the Dock, and macOS keeps one request for each.
    nonisolated private static func outOfSight(_ window: SCWindow) -> Bool {
        guard !window.isOnScreen, let pid = window.owningApplication?.processID else { return false }
        if NSRunningApplication(processIdentifier: pid)?.isHidden == true || MacSpaces.count(window.windowID) == 0 { return true }
        return AppWindows.list(pid).contains { AX.number(of: $0) == window.windowID && AppWindows.minimized($0) }
    }
}

/// How the pictures of an app's windows stand in the pane over the dock. They are large and in one
/// row where the display has room for that; many windows get smaller pictures, then more rows, and
/// more than even those hold can be scrolled.
struct PreviewGrid: Equatable {
    var columns: Int
    /// The width of a picture.
    var picture: CGFloat = 200
    /// The height of the rows when they are scrolled. Nil when all of them are in view.
    var scroll: CGFloat?
    /// The width of a full row.
    var width: CGFloat { CGFloat(columns) * (picture + Self.gap) - Self.gap }

    static let gap: CGFloat = 10
    static let padding: CGFloat = 12
    /// The row with the app's name.
    static let header: CGFloat = 18
    static let title: CGFloat = 14
    /// Room for the scroller, where the Mac always shows one.
    static let scroller: CGFloat = 16

    static func pictureHeight(_ width: CGFloat) -> CGFloat { (width * 0.625).rounded() }
    /// A picture with the title under it.
    static func cell(_ width: CGFloat) -> CGFloat { pictureHeight(width) + 6 + title }

    /// The layout for so many windows in a pane that may be as large as `room`.
    static func fit(_ count: Int, in room: CGSize) -> PreviewGrid {
        let wide = room.width - padding * 2
        let row = ((wide - gap * CGFloat(count - 1)) / CGFloat(max(count, 1))).rounded(.down)
        if row >= 160 { return PreviewGrid(columns: max(count, 1), picture: min(row, 200)) }
        let tall = room.height - padding * 2 - header - gap
        func most(_ width: CGFloat, _ picture: CGFloat) -> Int { max(Int((width + gap) / (picture + gap)), 1) }
        for picture in stride(from: CGFloat(200), through: 120, by: -10) {
            let rows = (count - 1) / most(wide, picture) + 1
            if CGFloat(rows) * (cell(picture) + gap) - gap <= tall {
                // Rows of about the same length, not one long row and a short one.
                return PreviewGrid(columns: (count - 1) / rows + 1, picture: picture)
            }
        }
        return PreviewGrid(columns: most(wide - scroller, 120), picture: 120, scroll: max(tall, cell(120)))
    }
}

/// Shows live thumbnails of an app's windows above its dock icon.
@MainActor
final class PreviewController: ObservableObject {
    static let shared = PreviewController()

    @Published private(set) var appName = ""
    @Published private(set) var appIcon: NSImage?
    @Published private(set) var windows: [WindowThumb] = []
    @Published private(set) var permissionMissing = false
    /// True once the user has been sent to grant Screen Recording in this run.
    @Published private(set) var askedForAccess = false
    @Published private(set) var loading = false

    private(set) var panel: NSPanel?
    private var showTask: Task<Void, Never>?
    private var hideTask: Task<Void, Never>?
    private var hoverID: String?
    private var currentID: String?
    private var currentApp: NSRunningApplication?
    private var anchor = CGPoint.zero
    private var size = CGSize.zero
    private var generation = 0
    /// Pictures taken at the same time.
    private static let lanes = 8

    private init() {}

    var isVisible: Bool { panel?.isVisible == true }
    /// Screen frame of the preview panel while it is showing.
    var visibleFrame: NSRect? { isVisible ? panel?.frame : nil }
    var canControlWindows: Bool { AX.trusted }

    // MARK: Hover flow

    func iconEntered(id: String, app: NSRunningApplication?, name: String, icon: NSImage, anchor: CGPoint) {
        hoverID = id
        hideTask?.cancel()
        showTask?.cancel()
        guard Prefs.shared.previews, let app else {
            close()
            return
        }
        if currentID == id, isVisible { return }
        let delay: UInt64 = isVisible ? 80_000_000 : 380_000_000
        showTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled, let self else { return }
            await self.present(id: id, app: app, name: name, icon: icon, anchor: anchor)
        }
    }

    func iconExited(id: String) {
        guard hoverID == id else { return }
        hoverID = nil
        showTask?.cancel()
        scheduleHide()
    }

    func panelHover(_ inside: Bool) {
        if inside {
            hideTask?.cancel()
        } else if hoverID == nil {
            scheduleHide()
        }
    }

    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            var height = NSEvent.mouseLocation.y
            while true {
                // Long enough to cross the Space numbers on the way up to the pictures.
                try? await Task.sleep(nanoseconds: 450_000_000)
                guard !Task.isCancelled, let self else { return }
                let mouse = NSEvent.mouseLocation
                // That the pointer left the icon can be said after it has already reached the pictures.
                if let pictures = self.visibleFrame {
                    if pictures.contains(mouse) { return }
                    // A slow hand is still on its way: under the pictures, and higher than before.
                    if mouse.y >= height + 4, mouse.y < pictures.minY, mouse.x >= pictures.minX, mouse.x <= pictures.maxX {
                        height = mouse.y
                        continue
                    }
                }
                self.close()
                return
            }
        }
    }

    func close() {
        showTask?.cancel()
        hideTask?.cancel()
        generation += 1
        currentID = nil
        currentApp = nil
        panel?.orderOut(nil)
    }

    // MARK: Loading

    private func present(id: String, app: NSRunningApplication, name: String, icon: NSImage, anchor: CGPoint) async {
        generation += 1
        let gen = generation
        currentID = id
        currentApp = app
        self.anchor = anchor
        appName = name
        appIcon = icon
        windows = []
        ensurePanel()

        guard CGPreflightScreenCaptureAccess() else {
            permissionMissing = true
            loading = false
            show()
            return
        }
        permissionMissing = false
        loading = true
        show()

        let found = await Self.fetchWindows(pid: app.processIdentifier)
        guard gen == generation else { return }
        loading = false
        windows = found.map { WindowThumb(id: $0.windowID, title: $0.title ?? "", frame: $0.frame) }
        // A few at a time: an app can have dozens of windows.
        for lane in 0..<min(Self.lanes, found.count) {
            Task { [weak self] in
                for at in stride(from: lane, to: found.count, by: Self.lanes) {
                    let image = await Self.capture(found[at])
                    guard let self, gen == self.generation else { return }
                    guard let index = self.windows.firstIndex(where: { $0.id == found[at].windowID }) else { continue }
                    if let image {
                        self.windows[index].image = image
                    } else {
                        self.windows[index].failed = true
                    }
                }
            }
        }
    }

    private func reload() {
        guard let id = currentID, let app = currentApp, let icon = appIcon else { return }
        let name = appName
        let anchor = anchor
        Task { await present(id: id, app: app, name: name, icon: icon, anchor: anchor) }
    }

    nonisolated private static func fetchWindows(pid: pid_t) async -> [SCWindow] {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
        else { return [] }
        return content.windows.filter { window in
            window.owningApplication?.processID == pid
                && window.windowLayer == 0
                && window.frame.width >= 120
                && window.frame.height >= 80
                && (window.isOnScreen || !(window.title ?? "").isEmpty)
        }
    }

    nonisolated private static func capture(_ window: SCWindow) async -> CGImage? {
        let config = SCStreamConfiguration()
        let scale = min(440 / window.frame.width, 280 / window.frame.height, 1)
        config.width = max(Int(window.frame.width * scale), 16)
        config.height = max(Int(window.frame.height * scale), 16)
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        return await WindowPictures.take(window, config)
    }

    // MARK: Window actions

    func focus(_ thumb: WindowThumb) {
        guard let app = currentApp else { return }
        if AX.trusted {
            // As in the window switcher: the window can be on another desktop or in full screen.
            WindowSwitcher.go(to: thumb.id, pid: app.processIdentifier, title: thumb.title, frame: thumb.frame)
        } else if let url = app.bundleURL {
            // Without Accessibility, Launch Services is the reliable way to bring an app forward.
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in }
        }
        close()
    }

    func closeWindow(_ thumb: WindowThumb) {
        guard let app = currentApp, AX.trusted,
              let window = AX.window(pid: app.processIdentifier, id: thumb.id, title: thumb.title, frame: thumb.frame)
        else { return }
        AX.close(window)
        windows.removeAll { $0.id == thumb.id }
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            self?.reload()
        }
    }

    func requestScreenAccess() {
        askedForAccess = true
        if !CGRequestScreenCaptureAccess(),
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Panel

    private func ensurePanel() {
        guard panel == nil else { return }
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 240, height: 180),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)
        p.backgroundColor = .clear
        p.isOpaque = false
        // The system's shadow follows the rounded pane, so it stands off the windows under it.
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let root = PreviewView()
            .environmentObject(self)
            .fixedSize()
        let host = SizingHostingView(rootView: root)
        host.sizingOptions = [.intrinsicContentSize]
        host.onIdealSize = { [weak self] size in self?.sizeChanged(size) }
        p.contentView = host
        panel = p
        host.layoutSubtreeIfNeeded()
        let ideal = host.intrinsicContentSize
        if ideal.width > 1, ideal.height > 1 { size = ideal }
    }

    private func show() {
        position()
        panel?.orderFrontRegardless()
    }

    private func sizeChanged(_ newSize: CGSize) {
        guard newSize.width > 1, newSize.height > 1 else { return }
        size = newSize
        position()
    }

    /// The layout of the pictures: the pane may be as wide as the display and reach from the dock
    /// up to the menu bar.
    var grid: PreviewGrid {
        let screen = NSScreen.screens.first
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let top = screen?.visibleFrame.maxY ?? frame.maxY
        return .fit(windows.count, in: CGSize(width: frame.width - 16, height: top - 8 - anchor.y))
    }

    /// The main display has another size or place: the pane stays over its icon.
    func follow(from old: DisplaySpot, to new: DisplaySpot) {
        guard isVisible, old.frame != new.frame else { return }
        anchor = old.carry(CGRect(origin: anchor, size: .zero), to: new, foot: true).origin
        objectWillChange.send()
        position()
    }

    private func position() {
        guard let panel, size.width > 1 else { return }
        let screen = NSScreen.screens.first?.frame ?? .zero
        var x = anchor.x - size.width / 2
        x = max(screen.minX + 8, min(x, screen.maxX - size.width - 8))
        panel.setFrame(NSRect(x: x, y: anchor.y, width: size.width, height: size.height), display: true)
        panel.invalidateShadow()
    }
}

struct PreviewView: View {
    @EnvironmentObject var controller: PreviewController

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                if let icon = controller.appIcon {
                    Image(nsImage: icon).resizable().frame(width: 18, height: 18)
                }
                Text(controller.appName).font(.system(size: 13, weight: .semibold))
            }
            if controller.permissionMissing {
                VStack(alignment: .leading, spacing: 6) {
                    Text(controller.askedForAccess
                        ? "Turned Screen Recording on for Perch? Perch sees it after a restart."
                        : "Window previews need Screen Recording access.")
                        .font(.system(size: 12))
                        .foregroundStyle(Film.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        if controller.askedForAccess {
                            Button("Restart Perch") { AppDelegate.shared?.relaunch() }
                        }
                        Button(controller.askedForAccess ? "Open Settings…" : "Grant Access…") {
                            controller.requestScreenAccess()
                        }
                    }
                    .buttonStyle(FilmButtonStyle(height: 24))
                }
                .frame(width: 230, alignment: .leading)
            } else if controller.windows.isEmpty {
                if controller.loading {
                    ProgressView().controlSize(.small).frame(width: 200, height: 40)
                } else {
                    Text("No open windows")
                        .font(.system(size: 12))
                        .foregroundStyle(Film.secondary)
                        .frame(width: 200, alignment: .leading)
                }
            } else {
                pictures
            }
        }
        .padding(PreviewGrid.padding)
        .filmPane(Film.ground, radius: Film.Radius.xl)
        .onHoverAlways { controller.panelHover($0) }
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder
    private var pictures: some View {
        let grid = controller.grid
        let rows = VStack(alignment: .leading, spacing: PreviewGrid.gap) {
            ForEach(Array(stride(from: 0, to: controller.windows.count, by: grid.columns)), id: \.self) { start in
                HStack(alignment: .top, spacing: PreviewGrid.gap) {
                    ForEach(controller.windows.dropFirst(start).prefix(grid.columns)) { ThumbView(thumb: $0, width: grid.picture) }
                }
            }
        }
        if let height = grid.scroll {
            ScrollView(.vertical) { rows.frame(maxWidth: .infinity, alignment: .leading) }
                .frame(width: grid.width + PreviewGrid.scroller, height: height)
        } else {
            rows
        }
    }
}

struct ThumbView: View {
    let thumb: WindowThumb
    let width: CGFloat
    @EnvironmentObject var controller: PreviewController
    @State private var hover = false

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Film.shape(Film.Radius.m).fill(Film.well)
                Film.shape(Film.Radius.m).fill(hover ? Film.hover : Color.clear)
                if let image = thumb.image {
                    Image(decorative: image, scale: 2)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(Film.shape(Film.Radius.xs))
                        .padding(5)
                } else if thumb.failed {
                    Image(systemName: "macwindow").font(.system(size: 30)).foregroundStyle(Film.secondary)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .frame(width: width, height: PreviewGrid.pictureHeight(width))
            .overlay(Film.shape(Film.Radius.m).strokeBorder(hover ? Film.ink : Film.hairline, lineWidth: 1))
            .animation(Film.ease, value: hover)
            .overlay(alignment: .topLeading) {
                if hover && controller.canControlWindows {
                    Button { controller.closeWindow(thumb) } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Film.ink)
                            .frame(width: 20, height: 20)
                            .background(Film.lifted, in: Circle())
                            .overlay(Circle().strokeBorder(Film.strong, lineWidth: 1))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(6)
                    .help("Close Window")
                    .accessibilityLabel("Close Window")
                }
            }
            Text(thumb.title.isEmpty ? "Untitled" : thumb.title)
                .font(.system(size: 11))
                .foregroundStyle(hover ? Film.ink : Film.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: width - 10, height: PreviewGrid.title)
        }
        .contentShape(Rectangle())
        .onHoverAlways { hover = $0 }
        .onTapGesture { controller.focus(thumb) }
    }
}
