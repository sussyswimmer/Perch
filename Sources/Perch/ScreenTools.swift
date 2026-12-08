import AppKit
@preconcurrency import AVFoundation
import Carbon.HIToolbox
import SwiftUI

// Small tools that work on the screen: a color picker, a mode that locks the keyboard and
// blacks the screen for cleaning, a mirror from the camera, and pads for notes.

// MARK: Color picker

@MainActor
final class ColorPick: ObservableObject {
    static let shared = ColorPick()

    enum Format: String, CaseIterable, Identifiable {
        case hex, rgb, hsl, oklch, swiftUI, appKit
        var id: String { rawValue }
        var title: String {
            switch self {
            case .hex: return "Hex"
            case .rgb: return "RGB"
            case .hsl: return "HSL"
            case .oklch: return "OKLCH"
            case .swiftUI: return "SwiftUI"
            case .appKit: return "NSColor"
            }
        }
    }

    /// The colors picked last, as hex, newest first.
    @Published private(set) var recent: [String] = ToolPrefs.list(UserDefaults.standard.string(forKey: "color.recent") ?? "")
    @Published var format: Format = Format(rawValue: UserDefaults.standard.string(forKey: "color.format") ?? "") ?? .hex {
        didSet { UserDefaults.standard.set(format.rawValue, forKey: "color.format") }
    }
    private var sampler: NSColorSampler?

    private init() {}

    func apply() {
        Tools.bind("color", title: "Pick a Color", on: ToolPrefs.shared.colorKey) { ColorPick.shared.pick() }
    }

    /// Shows the system's magnifier. The color under the click is copied in the chosen format.
    func pick() {
        let made = NSColorSampler()
        sampler = made
        made.show { color in
            MainActor.assumeIsolated {
                ColorPick.shared.sampler = nil
                guard let picked = color?.usingColorSpace(.sRGB) else { return }
                let hex = String(format: "#%02X%02X%02X", Int((picked.redComponent * 255).rounded()), Int((picked.greenComponent * 255).rounded()), Int((picked.blueComponent * 255).rounded()))
                ColorPick.shared.copy(hex)
            }
        }
    }

    func copy(_ hex: String) {
        let text = Self.text(hex, as: format)
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(text, forType: .string)
        var list = recent.filter { $0 != hex }
        list.insert(hex, at: 0)
        recent = Array(list.prefix(12))
        UserDefaults.standard.set(recent.joined(separator: ","), forKey: "color.recent")
        NoticeCenter.shared.post(.info(symbol: "eyedropper.halffull", title: text, detail: "Copied"), hold: 3)
    }

    static func text(_ hex: String, as format: Format) -> String {
        let color = NSColor(Color(hex: hex)).usingColorSpace(.sRGB) ?? .black
        let r = color.redComponent, g = color.greenComponent, b = color.blueComponent
        switch format {
        case .hex:
            return hex
        case .rgb:
            let red = Int((r * 255).rounded()), green = Int((g * 255).rounded()), blue = Int((b * 255).rounded())
            return "rgb(\(red), \(green), \(blue))"
        case .hsl:
            let high = max(r, g, b), low = min(r, g, b)
            let light = (high + low) / 2
            var hue: CGFloat = 0
            var saturation: CGFloat = 0
            if high != low {
                let spread = high - low
                let sum: CGFloat = high + low
                saturation = light > 0.5 ? spread / (2 - sum) : spread / sum
                if high == r {
                    let turn: CGFloat = g < b ? 6 : 0
                    hue = (g - b) / spread + turn
                } else if high == g {
                    hue = (b - r) / spread + 2
                } else {
                    hue = (r - g) / spread + 4
                }
                hue /= 6
            }
            let h = Int((hue * 360).rounded()), s = Int((saturation * 100).rounded()), l = Int((light * 100).rounded())
            return "hsl(\(h), \(s)%, \(l)%)"
        case .oklch:
            return oklch(r, g, b)
        case .swiftUI:
            return String(format: "Color(red: %.3f, green: %.3f, blue: %.3f)", r, g, b)
        case .appKit:
            return String(format: "NSColor(srgbRed: %.3f, green: %.3f, blue: %.3f, alpha: 1)", r, g, b)
        }
    }

    /// sRGB to OKLab to OKLCH, the way CSS writes it.
    private static func oklch(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> String {
        func linear(_ c: CGFloat) -> Double {
            let v = Double(c)
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        let red = linear(r), green = linear(g), blue = linear(b)
        let l = cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue)
        let m = cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue)
        let s = cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue)
        let lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        let chroma = (a * a + bb * bb).squareRoot()
        var hue = chroma < 0.0001 ? 0 : atan2(bb, a) * 180 / .pi
        if hue < 0 { hue += 360 }
        return String(format: "oklch(%.1f%% %.3f %.1f)", lightness * 100, chroma, hue)
    }
}

// MARK: Cleaning mode

/// Blacks every display and keeps every key from the apps, so the keyboard and the screen can
/// be wiped. It ends when both ⌘ keys are held for two seconds, when the button on the screen
/// is held with the pointer, or by itself after five minutes.
@MainActor
final class CleaningMode: ObservableObject {
    static let shared = CleaningMode()
    @Published private(set) var on = false
    private var windows: [NSWindow] = []
    private var tap: KeyTap?
    private var limit: Timer?
    private var bothSince: Date?
    private var check: Timer?
    /// Cat mode keeps the screen and the pointer; only the keys are taken.
    private var blackout = true
    /// Set by the key tap's thread: both ⌘ keys are down.
    private let both = UnsafeMutablePointer<Int32>.allocate(capacity: 1)

    private init() {
        both.initialize(to: 0)
    }

    func start(blackout: Bool = true) {
        guard !on else { return }
        guard PermissionAsk.accessibility("To keep the keys from the apps while you wipe the keyboard, Perch has to take them first, and macOS allows that only with Accessibility.") else { return }
        var events: [CGEventType] = [.keyDown, .keyUp, .flagsChanged]
        // Type 14 is the keys at the top of the keyboard: brightness, sound, play.
        if let media = CGEventType(rawValue: 14) { events.append(media) }
        let flag = both
        let made = KeyTap(name: "perch.cleaning", events: events) { type, event in
            if type == .flagsChanged {
                // 0x08 and 0x10 are the left and the right ⌘ key.
                flag.pointee = event.flags.rawValue & 0x18 == 0x18 ? 1 : 0
            }
            return true
        }
        guard made.start() else { return }
        tap = made
        both.pointee = 0
        self.blackout = blackout
        for screen in blackout ? NSScreen.screens : [] {
            let window = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.level = .screenSaver
            window.backgroundColor = .black
            window.isReleasedWhenClosed = false
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            let host = NSHostingView(rootView: CleaningView().frame(width: screen.frame.width, height: screen.frame.height))
            host.sizingOptions = []
            window.contentView = host
            window.orderFrontRegardless()
            windows.append(window)
        }
        if blackout {
            NSCursor.hide()
        } else {
            NoticeCenter.shared.post(.info(symbol: "cat.fill", title: "Keyboard locked", detail: "Hold both ⌘ keys to unlock"), hold: 4)
        }
        on = true
        limit = Timer.scheduledTimer(withTimeInterval: 300, repeats: false) { _ in
            MainActor.assumeIsolated { CleaningMode.shared.stop() }
        }
        check = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
            MainActor.assumeIsolated { CleaningMode.shared.look() }
        }
    }

    private func look() {
        guard both.pointee == 1 else {
            bothSince = nil
            return
        }
        if let since = bothSince {
            if Date().timeIntervalSince(since) >= 2 { stop() }
        } else {
            bothSince = Date()
        }
    }

    func stop() {
        guard on else { return }
        on = false
        tap?.stop()
        tap = nil
        limit?.invalidate()
        check?.invalidate()
        limit = nil
        check = nil
        bothSince = nil
        windows.forEach { $0.orderOut(nil) }
        windows = []
        if blackout { NSCursor.unhide() }
    }
}

struct CleaningView: View {
    @State private var pressing = false

    var body: some View {
        ZStack {
            Color.black
            VStack(spacing: 14) {
                Image(systemName: "sparkles").font(.system(size: 34, weight: .light)).foregroundStyle(Film.label)
                Text("Cleaning Mode").filmHeading(22).foregroundStyle(Film.ink)
                Text("Hold both ⌘ keys to unlock")
                    .font(.system(size: 13)).foregroundStyle(Film.label)
                Text(pressing ? "Keep holding…" : "Or hold here with the pointer")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(pressing ? Film.ink : Film.secondary)
                    .padding(.horizontal, 16).padding(.vertical, 9)
                    .background(pressing ? Film.selected : Color.clear, in: Film.shape(Film.Radius.m))
                    .overlay(Film.shape(Film.Radius.m).strokeBorder(pressing ? Film.strong : Film.hairline, lineWidth: 1))
                    .contentShape(Film.shape(Film.Radius.m))
                    .onLongPressGesture(minimumDuration: 1.5, perform: { CleaningMode.shared.stop() }, onPressingChanged: { pressing = $0 })
                    .padding(.top, 10)
                    .accessibilityLabel("Unlock the keyboard")
                    .accessibilityHint("Press and hold")
            }
        }
    }
}

// MARK: Camera mirror

private final class MirrorView: NSView {
    var onMenu: ((NSEvent) -> Void)?
    override func rightMouseDown(with event: NSEvent) { onMenu?(event) }
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { MainActor.assumeIsolated { CameraMirror.shared.close() } } else { window?.performDrag(with: event) }
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// A small window that floats above the others and shows the camera, mirrored, to check how
/// you look before a call. Nothing is recorded or kept.
@MainActor
final class CameraMirror: ObservableObject {
    static let shared = CameraMirror()
    @Published private(set) var open = false
    private var panel: NSPanel?
    private var session: AVCaptureSession?
    private var side: CGFloat = CGFloat(UserDefaults.standard.double(forKey: "camera.side")) {
        didSet { UserDefaults.standard.set(Double(side), forKey: "camera.side") }
    }
    private var round: Bool = !UserDefaults.standard.bool(forKey: "camera.square") {
        didSet { UserDefaults.standard.set(!round, forKey: "camera.square") }
    }

    private init() {
        if side < 120 { side = 220 }
    }

    func apply() {
        Tools.bind("camera", title: "Camera Mirror", on: ToolPrefs.shared.cameraKey) { CameraMirror.shared.toggle() }
    }

    func toggle() {
        open ? close() : show()
    }

    func show() {
        guard !open else { return }
        AVCaptureDevice.requestAccess(for: .video) { granted in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if granted {
                        CameraMirror.shared.build()
                    } else {
                        NoticeCenter.shared.post(.info(symbol: "video.slash.fill", title: "The camera is not allowed", detail: "Allow Perch under Privacy & Security, Camera"), hold: 5)
                    }
                }
            }
        }
    }

    private func build() {
        guard !open, let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device) else {
            NoticeCenter.shared.post(.info(symbol: "video.slash.fill", title: "No camera found", detail: ""), hold: 4)
            return
        }
        let made = AVCaptureSession()
        guard made.canAddInput(input) else { return }
        made.addInput(input)
        let layer = AVCaptureVideoPreviewLayer(session: made)
        layer.videoGravity = .resizeAspectFill
        if let connection = layer.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
        let frame = NSRect(x: 0, y: 0, width: side, height: side)
        let view = MirrorView(frame: frame)
        view.wantsLayer = true
        view.layer = layer
        view.onMenu = { event in MainActor.assumeIsolated { CameraMirror.shared.menu(event, in: view) } }
        let window = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .floating
        window.hasShadow = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.contentView = view
        if let area = NSScreen.main?.visibleFrame {
            window.setFrameOrigin(NSPoint(x: area.maxX - side - 28, y: area.minY + 28))
        }
        panel = window
        session = made
        shape()
        window.orderFrontRegardless()
        open = true
        DispatchQueue.global(qos: .userInitiated).async { made.startRunning() }
    }

    private func shape() {
        guard let panel, let layer = panel.contentView?.layer else { return }
        let origin = panel.frame.origin
        panel.setFrame(NSRect(x: origin.x, y: origin.y, width: side, height: side), display: true)
        // Round when chosen in its menu (a round mirror), otherwise a rounded square.
        layer.cornerRadius = round ? side / 2 : Film.Radius.xl
        layer.cornerCurve = round ? .circular : .continuous
        layer.masksToBounds = true
        panel.invalidateShadow()
    }

    private func menu(_ event: NSEvent, in view: NSView) {
        let menu = NSMenu()
        for (title, size) in [("Small", CGFloat(160)), ("Medium", CGFloat(220)), ("Large", CGFloat(320))] {
            menu.addItem(ActionItem(title, checked: side == size) {
                CameraMirror.shared.side = size
                CameraMirror.shared.shape()
            })
        }
        menu.addItem(.separator())
        menu.addItem(ActionItem("Round", checked: round) {
            CameraMirror.shared.round.toggle()
            CameraMirror.shared.shape()
        })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Close") { CameraMirror.shared.close() })
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }

    func close() {
        guard open else { return }
        open = false
        let old = session
        session = nil
        DispatchQueue.global(qos: .userInitiated).async { old?.stopRunning() }
        panel?.orderOut(nil)
        panel = nil
    }
}

// MARK: Scratchpad

struct ScratchPad: Codable, Identifiable, Equatable {
    var id = UUID()
    var text = ""
    var edited = Date()
}

/// Pads for notes that are not meant to last: a floating window, kept in one small file.
@MainActor
final class Scratchpad: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = Scratchpad()
    @Published var pads: [ScratchPad] = []
    @Published var current = UUID()
    @Published private(set) var open = false
    private var panel: NSPanel?
    private var pendingSave = false
    /// True once a pad was changed. Until then the file is left alone, so a file Tally renamed
    /// is not written again when Perch quits.
    private var changed = false

    private static let file: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support")
        return base.appendingPathComponent("Perch/scratch.json")
    }()

    private override init() {
        super.init()
        if let data = try? Data(contentsOf: Self.file), let made = try? JSONDecoder().decode([ScratchPad].self, from: data) { pads = made }
        if pads.isEmpty { pads = [ScratchPad()] }
        current = pads[0].id
    }

    func apply() {
        Tools.bind("scratch", title: "Scratchpad", on: ToolPrefs.shared.scratchKey) { Scratchpad.open() }
    }

    /// Scratchpad's key, its tool in the Quick Panel and the Launcher: Tally's compact window while
    /// Tally is on, which took Scratchpad's place and its pads (TallyWindow.swift, TallyStore.swift);
    /// this window while Tally is off.
    static func open() {
        if TallyWindow.enabled { TallyWindow.shared.toggleCompact() } else { shared.toggle() }
    }

    var text: String {
        get { pads.first { $0.id == current }?.text ?? "" }
        set {
            guard let index = pads.firstIndex(where: { $0.id == current }), pads[index].text != newValue else { return }
            pads[index].text = newValue
            pads[index].edited = Date()
            changed = true
            saveSoon()
        }
    }

    func add() {
        let pad = ScratchPad()
        pads.append(pad)
        current = pad.id
        changed = true
        saveSoon()
    }

    func removeCurrent() {
        pads.removeAll { $0.id == current }
        if pads.isEmpty { pads = [ScratchPad()] }
        current = pads[pads.count - 1].id
        changed = true
        saveSoon()
    }

    private func saveSoon() {
        guard !pendingSave else { return }
        pendingSave = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            MainActor.assumeIsolated { Scratchpad.shared.saveNow() }
        }
    }

    func saveNow() {
        pendingSave = false
        guard changed else { return }
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(pads), (try? data.write(to: Self.file, options: .atomic)) != nil else { return }
        changed = false
    }

    /// Tally takes Scratchpad's place: an open Scratchpad window closes and saves first, so Tally
    /// takes in the pads as they are now.
    func handOver() {
        if let panel, panel.isVisible { panel.close() }
        if pendingSave { saveNow() }
    }

    func toggle() {
        if let panel, panel.isVisible { panel.close() } else { show() }
    }

    func show() {
        if panel == nil {
            // A plain graphite utility window, not the see-through HUD kind.
            let made = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 340, height: 300), styleMask: [.titled, .closable, .resizable, .utilityWindow], backing: .buffered, defer: false)
            made.title = "Scratchpad"
            made.appearance = NSAppearance(named: .darkAqua)
            made.backgroundColor = Film.groundNS
            made.titlebarAppearsTransparent = true
            made.level = .floating
            made.isReleasedWhenClosed = false
            made.hidesOnDeactivate = false
            made.becomesKeyOnlyIfNeeded = false
            made.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            made.minSize = NSSize(width: 240, height: 180)
            made.delegate = self
            made.contentView = NSHostingView(rootView: ScratchpadView())
            made.setFrameAutosaveName("PerchScratchpad")
            if made.frame.origin == .zero, let area = NSScreen.main?.visibleFrame {
                made.setFrameOrigin(NSPoint(x: area.maxX - 368, y: area.maxY - 340))
            }
            panel = made
        }
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
        open = true
    }

    func windowWillClose(_ notification: Notification) {
        open = false
        saveNow()
    }
}

struct ScratchpadView: View {
    @ObservedObject private var store = Scratchpad.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(Array(store.pads.enumerated()), id: \.element.id) { index, pad in
                            Button { store.current = pad.id } label: {
                                Text(String(index + 1))
                                    .font(.system(size: 11, weight: .semibold))
                                    .frame(width: 24, height: 20)
                                    .background(pad.id == store.current ? Film.selected : Film.control, in: Film.shape(Film.Radius.s))
                                    .overlay(Film.shape(Film.Radius.s).strokeBorder(pad.id == store.current ? Film.strong : Film.hairline, lineWidth: 1))
                                    .contentShape(Film.shape(Film.Radius.s))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Pad " + String(index + 1))
                            .accessibilityAddTraits(pad.id == store.current ? .isSelected : [])
                        }
                    }
                }
                Spacer(minLength: 0)
                Button { store.add() } label: { Image(systemName: "plus") }
                    .buttonStyle(.plain).help("New pad").accessibilityLabel("New pad")
                Button { store.removeCurrent() } label: { Image(systemName: "trash") }
                    .buttonStyle(.plain).help("Delete this pad").accessibilityLabel("Delete this pad")
            }
            .font(.system(size: 12))
            .foregroundStyle(Film.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .overlay(alignment: .bottom) { FilmRule() }
            TextEditor(text: Binding(get: { store.text }, set: { store.text = $0 }))
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 6)
                .padding(.bottom, 6)
                .accessibilityLabel("Note")
        }
        .frame(minWidth: 240, minHeight: 160)
        .background(Film.ground)
        .environment(\.colorScheme, .dark)
    }
}
