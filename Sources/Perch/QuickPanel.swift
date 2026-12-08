import AppKit
import Carbon.HIToolbox
import SwiftUI

// The tools as a list with one way to run each, for the Tools tab, the quick panel, the tool
// ring and the launcher.

struct Tool: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let group: String
    /// The id of its key in ToolKeys, when it has one.
    var key: String?
    /// The screen in the panel it opens, when it is one.
    var page: PanelPage?
    var keywords: [String] = []
    var run: @MainActor () -> Void = {}
}

@MainActor
enum ToolBox {
    static let groups = ["Capture", "Write and Paste", "Windows", "Clean Up", "Running"]

    static let all: [Tool] = [
        Tool(id: "shot", title: "Screenshot", symbol: "camera.viewfinder", group: "Capture", keywords: ["capture", "snap"]) { Screenshotter.shared.showPicker() },
        Tool(id: "grab", title: "Copy Text from Screen", symbol: "text.viewfinder", group: "Capture", keywords: ["ocr", "text", "qr"]) { TextGrab.shared.begin() },
        Tool(id: "color", title: "Pick a Color", symbol: "eyedropper.halffull", group: "Capture", key: "color", keywords: ["color", "hex", "eyedropper"]) { ColorPick.shared.pick() },
        Tool(id: "colors", title: "Colors", symbol: "paintpalette.fill", group: "Capture", page: .colors, keywords: ["color", "palette"]),
        Tool(id: "record", title: "Record the Screen", symbol: "record.circle", group: "Capture", keywords: ["record", "video"]) {
            ScreenRecorder.shared.recording ? ScreenRecorder.shared.stop() : ScreenRecorder.shared.start()
        },
        Tool(id: "camera", title: "Camera Mirror", symbol: "web.camera.fill", group: "Capture", keywords: ["camera", "mirror", "webcam"]) { CameraMirror.shared.toggle() },
        Tool(id: "media", title: "Compress Media", symbol: "arrow.down.right.and.arrow.up.left", group: "Capture", page: .media, keywords: ["compress", "video", "image", "smaller"]),

        Tool(id: "scratch", title: "Scratchpad", symbol: "note.text", group: "Write and Paste", key: "scratch", keywords: ["note", "pad", "tally", "sheet", "calculator"]) { Scratchpad.open() },
        Tool(id: "clipboard", title: "Clipboard History", symbol: "doc.on.clipboard.fill", group: "Write and Paste", keywords: ["clipboard", "paste"]) { Features.run("clipboard") },
        Tool(id: "pastePlain", title: "Paste as Plain Text", symbol: "doc.plaintext.fill", group: "Write and Paste", key: "pastePlain", keywords: ["paste", "plain"]) { FileTools.shared.pastePlain() },
        Tool(id: "cleanURL", title: "Clean the Copied Link", symbol: "link", group: "Write and Paste", keywords: ["url", "link", "tracking", "utm"]) {
            let said = FileTools.shared.cleanNow()
            NoticeCenter.shared.post(.info(symbol: "link", title: "Clean link", detail: said), hold: 4)
        },

        Tool(id: "layout", title: "Window Layout", symbol: "rectangle.split.2x1.fill", group: "Windows", page: .layout, keywords: ["tile", "window", "layout"]),
        Tool(id: "launcher", title: "Command Bar", symbol: "magnifyingglass", group: "Windows", keywords: ["launcher", "search", "command"]) { Features.run("launcher") },
        Tool(id: "quick", title: "Quick Panel", symbol: "square.grid.3x3.fill", group: "Windows", key: "quickPanel", keywords: ["quick", "tools"]) { QuickPanel.shared.show(.grid) },
        Tool(id: "ring", title: "Tool Ring", symbol: "circle.dotted.circle", group: "Windows", key: "radial", keywords: ["radial", "ring", "pie"]) { QuickPanel.shared.show(.ring) },

        Tool(id: "cleanup", title: "Perch Cleaner", symbol: "internaldrive.fill", group: "Clean Up", keywords: ["clean", "cleanup", "cleaner", "junk", "cache", "space", "disk", "storage", "free"]) { CleanupWindow.shared.show() },
        Tool(id: "scanEverything", title: "Scan Everything", symbol: "checklist", group: "Clean Up", keywords: ["scan", "everything", "clean", "junk", "smart", "check"]) {
            CleanupWindow.shared.show(.everything)
            ScanEverything.shared.run()
        },
        Tool(id: "spaceLens", title: "Space Lens", symbol: "chart.pie.fill", group: "Clean Up", keywords: ["space", "lens", "disk", "map", "storage", "large", "files", "folder"]) { CleanupWindow.shared.show(.lens) },
        Tool(id: "appUpdates", title: "App Updates", symbol: "arrow.down.app.fill", group: "Clean Up", keywords: ["update", "updates", "apps", "outdated", "version"]) { CleanupWindow.shared.showUpdates() },
        Tool(id: "startupItems", title: "Startup Items", symbol: "power.circle.fill", group: "Clean Up", keywords: ["startup", "login", "launch", "agent", "extension", "plug-in", "background"]) { CleanupWindow.shared.show(.startup) },
        Tool(id: "cleaner", title: "Cleaner", symbol: "sparkles", group: "Clean Up", page: .cleaner, keywords: ["clean", "cache", "space"]),
        Tool(id: "uninstaller", title: "Uninstaller", symbol: "trash.square.fill", group: "Clean Up", page: .uninstaller, keywords: ["uninstall", "remove", "app"]),
        Tool(id: "brew", title: "Homebrew", symbol: "mug.fill", group: "Clean Up", page: .brew, keywords: ["brew", "update", "package"]),
        Tool(id: "images", title: "Disk Images", symbol: "shippingbox.fill", group: "Clean Up", page: .images, keywords: ["dmg", "install", "image"]),
        Tool(id: "clean", title: "Cleaning Mode", symbol: "bubbles.and.sparkles.fill", group: "Clean Up", keywords: ["clean", "keyboard", "lock"]) { CleaningMode.shared.start() },

        Tool(id: "processes", title: "Processes", symbol: "list.bullet.rectangle.fill", group: "Running", page: .processes, keywords: ["kill", "process", "quit", "force"]),
        Tool(id: "ports", title: "Ports", symbol: "point.3.connected.trianglepath.dotted", group: "Running", page: .ports, keywords: ["port", "listen", "server"]),
        Tool(id: "awake", title: "Keep Awake", symbol: "cup.and.saucer.fill", group: "Running", keywords: ["awake", "caffeine", "sleep"]) { KeepAwake.shared.toggle() },
        Tool(id: "mic", title: "Mute the Microphone", symbol: "mic.slash.fill", group: "Running", key: "mic", keywords: ["mic", "mute"]) { SoundKeys.shared.toggleMic() },
        Tool(id: "output", title: "Next Sound Output", symbol: "hifispeaker.2.fill", group: "Running", key: "output", keywords: ["output", "speaker", "headphones"]) { SoundKeys.shared.nextOutput() },
    ]

    static func tool(_ id: String) -> Tool? { all.first { $0.id == id } }

    /// Runs a tool from anywhere. One that is a screen of the panel opens the panel there.
    static func run(_ id: String) {
        guard let tool = tool(id) else { return }
        if let page = tool.page { MenuPanel.shared.show(page: page) } else { tool.run() }
    }

    static var favorites: [Tool] {
        let picked = ToolPrefs.list(ToolPrefs.shared.favorites).compactMap(tool)
        return picked.isEmpty ? Array(all.prefix(8)) : picked
    }

    static func setFavorite(_ id: String, _ on: Bool) {
        var list = ToolPrefs.list(ToolPrefs.shared.favorites).filter { $0 != id }
        if on { list.append(id) }
        ToolPrefs.shared.favorites = list.joined(separator: ",")
    }

    /// Adds the tools to what the launcher finds, after the features it already lists.
    static func joinLauncher() {
        let items = Launcher.shared.featureItems
        let runner = Launcher.shared.runFeature
        Launcher.shared.featureItems = {
            items() + all.map { (id: "tool." + $0.id, title: $0.title, symbol: $0.symbol, keywords: $0.keywords) }
        }
        Launcher.shared.runFeature = { id in
            if id.hasPrefix("tool.") { run(String(id.dropFirst(5))) } else { runner(id) }
        }
    }
}

// MARK: Quick panel and tool ring

@MainActor
final class QuickPanel: ObservableObject {
    static let shared = QuickPanel()
    enum Shape { case grid, ring }
    @Published private(set) var shape = Shape.grid
    @Published var hovered: String?
    private var panel: PanelWindow?
    private var monitors: [Any] = []

    private init() {}

    func apply() {
        let prefs = ToolPrefs.shared
        Tools.bind("quickPanel", title: "Quick Panel", on: prefs.quickPanel) { QuickPanel.shared.toggle(.grid) }
        Tools.bind("radial", title: "Tool Ring", on: prefs.radial) { QuickPanel.shared.toggle(.ring) }
    }

    func toggle(_ shape: Shape) {
        if panel?.isVisible == true, self.shape == shape { close() } else { show(shape) }
    }

    static func size(_ shape: Shape, count: Int) -> CGSize {
        switch shape {
        case .ring: return CGSize(width: 300, height: 300)
        case .grid:
            let rows = CGFloat((count + 3) / 4)
            let height: CGFloat = rows * 72 + (rows - 1) * 6 + 20
            return CGSize(width: 350, height: height)
        }
    }

    func show(_ shape: Shape) {
        close()
        MenuPanel.shared.close()
        self.shape = shape
        hovered = nil
        let size = Self.size(shape, count: ToolBox.favorites.count)
        let made = PanelWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        made.isOpaque = false
        made.backgroundColor = .clear
        // The system's shadow follows the rounded pane the view draws.
        made.hasShadow = true
        made.level = .popUpMenu
        made.isReleasedWhenClosed = false
        made.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        let host = SizingHostingView(rootView: QuickPanelView())
        host.sizingOptions = []
        made.contentView = host
        // Centered on the pointer, and kept on its screen.
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        var origin = CGPoint(x: mouse.x - size.width / 2, y: mouse.y - size.height / 2)
        if let area = screen?.visibleFrame {
            origin.x = min(max(area.minX + 8, origin.x), area.maxX - size.width - 8)
            origin.y = min(max(area.minY + 8, origin.y), area.maxY - size.height - 8)
        }
        made.setFrameOrigin(origin)
        panel = made
        made.makeKeyAndOrderFront(nil)
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { _ in
            MainActor.assumeIsolated { QuickPanel.shared.close() }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown], handler: { event in
            MainActor.assumeIsolated { QuickPanel.shared.local(event) }
        }) { monitors.append(local) }
    }

    private func local(_ event: NSEvent) -> NSEvent? {
        if event.type == .leftMouseDown {
            if event.window !== panel { close() }
            return event
        }
        guard event.window === panel else { return event }
        if Int(event.keyCode) == kVK_Escape {
            close()
            return nil
        }
        // The number keys choose, 1 for the first tool.
        if let typed = event.charactersIgnoringModifiers, let number = Int(typed), number >= 1, number <= ToolBox.favorites.count {
            pick(ToolBox.favorites[number - 1])
            return nil
        }
        return event
    }

    func pick(_ tool: Tool) {
        close()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { ToolBox.run(tool.id) }
    }

    func close() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        panel?.orderOut(nil)
        panel = nil
    }
}

struct QuickPanelView: View {
    @ObservedObject private var model = QuickPanel.shared
    var plain = false
    var shape: QuickPanel.Shape?

    var body: some View {
        let tools = ToolBox.favorites
        Group {
            switch shape ?? model.shape {
            case .grid: grid(tools)
            case .ring: ring(tools)
            }
        }
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder private func backdrop<S: InsettableShape>(_ shape: S) -> some View {
        // Solid graphite with a hairline edge, never glass.
        Film.ground
            .clipShape(shape)
            .overlay(shape.strokeBorder(Film.hairline, lineWidth: 1))
    }

    private func grid(_ tools: [Tool]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(78), spacing: 6), count: 4), spacing: 6) {
            ForEach(Array(tools.enumerated()), id: \.element.id) { index, tool in
                Button { model.pick(tool) } label: {
                    VStack(spacing: 6) {
                        Image(systemName: tool.symbol).font(.system(size: 18, weight: .medium)).frame(height: 22)
                        Text(tool.title).font(.system(size: 10.5, weight: .medium)).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.85)
                    }
                    .padding(.horizontal, 4)
                    .frame(width: 78, height: 72)
                }
                .buttonStyle(PanelButtonStyle())
                .help(index < 9 ? "\(tool.title)  (\(index + 1))" : tool.title)
            }
        }
        .padding(10)
        .background(backdrop(Film.shape(Film.Radius.xl)))
    }

    private func ring(_ tools: [Tool]) -> some View {
        let radius: CGFloat = 104
        return ZStack {
            // A round pane, as the window ring has; the tools sit on a circle inside it.
            backdrop(Circle())
            Circle().strokeBorder(Film.hairline, lineWidth: 1).frame(width: 118, height: 118)
            VStack(spacing: 3) {
                Text(tools.first { $0.id == model.hovered }?.title ?? "Tools")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PanelStyle.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Text(model.hovered == nil ? "Esc closes" : "Click to run").font(.system(size: 10)).foregroundStyle(PanelStyle.faint)
            }
            .frame(width: 100)
            ForEach(Array(tools.enumerated()), id: \.element.id) { index, tool in
                let angle = Double(index) / Double(max(1, tools.count)) * 2 * Double.pi - Double.pi / 2
                Button { model.pick(tool) } label: {
                    Image(systemName: tool.symbol).font(.system(size: 17, weight: .medium)).frame(width: 46, height: 46)
                }
                .buttonStyle(PanelButtonStyle(selected: model.hovered == tool.id))
                .onHover { inside in
                    if inside { model.hovered = tool.id } else if model.hovered == tool.id { model.hovered = nil }
                }
                .accessibilityLabel(tool.title)
                .offset(x: CGFloat(cos(angle)) * radius, y: CGFloat(sin(angle)) * radius)
            }
        }
        .frame(width: 300, height: 300)
    }
}
