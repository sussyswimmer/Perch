import AppKit
import SwiftUI

// The tools as a list with one way to run each, for the Tools tab of the menu bar panel and the
// launcher.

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

        // Tally's compact window, which took the Scratchpad's place and its pads.
        Tool(id: "scratch", title: "Scratchpad", symbol: "note.text", group: "Write and Paste", keywords: ["note", "pad", "tally", "sheet", "calculator"]) {
            guard TallyWindow.enabled else {
                NoticeCenter.shared.post(.info(symbol: "switch.2", title: "Tally is switched off", detail: "Turn it on in Settings, Tally"), hold: 4)
                return
            }
            TallyWindow.shared.toggleCompact()
        },
        Tool(id: "clipboard", title: "Clipboard History", symbol: "doc.on.clipboard.fill", group: "Write and Paste", keywords: ["clipboard", "paste"]) { Features.run("clipboard") },
        Tool(id: "pastePlain", title: "Paste as Plain Text", symbol: "doc.plaintext.fill", group: "Write and Paste", key: "pastePlain", keywords: ["paste", "plain"]) { FileTools.shared.pastePlain() },
        Tool(id: "cleanURL", title: "Clean the Copied Link", symbol: "link", group: "Write and Paste", keywords: ["url", "link", "tracking", "utm"]) {
            let said = FileTools.shared.cleanNow()
            NoticeCenter.shared.post(.info(symbol: "link", title: "Clean link", detail: said), hold: 4)
        },

        Tool(id: "layout", title: "Window Layout", symbol: "rectangle.split.2x1.fill", group: "Windows", page: .layout, keywords: ["tile", "window", "layout"]),
        Tool(id: "launcher", title: "Command Bar", symbol: "magnifyingglass", group: "Windows", keywords: ["launcher", "search", "command"]) { Features.run("launcher") },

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
