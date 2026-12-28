import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Temporary holding area for files. Stores references only; files stay where they are.
@MainActor
final class Shelf: ObservableObject {
    static let shared = Shelf()

    @Published var paths: [String] {
        didSet { UserDefaults.standard.set(paths, forKey: "shelf") }
    }
    @Published var popoverOpen = false {
        didSet { if popoverOpen { HoverCards.shared.close() } }
    }

    private init() {
        paths = UserDefaults.standard.stringArray(forKey: "shelf") ?? []
    }

    func add(_ url: URL) {
        let path = url.path
        guard !paths.contains(path) else { return }
        paths.insert(path, at: 0)
    }

    func remove(_ path: String) { paths.removeAll { $0 == path } }
    func clear() { paths = [] }
}

struct ShelfTile: View {
    let spec: TileSpec
    @ObservedObject private var shelf = Shelf.shared
    @State private var targeted = false
    @State private var lastDismiss = Date.distantPast

    var body: some View {
        GlyphTile(
            symbol: shelf.paths.isEmpty ? "tray" : "tray.full.fill",
            badge: shelf.paths.count,
            highlighted: targeted
        )
        .onTapGesture {
            // A click on the tray while the popover is open already dismissed it; do not reopen.
            if Date().timeIntervalSince(lastDismiss) > 0.25 { shelf.popoverOpen.toggle() }
        }
        .onChange(of: shelf.popoverOpen) { _, open in
            if !open { lastDismiss = Date() }
        }
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            loadURLs(providers) { shelf.add($0) }
            return true
        }
        .popover(isPresented: $shelf.popoverOpen, arrowEdge: .top) {
            ShelfList().environmentObject(shelf)
        }
        .onDisappear { shelf.popoverOpen = false }
        .help("File Shelf")
    }
}

struct ShelfList: View {
    @EnvironmentObject var shelf: Shelf

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Shelf").font(Film.heading(15))
                Spacer()
                if !shelf.paths.isEmpty {
                    Button("Clear") { shelf.clear() }
                        .buttonStyle(FilmButtonStyle(kind: .quiet, height: 22))
                }
            }
            if shelf.paths.isEmpty {
                Text("Drop files here")
                    .font(.callout)
                    .foregroundStyle(Film.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(shelf.paths, id: \.self) { ShelfRow(path: $0) }
                    }
                }
                .frame(maxHeight: 320)
            }
        }
        .padding(12)
        .frame(width: 300)
        .foregroundStyle(Film.ink)
        .background(Film.ground)
        .environment(\.colorScheme, .dark)
    }
}

struct ShelfRow: View {
    let path: String
    @EnvironmentObject var shelf: Shelf
    @State private var hover = false

    private var url: URL { URL(fileURLWithPath: path) }
    /// The folder the file is in. That of a copy macOS made for a drag says nothing to anyone.
    private var place: String {
        LeavingFile.isCopy(path) ? "A copy, not the original" : url.deletingLastPathComponent().lastPathComponent
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable()
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text(url.lastPathComponent)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(place)
                    .font(.system(size: 10))
                    .foregroundStyle(Film.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if hover {
                Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: {
                    Image(systemName: "magnifyingglass")
                }
                .buttonStyle(.plain)
                .help("Show in Finder")
                Button { shelf.remove(path) } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .help("Remove from Shelf")
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(hover ? Film.hover : Color.clear, in: Film.shape(Film.Radius.m))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .onDrag { LeavingFile.provider(url) }
    }
}
