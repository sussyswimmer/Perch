import AppKit
import SwiftUI
import UniformTypeIdentifiers

// Two tiles that hold the user's own things: a picture, and a line of text in dots.

/// A soft, wavy outline, like the edge of a biscuit.
struct Scallop: Shape {
    var waves = 12

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let steps = 240
        for step in 0...steps {
            let angle = Double(step) / Double(steps) * 2 * Double.pi
            let reach = 0.935 + 0.065 * cos(angle * Double(waves))
            let point = CGPoint(
                x: rect.midX + CGFloat(cos(angle) * reach) * rect.width / 2,
                y: rect.midY + CGFloat(sin(angle) * reach) * rect.height / 2
            )
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

struct PhotoTile: View {
    let spec: TileSpec
    @Environment(\.tile) private var t
    @State private var image: NSImage?
    @State private var failed = false
    @State private var targeted = false

    private var scalloped: Bool { spec.label == "scallop" }

    var body: some View {
        TileShell(spec.size) {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .clipShape(scalloped ? AnyShape(Scallop()) : AnyShape(Rectangle()))
                    .padding(scalloped ? 5 * t.u : 0)
            } else {
                VStack(spacing: 2 * t.u) {
                    Image(systemName: failed ? "exclamationmark.triangle" : "photo").font(.system(size: 13 * t.u))
                    Text(failed ? "Not a picture" : "Drop a picture").font(t.text(8, .semibold))
                }
                .foregroundStyle(t.dim)
            }
        }
        .overlay {
            if targeted { RoundedRectangle(cornerRadius: t.radius, style: .continuous).strokeBorder(t.accent, lineWidth: 2) }
        }
        .task(id: spec.path) { await load() }
        .onTapGesture { if image == nil { choose() } }
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            loadURLs(providers) { url in LayoutStore.shared.edit(spec.id) { $0.path = url.path } }
            return true
        }
        .contextMenu {
            Button("Choose Picture…") { choose() }
            Button(scalloped ? "Plain Corners" : "Scalloped Edge") {
                LayoutStore.shared.edit(spec.id) { $0.label = scalloped ? nil : "scallop" }
            }
            Divider()
            TileMenu(spec: spec)
        }
        .accessibilityLabel("Picture")
        .help(spec.path.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "Drop a picture here, or click to choose one")
    }

    private func load() async {
        guard let path = spec.path else {
            image = nil
            failed = false
            return
        }
        let url = URL(fileURLWithPath: path)
        let loaded = await Task.detached(priority: .utility) { () -> NSImage? in
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 900,
            ]
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            else { return nil }
            return NSImage(cgImage: small, size: .zero)
        }.value
        image = loaded
        failed = loaded == nil
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.prompt = "Use Picture"
        NotchController.shared.collapseAll()
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url { LayoutStore.shared.edit(spec.id) { $0.path = url.path } }
    }
}

struct QuoteTile: View {
    let spec: TileSpec
    @Environment(\.tile) private var t

    private var text: String { spec.label?.isEmpty == false ? spec.label ?? "" : "Keep going" }

    /// The words on up to three lines, no line longer than fits the tile.
    private var lines: [String] {
        let limit = spec.size == .wide ? 17 : 9
        var out: [String] = []
        var line = ""
        for word in text.split(separator: " ").map(String.init) {
            if line.isEmpty {
                line = word
            } else if line.count + 1 + word.count <= limit {
                line += " " + word
            } else {
                out.append(line)
                line = word
            }
        }
        if !line.isEmpty { out.append(line) }
        return Array(out.prefix(3))
    }

    var body: some View {
        TileShell(spec.size) {
            VStack(spacing: 2 * t.u) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    DotDisplay(text: line, lit: t.look.mono ? t.accent : t.fg, unlit: .clear, glow: true, field: false)
                }
            }
            .padding(.horizontal, 5 * t.u)
            .padding(.vertical, lines.count == 1 ? 14 * t.u : lines.count == 2 ? 8 * t.u : 5 * t.u)
        }
        .onTapGesture(count: 2, perform: edit)
        .contextMenu {
            Button("Edit Text…", action: edit)
            Divider()
            TileMenu(spec: spec)
        }
        .accessibilityLabel(text)
        .help("Double-click to change the text")
    }

    private func edit() {
        let alert = NSAlert()
        alert.messageText = "Text for the tile"
        alert.informativeText = "Letters, digits and simple punctuation. It is drawn in dots, on up to three lines."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.stringValue = text
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        NotchController.shared.collapseAll()
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            let new = field.stringValue.trimmingCharacters(in: .whitespaces)
            LayoutStore.shared.edit(spec.id) { $0.label = new.isEmpty ? nil : new }
        }
    }
}
