import AppKit
import SwiftUI

// Temporary, never merged: every notice in the app's own view, measured and drawn, and a window with the ways
// a switch can tell VoiceOver what it is. With --pane-notices LIST FOLDER and --pane-switches.

@MainActor
enum PaneProbeViews {
    /// True when Perch was only asked to draw.
    static func run() -> Bool {
        let args = CommandLine.arguments
        if let at = args.firstIndex(of: "--pane-notices"), args.count > at + 2 {
            notices(args[at + 1], args[at + 2])
            exit(0)
        }
        if args.contains("--pane-switches") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { MainActor.assumeIsolated { PaneProbeViews.switches() } }
        }
        return false
    }

    // MARK: Notices

    private static func kind(_ row: [String]) -> Notice.Kind {
        switch row[0] {
        case "done": return .done(row[1])
        case "blocked": return .blocked(String(row[1].dropLast(" is blocked".count)))
        case "low": return .lowBattery(20)
        case "charging": return .charging(100)
        case "download": return .download(URL(fileURLWithPath: "/tmp/" + row[1]), 1_230_000_000)
        case "device": return .device(row[1], nil)
        default: return .info(symbol: row[0], title: row[1], detail: row[2])
        }
    }

    private static func width(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight) -> Double {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        return Double((text as NSString).size(withAttributes: [.font: font]).width)
    }

    /// A line of the list: symbol, title, detail, then what stands before and after a name in the title, and before one in the detail.
    private static func notices(_ list: String, _ folder: String) {
        guard let text = try? String(contentsOfFile: list, encoding: .utf8) else { return print("no list") }
        var rows: [[String]] = []
        for line in text.components(separatedBy: "\n") {
            let row = line.components(separatedBy: "\t")
            if row.count >= 6 { rows.append(row) }
        }
        var out = ""
        for row in rows {
            let notice = Notice(kind: kind(row))
            let host = NSHostingView(rootView: NoticeView(notice: notice, accent: Color.white).fixedSize())
            let image = NSImage(systemSymbolName: row[0], accessibilityDescription: nil)
            var sizes: [Double] = [Double(host.fittingSize.width), Double(image?.size.width ?? 0)]
            sizes.append(width(row[1], 15, .semibold))
            sizes.append(width(row[2], 12, .medium))
            sizes.append(width(row[3], 15, .semibold))
            sizes.append(width(row[4], 15, .semibold))
            sizes.append(width(row[5], 12, .medium))
            var fields: [String] = sizes.map { String(format: "%.1f", $0) }
            fields.append(contentsOf: [row[0], row[1], row[2]])
            out += fields.joined(separator: "\t") + "\n"
        }
        try? out.write(toFile: folder + "/notices.txt", atomically: true, encoding: .utf8)
        var page = 1
        var left = rows
        while !left.isEmpty {
            let part = Array(left.prefix(64))
            left.removeFirst(part.count)
            let renderer = ImageRenderer(content: PaneNoticeSheet(notices: part.map { Notice(kind: kind($0)) }))
            renderer.scale = 1.5
            if let image = renderer.cgImage, let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                try? data.write(to: URL(fileURLWithPath: folder + "/notices-" + String(page) + ".png"))
            }
            page += 1
        }
        print("notices " + String(rows.count))
    }

    // MARK: Switches

    private static var window: NSWindow?

    private static func switches() {
        guard #available(macOS 15, *) else { return }
        let made = NSWindow(contentRect: NSRect(x: 900, y: 60, width: 560, height: 900), styleMask: [.titled], backing: .buffered, defer: false)
        made.title = "Ways"
        made.isReleasedWhenClosed = false
        made.contentView = NSHostingView(rootView: PaneWays().environment(\.colorScheme, .dark))
        made.orderFrontRegardless()
        window = made
    }
}

/// Four columns of notices, each in the size it has on a display without a housing.
private struct PaneNoticeSheet: View {
    let notices: [Notice]

    private func part(_ column: Int) -> [Notice] {
        notices.indices.filter { $0 % 4 == column }.map { notices[$0] }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(0..<4, id: \.self) { column in
                VStack(spacing: 6) {
                    ForEach(part(column)) { notice in
                        NoticeView(notice: notice, accent: Color.white)
                            .frame(width: 320, height: 58)
                            .background(Color.black)
                    }
                }
            }
        }
        .padding(8)
        .background(Color.gray)
        .environment(\.colorScheme, .dark)
    }
}

@available(macOS 15, *)
private struct PaneWays: View {
    @State private var on = Array(repeating: true, count: 60)

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(0..<8, id: \.self) { way in
                row(way, 0, "Way " + String(way) + " plain")
                Toggle(isOn: $on[way * 4 + 1]) {
                    VStack(alignment: .leading) {
                        Text("Way " + String(way) + " noted")
                        Text("What it does").font(.caption)
                    }
                }
                .toggleStyle(PaneWayStyle(way: way))
                HStack {
                    Text("beside")
                    row(way, 2, "Way " + String(way) + " hidden").labelsHidden()
                }
                row(way, 3, "Way " + String(way) + " dead").disabled(true)
            }
            Toggle("Panel plain", isOn: $on[40]).toggleStyle(PanelSwitchStyle())
            Toggle("Panel dead", isOn: $on[41]).toggleStyle(PanelSwitchStyle()).disabled(true)
        }
        .font(.system(size: 11))
        .padding(12)
        .background(Film.ground)
        .onChange(of: on) { old, new in
            for index in new.indices where old[index] != new[index] { PaneClock.log("way " + String(index / 4) + "." + String(index % 4) + " is " + String(new[index])) }
        }
    }

    private func row(_ way: Int, _ part: Int, _ name: String) -> some View {
        Toggle(name, isOn: $on[way * 4 + part]).toggleStyle(PaneWayStyle(way: way))
    }
}

@available(macOS 15, *)
private struct PaneWayStyle: ToggleStyle {
    let way: Int
    func makeBody(configuration: Configuration) -> some View { PaneWayLine(configuration: configuration, way: way) }
}

@available(macOS 15, *)
private struct PaneWayLine: View {
    let configuration: ToggleStyleConfiguration
    let way: Int
    @Environment(\.labelsVisibility) private var labels

    private var line: some View {
        HStack(spacing: 16) {
            if labels != .hidden { configuration.label.frame(maxWidth: .infinity, alignment: .leading) }
            FilmSwitch(isOn: configuration.$isOn)
        }
    }

    private var said: String { configuration.isOn ? "On" : "Off" }

    var body: some View {
        switch way {
        case 0:
            line.accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch) }
        case 1:
            HStack(spacing: 16) {
                if labels != .hidden { configuration.label.frame(maxWidth: .infinity, alignment: .leading) }
                FilmSwitch(isOn: configuration.$isOn).accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isToggle)
            .accessibilityValue(said)
            .accessibilityAction { configuration.isOn.toggle() }
        case 2:
            line.accessibilityRepresentation {
                Button { configuration.isOn.toggle() } label: { configuration.label }
                    .accessibilityAddTraits(.isToggle)
                    .accessibilityValue(said)
            }
        case 3:
            line.accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.checkbox) }
        case 4:
            line.accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.button) }
        case 5:
            HStack(spacing: 16) {
                if labels != .hidden { configuration.label.frame(maxWidth: .infinity, alignment: .leading) }
                FilmSwitch(isOn: configuration.$isOn).accessibilityLabel { _ in configuration.label }
            }
        case 6:
            line.accessibilityElement(children: .combine)
        default:
            line.accessibilityElement(children: .ignore)
                .accessibilityLabel { _ in configuration.label }
                .accessibilityAddTraits(.isToggle)
                .accessibilityValue(said)
                .accessibilityAction { configuration.isOn.toggle() }
        }
    }
}
