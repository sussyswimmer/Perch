import AppKit
import ApplicationServices
import SwiftUI
import UniformTypeIdentifiers

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        guard s.count == 6, Scanner(string: s).scanHexInt64(&v) else {
            self.init(.sRGB, red: 0.1, green: 0.11, blue: 0.14, opacity: 1)
            return
        }
        self.init(
            .sRGB,
            red: Double((v >> 16) & 0xFF) / 255,
            green: Double((v >> 8) & 0xFF) / 255,
            blue: Double(v & 0xFF) / 255,
            opacity: 1
        )
    }

    private var srgb: NSColor { NSColor(self).usingColorSpace(.sRGB) ?? .black }

    var hexString: String {
        let c = srgb
        return String(
            format: "#%02X%02X%02X",
            Int((c.redComponent * 255).rounded()),
            Int((c.greenComponent * 255).rounded()),
            Int((c.blueComponent * 255).rounded())
        )
    }

    var luminance: Double {
        let c = srgb
        return 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
    }
}

/// Hover tracking that also works while the app is in the background.
struct HoverTracker: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> TrackingView {
        let v = TrackingView()
        v.onChange = onChange
        return v
    }

    func updateNSView(_ v: TrackingView, context: Context) {
        v.onChange = onChange
    }

    final class TrackingView: NSView {
        static let all = NSHashTable<TrackingView>.weakObjects()
        var onChange: ((Bool) -> Void)?
        private var area: NSTrackingArea?
        private(set) var inside = false

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            Self.all.add(self)
            ProofLog.say("areas \(spot)")
            if ProofLog.way > 0, let area, trackingAreas.contains(area) { return }
            trackingAreas.forEach(removeTrackingArea)
            var options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeAlways, .inVisibleRect]
            if ProofLog.way > 1 { options.insert(.mouseMoved) }
            let made = NSTrackingArea(rect: .zero, options: options, owner: self, userInfo: nil)
            addTrackingArea(made)
            area = made
        }

        override func mouseEntered(with event: NSEvent) { tell(true, "entered") }
        override func mouseMoved(with event: NSEvent) { if !inside { tell(true, "moved") } }
        override func mouseExited(with event: NSEvent) { tell(false, "exited") }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        private func tell(_ now: Bool, _ how: String) {
            ProofLog.say("\(how) \(spot)")
            if ProofLog.way > 1, now == inside { return }
            inside = now
            onChange?(now)
        }

        private var spot: String {
            let r = convert(bounds, to: nil)
            return "\(Int(r.minX)),\(Int(r.minY)) \(Int(r.width))x\(Int(r.height)) window \(window?.windowNumber ?? 0)"
        }

        /// Compares what the views of a window were told with where the pointer is.
        static func check(_ window: NSWindow) {
            let at = window.mouseLocationOutsideOfEventStream
            for view in all.allObjects where view.window === window {
                let now = view.visibleRect.contains(view.convert(at, from: nil))
                guard now != view.inside else { continue }
                if now, NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) != window.windowNumber { continue }
                if ProofLog.way > 2 { view.tell(now, "checked") } else { ProofLog.say("differs, the pointer is \(now ? "in" : "out of") \(view.spot)") }
            }
        }
    }
}

/// Only for a test on a Mac: writes down what the pointer did, and chooses between ways to follow it.
enum ProofLog {
    static let way = UserDefaults.standard.integer(forKey: "proof.way")
    private static let file: UnsafeMutablePointer<FILE>? = UserDefaults.standard.string(forKey: "proof.log").flatMap { fopen($0, "a") }

    static func say(_ words: @autoclosure () -> String) {
        guard let file else { return }
        fputs(String(format: "%.3f ", Date().timeIntervalSince1970) + words() + "\n", file)
        fflush(file)
    }
}

extension View {
    func onHoverAlways(_ action: @escaping (Bool) -> Void) -> some View {
        background(HoverTracker(onChange: action))
    }
}

/// Hosting view for a panel of a fixed size that reacts to the first click even when its window is
/// not key.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Hosting view for the borderless panels. Reacts to the first click even when its window is
/// not key, and reports the ideal size of its content so the owner can resize the window.
final class SizingHostingView<Content: View>: NSHostingView<Content> {
    var onIdealSize: ((CGSize) -> Void)?
    private var lastReported = CGSize.zero

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        Task { @MainActor [weak self] in self?.reportIdealSize() }
    }

    override func layout() {
        super.layout()
        reportIdealSize()
    }

    func reportIdealSize() {
        let size = intrinsicContentSize
        guard size.width > 1, size.height > 1, size != lastReported else { return }
        lastReported = size
        onIdealSize?(size)
    }
}

final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, checked: Bool = false, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        state = checked ? .on : .off
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func fire() { handler() }
}

/// Writes a picture to a PNG file. False when it could not be written.
func savePNG(_ image: CGImage, to url: URL) -> Bool {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return false }
    CGImageDestinationAddImage(destination, image, nil)
    return CGImageDestinationFinalize(destination)
}

@discardableResult
func runProcess(_ path: String, _ args: [String]) -> (status: Int32, output: String) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return (-1, "") }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
}

func loadURLs(_ providers: [NSItemProvider], _ each: @escaping @MainActor (URL) -> Void) {
    for p in providers where p.canLoadObject(ofClass: URL.self) {
        _ = p.loadObject(ofClass: URL.self) { url, _ in
            guard let url else { return }
            Task { @MainActor in each(url) }
        }
    }
}


// MARK: Film pieces for the settings panes

/// A text field in the film's look: no bezel, a rounded well with a hairline edge that brightens
/// while the field has the keyboard.
struct PaneFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        PaneFieldFrame { configuration }
    }
}

private struct PaneFieldFrame<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @FocusState private var focused: Bool

    var body: some View {
        content()
            .textFieldStyle(.plain)
            .focused($focused)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Film.well, in: Film.shape(Film.Radius.s))
            .overlay(Film.shape(Film.Radius.s).strokeBorder(focused ? Film.secondary : Film.hairline, lineWidth: 1).allowsHitTesting(false))
            .animation(Film.ease, value: focused)
    }
}

/// An icon-only button in the film's look: the bare symbol, with a rounded patch of light under
/// the pointer and a brighter one while it is held.
struct PaneIconStyle: ButtonStyle {
    var side: CGFloat = 22

    func makeBody(configuration: Configuration) -> some View {
        PaneIconBody(configuration: configuration, side: side)
    }
}

private struct PaneIconBody: View {
    let configuration: ButtonStyleConfiguration
    let side: CGFloat
    @State private var hover = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let shape = Film.shape(side < 26 ? Film.Radius.s : Film.Radius.m)
        configuration.label
            .foregroundStyle(hover && enabled ? Film.ink : Film.secondary)
            .frame(minWidth: side, minHeight: side)
            .background(configuration.isPressed ? Film.selected : hover && enabled ? Film.hover : Color.clear, in: shape)
            .contentShape(shape)
            .opacity(enabled ? 1 : 0.4)
            .onHover { hover = $0 }
            .animation(Film.ease, value: hover)
            .animation(Film.ease, value: configuration.isPressed)
    }
}

/// A checkbox in the film's look: a small rounded hairline box, solid ink with a dark tick when on.
struct PaneCheckStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        PaneCheckBody(configuration: configuration)
    }
}

private struct PaneCheckBody: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 7) {
                ZStack {
                    Film.shape(Film.Radius.xs).fill(configuration.isOn ? Film.ink : Color.clear)
                    Film.shape(Film.Radius.xs).strokeBorder(configuration.isOn ? Film.ink : Film.strong, lineWidth: 1)
                    if configuration.isOn {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(Film.onInk)
                    }
                }
                .frame(width: 14, height: 14)
                configuration.label
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.4)
        .animation(Film.ease, value: configuration.isOn)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.checkbox)
        }
    }
}

// MARK: Shared helpers

extension CommandLine {
    /// The argument that follows `flag`, or nil when the flag is absent or last.
    static func value(after flag: String) -> String? {
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }
}

/// Runs `work` on the main actor `seconds` from now.
func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
        MainActor.assumeIsolated { work() }
    }
}

/// A Perch window: the film's graphite ground, a hidden title bar and a dark appearance.
@MainActor
func perchWindow(_ hosting: NSViewController, title: String? = nil, delegate: NSWindowDelegate?) -> NSWindow {
    let window = NSWindow(contentViewController: hosting)
    if let title { window.title = title }
    window.styleMask = [.titled, .closable, .fullSizeContentView]
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.appearance = NSAppearance(named: .darkAqua)
    window.backgroundColor = Film.groundNS
    window.isReleasedWhenClosed = false
    window.delegate = delegate
    return window
}

/// The CPU time this process has used, in seconds: user and system.
func processCPUSeconds() -> Double {
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    return Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1_000_000
        + Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1_000_000
}

/// A Codable value kept in UserDefaults, for the small stores that need no file of their own.
enum StoredJSON {
    static func load<Value: Decodable>(_ key: String) -> Value? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    static func save<Value: Encodable>(_ value: Value, key: String) {
        if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
    }
}

/// A string attribute of an accessibility element.
func axString(_ element: AXUIElement, _ attribute: String) -> String? {
    var ref: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attribute as CFString, &ref) == .success else { return nil }
    return ref as? String
}
