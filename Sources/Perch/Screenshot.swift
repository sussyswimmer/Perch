import AppKit
import Carbon.HIToolbox
import ScreenCaptureKit
import SwiftUI

// The screenshot tool, in place of ⌘⇧3, ⌘⇧4 and ⌘⇧5. It takes an area, a window, the whole
// screen, or a page longer than the screen that is stitched together while it scrolls. The
// picture then drops from the notch as a thumbnail with what can be done to it: copy, save,
// annotate, pin on top of everything, or read its text.
//
// Pictures are taken with ScreenCaptureKit, which needs the Screen Recording permission. The
// keys are taken only once macOS has let go of them in System Settings.

enum ShotMode: String, CaseIterable, Identifiable {
    case area, window, full, scrolling
    var id: String { rawValue }

    var title: String {
        switch self {
        case .area: return "Area"
        case .window: return "Window"
        case .full: return "Full Screen"
        case .scrolling: return "Scrolling"
        }
    }

    var symbol: String {
        switch self {
        case .area: return "rectangle.dashed"
        case .window: return "macwindow"
        case .full: return "display"
        case .scrolling: return "scroll"
        }
    }
}

/// The three keys of the tool.
enum ShotKey: String, CaseIterable, Identifiable {
    case full, area, picker
    var id: String { rawValue }

    var title: String {
        switch self {
        case .full: return "Full screen"
        case .area: return "Area"
        case .picker: return "Choose a mode"
        }
    }

    var defaultCombo: KeyCombo {
        let mods = KeyCombo.command | KeyCombo.shift
        switch self {
        case .full: return KeyCombo(kVK_ANSI_3, mods)
        case .area: return KeyCombo(kVK_ANSI_4, mods)
        case .picker: return KeyCombo(kVK_ANSI_5, mods)
        }
    }

    var hotkeyID: String { "shot." + rawValue }
}

struct Shot: Identifiable {
    let id = UUID()
    let image: CGImage
    /// Pixels per point of the display it was taken on.
    let scale: CGFloat
    let date = Date()
    /// Where on the screen it was taken, in AppKit coordinates. A pin opens there.
    var place: CGRect?

    var pointSize: CGSize { CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale) }

    /// The picture as a PNG file that says how many pixels make a point.
    nonisolated static func png(_ image: CGImage, scale: CGFloat) -> Data? {
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
        return rep.representation(using: .png, properties: [:])
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

@MainActor
final class Screenshotter: ObservableObject {
    static let shared = Screenshotter()

    private struct SavedKeys: Codable {
        var combos: [String: KeyCombo] = [:]
        var cleared: [String] = []
    }

    @Published private(set) var last: Shot?
    @Published private var keys: SavedKeys
    private var overlays: [NSPanel] = []
    private var picker: LauncherPanel?
    private var pickerMonitor: Any?
    private var scroll: ScrollCapture?
    private var busy = false

    private init() {
        keys = UserDefaults.standard.data(forKey: "shots.keys").flatMap { try? JSONDecoder().decode(SavedKeys.self, from: $0) } ?? SavedKeys()
    }

    // MARK: Keys

    func combo(_ key: ShotKey) -> KeyCombo? {
        if keys.cleared.contains(key.rawValue) { return nil }
        return keys.combos[key.rawValue] ?? key.defaultCombo
    }

    func setCombo(_ combo: KeyCombo?, for key: ShotKey) {
        keys.cleared.removeAll { $0 == key.rawValue }
        keys.combos[key.rawValue] = combo
        if combo == nil { keys.cleared.append(key.rawValue) }
        if let data = try? JSONEncoder().encode(keys) { UserDefaults.standard.set(data, forKey: "shots.keys") }
        apply()
    }

    /// Takes the keys, or gives them back. A key macOS still holds stays with macOS.
    func apply() {
        let center = HotkeyCenter.shared
        center.clear(prefix: "shot.")
        guard SystemPrefs.shared.shots else {
            cancelSelection()
            hidePicker()
            scroll?.cancel()
            ShotHUD.shared.dismiss()
            return
        }
        for key in ShotKey.allCases {
            guard let combo = combo(key) else { continue }
            center.set(key.hotkeyID, combo, title: "Screenshot: " + key.title) {
                switch key {
                case .full: Screenshotter.shared.start(.full)
                case .area: Screenshotter.shared.start(.area)
                case .picker: Screenshotter.shared.showPicker()
                }
            }
        }
    }

    /// True while macOS still answers one of the tool's keys itself.
    var systemHoldsAKey: Bool {
        let held = SystemShortcuts.held()
        return ShotKey.allCases.contains { key in combo(key).map(held.contains) ?? false }
    }

    func showGuide() {
        let alert = NSAlert()
        alert.messageText = "Give the screenshot keys to Perch"
        alert.informativeText = "macOS has ⌘⇧3, ⌘⇧4 and ⌘⇧5, and Perch does not take them away. To hand them over:\n\n1. Open System Settings, Keyboard.\n2. Click Keyboard Shortcuts…, then Screenshots.\n3. Switch off the shortcuts in the list.\n\nPerch takes each key within a few seconds of the change. Until then the tool is in the Perch menu and in the launcher, and you can give it other keys in Settings. Switch the shortcuts back on at any time and they are Apple's again."
        alert.addButton(withTitle: "Open Keyboard Settings")
        alert.addButton(withTitle: "Later")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { SystemShortcuts.openKeyboardSettings() }
    }

    // MARK: Taking a picture

    func start(_ mode: ShotMode) {
        guard SystemPrefs.shared.shots else { return }
        guard PermissionAsk.screenRecording("A screenshot is a picture of the screen, and macOS lets an app take one only with Screen Recording.") else { return }
        guard !busy, scroll == nil else { return }
        hidePicker()
        cancelSelection()
        ShotHUD.shared.dismiss()
        switch mode {
        case .full: captureFull()
        case .area, .window, .scrolling: select(mode)
        }
    }

    /// The windows of the tool itself, which must not be in the picture.
    private var ownWindows: Set<CGWindowID> {
        var all: [NSWindow?] = overlays
        all.append(picker)
        all.append(ShotHUD.shared.window)
        all += scroll?.windows ?? []
        return Set(all.compactMap { $0 }.filter { $0.windowNumber > 0 }.map { CGWindowID($0.windowNumber) })
    }

    private func captureFull() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main, let id = screen.displayID else { return }
        let scale = screen.backingScaleFactor
        let hide = ownWindows
        busy = true
        Task {
            let image = await Self.grab(display: id, rect: nil, scale: scale, hiding: hide)
            self.busy = false
            self.finish(image, scale: scale, place: nil)
        }
    }

    /// A picture of a display, or of a part of it in the display's own points from its top left.
    nonisolated static func grab(display id: CGDirectDisplayID, rect: CGRect?, scale: CGFloat, hiding: Set<CGWindowID>) async -> CGImage? {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let display = content.displays.first(where: { $0.displayID == id })
        else { return nil }
        let filter = SCContentFilter(display: display, excludingWindows: content.windows.filter { hiding.contains($0.windowID) })
        let config = SCStreamConfiguration()
        let area = rect ?? CGRect(x: 0, y: 0, width: CGFloat(display.width), height: CGFloat(display.height))
        if rect != nil { config.sourceRect = area }
        config.width = max(Int((area.width * scale).rounded()), 2)
        config.height = max(Int((area.height * scale).rounded()), 2)
        config.showsCursor = ShotExtras.pointer
        config.captureResolution = .best
        return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    nonisolated static func grab(window id: CGWindowID, scale: CGFloat) async -> CGImage? {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true),
              let window = content.windows.first(where: { $0.windowID == id }), window.frame.width > 1, window.frame.height > 1
        else { return nil }
        let config = SCStreamConfiguration()
        config.width = max(Int((window.frame.width * scale).rounded()), 2)
        config.height = max(Int((window.frame.height * scale).rounded()), 2)
        config.showsCursor = false
        config.captureResolution = .best
        config.ignoreShadowsSingleWindow = true
        return try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: config)
    }

    private func finish(_ image: CGImage?, scale: CGFloat, place: CGRect?) {
        guard let image else {
            NoticeCenter.shared.post(.info(symbol: "exclamationmark.triangle.fill", title: "No screenshot", detail: "Check Screen Recording in Settings, Permissions"), hold: 5)
            return
        }
        adopt(Shot(image: image, scale: scale, place: place))
    }

    /// Makes a picture the latest one: into the clipboard history, and out of the notch.
    func adopt(_ shot: Shot) {
        last = shot
        // "Copy new screenshots" in the Clipboard pane counts for Perch's own captures too.
        if NotchPrefs.shared.copyScreenshots { copy(shot) }
        if SystemPrefs.shared.shotsHistory, NotchPrefs.shared.clipsEnabled {
            let image = shot.image
            let scale = shot.scale
            Task.detached(priority: .utility) {
                guard let data = Shot.png(image, scale: scale) else { return }
                await MainActor.run { _ = ClipboardService.shared.addScreenshot(data) }
            }
        }
        ShotHUD.shared.show(shot)
        ShotExtras.adopted(shot)
    }

    // MARK: Choosing an area or a window

    private func select(_ mode: ShotMode) {
        // The windows on screen now, front first, for the window mode.
        var windows: [(id: CGWindowID, frame: CGRect)] = []
        if mode == .window {
            let me = Int(ProcessInfo.processInfo.processIdentifier)
            let raw = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
            for info in raw {
                guard (info[kCGWindowLayer as String] as? Int) == 0, (info[kCGWindowOwnerPID as String] as? Int) != me,
                      (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.01,
                      let number = info[kCGWindowNumber as String] as? Int,
                      let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                      let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary), frame.width >= 60, frame.height >= 40
                else { continue }
                windows.append((CGWindowID(number), frame))
            }
        }
        for screen in NSScreen.screens {
            let panel = LauncherPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) - 1)
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = false
            panel.hidesOnDeactivate = false
            panel.acceptsMouseMovedEvents = true
            let view = SelectionView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.mode = mode
            view.screenFrame = screen.frame
            view.windows = windows
            view.onCancel = { Screenshotter.shared.cancelSelection() }
            view.onArea = { rect in Screenshotter.shared.chose(area: rect, on: screen, mode: mode) }
            view.onWindow = { id, frame in Screenshotter.shared.chose(window: id, frame: frame, on: screen) }
            panel.contentView = view
            panel.setFrame(screen.frame, display: true)
            panel.orderFrontRegardless()
            overlays.append(panel)
        }
        // The panel under the pointer takes the keys, so Esc cancels.
        let mouse = NSEvent.mouseLocation
        let front = overlays.first { $0.frame.contains(mouse) } ?? overlays.first
        front?.makeKeyAndOrderFront(nil)
        if let view = front?.contentView { front?.makeFirstResponder(view) }
        NSCursor.crosshair.set()
    }

    func cancelSelection() {
        guard !overlays.isEmpty else { return }
        overlays.forEach { $0.orderOut(nil) }
        overlays = []
        NSCursor.arrow.set()
    }

    /// An area was dragged out. The rectangle is in the screen's points from its top left.
    private func chose(area: CGRect, on screen: NSScreen, mode: ShotMode) {
        cancelSelection()
        guard let id = screen.displayID else { return }
        let scale = screen.backingScaleFactor
        let place = CGRect(x: screen.frame.minX + area.minX, y: screen.frame.maxY - area.maxY, width: area.width, height: area.height)
        if mode == .scrolling {
            let session = ScrollCapture(display: id, rect: area, scale: scale, place: place, screen: screen)
            scroll = session
            session.onEnd = { image in
                Screenshotter.shared.scroll = nil
                if let image { Screenshotter.shared.finish(image, scale: scale, place: nil) }
            }
            session.begin()
            return
        }
        busy = true
        Task {
            // A moment for the selection to leave the screen.
            try? await Task.sleep(nanoseconds: 70_000_000)
            let image = await Self.grab(display: id, rect: area, scale: scale, hiding: [])
            self.busy = false
            self.finish(image, scale: scale, place: place)
        }
    }

    private func chose(window id: CGWindowID, frame: CGRect, on screen: NSScreen) {
        cancelSelection()
        let scale = screen.backingScaleFactor
        busy = true
        Task {
            try? await Task.sleep(nanoseconds: 70_000_000)
            let image = await Self.grab(window: id, scale: scale)
            self.busy = false
            self.finish(image, scale: scale, place: AXWindow.flip(frame))
        }
    }

    // MARK: The mode picker

    func showPicker() {
        guard SystemPrefs.shared.shots, scroll == nil else { return }
        if picker?.isVisible == true {
            hidePicker()
            return
        }
        cancelSelection()
        if picker == nil {
            let size = CGSize(width: 520, height: 150)
            let made = LauncherPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            made.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.modalPanelWindow)))
            made.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
            made.backgroundColor = .clear
            made.isOpaque = false
            made.hasShadow = false
            made.hidesOnDeactivate = false
            made.onResign = {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { Screenshotter.shared.hidePicker() }
                }
            }
            let host = NSHostingView(rootView: ShotPickerView().frame(width: size.width, height: size.height))
            host.sizingOptions = []
            made.contentView = host
            picker = made
        }
        guard let picker else { return }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens[0]
        picker.setFrameOrigin(NSPoint(x: (screen.frame.midX - picker.frame.width / 2).rounded(), y: (screen.visibleFrame.minY + screen.visibleFrame.height * 0.2).rounded()))
        picker.makeKeyAndOrderFront(nil)
        if pickerMonitor == nil {
            pickerMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                MainActor.assumeIsolated { Screenshotter.shared.pickerKey(event) }
            }
        }
    }

    private func pickerKey(_ event: NSEvent) -> NSEvent? {
        guard let picker, picker.isVisible, event.window === picker else { return event }
        if Int(event.keyCode) == kVK_Escape {
            hidePicker()
            return nil
        }
        let numbers = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4]
        if let index = numbers.firstIndex(of: Int(event.keyCode)), event.modifierFlags.intersection([.command, .option, .control]).isEmpty {
            start(ShotMode.allCases[index])
            return nil
        }
        return event
    }

    func hidePicker() {
        guard let picker, picker.isVisible else { return }
        if let pickerMonitor { NSEvent.removeMonitor(pickerMonitor) }
        pickerMonitor = nil
        picker.orderOut(nil)
    }

    // MARK: What can be done with a picture

    func copy(_ shot: Shot) {
        let board = NSPasteboard.general
        board.clearContents()
        board.writeObjects([NSImage(cgImage: shot.image, size: shot.pointSize)])
        ClipboardService.shared.noteOwnCopy()
    }

    /// The folder pictures are saved to: the one chosen in Settings, else the one macOS uses.
    var saveFolder: URL {
        func folder(_ path: String) -> URL? {
            var isFolder: ObjCBool = false
            let full = (path as NSString).expandingTildeInPath
            return FileManager.default.fileExists(atPath: full, isDirectory: &isFolder) && isFolder.boolValue ? URL(fileURLWithPath: full) : nil
        }
        let chosen = SystemPrefs.shared.shotsFolder
        if !chosen.isEmpty, let url = folder(chosen) { return url }
        if let system = CFPreferencesCopyAppValue("location" as CFString, "com.apple.screencapture" as CFString) as? String, let url = folder(system) { return url }
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory())
    }

    @discardableResult
    func save(_ shot: Shot) -> URL? {
        let folder = saveFolder
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let base = "Screenshot " + formatter.string(from: shot.date)
        var url = folder.appendingPathComponent(base + ".png")
        var number = 2
        // A file that is already there is never written over.
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent(base + " " + String(number) + ".png")
            number += 1
        }
        guard let data = Shot.png(shot.image, scale: shot.scale), (try? data.write(to: url, options: .withoutOverwriting)) != nil else {
            NoticeCenter.shared.post(.info(symbol: "exclamationmark.triangle.fill", title: "Could not save the screenshot", detail: folder.lastPathComponent + " cannot be written to"), hold: 5)
            return nil
        }
        NoticeCenter.shared.post(.info(symbol: "square.and.arrow.down.fill", title: "Saved to " + folder.lastPathComponent, detail: url.lastPathComponent))
        return url
    }

    func pin(_ shot: Shot) {
        PinBoard.shared.pin(shot)
    }

    func pinLast() {
        guard let last else {
            NoticeCenter.shared.post(.info(symbol: "pin.slash.fill", title: "No screenshot to pin", detail: "Take one first"))
            return
        }
        ShotHUD.shared.dismiss()
        pin(last)
    }

    func readText(_ shot: Shot) {
        TextReader.copyText(in: shot.image)
    }
}

// MARK: Selection overlay

/// Covers a screen while an area is dragged out or a window is pointed at.
private final class SelectionView: NSView {
    var mode = ShotMode.area
    var screenFrame = CGRect.zero
    var windows: [(id: CGWindowID, frame: CGRect)] = []
    var onCancel: () -> Void = {}
    var onArea: (CGRect) -> Void = { _ in }
    var onWindow: (CGWindowID, CGRect) -> Void = { _, _ in }

    private var start: CGPoint?
    private var current: CGPoint?
    private var hovered: (id: CGWindowID, frame: CGRect)?
    private var tracking: NSTrackingArea?

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .cursorUpdate], owner: self)
        addTrackingArea(area)
        tracking = area
    }

    override func cursorUpdate(with event: NSEvent) { NSCursor.crosshair.set() }
    override func mouseEntered(with event: NSEvent) {
        NSCursor.crosshair.set()
        window?.makeKey()
    }

    override func mouseMoved(with event: NSEvent) {
        NSCursor.crosshair.set()
        guard mode == .window else { return }
        let point = convert(event.locationInWindow, from: nil)
        // To the top-left coordinates the window list uses.
        let global = CGPoint(x: screenFrame.minX + point.x, y: AXWindow.mainHeight - (screenFrame.minY + point.y))
        let found = windows.first { $0.frame.contains(global) }
        if found?.id != hovered?.id {
            hovered = found
            needsDisplay = true
        }
    }

    override func mouseExited(with event: NSEvent) {
        if hovered != nil {
            hovered = nil
            needsDisplay = true
        }
    }

    override func mouseDown(with event: NSEvent) {
        if mode == .window {
            if let hovered { onWindow(hovered.id, hovered.frame) } else { onCancel() }
            return
        }
        start = convert(event.locationInWindow, from: nil)
        current = start
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard start != nil else { return }
        let point = convert(event.locationInWindow, from: nil)
        current = CGPoint(x: min(max(point.x, 0), bounds.width), y: min(max(point.y, 0), bounds.height))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let rect = selection else { return }
        start = nil
        current = nil
        // A click without a drag is not an area.
        guard rect.width >= 8, rect.height >= 8 else {
            onCancel()
            return
        }
        onArea(CGRect(x: rect.minX, y: bounds.height - rect.maxY, width: rect.width, height: rect.height))
    }

    override func rightMouseDown(with event: NSEvent) { onCancel() }

    override func keyDown(with event: NSEvent) {
        if Int(event.keyCode) == kVK_Escape { onCancel() }
    }

    private var selection: CGRect? {
        guard let start, let current else { return nil }
        return CGRect(x: min(start.x, current.x), y: min(start.y, current.y), width: abs(current.x - start.x), height: abs(current.y - start.y)).integral
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.26).setFill()
        bounds.fill()
        if mode == .window {
            if let hovered {
                let cocoa = AXWindow.flip(hovered.frame).offsetBy(dx: -screenFrame.minX, dy: -screenFrame.minY)
                let path = NSBezierPath(roundedRect: cocoa.insetBy(dx: 1, dy: 1), xRadius: 10, yRadius: 10)
                NSColor.clear.setFill()
                cocoa.fill(using: .copy)
                NSColor.white.withAlphaComponent(0.1).setFill()
                path.fill()
                NSColor.white.setStroke()
                path.lineWidth = 2
                path.stroke()
            }
            label(hovered == nil ? "Point at a window · Esc cancels" : "Click to capture", at: CGPoint(x: bounds.midX, y: bounds.maxY - 90), centered: true)
            return
        }
        guard let rect = selection else {
            label(mode == .scrolling ? "Drag over the part that scrolls · Esc cancels" : "Drag to capture · Esc cancels", at: CGPoint(x: bounds.midX, y: bounds.maxY - 90), centered: true)
            return
        }
        NSColor.clear.setFill()
        rect.fill(using: .copy)
        NSColor.white.setStroke()
        let border = NSBezierPath(rect: rect.insetBy(dx: -0.5, dy: -0.5))
        border.lineWidth = 1
        border.stroke()
        let below = rect.minY > 34
        label(String(Int(rect.width)) + " × " + String(Int(rect.height)), at: CGPoint(x: rect.maxX, y: below ? rect.minY - 8 : rect.minY + 30), centered: false)
    }

    /// A small black plate with white words. With centered false its right edge is at the point.
    private func label(_ text: String, at point: CGPoint, centered: Bool) {
        let words = NSAttributedString(string: text, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.white,
            .kern: 0.6,
        ])
        let size = words.size()
        let plate = CGRect(
            x: (centered ? point.x - size.width / 2 : point.x - size.width) - 10, y: point.y - size.height - 8,
            width: size.width + 20, height: size.height + 8
        )
        NSColor.black.withAlphaComponent(0.82).setFill()
        NSBezierPath(roundedRect: plate, xRadius: plate.height / 2, yRadius: plate.height / 2).fill()
        words.draw(at: CGPoint(x: plate.minX + 10, y: plate.minY + 4))
    }
}

// MARK: Scrolling capture

/// Joins pictures of one area into one long picture while the content under it scrolls up.
/// Each new picture is laid over the last one row by row until the rows agree; the rows that
/// came into view are added at the bottom. Bars that stay in place at the top and the bottom
/// (a toolbar, a footer) are left out of the comparison and appear once.
actor ScrollStitcher {
    enum Step: Equatable {
        case first
        case added(Int)
        case same
        case lost
        case full(Int)
    }

    private static let columns = 16
    static let maxHeight = 20_000

    private var base: CGImage?
    private var lastFrame: CGImage?
    private var lastRows: [UInt8] = []
    private var strips: [CGImage] = []
    private var header = 0
    private var footer = 0
    private var fixed = false
    private var misses = 0
    private(set) var height = 0

    /// Each row of the picture as a few gray values, top row first.
    private static func rows(of image: CGImage) -> [UInt8]? {
        let height = image.height
        var bytes = [UInt8](repeating: 0, count: columns * height)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: columns, height: height, bitsPerComponent: 8, bytesPerRow: columns,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: columns, height: height))
            return true
        }
        return drawn ? bytes : nil
    }

    func add(_ frame: CGImage) -> Step {
        guard let rows = Self.rows(of: frame) else { return .same }
        let h = frame.height
        guard let previous = lastFrame, previous.height == h, previous.width == frame.width else {
            base = frame
            lastFrame = frame
            lastRows = rows
            strips = []
            fixed = false
            height = h
            return .first
        }
        let columns = Self.columns
        let knownHeader = fixed ? header : nil
        let knownFooter = fixed ? footer : nil
        let found: (shift: Int, header: Int, footer: Int)? = lastRows.withUnsafeBufferPointer { old in
            rows.withUnsafeBufferPointer { new in
                func differ(_ a: UnsafeBufferPointer<UInt8>, _ ya: Int, _ b: UnsafeBufferPointer<UInt8>, _ yb: Int) -> Int {
                    var sum = 0
                    let pa = ya * columns
                    let pb = yb * columns
                    for index in 0..<columns { sum += abs(Int(a[pa + index]) - Int(b[pb + index])) }
                    return sum
                }
                let same = columns * 2
                // Rows that did not move: the whole picture (nothing scrolled), or bars at the edges.
                var top = 0
                while top < h, differ(old, top, new, top) <= same { top += 1 }
                if top == h { return (0, 0, 0) }
                var bottom = 0
                while bottom < h - top, differ(old, h - 1 - bottom, new, h - 1 - bottom) <= same { bottom += 1 }
                let head = knownHeader ?? min(top, h * 4 / 10)
                let foot = knownFooter ?? min(bottom, h * 4 / 10)
                let band = h - head - foot
                guard band >= 48 else { return nil }
                // A band of one flat color says nothing about how far it moved.
                var edges = 0
                var y = head
                while y < h - foot - 1 {
                    if differ(new, y, new, y + 1) > columns * 3 { edges += 1 }
                    y += 1
                }
                guard edges >= 6 else { return nil }
                let overlap = max(24, band / 8)
                let step = band > 600 ? 2 : 1
                var best = Int.max
                var bestShift = 0
                var shift = 1
                while shift <= band - overlap {
                    let count = (band - shift + step - 1) / step
                    // Per row, no worse than the best so far and no worse than what counts as a match.
                    let limit = min(best == Int.max ? Int.max : best * count, columns * 3 * count)
                    var total = 0
                    var row = head
                    while row < h - foot - shift {
                        total += differ(new, row, old, row + shift)
                        if total > limit { break }
                        row += step
                    }
                    if total <= limit {
                        let mean = total / max(count, 1)
                        if mean < best {
                            best = mean
                            bestShift = shift
                            if mean == 0 { break }
                        }
                    }
                    shift += 1
                }
                return bestShift > 0 ? (bestShift, head, foot) : nil
            }
        }
        guard let found else {
            misses += 1
            return misses >= 6 ? .lost : .same
        }
        guard found.shift > 0 else { return .same }
        misses = 0
        if !fixed {
            header = found.header
            footer = found.footer
            fixed = true
        }
        guard let strip = frame.cropping(to: CGRect(x: 0, y: h - footer - found.shift, width: frame.width, height: found.shift)) else { return .same }
        strips.append(strip)
        lastFrame = frame
        lastRows = rows
        height += found.shift
        return height >= Self.maxHeight ? .full(height) : .added(height)
    }

    /// The long picture: the first one, the rows added since, and the bar at the bottom.
    func result() -> CGImage? {
        guard let base else { return nil }
        guard !strips.isEmpty, let lastFrame else { return base }
        let width = base.width
        let h = base.height
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: base.colorSpace ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) ?? CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        var used = 0
        func put(_ image: CGImage?) {
            guard let image else { return }
            context.draw(image, in: CGRect(x: 0, y: height - used - image.height, width: width, height: image.height))
            used += image.height
        }
        put(footer > 0 ? base.cropping(to: CGRect(x: 0, y: 0, width: width, height: h - footer)) : base)
        strips.forEach(put)
        if footer > 0 { put(lastFrame.cropping(to: CGRect(x: 0, y: h - footer, width: width, height: footer))) }
        return context.makeImage()
    }
}

/// One scrolling capture: a frame around the area, a small bar with Done and Cancel, and a
/// picture of the area a few times a second while the user scrolls.
@MainActor
final class ScrollCapture: ObservableObject {
    @Published private(set) var status = "Scroll down slowly"
    @Published private(set) var pixels = 0
    @Published private(set) var warning = false
    var onEnd: (CGImage?) -> Void = { _ in }

    private let display: CGDirectDisplayID
    private let rect: CGRect
    private let scale: CGFloat
    private let place: CGRect
    private let screen: NSScreen
    private let stitcher = ScrollStitcher()
    private var frame: NSPanel?
    private var bar: NSPanel?
    private var timer: Timer?
    private var working = false
    private var ended = false

    init(display: CGDirectDisplayID, rect: CGRect, scale: CGFloat, place: CGRect, screen: NSScreen) {
        self.display = display
        self.rect = rect
        self.scale = scale
        self.place = place
        self.screen = screen
    }

    var windows: [NSWindow] { [frame, bar].compactMap { $0 } }

    func begin() {
        // A line around the area. Clicks and the scroll wheel pass through it.
        let outline = NSPanel(contentRect: place.insetBy(dx: -4, dy: -4), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        outline.level = .statusBar
        outline.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        outline.backgroundColor = .clear
        outline.isOpaque = false
        outline.hasShadow = false
        outline.ignoresMouseEvents = true
        outline.hidesOnDeactivate = false
        let outlineHost = NSHostingView(rootView: RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.white.opacity(0.95), lineWidth: 2).padding(1))
        outlineHost.sizingOptions = []
        outline.contentView = outlineHost
        outline.orderFrontRegardless()
        frame = outline

        let size = CGSize(width: 380, height: 52)
        let controls = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        controls.level = .statusBar
        controls.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        controls.backgroundColor = .clear
        controls.isOpaque = false
        controls.hasShadow = true
        controls.hidesOnDeactivate = false
        let host = NSHostingView(rootView: ScrollBarView(capture: self).frame(width: size.width, height: size.height))
        host.sizingOptions = []
        controls.contentView = host
        // Under the area when there is room, else over it, else inside its top edge.
        var y = place.minY - size.height - 12
        if y < screen.visibleFrame.minY { y = place.maxY + 12 }
        if y + size.height > screen.frame.maxY { y = place.maxY - size.height - 12 }
        let x = min(max(place.midX - size.width / 2, screen.frame.minX + 8), screen.frame.maxX - size.width - 8)
        controls.setFrameOrigin(NSPoint(x: x.rounded(), y: y.rounded()))
        controls.orderFrontRegardless()
        bar = controls

        let made = Timer(timeInterval: 0.22, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(made, forMode: .common)
        timer = made
        tick()
    }

    private func tick() {
        guard !working, !ended else { return }
        working = true
        let hide = Set(windows.filter { $0.windowNumber > 0 }.map { CGWindowID($0.windowNumber) })
        Task {
            defer { self.working = false }
            guard let image = await Screenshotter.grab(display: display, rect: rect, scale: scale, hiding: hide), !self.ended else { return }
            switch await stitcher.add(image) {
            case .first:
                self.pixels = image.height
            case .added(let total):
                self.pixels = total
                self.status = "Keep scrolling, then press Done"
                self.warning = false
            case .same:
                break
            case .lost:
                self.status = "Lost the place. Scroll back up a little"
                self.warning = true
            case .full(let total):
                self.pixels = total
                self.done()
            }
        }
    }

    func done() {
        guard !ended else { return }
        close()
        Task {
            let image = await stitcher.result()
            self.onEnd(image)
        }
    }

    func cancel() {
        guard !ended else { return }
        close()
        onEnd(nil)
    }

    private func close() {
        ended = true
        timer?.invalidate()
        timer = nil
        frame?.orderOut(nil)
        bar?.orderOut(nil)
    }
}

private struct ScrollBarView: View {
    @ObservedObject var capture: ScrollCapture

    var body: some View {
        let shape = Capsule()
        HStack(spacing: 10) {
            Image(systemName: capture.warning ? "exclamationmark.triangle.fill" : "scroll")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(capture.warning ? Color(hex: "#FFB13B") : Color.white.opacity(0.85))
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(capture.status)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.95))
                    .lineLimit(1)
                Text(String(capture.pixels) + " PX TALL")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .tracking(1)
                    .foregroundStyle(Color.white.opacity(0.55))
            }
            Spacer(minLength: 6)
            Button("Cancel") { capture.cancel() }
                .buttonStyle(ShotPillStyle(filled: false))
            Button("Done") { capture.done() }
                .buttonStyle(ShotPillStyle(filled: true))
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            shape.fill(Color.black.opacity(Glass.usable ? 0.6 : 0.78))
                .background {
                    if Glass.usable { Glass(radius: 26) } else { VisualEffect(material: .hudWindow).clipShape(shape) }
                }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
        .padding(4)
        .environment(\.colorScheme, .dark)
    }
}

struct ShotPillStyle: ButtonStyle {
    let filled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            // The words never give way: squeezed, a pill used to shrink to an empty circle.
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(filled ? Color.black : Color.white.opacity(0.92))
            .padding(.horizontal, 13)
            .frame(height: 28)
            .background(filled ? Color.white : Color.white.opacity(0.14), in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .contentShape(Capsule())
    }
}

// MARK: Mode picker

struct ShotPickerView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered: ShotMode?
    @State private var appeared = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        HStack(spacing: 8) {
            ForEach(Array(ShotMode.allCases.enumerated()), id: \.element.id) { index, mode in
                Button { Screenshotter.shared.start(mode) } label: {
                    VStack(spacing: 8) {
                        Image(systemName: mode.symbol)
                            .font(.system(size: 22, weight: .medium))
                            .frame(height: 28)
                        Text(mode.title).font(.system(size: 12, weight: .semibold))
                        Text(String(index + 1))
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(0.5))
                    }
                    .foregroundStyle(Color.white.opacity(0.94))
                    .frame(width: 106, height: 92)
                    .background(Color.white.opacity(hovered == mode ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .onHover { hovered = $0 ? mode : (hovered == mode ? nil : hovered) }
                .accessibilityLabel(mode.title + " screenshot")
            }
        }
        .padding(10)
        .background {
            shape.fill(Color.black.opacity(Glass.usable ? 0.56 : 0.5))
                .background {
                    if Glass.usable { Glass(radius: 26) } else { VisualEffect(material: .hudWindow).clipShape(shape) }
                }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
        .scaleEffect(appeared || reduceMotion ? 1 : 0.94)
        .opacity(appeared ? 1 : 0)
        .animation(reduceMotion ? .easeOut(duration: 0.1) : .spring(response: 0.26, dampingFraction: 0.8), value: appeared)
        .onAppear { appeared = true }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
    }
}

// MARK: The thumbnail under the notch

@MainActor
final class ShotHUD: ObservableObject {
    static let shared = ShotHUD()
    static let size = CGSize(width: 348, height: 286)

    @Published private(set) var shot: Shot?
    @Published private(set) var shown = false
    @Published private(set) var note: String?
    private var panel: NSPanel?
    private var timer: Timer?
    private var hovering = false
    /// Where the window was when a drag began, and where the pointer was, in screen points.
    private var dragBase: NSPoint?
    private var dragStart = NSPoint.zero
    /// Where the card sits under the notch; a drag that is let go early springs back here.
    private var home = NSPoint.zero
    /// The pointer's last few positions, for the speed of a flick.
    private var dragSamples: [(time: TimeInterval, point: NSPoint)] = []
    /// Counts flings, so the end of an old one leaves a newer screenshot alone.
    private var flight = 0

    private init() {}

    var window: NSWindow? { panel }

    func show(_ new: Shot) {
        if panel == nil {
            let made = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            made.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
            made.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            made.backgroundColor = .clear
            made.isOpaque = false
            made.hasShadow = false
            made.hidesOnDeactivate = false
            let host = NSHostingView(rootView: ShotHUDView().frame(width: Self.size.width, height: Self.size.height, alignment: .top))
            host.sizingOptions = []
            made.contentView = host
            panel = made
        }
        guard let panel else { return }
        // Under the notch of the display that has one, else under the menu bar of the main one.
        let screen = NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
        let top = screen.frame.maxY - max(screen.safeAreaInsets.top, screen.frame.maxY - screen.visibleFrame.maxY)
        flight += 1
        dragBase = nil
        panel.alphaValue = 1
        home = NSPoint(x: (screen.frame.midX - Self.size.width / 2).rounded(), y: top - Self.size.height)
        panel.setFrameOrigin(home)
        shot = new
        note = nil
        panel.orderFrontRegardless()
        // The card starts above the panel and drops in.
        shown = false
        DispatchQueue.main.async {
            MainActor.assumeIsolated { ShotHUD.shared.shown = true }
        }
        restartTimer(8)
    }

    private func restartTimer(_ seconds: TimeInterval) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in
            MainActor.assumeIsolated {
                // It stays for as long as the pointer is on it or holds it.
                let hud = ShotHUD.shared
                // A drag whose end never came (the gesture was cancelled) is over once the button is up.
                if hud.dragBase != nil, NSEvent.pressedMouseButtons & 1 == 0 {
                    hud.dragEnded()
                    return
                }
                if hud.hovering || hud.dragBase != nil { hud.restartTimer(2) } else { hud.dismiss() }
            }
        }
    }

    func hover(_ inside: Bool) {
        hovering = inside
    }

    func dismiss() {
        timer?.invalidate()
        timer = nil
        guard shown else { return }
        shown = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            MainActor.assumeIsolated {
                guard !ShotHUD.shared.shown else { return }
                ShotHUD.shared.panel?.orderOut(nil)
                ShotHUD.shared.shot = nil
            }
        }
    }

    // MARK: Drag away

    /// The card follows the pointer. The window itself moves, so the card is never cut off at the
    /// window's edges, and the pointer is read in screen points, which the move does not shift.
    func dragChanged() {
        guard let panel, shown else { return }
        let mouse = NSEvent.mouseLocation
        if dragBase == nil {
            dragBase = panel.frame.origin
            dragStart = mouse
            dragSamples = []
        }
        guard let base = dragBase else { return }
        let dx = mouse.x - dragStart.x
        let dy = mouse.y - dragStart.y
        panel.setFrameOrigin(NSPoint(x: base.x + dx, y: base.y + dy))
        // It fades as it goes, so letting go far away reads as throwing it out.
        panel.alphaValue = 1 - min(hypot(dx, dy) / 320, 0.5)
        let now = ProcessInfo.processInfo.systemUptime
        dragSamples.append((now, mouse))
        dragSamples.removeAll { now - $0.time > 0.08 }
    }

    /// Far enough or fast enough and the card flies off the way it was going; otherwise it
    /// springs back under the notch.
    func dragEnded() {
        guard let panel, dragBase != nil else { return }
        dragBase = nil
        let mouse = NSEvent.mouseLocation
        let moved = CGVector(dx: mouse.x - dragStart.x, dy: mouse.y - dragStart.y)
        var velocity = CGVector.zero
        if let first = dragSamples.first, let last = dragSamples.last, last.time - first.time > 0.005 {
            let span = last.time - first.time
            velocity = CGVector(dx: (last.point.x - first.point.x) / span, dy: (last.point.y - first.point.y) / span)
        }
        dragSamples = []
        let distance = hypot(moved.dx, moved.dy)
        let speed = hypot(velocity.dx, velocity.dy)
        if distance > 70 || speed > 650 {
            let way = speed > 650 ? velocity : moved
            let length = max(hypot(way.dx, way.dy), 1)
            fling(toward: CGVector(dx: way.dx / length, dy: way.dy / length))
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.28
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            panel.animator().setFrameOrigin(home)
            panel.animator().alphaValue = 1
        }
        restartTimer(note == nil ? 3 : 0.9)
    }

    private func fling(toward way: CGVector) {
        guard let panel else { return }
        timer?.invalidate()
        timer = nil
        flight += 1
        let this = flight
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let from = panel.frame.origin
        let target = still ? from : NSPoint(x: from.x + way.dx * 280, y: from.y + way.dy * 280)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = still ? 0.15 : 0.22
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrameOrigin(target)
            panel.animator().alphaValue = 0
        }, completionHandler: {
            MainActor.assumeIsolated {
                let hud = ShotHUD.shared
                // A new screenshot came in during the flight and has the window now.
                guard hud.flight == this else { return }
                hud.panel?.orderOut(nil)
                hud.panel?.alphaValue = 1
                hud.shown = false
                hud.shot = nil
                hud.note = nil
            }
        })
    }

    /// Says what was done, then leaves.
    func finish(_ words: String) {
        note = words
        restartTimer(0.9)
        hovering = false
    }

    /// A drawn screenshot for the snapshot development aid.
    func showDemo() {
        let size = CGSize(width: 1280, height: 800)
        let image = NSImage(size: size, flipped: true) { rect in
            NSColor(calibratedRed: 0.12, green: 0.14, blue: 0.2, alpha: 1).setFill()
            rect.fill()
            NSColor(calibratedWhite: 0.97, alpha: 1).setFill()
            NSBezierPath(roundedRect: NSRect(x: 180, y: 110, width: 920, height: 580), xRadius: 18, yRadius: 18).fill()
            NSColor(calibratedRed: 0.36, green: 0.5, blue: 1, alpha: 1).setFill()
            NSRect(x: 240, y: 180, width: 300, height: 26).fill()
            NSColor(calibratedWhite: 0, alpha: 0.14).setFill()
            for line in 0..<9 { NSRect(x: 240, y: 250 + CGFloat(line) * 42, width: line % 3 == 2 ? 420 : 760, height: 14).fill() }
            return true
        }
        guard let made = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        shot = Shot(image: made, scale: 1, place: nil)
        shown = true
    }
}

struct ShotHUDView: View {
    @ObservedObject private var hud = ShotHUD.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The top corners are small, so the card reads as a part of the notch above it.
        let shape = UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 26, bottomTrailingRadius: 26, topTrailingRadius: 10, style: .continuous)
        VStack(spacing: 12) {
            if let shot = hud.shot {
                Image(decorative: shot.image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                    .frame(maxWidth: 284, maxHeight: 150)
                    .frame(height: 150)
                    .accessibilityLabel("Screenshot")
                if let note = hud.note {
                    Text(note)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.9))
                        .frame(height: 52)
                } else {
                    HStack(spacing: 4) {
                        action("Copy", "doc.on.doc") {
                            Screenshotter.shared.copy(shot)
                            hud.finish("Copied")
                        }
                        action("Save", "square.and.arrow.down") {
                            if Screenshotter.shared.save(shot) != nil { hud.finish("Saved") }
                        }
                        action("Annotate", "pencil.tip.crop.circle") {
                            hud.dismiss()
                            Annotator.shared.open(shot)
                        }
                        action("Pin", "pin") {
                            hud.dismiss()
                            Screenshotter.shared.pin(shot)
                        }
                        action("OCR", "text.viewfinder") {
                            hud.dismiss()
                            Screenshotter.shared.readText(shot)
                        }
                    }
                    .frame(height: 52)
                }
            }
        }
        .padding(.top, 16)
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .frame(width: 316)
        .background(Color.black, in: shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        // Drag it anywhere but on a button to throw it away before its time is up.
        .contentShape(shape)
        .gesture(
            DragGesture(minimumDistance: 3)
                .onChanged { _ in hud.dragChanged() }
                .onEnded { _ in hud.dragEnded() }
        )
        .shadow(color: .black.opacity(0.4), radius: 14, y: 8)
        .onHover { hud.hover($0) }
        .offset(y: hud.shown ? 0 : -ShotHUD.size.height)
        .opacity(hud.shown ? 1 : 0)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.42, dampingFraction: 0.76), value: hud.shown)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    private func action(_ title: String, _ symbol: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .medium))
                    .frame(height: 18)
                // Sentence case at 11 pt, as everywhere in the notch; one line, never cut.
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(Color.white.opacity(0.92))
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(title == "OCR" ? "Copy the text in the screenshot" : title)
    }
}

// MARK: Pins

/// A pinned picture: a window with nothing but the picture, on top of everything.
private final class PinPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func keyDown(with event: NSEvent) {
        if Int(event.keyCode) == kVK_Escape { close() } else { super.keyDown(with: event) }
    }

    override func cancelOperation(_ sender: Any?) { close() }
}

private final class PinView: NSView {
    var shot: Shot?

    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        if event.clickCount == 2 { window?.close() } else { super.mouseDown(with: event) }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let shot else { return nil }
        let menu = NSMenu()
        menu.addItem(ActionItem("Copy") { Screenshotter.shared.copy(shot) })
        menu.addItem(ActionItem("Save") { Screenshotter.shared.save(shot) })
        menu.addItem(ActionItem("Annotate…") { [weak self] in
            self?.window?.close()
            Annotator.shared.open(shot)
        })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Close (Esc)") { [weak self] in self?.window?.close() })
        return menu
    }
}

@MainActor
final class PinBoard: NSObject, NSWindowDelegate {
    static let shared = PinBoard()
    private var pins: [NSPanel] = []

    func pin(_ shot: Shot) {
        let screen = shot.place.flatMap { place in NSScreen.screens.first { $0.frame.intersects(place) } } ?? NSScreen.main ?? NSScreen.screens[0]
        var size = shot.pointSize
        // Never larger than most of the screen. The picture keeps its shape.
        let fit = min(1, screen.visibleFrame.width * 0.7 / size.width, screen.visibleFrame.height * 0.7 / size.height)
        size = CGSize(width: (size.width * fit).rounded(), height: (size.height * fit).rounded())
        var origin = CGPoint(x: screen.visibleFrame.midX - size.width / 2, y: screen.visibleFrame.midY - size.height / 2)
        if let place = shot.place, fit == 1 { origin = place.origin }
        // Each new pin a little off the last, so one does not hide another.
        origin.x += CGFloat(pins.count % 6) * 18
        origin.y -= CGFloat(pins.count % 6) * 18

        let panel = PinPanel(contentRect: NSRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel, .resizable], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.contentAspectRatio = size
        panel.minSize = CGSize(width: 80, height: 80 * size.height / max(size.width, 1))
        panel.delegate = self
        let view = PinView(frame: NSRect(origin: .zero, size: size))
        view.shot = shot
        view.wantsLayer = true
        view.layer?.contents = shot.image
        view.layer?.contentsGravity = .resizeAspect
        view.layer?.cornerRadius = 8
        view.layer?.cornerCurve = .continuous
        view.layer?.masksToBounds = true
        view.layer?.borderWidth = 1
        view.layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor
        view.toolTip = "Esc or a double click closes the pin. Drag an edge to resize."
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.image)
        view.setAccessibilityLabel("Pinned screenshot")
        panel.contentView = view
        pins.append(panel)
        panel.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSPanel else { return }
        pins.removeAll { $0 === window }
    }

    func closeAll() {
        pins.forEach { $0.close() }
        pins = []
    }
}
