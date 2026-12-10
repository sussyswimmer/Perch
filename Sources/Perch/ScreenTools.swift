import AppKit
@preconcurrency import AVFoundation
import SwiftUI

// Small tools that work on the screen: a color picker and a mirror from the camera.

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
