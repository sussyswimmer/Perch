import AppKit
import SwiftUI
import UniformTypeIdentifiers

// Tiles that stand on their own in the bar: one app, a gap, a link. They go anywhere among the
// widgets and move like any other tile, so a dock can be built from them without the row of
// pinned apps.

/// Asks for what a new tile needs before it can be added: a folder, apps, or an address.
@MainActor
enum TilePrompt {
    /// One entry per tile to add. Empty when the user cancelled.
    static func details(for kind: TileKind) -> [(path: String?, label: String?)] {
        switch kind {
        case .folder:
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.prompt = "Add Folder"
            NSApp.activate(ignoringOtherApps: true)
            return panel.runModal() == .OK ? panel.urls.map { ($0.path, nil) } : []
        case .app:
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.application]
            panel.allowsMultipleSelection = true
            panel.directoryURL = URL(fileURLWithPath: "/Applications")
            panel.prompt = "Add"
            panel.message = "Choose one or more apps"
            NSApp.activate(ignoringOtherApps: true)
            return panel.runModal() == .OK ? panel.urls.map { ($0.path, nil) } : []
        case .link:
            guard let link = askLink(name: "", address: "") else { return [] }
            return [(link.address, link.name)]
        default:
            return [(nil, nil)]
        }
    }

    /// A small dialog with a name and an address.
    static func askLink(name: String, address: String) -> (name: String?, address: String)? {
        let alert = NSAlert()
        alert.messageText = address.isEmpty ? "New link" : "Edit link"
        alert.informativeText = "The address opens in your browser, or in the app it belongs to, with one click. The name is optional."
        let addressField = NSTextField(frame: NSRect(x: 0, y: 30, width: 300, height: 24))
        addressField.placeholderString = "example.com/page"
        addressField.stringValue = address
        let nameField = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        nameField.placeholderString = "Name"
        nameField.stringValue = name
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 54))
        box.addSubview(addressField)
        box.addSubview(nameField)
        alert.accessoryView = box
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = addressField
        NotchController.shared.collapseAll()
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let typed = addressField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return nil }
        let label = nameField.stringValue.trimmingCharacters(in: .whitespaces)
        return (label.isEmpty ? nil : label, typed)
    }
}

extension LayoutStore {
    /// Keeps an app in the dock: in the row of pinned apps where a Space has one, else as a tile of its own.
    func keepApp(_ path: String) {
        if has(.apps) {
            DockModel.shared.pin(path)
        } else if !tiles.contains(where: { $0.kind == .app && $0.path == path }) {
            add(.app, path: path)
        }
    }

    /// Turns the row of pinned apps into separate tiles, apps and gaps in the same order, each
    /// free to move among the widgets.
    func separatePinnedApps() {
        guard let at = tiles.firstIndex(where: { $0.kind == .apps }) else { return }
        let made: [TileSpec] = space.pinned.map { entry in
            guard entry.hasPrefix(DockModel.spacerPrefix) else { return TileSpec(.app, path: entry) }
            let style = DockModel.spacerStyle(of: entry) ?? .medium
            return TileSpec(.spacer, style == .line ? .compact : .medium, label: style == .line ? "line" : nil)
        }
        update { space in
            space.tiles.remove(at: at)
            space.tiles.insert(contentsOf: made, at: at)
        }
        DockModel.shared.pinned = []
    }
}

// MARK: One app

struct SoloAppTile: View {
    let spec: TileSpec
    @ObservedObject private var model = DockModel.shared
    @ObservedObject private var prefs = Prefs.shared
    @Environment(\.tile) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    @State private var hops = 0

    var body: some View {
        if let path = spec.path {
            icon(path)
        } else {
            TileShell(.compact) {
                VStack(spacing: 2 * t.u) {
                    Image(systemName: "plus").font(.system(size: 12 * t.u, weight: .semibold))
                    Text("Choose app").font(t.text(7.5))
                }
                .foregroundStyle(t.dim)
            }
            .onTapGesture {
                if let first = TilePrompt.details(for: .app).first?.path { LayoutStore.shared.edit(spec.id) { $0.path = first } }
            }
            .contextMenu { TileMenu(spec: spec) }
        }
    }

    private func icon(_ path: String) -> some View {
        let item = DockItem(id: path, kind: .app, path: path, pinned: false)
        let running = model.isRunning(item)
        let inDock = t.h < 100 && !t.preview
        let scale = hovering && !reduceMotion ? (inDock && prefs.magnify ? prefs.magnifyScale : 1.06) : 1
        return Image(nsImage: model.icon(for: path))
            .resizable()
            .interpolation(.high)
            .modifier(IconTint())
            .frame(width: t.h, height: t.h)
            .scaleEffect(scale, anchor: .bottom)
            .phaseAnimator([false, true], trigger: hops) { icon, up in
                icon.offset(y: up && !reduceMotion ? -t.h * 0.22 : 0)
            } animation: { up in
                up ? .easeOut(duration: 0.1) : .spring(response: 0.28, dampingFraction: 0.5)
            }
            .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.68), value: hovering)
            .overlay(alignment: .top) {
                if hovering && inDock { NameBubble(text: model.name(for: path)).offset(y: -(t.h * (scale - 1)) - 30) }
            }
            .overlay(alignment: .bottom) {
                if prefs.indicators && running {
                    Circle().fill(Color.white.opacity(model.isFrontmost(item) ? 0.95 : 0.55)).frame(width: 4, height: 4).offset(y: 7)
                }
            }
            .contentShape(Rectangle())
            .onHoverAlways { hovering = $0 }
            .onTapGesture {
                hops += 1
                model.open(path: path)
            }
            .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                loadURLs(providers) { model.open(files: [$0], with: item) }
                return true
            }
            .contextMenu {
                Button(running ? "Show" : "Open") { model.open(path: path) }
                if running { Button("Quit") { model.quit(path: path) } }
                Divider()
                Button("Choose Icon…") {
                    let panel = NSOpenPanel()
                    panel.allowedContentTypes = [.png, .jpeg]
                    panel.prompt = "Use as Icon"
                    NSApp.activate(ignoringOtherApps: true)
                    if panel.runModal() == .OK, let url = panel.url { model.setCustomIcon(url, for: path) }
                }
                if model.customIcons[path] != nil {
                    Button("Use the App's Own Icon") { model.clearCustomIcon(for: path) }
                }
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
                Divider()
                TileMenu(spec: spec)
            }
            .accessibilityLabel(model.name(for: path))
            .accessibilityAddTraits(.isButton)
    }
}

/// The name that floats over an icon while the pointer is on it.
struct NameBubble: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Color.black.opacity(0.78), in: Capsule())
            .fixedSize()
            .allowsHitTesting(false)
            .transition(.opacity)
    }
}

// MARK: A gap

struct SpacerBlock: View {
    let spec: TileSpec
    @ObservedObject private var ui = DockUI.shared
    @ObservedObject private var panel = NotchStore.shared
    @Environment(\.tile) private var t

    var body: some View {
        let editing = ui.editing || panel.editing || t.preview
        ZStack {
            Color.clear
            if spec.label == "line" {
                RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.28)).frame(width: 1.5, height: t.h * 0.72)
            }
            if editing {
                // A gap cannot be seen, so while the bar is being arranged it gets an outline.
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .frame(width: spec.width(t.h), height: t.h)
        .contentShape(Rectangle())
        .contextMenu {
            Button(spec.label == "line" ? "Without a Line" : "With a Line") {
                let line = spec.label == "line"
                LayoutStore.shared.edit(spec.id) { $0.label = line ? nil : "line" }
            }
            Divider()
            TileMenu(spec: spec)
        }
        .accessibilityLabel("Spacer")
    }
}

// MARK: A link

/// The pictures of sites, for link tiles. Each is fetched once from the site itself and kept.
@MainActor
final class LinkIcons: ObservableObject {
    static let shared = LinkIcons()
    @Published private var images: [String: NSImage] = [:]
    private var asked = Set<String>()

    private static var folder: URL { LayoutStore.directory.appendingPathComponent("Links", isDirectory: true) }

    /// Schemes a link tile never opens: they run or mount things, or reach into another machine.
    nonisolated private static let refused: Set<String> = ["file", "ssh", "sftp", "telnet", "vnc", "smb", "afp", "nfs", "ftp", "javascript", "data"]

    /// A typed address as a URL. An address without "://" is a web address: https, or http for
    /// this Mac itself ("localhost:3000"). Nil for an address a link tile must not open.
    nonisolated static func url(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()
        var made: URL?
        if trimmed.contains("://") || lower.hasPrefix("mailto:") || lower.hasPrefix("tel:") {
            made = URL(string: trimmed)
        } else {
            let local = lower.hasPrefix("localhost") || lower.hasPrefix("127.0.0.1")
            made = URL(string: (local ? "http://" : "https://") + trimmed)
        }
        guard let url = made, let scheme = url.scheme?.lowercased(), !refused.contains(scheme) else { return nil }
        return url
    }

    private static func fileName(_ host: String) -> String {
        String(host.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "." || $0 == "-" }) + ".icon"
    }

    func image(for url: URL) -> NSImage? {
        guard let host = url.host, ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        if let known = images[host] { return known }
        guard asked.insert(host).inserted else { return nil }
        let file = Self.folder.appendingPathComponent(Self.fileName(host))
        if let saved = NSImage(contentsOf: file) {
            // Not during a view update: this is called from one.
            DispatchQueue.main.async { MainActor.assumeIsolated { self.images[host] = saved } }
            return saved
        }
        Task {
            for path in ["/apple-touch-icon.png", "/favicon.ico"] {
                guard let source = URL(string: "https://" + host + path) else { continue }
                var request = URLRequest(url: source)
                request.timeoutInterval = 8
                guard let (data, response) = try? await URLSession.shared.data(for: request),
                      (response as? HTTPURLResponse)?.statusCode == 200, data.count < 1_500_000, let image = NSImage(data: data)
                else { continue }
                try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
                try? data.write(to: file, options: .atomic)
                self.images[host] = image
                return
            }
        }
        return nil
    }
}

struct LinkTile: View {
    let spec: TileSpec
    @ObservedObject private var icons = LinkIcons.shared
    @Environment(\.tile) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    @State private var hops = 0

    private var url: URL? { spec.path.flatMap { LinkIcons.url($0) } }
    private var name: String {
        if let label = spec.label, !label.isEmpty { return label }
        let host = url?.host ?? spec.path ?? "Link"
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: t.h * 0.225, style: .continuous)
        let picture = url.flatMap { icons.image(for: $0) }
        let inDock = t.h < 100 && !t.preview
        ZStack {
            if let picture {
                // A large picture fills the tile like an app icon; a small one sits on a plate.
                if picture.size.width >= 96 {
                    Image(nsImage: picture).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                } else {
                    Color.white.opacity(0.92)
                    Image(nsImage: picture).resizable().interpolation(.high).aspectRatio(contentMode: .fit).padding(t.h * 0.2)
                }
            } else {
                t.fill
                if url == nil {
                    Image(systemName: "link.badge.plus").font(.system(size: t.h * 0.34, weight: .medium)).foregroundStyle(t.dim)
                } else {
                    Text(String(name.first { $0.isLetter || $0.isNumber } ?? "#").uppercased())
                        .font(.system(size: t.h * 0.44, weight: .bold, design: .rounded))
                        .foregroundStyle(t.accent)
                }
            }
        }
        .frame(width: t.h * 0.84, height: t.h * 0.84)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        .overlay(alignment: .bottomTrailing) {
            // The mark of a link, so it is not taken for an app.
            Image(systemName: "arrow.up.right")
                .font(.system(size: t.h * 0.13, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: t.h * 0.26, height: t.h * 0.26)
                .background(Color.black.opacity(0.7), in: Circle())
                .offset(x: t.h * 0.05, y: t.h * 0.05)
        }
        .frame(width: t.h, height: t.h)
        .scaleEffect(hovering && !reduceMotion ? 1.08 : 1, anchor: .bottom)
        .phaseAnimator([false, true], trigger: hops) { icon, up in
            icon.offset(y: up && !reduceMotion ? -t.h * 0.2 : 0)
        } animation: { up in
            up ? .easeOut(duration: 0.1) : .spring(response: 0.28, dampingFraction: 0.5)
        }
        .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.68), value: hovering)
        .overlay(alignment: .top) {
            if hovering && inDock { NameBubble(text: name).offset(y: -30) }
        }
        .contentShape(Rectangle())
        .onHoverAlways { hovering = $0 }
        .onTapGesture(perform: open)
        .contextMenu {
            Button("Open", action: open).disabled(url == nil)
            Button("Edit Link…", action: edit)
            if let url {
                Button("Copy Address") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(url.absoluteString, forType: .string)
                }
            }
            Divider()
            TileMenu(spec: spec)
        }
        .help(url?.absoluteString ?? "Click to set the address")
        .accessibilityLabel("Link: " + name)
        .accessibilityAddTraits(.isButton)
    }

    private func open() {
        guard let url else {
            edit()
            return
        }
        hops += 1
        NSWorkspace.shared.open(url)
        NotchController.shared.collapseAll()
    }

    private func edit() {
        guard let link = TilePrompt.askLink(name: spec.label ?? "", address: spec.path ?? "") else { return }
        LayoutStore.shared.edit(spec.id) { tile in
            tile.path = link.address
            tile.label = link.name
        }
    }
}
