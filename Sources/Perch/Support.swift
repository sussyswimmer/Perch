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
        private static let all = NSHashTable<TrackingView>.weakObjects()
        var onChange: ((Bool) -> Void)?
        /// What was last said about the pointer.
        private var inside = false

        /// Tells the views of a window where the pointer is, as far as macOS did not. It can stay silent
        /// when the pointer comes to rest on a tile at once, or when a list is scrolled under it.
        /// `shown` is false for a dock that is hidden or still on its way: its tiles only pass the pointer.
        static func check(_ window: NSWindow, shown: Bool = true) {
            // During a drag nothing is said, as macOS does it.
            guard NSEvent.pressedMouseButtons == 0 else { return }
            let mouse = NSEvent.mouseLocation
            let near = window.frame.contains(mouse)
            // Not through a window in front of this one. Only asked when there is something to say: the
            // answer comes from outside of Perch and can take a while.
            lazy var open = shown && NSWindow.windowNumber(at: mouse, belowWindowWithWindowNumber: 0) == window.windowNumber
            let at = window.mouseLocationOutsideOfEventStream
            for view in all.allObjects where view.window === window && (near || view.inside) {
                let there = near && view.bounds.intersection(view.visibleRect).contains(view.convert(at, from: nil))
                if there != view.inside, !there || open { view.tell(there) }
            }
        }

        private func tell(_ there: Bool) {
            // Once each time: macOS often says it a moment after the check has.
            guard there != inside else { return }
            inside = there
            onChange?(there)
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            Self.all.add(self)
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            ))
        }

        override func mouseEntered(with event: NSEvent) { tell(true) }
        override func mouseExited(with event: NSEvent) { tell(false) }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

extension View {
    func onHoverAlways(_ action: @escaping (Bool) -> Void) -> some View {
        background(HoverTracker(onChange: action))
    }

    /// Keeps a value at the width the view has.
    func tellsWidth(_ width: Binding<CGFloat>) -> some View {
        background(GeometryReader { g in
            Color.clear
                .onAppear { width.wrappedValue = g.size.width }
                .onChange(of: g.size.width) { _, new in width.wrappedValue = new }
        })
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

/// A file or an app of the person on its way out of Perch. From macOS 26 on a drag that SwiftUI starts
/// carries a copy that macOS puts among its caches, so the Trash took the copy and an app saved into it.
/// There the drag gets the file itself in the moment it begins. SwiftUI still starts it, with its own
/// picture.
@MainActor
enum LeavingFile {
    /// The file of the drag that is about to begin, and the press of the mouse button it belongs to.
    private static var waiting: (url: URL, press: UInt32)?
    /// Puts `beginLeavingFile` in front of the method every drag begins with, once.
    private static let watching: Bool = {
        guard let own = class_getInstanceMethod(NSView.self, #selector(NSView.beginDraggingSession(with:event:source:))),
              let ours = class_getInstanceMethod(NSView.self, #selector(NSView.beginLeavingFile(with:event:source:))) else { return false }
        method_exchangeImplementations(own, ours)
        return true
    }()

    /// What a drag of the file carries.
    static func provider(_ url: URL) -> NSItemProvider {
        if #available(macOS 26, *), watching { waiting = (url, DraggedApp.presses) }
        return NSItemProvider(object: url as NSURL)
    }

    /// Who speaks for the drag that began last. AppKit need not keep it.
    private static var source: LeavingSource?

    /// The file itself in place of what SwiftUI would drag, and who speaks for it. Nil for any other drag,
    /// which stays as it is.
    fileprivate static func filled(_ items: [NSDraggingItem], from own: NSDraggingSource) -> (item: NSDraggingItem, source: NSDraggingSource)? {
        defer { waiting = nil }
        guard let (url, press) = waiting, press == DraggedApp.presses, let old = items.first else { return nil }
        let speaker = LeavingSource(own)
        source = speaker
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        item.draggingFrame = old.draggingFrame
        let parts = old.imageComponents
        item.imageComponentsProvider = old.imageComponentsProvider ?? { parts ?? [] }
        return (item, speaker)
    }

    /// Whether a saved path leads to such a copy. Perch kept some before it dragged the file itself.
    nonisolated static func isCopy(_ path: String) -> Bool { path.contains("/com.apple.SwiftUI.Drag-") }

    /// The app such a copy was made of. Nil unless this Mac has exactly one of that name and identifier.
    static func original(ofApp path: String) -> String? {
        guard isCopy(path), let id = Bundle(path: path)?.bundleIdentifier else { return nil }
        let name = (path as NSString).lastPathComponent
        let apps = Set(NSWorkspace.shared.urlsForApplications(withBundleIdentifier: id).map(\.path))
            .filter { !isCopy($0) && ($0 as NSString).lastPathComponent == name }
        return apps.count == 1 ? apps.first : nil
    }
}

extension NSView {
    /// Changes places with AppKit's own method, so the call inside leads to that one.
    @objc dynamic fileprivate func beginLeavingFile(with items: [NSDraggingItem], event: NSEvent, source: NSDraggingSource) -> NSDraggingSession {
        guard let file = LeavingFile.filled(items, from: source) else { return beginLeavingFile(with: items, event: event, source: source) }
        return beginLeavingFile(with: [file.item], event: event, source: file.source)
    }
}

/// SwiftUI's own word on a drag, except that another app may also move the file or link to it, as on
/// macOS 14 and 15. From macOS 26 on SwiftUI allows a copy only, so Finder copied what it moves on the
/// same disk.
@MainActor
private final class LeavingSource: NSObject, NSDraggingSource {
    nonisolated(unsafe) private let own: NSDraggingSource

    init(_ own: NSDraggingSource) { self.own = own }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        let allowed = own.draggingSession(session, sourceOperationMaskFor: context)
        return context == .outsideApplication ? allowed.union([.copy, .link, .generic, .move]) : allowed
    }

    // Everything else that is asked of the source goes to SwiftUI.
    nonisolated override func responds(to call: Selector!) -> Bool { super.responds(to: call) || own.responds(to: call) }
    nonisolated override func forwardingTarget(for call: Selector!) -> Any? { own }
}

/// Reads the files and addresses that were let go on something of Perch.
func loadURLs(_ providers: [NSItemProvider], _ each: @escaping @MainActor (URL) -> Void) {
    FolderOverlay.dropped()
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
