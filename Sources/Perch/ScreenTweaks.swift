import AppKit
import ApplicationServices
import CoreAudio
import SwiftUI
import Translation
import Vision

// Tweaks for the screen, screenshots, the clipboard, sound, the pointer and the trackpad:
// translating text on the screen, reading QR codes and barcodes, options for Perch's own
// screenshots, clearing the clipboard, the volume after waking, the next sound input, the sound
// of Quick Look, the pointer after waking or at rest, and clicks and slides on the trackpad.

// MARK: Translating and reading codes

@MainActor
enum ScreenExtras {
    static func apply() {
        let prefs = ToolPrefs.shared
        Tools.bind("translate", title: "Capture and Translate", on: prefs.translateKey) { ScreenExtras.captureAndTranslate() }
        Tools.bind("qr", title: "Scan a Code on the Screen", on: prefs.qrKey) { ScreenExtras.scanScreen() }
    }

    /// The commands live in TweakFeatures, so each can also have a key.
    static let commands: [QuickCommand] = []

    static func captureAndTranslate() {
        TextGrab.shared.begin(hint: "Drag over text to translate · Esc to cancel") { image in
            Task.detached(priority: .userInitiated) {
                let lines = TextReader.lines(in: image)
                await MainActor.run {
                    guard !lines.isEmpty else {
                        Tweaks.say("character.bubble", "No text found")
                        return
                    }
                    TranslateWindow.shared.show(lines.joined(separator: "\n"))
                }
            }
        }
    }

    static func scanScreen() {
        TextGrab.shared.begin(hint: "Drag over a code · Esc to cancel") { image in ScreenExtras.decode([image]) }
    }

    /// Reads the codes in a picture on the clipboard, or in picture files copied in Finder.
    static func scanClipboard() {
        let board = NSPasteboard.general
        var images: [CGImage] = []
        if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] {
            images = urls.compactMap(Self.image)
        }
        if images.isEmpty, let picture = NSImage(pasteboard: board), let image = picture.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            images.append(image)
        }
        guard !images.isEmpty else {
            Tweaks.say("qrcode", "No picture on the clipboard")
            return
        }
        decode(images)
    }

    nonisolated static func image(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// The text of every QR code and barcode in a picture, each once.
    nonisolated static func codes(in image: CGImage) -> [String] {
        let request = VNDetectBarcodesRequest()
        guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil else { return [] }
        var found: [String] = []
        for result in request.results ?? [] {
            if let text = result.payloadStringValue, !found.contains(text) { found.append(text) }
        }
        return found
    }

    private static func decode(_ images: [CGImage]) {
        Task.detached(priority: .userInitiated) {
            var found: [String] = []
            for image in images {
                for code in codes(in: image) where !found.contains(code) { found.append(code) }
            }
            let all = found
            await MainActor.run { ScreenExtras.finish(all) }
        }
    }

    private static func finish(_ found: [String]) {
        // A notice does not show while the panel is open.
        NotchController.shared.collapseAll()
        guard let first = found.first else {
            Tweaks.say("qrcode", "No code found", "Nothing was copied")
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(found.joined(separator: "\n"), forType: .string)
        let link = URL(string: first).map { ["http", "https"].contains($0.scheme?.lowercased() ?? "") } ?? false
        let title = found.count > 1 ? "Copied " + String(found.count) + " codes" : link ? "Copied a link" : "Copied a code"
        Tweaks.say("qrcode", title, first, hold: 5)
    }
}

/// A small window with the text read from the screen, and the system's translation over it.
@MainActor
final class TranslateWindow {
    static let shared = TranslateWindow()
    private var panel: NSPanel?

    private init() {}

    func show(_ text: String) {
        panel?.close()
        let made = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 440, height: 280), styleMask: [.titled, .closable, .resizable, .utilityWindow], backing: .buffered, defer: false)
        made.title = "Translate"
        made.appearance = NSAppearance(named: .darkAqua)
        made.backgroundColor = Film.groundNS
        made.isFloatingPanel = true
        made.isReleasedWhenClosed = false
        made.contentView = NSHostingView(rootView: TranslateView(text: text))
        made.center()
        panel = made
        NSApp.activate(ignoringOtherApps: true)
        made.makeKeyAndOrderFront(nil)
    }
}

struct TranslateView: View {
    let text: String
    @State private var asking = false
    @State private var translated: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView {
                Text(translated ?? text)
                    .font(.system(size: 14))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                if translated != nil {
                    Button("Show Original") { translated = nil }
                        .buttonStyle(FilmButtonStyle(kind: .quiet))
                }
                Spacer()
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(translated ?? text, forType: .string)
                }
                .buttonStyle(FilmButtonStyle())
                Button("Translate") { asking = true }
                    .buttonStyle(FilmButtonStyle(kind: .primary))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(minWidth: 360, minHeight: 200)
        .background(Film.ground)
        .environment(\.colorScheme, .dark)
        // "Replace with Translation" puts the translation in the window, where it can be copied.
        .translationPresentation(isPresented: $asking, text: text) { result in translated = result }
        .onAppear { asking = true }
    }
}

// MARK: Screenshots

@MainActor
enum ShotExtras {
    private static var timer: Timer?
    nonisolated static let archiveName = "Older Screenshots"

    /// Read off the main thread while a picture is taken.
    nonisolated static var pointer: Bool { UserDefaults.standard.bool(forKey: "shots.pointer") }

    static let commands: [QuickCommand] = []

    static func apply() {
        let on = ToolPrefs.shared.shotsArchive && Tools.running
        if on, timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in MainActor.assumeIsolated { ShotExtras.archive() } }
            timer?.tolerance = 300
            archive()
        } else if !on {
            timer?.invalidate()
            timer = nil
        }
    }

    /// Called after each capture of Perch's own screenshot tool.
    static func adopted(_ shot: Shot) {
        guard ToolPrefs.shared.shotsAutoEdit, Tools.running else { return }
        ShotHUD.shared.dismiss()
        Annotator.shared.open(shot)
    }

    /// Perch's screenshot folder, and the folder of the system's screenshots when it is another.
    static var folders: [URL] {
        var list = [Screenshotter.shared.saveFolder]
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory() + "/Desktop")
        let system = (DefaultsKeeper.read("com.apple.screencapture", "location") as? String).map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) } ?? desktop
        if !list.contains(where: { $0.standardizedFileURL == system.standardizedFileURL }) { list.append(system) }
        return list
    }

    nonisolated static func isScreenshot(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        let kinds: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "pdf", "mov", "mp4", "gif"]
        return ["Screenshot ", "Screen Shot ", "Screen Recording "].contains(where: name.hasPrefix) && kinds.contains(url.pathExtension.lowercased())
    }

    nonisolated private static func screenshots(in folder: URL) -> [(url: URL, date: Date)] {
        let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles])) ?? []
        return items.filter(isScreenshot).map { ($0, (try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast) }
    }

    /// Moves screenshots older than the days set into a folder next to them.
    static func archive() {
        guard Tools.running else { return }
        let days = max(1, ToolPrefs.shared.shotsArchiveDays)
        let folders = folders
        DispatchQueue.global(qos: .utility).async {
            let limit = Date().addingTimeInterval(-days * 86400)
            for folder in folders {
                let old = screenshots(in: folder).filter { $0.date < limit }
                guard !old.isEmpty else { continue }
                let target = folder.appendingPathComponent(archiveName, isDirectory: true)
                try? FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
                for item in old {
                    try? FileManager.default.moveItem(at: item.url, to: FinderExtras.free(target.appendingPathComponent(item.url.lastPathComponent)))
                }
            }
        }
    }

    static func openLatest() {
        let folders = folders
        let mode = ToolPrefs.shared.shotsOpenLatest
        DispatchQueue.global(qos: .userInitiated).async {
            let newest = folders.flatMap(screenshots).max { $0.date < $1.date }?.url
            DispatchQueue.main.async { MainActor.assumeIsolated { ShotExtras.open(newest, mode) } }
        }
    }

    private static func open(_ url: URL?, _ mode: String) {
        guard let url else {
            Tweaks.say("photo", "No screenshot found")
            return
        }
        switch mode {
        case "quicklook":
            let viewer = Process()
            viewer.executableURL = URL(fileURLWithPath: "/usr/bin/qlmanage")
            viewer.arguments = ["-p", url.path]
            viewer.standardOutput = FileHandle.nullDevice
            viewer.standardError = FileHandle.nullDevice
            try? viewer.run()
        case "app":
            NSWorkspace.shared.open(url)
        default:
            guard let image = ScreenExtras.image(url) else {
                NSWorkspace.shared.open(url)
                return
            }
            Annotator.shared.open(Shot(image: image, scale: NSScreen.main?.backingScaleFactor ?? 2))
        }
    }
}

// MARK: Clipboard

@MainActor
enum ClipboardExtras {
    private static var lockToken: NSObjectProtocol?
    private static var sleepToken: NSObjectProtocol?

    static func apply() {
        let prefs = ToolPrefs.shared
        let clearing = prefs.clearClipboard && prefs.clearOnLock && Tools.running
        if clearing, lockToken == nil {
            lockToken = DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { ClipboardExtras.clear(quiet: true) }
            }
            sleepToken = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { ClipboardExtras.clear(quiet: true) }
            }
        } else if !clearing {
            if let token = lockToken { DistributedNotificationCenter.default().removeObserver(token) }
            if let token = sleepToken { NSWorkspace.shared.notificationCenter.removeObserver(token) }
            lockToken = nil
            sleepToken = nil
        }
        // Universal Clipboard off; Handoff stays on.
        if prefs.noUniversalClipboard, Tools.running {
            DefaultsKeeper.hold("tweak.universalClipboard", domain: "com.apple.coreservices.useractivityd", key: "ClipboardSharingEnabled", .bool(false), currentHost: true, restart: "useractivityd")
        } else {
            DefaultsKeeper.release("tweak.universalClipboard")
        }
    }

    static func clear(quiet: Bool) {
        NSPasteboard.general.clearContents()
        ClipboardService.shared.noteOwnCopy()
        if !quiet { Tweaks.say("clipboard", "Clipboard cleared") }
    }

    static let commands: [QuickCommand] = [
        QuickCommand(id: "clearclipboard", title: "Clear Clipboard", symbol: "clipboard", keywords: ["clear", "clipboard", "empty", "pasteboard"]) { ClipboardExtras.clear(quiet: false) },
    ]
}

// MARK: Volume and brightness

/// The volume of the sound output and the brightness of the built-in display, for the tweaks
/// that move them by their own steps.
@MainActor
enum Levels {
    /// The main volume of a device, for devices that have one knob for all their channels.
    private static let virtualMainVolume = AudioObjectPropertySelector(0x766D_7663)

    static var volume: Double? {
        let device = AudioHW.defaultOutput
        guard device != 0, let value: Float32 = AudioHW.get(device, virtualMainVolume, kAudioDevicePropertyScopeOutput, Float32(0)) else { return nil }
        return Double(value)
    }

    @discardableResult
    static func setVolume(_ value: Double) -> Bool {
        let device = AudioHW.defaultOutput
        guard device != 0 else { return false }
        return AudioHW.set(device, virtualMainVolume, kAudioDevicePropertyScopeOutput, Float32(min(max(value, 0), 1)))
    }

    static func stepVolume(by step: Double) {
        guard let now = volume else { return }
        let next = min(max(now + step, 0), 1)
        if setVolume(next) { NoticeCenter.shared.post(.volume(next), hold: 1.4) }
    }

    static func stepBrightness(by step: Double) {
        guard let now = Hardware.displayBrightness(),
              let library = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY),
              let symbol = dlsym(library, "DisplayServicesSetBrightness")
        else { return }
        let next = min(max(now + step, 0), 1)
        typealias Write = @convention(c) (CGDirectDisplayID, Float) -> Int32
        guard unsafeBitCast(symbol, to: Write.self)(CGMainDisplayID(), Float(next)) == 0 else { return }
        NoticeCenter.shared.post(.brightness(next), hold: 1.4)
    }
}

// MARK: Sound

@MainActor
enum SoundExtras {
    private static var wakeToken: NSObjectProtocol?
    private static var unlockToken: NSObjectProtocol?
    private static var quickLookTimer: Timer?
    private static var quickLookRoute: AppRoute?

    static func apply() {
        let prefs = ToolPrefs.shared
        Tools.bind("input", title: "Next Sound Input", on: prefs.inputKey) { SoundExtras.nextInput() }
        let capping = prefs.volumeCapOnWake && Tools.running
        if capping, wakeToken == nil {
            wakeToken = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { SoundExtras.capVolume() }
            }
            unlockToken = DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { SoundExtras.capVolume() }
            }
        } else if !capping {
            if let token = wakeToken { NSWorkspace.shared.notificationCenter.removeObserver(token) }
            if let token = unlockToken { DistributedNotificationCenter.default().removeObserver(token) }
            wakeToken = nil
            unlockToken = nil
        }
        let muting = prefs.muteQuickLook && Tools.running
        if muting, quickLookTimer == nil {
            quickLookTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in MainActor.assumeIsolated { SoundExtras.checkQuickLook() } }
            quickLookTimer?.tolerance = 0.2
        } else if !muting {
            quickLookTimer?.invalidate()
            quickLookTimer = nil
            quickLookRoute = nil
        }
    }

    /// Lowers the volume to the level set. It never raises it, and never unmutes.
    private static func capVolume() {
        let cap = min(max(Double(ToolPrefs.shared.volumeCapLevel), 0), 100) / 100
        guard let now = Levels.volume, now > cap + 0.005, Levels.setVolume(cap) else { return }
        NoticeCenter.shared.post(.volume(cap), hold: 1.6)
    }

    static func nextInput() {
        let inputs = AudioHW.devices().filter(\.input)
        guard inputs.count > 1 else {
            Tweaks.say("mic.fill", inputs.first?.name ?? "No sound input", "The only input")
            return
        }
        let now = inputs.firstIndex { $0.id == AudioHW.defaultInput } ?? -1
        let next = inputs[(now + 1) % inputs.count]
        SoundKeys.shared.use(input: next.id)
        Tweaks.say("mic.fill", next.name, "Sound input")
    }

    /// The sound of Quick Look goes through a tap at level 0 while Quick Look plays.
    private static func checkQuickLook() {
        let playing = AudioHW.list(AudioHW.system, kAudioHardwarePropertyProcessObjectList).filter { object in
            guard let bundle = AudioHW.string(object, kAudioProcessPropertyBundleID), bundle.lowercased().contains("quicklook") else { return false }
            return (AudioHW.get(object, kAudioProcessPropertyIsRunningOutput, kAudioObjectPropertyScopeGlobal, UInt32(0)) ?? 0) != 0
        }
        guard !playing.isEmpty else {
            quickLookRoute = nil
            return
        }
        if let route = quickLookRoute, Set(route.objects) == Set(playing) { return }
        quickLookRoute = AppRoute(objects: playing, output: AudioHW.defaultOutput, level: 0)
    }
}

// MARK: Pointer

@MainActor
final class PointerExtras {
    static let shared = PointerExtras()
    private var wakeToken: NSObjectProtocol?
    private var unlockToken: NSObjectProtocol?
    private var timer: Timer?
    private var hidden = false
    private var background = false

    private init() {}

    func apply() {
        let prefs = ToolPrefs.shared
        Tools.bind("hidePointer", title: "Hide the Pointer", on: prefs.autoHidePointer) { PointerExtras.shared.hide() }
        let centering = prefs.centerOnWake && Tools.running
        if centering, wakeToken == nil {
            wakeToken = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { PointerExtras.shared.center() }
            }
            unlockToken = DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { PointerExtras.shared.center() }
            }
        } else if !centering {
            if let token = wakeToken { NSWorkspace.shared.notificationCenter.removeObserver(token) }
            if let token = unlockToken { DistributedNotificationCenter.default().removeObserver(token) }
            wakeToken = nil
            unlockToken = nil
        }
        let hiding = prefs.autoHidePointer && Tools.running
        if hiding, timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in MainActor.assumeIsolated { PointerExtras.shared.tick() } }
            timer?.tolerance = 0.1
        } else if !hiding {
            timer?.invalidate()
            timer = nil
            showPointer()
        }
    }

    static let commands: [QuickCommand] = [
        QuickCommand(id: "centerpointer", title: "Center the Pointer", symbol: "cursorarrow.rays", keywords: ["center", "pointer", "cursor", "mouse", "find"]) { PointerExtras.shared.center() },
    ]

    /// The middle of the main display.
    func center() {
        guard let screen = NSScreen.screens.first else { return }
        CGWarpMouseCursorPosition(CGPoint(x: screen.frame.midX, y: screen.frame.midY))
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    private func tick() {
        let kinds: [CGEventType] = [.mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseDragged, .scrollWheel]
        let idle = kinds.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 0
        if hidden {
            if idle < 0.3 { showPointer() }
        } else if idle >= max(1, ToolPrefs.shared.autoHideAfter) {
            hide()
        }
    }

    func hide() {
        guard !hidden else { return }
        // An app that is not in front may hide the pointer only with this switch of the window server.
        if !background { background = Self.allowBackgroundHiding() }
        guard background, CGDisplayHideCursor(CGMainDisplayID()) == .success else { return }
        hidden = true
    }

    func showPointer() {
        guard hidden else { return }
        CGDisplayShowCursor(CGMainDisplayID())
        hidden = false
    }

    private static func allowBackgroundHiding() -> Bool {
        let any = UnsafeMutableRawPointer(bitPattern: -2)
        guard let connection = dlsym(any, "_CGSDefaultConnection"), let setter = dlsym(any, "CGSSetConnectionProperty") else { return false }
        typealias Connection = @convention(c) () -> Int32
        typealias Setter = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
        let id = unsafeBitCast(connection, to: Connection.self)()
        return unsafeBitCast(setter, to: Setter.self)(id, id, "SetsCursorInBackground" as CFString, kCFBooleanTrue) == 0
    }
}

// MARK: Trackpad

/// Touches on the trackpad, read through the system's multitouch library, looked up by name.
/// Experimental: it is not a public part of macOS.
final class TrackpadTouches: @unchecked Sendable {
    static let shared = TrackpadTouches()

    fileprivate struct Point { var x: Float; var y: Float }
    fileprivate struct Vector { var position: Point; var velocity: Point }
    /// One finger, as the library lays it out.
    fileprivate struct Touch {
        var frame: Int32
        var timestamp: Double
        var identifier: Int32
        var state: Int32
        var fingerID: Int32
        var handID: Int32
        var normalized: Vector
        var size: Float
        var zero1: Int32
        var angle: Float
        var majorAxis: Float
        var minorAxis: Float
        var absolute: Vector
        var zero2: Int32
        var zero3: Int32
        var density: Float
    }

    typealias Callback = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32

    private let lock = NSLock()
    private var middle = false
    private var fingers = 3
    private var edges = false
    @MainActor private var devices: [UnsafeMutableRawPointer] = []
    @MainActor private var list: CFArray?
    @MainActor private var wakeToken: NSObjectProtocol?

    // The library's thread only.
    private var tapStart: Double?
    private var tapMost = 0
    private var tapFrom: [Int32: Point] = [:]
    private var tapMoved = false
    private var edgeID: Int32 = -1
    private var edgeSide = 0
    private var edgeLastY: Float = 0

    private init() {}

    @MainActor
    func apply() {
        let prefs = ToolPrefs.shared
        let wantsMiddle = prefs.trackpadMiddle && Tools.running && AX.trusted
        let wantsEdges = prefs.trackpadEdges && Tools.running
        lock.withLock {
            middle = wantsMiddle
            fingers = min(max(Int(prefs.middleFingers), 3), 5)
            edges = wantsEdges
        }
        let wanted = wantsMiddle || wantsEdges
        if wanted {
            if devices.isEmpty { start() }
            guard wakeToken == nil else { return }
            wakeToken = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
                // The devices are new after sleep.
                MainActor.assumeIsolated {
                    TrackpadTouches.shared.stop()
                    TrackpadTouches.shared.start()
                }
            }
        } else if !wanted, !devices.isEmpty || wakeToken != nil {
            stop()
            if let token = wakeToken { NSWorkspace.shared.notificationCenter.removeObserver(token) }
            wakeToken = nil
        }
    }

    private static let library = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY)

    @MainActor
    private func start() {
        guard devices.isEmpty, let library = Self.library,
              let listing = dlsym(library, "MTDeviceCreateList"),
              let register = dlsym(library, "MTRegisterContactFrameCallback"),
              let begin = dlsym(library, "MTDeviceStart")
        else { return }
        typealias Listing = @convention(c) () -> Unmanaged<CFArray>?
        typealias Register = @convention(c) (UnsafeMutableRawPointer, Callback) -> Void
        typealias Begin = @convention(c) (UnsafeMutableRawPointer, Int32) -> Int32
        guard let made = unsafeBitCast(listing, to: Listing.self)()?.takeRetainedValue() else { return }
        list = made
        for index in 0..<CFArrayGetCount(made) {
            guard let raw = CFArrayGetValueAtIndex(made, index) else { continue }
            let device = UnsafeMutableRawPointer(mutating: raw)
            unsafeBitCast(register, to: Register.self)(device, touchFrame)
            _ = unsafeBitCast(begin, to: Begin.self)(device, 0)
            devices.append(device)
        }
    }

    @MainActor
    private func stop() {
        if let library = Self.library, let unregister = dlsym(library, "MTUnregisterContactFrameCallback"), let end = dlsym(library, "MTDeviceStop") {
            typealias Unregister = @convention(c) (UnsafeMutableRawPointer, Callback) -> Void
            typealias End = @convention(c) (UnsafeMutableRawPointer) -> Int32
            for device in devices {
                unsafeBitCast(unregister, to: Unregister.self)(device, touchFrame)
                _ = unsafeBitCast(end, to: End.self)(device)
            }
        }
        devices = []
        list = nil
    }

    fileprivate func frame(_ raw: UnsafeMutableRawPointer?, _ count: Int, _ time: Double) {
        let (wantsMiddle, wanted, wantsEdges) = lock.withLock { (middle, fingers, edges) }
        let touches = raw.map { UnsafeBufferPointer(start: $0.assumingMemoryBound(to: Touch.self), count: count) } ?? UnsafeBufferPointer(start: nil, count: 0)
        if wantsMiddle { tap(touches, time, wanted) }
        if wantsEdges { slide(touches) }
    }

    /// A tap: the fingers set land and lift together, quickly, without moving.
    private func tap(_ touches: UnsafeBufferPointer<Touch>, _ time: Double, _ wanted: Int) {
        if touches.isEmpty {
            if let start = tapStart, tapMost == wanted, !tapMoved, time - start < 0.35 {
                DispatchQueue.main.async { TrackpadTouches.middleClick() }
            }
            tapStart = nil
            tapMost = 0
            tapFrom = [:]
            tapMoved = false
            return
        }
        if tapStart == nil { tapStart = time }
        tapMost = max(tapMost, touches.count)
        for touch in touches {
            let now = touch.normalized.position
            if let from = tapFrom[touch.identifier] {
                if abs(now.x - from.x) > 0.03 || abs(now.y - from.y) > 0.03 { tapMoved = true }
            } else {
                tapFrom[touch.identifier] = now
            }
        }
    }

    private static func middleClick() {
        let point = CGEvent(source: nil)?.location ?? .zero
        let source = Synthetic.source()
        for type in [CGEventType.otherMouseDown, .otherMouseUp] {
            CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .center)?.post(tap: .cgSessionEventTap)
        }
    }

    /// One finger that starts at the left or right edge and slides up or down.
    private func slide(_ touches: UnsafeBufferPointer<Touch>) {
        guard touches.count == 1, let touch = touches.first else {
            edgeID = -1
            return
        }
        let at = touch.normalized.position
        guard edgeID == touch.identifier else {
            edgeID = touch.identifier
            edgeSide = at.x < 0.07 ? -1 : at.x > 0.93 ? 1 : 0
            edgeLastY = at.y
            return
        }
        guard edgeSide != 0, abs(at.y - edgeLastY) >= 0.07 else { return }
        let step = at.y > edgeLastY ? 1.0 / 16 : -1.0 / 16
        edgeLastY = at.y
        let volume = edgeSide > 0
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if volume { Levels.stepVolume(by: step) } else { Levels.stepBrightness(by: step) }
            }
        }
    }
}

private let touchFrame: TrackpadTouches.Callback = { _, touches, count, time, _ in
    TrackpadTouches.shared.frame(touches, Int(count), time)
    return 0
}
