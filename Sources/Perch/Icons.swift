import AppKit
import CoreText
import CryptoKit
import SwiftUI
import UniformTypeIdentifiers

// Icons: a new picture for any app or folder. Perch's dock shows it at once, and where macOS
// lets Perch write to the app or folder, Finder, Launchpad and every Open panel show it too.
// The pictures come from a file, the clipboard or, for folders, the folder maker at the end of
// this file. Entry points: "Customize Icon…" on app and folder tiles, Settings > Icons, and
// IconPicker.shared.open(path).

// MARK: What gets a new icon

struct IconTarget: Identifiable, Hashable {
    let path: String
    var id: String { path }
    var isApp: Bool { path.hasSuffix(".app") }
    var isFolder: Bool { !isApp }

    var name: String {
        let name = FileManager.default.displayName(atPath: path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    /// On the system volume, which macOS never lets anyone change: only Perch shows a new icon.
    var isSealed: Bool { URL(fileURLWithPath: path).resolvingSymlinksInPath().path.hasPrefix("/System/") }
}

// MARK: The model

@MainActor
final class IconStudio: ObservableObject {
    static let shared = IconStudio()

    struct Note: Equatable {
        let text: String
        var warning = false
        /// Finder refused an app; macOS lets Perch change apps only with App Management.
        var appManagement = false
    }

    /// Off: the dock shows every app's own icon and the menus have no icon items.
    @Published var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: "icons.enabled")
            DockModel.shared.forgetIcons()
        }
    }
    /// Also write a new icon into the app or folder itself, so Finder and Launchpad show it.
    @Published var finderToo: Bool {
        didSet { defaults.set(finderToo, forKey: "icons.finder") }
    }
    /// Where each new icon came from, by path: "file" or "folder". Icons saved from macOSicons.com,
    /// which is gone, read as Custom. The Fur and Clay packs' icons left the dock with the packs
    /// (Migrations.swift).
    @Published private(set) var sources: [String: String] {
        didSet { defaults.set(sources, forKey: "icons.sources") }
    }
    /// The paths whose icon Perch also wrote for Finder.
    @Published private(set) var inFinder: Set<String> {
        didSet { defaults.set(Array(inFinder).sorted(), forKey: "icons.inFinder") }
    }
    /// The version of each app when Perch wrote its icon, so an update can be told from the user
    /// taking the icon off in Finder.
    private var finderVersions: [String: String] {
        didSet { defaults.set(finderVersions, forKey: "icons.finderVersions") }
    }
    /// What happened last, by path, for the status line of the picker.
    @Published private(set) var notes: [String: Note] = [:]

    private let defaults = UserDefaults.standard

    private init() {
        enabled = defaults.object(forKey: "icons.enabled") as? Bool ?? true
        finderToo = defaults.object(forKey: "icons.finder") as? Bool ?? true
        sources = defaults.dictionary(forKey: "icons.sources") as? [String: String] ?? [:]
        inFinder = Set(defaults.stringArray(forKey: "icons.inFinder") ?? [])
        finderVersions = defaults.dictionary(forKey: "icons.finderVersions") as? [String: String] ?? [:]
    }

    func isCustom(_ path: String) -> Bool { DockModel.shared.customIcons[path] != nil || inFinder.contains(path) }

    func sourceTitle(_ path: String) -> String? {
        guard isCustom(path) else { return nil }
        switch sources[path] {
        case "folder": return "Folder"
        case "file": return "Picture"
        default: return "Custom"
        }
    }

    func note(_ path: String) -> Note? { notes[path] }

    // MARK: Changing

    /// Gives an app or folder a new icon. False when the picture could not be used.
    @discardableResult
    func apply(_ image: CGImage, to target: IconTarget, source: String, finder: Bool = true) -> Bool {
        guard DockModel.shared.setCustomIcon(image: image, for: target.path) else {
            notes[target.path] = Note(text: "That picture cannot be used", warning: true)
            return false
        }
        sources[target.path] = source
        notes[target.path] = finder ? writeForFinder(image, target) : Note(text: "Changed in Perch")
        return true
    }

    func warn(_ text: String, for target: IconTarget) {
        notes[target.path] = Note(text: text, warning: true)
    }

    @discardableResult
    func apply(url: URL, to target: IconTarget, source: String) -> Bool {
        guard let image = Self.image(at: url) else {
            notes[target.path] = Note(text: "That file is not a picture", warning: true)
            return false
        }
        return apply(image, to: target, source: source)
    }

    private func writeForFinder(_ image: CGImage, _ target: IconTarget) -> Note {
        guard finderToo else {
            return inFinder.contains(target.path)
                ? Note(text: "Changed in Perch. Finder still shows the icon Perch gave it before.", warning: true)
                : Note(text: "Changed in Perch")
        }
        if target.isSealed || !FileManager.default.isWritableFile(atPath: target.path) {
            return Note(text: "Changed in Perch. macOS keeps this one as it is.")
        }
        guard let picture = DockModel.iconPicture(image, side: 1024) else { return Note(text: "Changed in Perch") }
        let icon = NSImage(cgImage: picture, size: NSSize(width: 512, height: 512))
        if NSWorkspace.shared.setIcon(icon, forFile: target.path, options: []) {
            inFinder.insert(target.path)
            finderVersions[target.path] = Self.version(target.path)
            _ = savePNG(picture, to: finderCopy(target.path))
            NSWorkspace.shared.noteFileSystemChanged(target.path)
            return Note(text: "Changed in Perch and Finder")
        }
        return Note(text: "Changed in Perch. Finder kept the old icon.", warning: true, appManagement: target.isApp)
    }

    func reset(_ target: IconTarget) {
        DockModel.shared.clearCustomIcon(for: target.path)
        sources[target.path] = nil
        notes[target.path] = nil
        guard inFinder.contains(target.path) else { return }
        if NSWorkspace.shared.setIcon(nil, forFile: target.path, options: []) || !Self.hasFinderIcon(target.path) {
            NSWorkspace.shared.noteFileSystemChanged(target.path)
            forgetFinderIcon(target.path)
        } else {
            notes[target.path] = Note(text: "Finder still shows the icon", warning: true, appManagement: target.isApp)
        }
    }

    private func forgetFinderIcon(_ path: String) {
        inFinder.remove(path)
        finderVersions[path] = nil
        try? FileManager.default.removeItem(at: finderCopy(path))
    }

    /// The 1024-pixel picture written for Finder, kept to write it again after an app update.
    private func finderCopy(_ path: String) -> URL {
        let digest = SHA256.hash(data: Data(path.utf8)).map { String(format: "%02x", $0) }.joined().prefix(24)
        let folder = LayoutStore.directory.appendingPathComponent("Icons", isDirectory: true).appendingPathComponent("Finder", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(String(digest) + ".png")
    }

    /// An app's version, or nothing for a folder.
    nonisolated private static func version(_ path: String) -> String {
        guard path.hasSuffix(".app"),
              let data = try? Data(contentsOf: URL(fileURLWithPath: path + "/Contents/Info.plist")),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return "" }
        return (info["CFBundleShortVersionString"] as? String ?? "") + " (" + (info["CFBundleVersion"] as? String ?? "") + ")"
    }

    // MARK: After app updates

    /// An app update replaces the app, and with it the icon Perch wrote. Writes those again,
    /// from the picture kept for the dock, half a minute after Perch starts.
    func startLater() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) {
            Task { @MainActor in await IconStudio.shared.restoreFinderIcons() }
        }
    }

    /// An icon that is gone from an app whose version changed is written again. One that is gone
    /// otherwise was taken off in Finder, and Perch lets it be.
    func restoreFinderIcons() async {
        guard enabled, finderToo else { return }
        for path in inFinder.sorted() {
            guard FileManager.default.fileExists(atPath: path), !Self.hasFinderIcon(path) else { continue }
            let now = Self.version(path)
            guard path.hasSuffix(".app"), now != finderVersions[path] else {
                forgetFinderIcon(path)
                continue
            }
            guard let image = Self.image(at: finderCopy(path)) ?? DockModel.shared.customPicture(for: path) else { continue }
            let icon = NSImage(cgImage: image, size: NSSize(width: 512, height: 512))
            if NSWorkspace.shared.setIcon(icon, forFile: path, options: []) {
                finderVersions[path] = now
                NSWorkspace.shared.noteFileSystemChanged(path)
            }
            await Task.yield()
        }
    }

    /// True when Finder has an icon of Perch's (or anyone's) for this folder or app: macOS keeps it
    /// in a hidden file named Icon and a return inside it.
    nonisolated static func hasFinderIcon(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: (path as NSString).appendingPathComponent("Icon\r"))
    }

    // MARK: Pictures

    /// The largest picture in a file: an .icns holds several sizes.
    nonisolated static func image(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return largest(in: source)
    }

    nonisolated private static func largest(in source: CGImageSource) -> CGImage? {
        var best: CGImage?
        for index in 0..<CGImageSourceGetCount(source) {
            if let image = CGImageSourceCreateImageAtIndex(source, index, nil), image.width > (best?.width ?? 0) { best = image }
        }
        return best
    }

    static func openAppManagement() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// The icon Perch shows for a file anywhere: the one chosen in Perch when there is one.
@MainActor
enum PerchIcon {
    static func image(for path: String) -> NSImage {
        let dock = DockModel.shared
        if dock.customIcons[path] != nil { return dock.icon(for: path) }
        return NSWorkspace.shared.icon(forFile: path)
    }
}

// MARK: Folder maker

enum FolderColor: String, CaseIterable, Identifiable {
    case standard, blue, graphite, red, orange, yellow, green, mint, purple, pink

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    /// What the folder is multiplied with. Standard is the folder as macOS draws it now.
    var tint: CGColor? {
        switch self {
        case .standard: return nil
        case .blue: return CGColor(srgbRed: 0.52, green: 0.78, blue: 1.0, alpha: 1)
        case .graphite: return CGColor(srgbRed: 0.78, green: 0.79, blue: 0.82, alpha: 1)
        case .red: return CGColor(srgbRed: 1.0, green: 0.42, blue: 0.40, alpha: 1)
        case .orange: return CGColor(srgbRed: 1.0, green: 0.66, blue: 0.30, alpha: 1)
        case .yellow: return CGColor(srgbRed: 1.0, green: 0.86, blue: 0.32, alpha: 1)
        case .green: return CGColor(srgbRed: 0.52, green: 0.88, blue: 0.44, alpha: 1)
        case .mint: return CGColor(srgbRed: 0.46, green: 0.90, blue: 0.84, alpha: 1)
        case .purple: return CGColor(srgbRed: 0.76, green: 0.58, blue: 1.0, alpha: 1)
        case .pink: return CGColor(srgbRed: 1.0, green: 0.56, blue: 0.78, alpha: 1)
        }
    }

    /// The symbol pressed into the front, darker than the folder.
    var mark: CGColor {
        switch self {
        case .standard: return CGColor(gray: 0, alpha: 0.32)
        case .blue: return CGColor(srgbRed: 0.19, green: 0.50, blue: 0.80, alpha: 1)
        case .graphite: return CGColor(srgbRed: 0.40, green: 0.41, blue: 0.44, alpha: 1)
        case .red: return CGColor(srgbRed: 0.66, green: 0.20, blue: 0.20, alpha: 1)
        case .orange: return CGColor(srgbRed: 0.70, green: 0.38, blue: 0.10, alpha: 1)
        case .yellow: return CGColor(srgbRed: 0.66, green: 0.52, blue: 0.08, alpha: 1)
        case .green: return CGColor(srgbRed: 0.24, green: 0.52, blue: 0.20, alpha: 1)
        case .mint: return CGColor(srgbRed: 0.14, green: 0.52, blue: 0.48, alpha: 1)
        case .purple: return CGColor(srgbRed: 0.42, green: 0.28, blue: 0.70, alpha: 1)
        case .pink: return CGColor(srgbRed: 0.70, green: 0.26, blue: 0.46, alpha: 1)
        }
    }

    var swatch: Color {
        Color(cgColor: tint ?? CGColor(gray: 0.62, alpha: 1))
    }
}

struct FolderStyle: Equatable {
    var color: FolderColor = .standard
    var symbol: String?
    var emoji = ""

    var isPlain: Bool { color == .standard && symbol == nil && emoji.isEmpty }
}

enum FolderArt {
    static let symbols = [
        "star.fill", "heart.fill", "music.note", "photo.fill", "film.fill", "doc.text.fill", "book.fill", "graduationcap.fill",
        "briefcase.fill", "gamecontroller.fill", "paintbrush.pointed.fill", "camera.fill", "hammer.fill", "terminal.fill",
        "chevron.left.forwardslash.chevron.right", "globe", "lock.fill", "person.fill", "house.fill", "cart.fill",
        "airplane", "leaf.fill", "flame.fill", "bolt.fill", "sparkles", "cloud.fill", "archivebox.fill", "tray.full.fill",
        "arrow.down", "trash.fill", "checkmark", "dollarsign",
    ]

    /// A folder in the shape macOS draws, tinted, with a symbol or an emoji pressed into the front.
    @MainActor
    static func make(_ style: FolderStyle, side: Int = 1024) -> CGImage? {
        let s = CGFloat(side)
        let rect = CGRect(x: 0, y: 0, width: s, height: s)
        var proposed = rect
        guard let base = NSWorkspace.shared.icon(for: .folder).cgImage(forProposedRect: &proposed, context: nil, hints: nil),
              let context = canvas(side)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(base, in: rect)
        if let tint = style.color.tint {
            // The hue of the color over the light and shade of the folder; then only what the
            // folder covers is kept.
            context.setBlendMode(.color)
            context.setFillColor(tint)
            context.fill(rect)
            context.setBlendMode(.destinationIn)
            context.draw(base, in: rect)
            context.setBlendMode(.normal)
        }
        // The middle of the folder's front.
        let center = CGPoint(x: s * 0.5, y: s * 0.405)
        let emoji = String(style.emoji.trimmingCharacters(in: .whitespaces).prefix(1))
        if !emoji.isEmpty {
            let font = CTFontCreateWithName("AppleColorEmoji" as CFString, s * 0.27, nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: emoji, attributes: [.font: font]))
            let bounds = CTLineGetImageBounds(line, context)
            context.textPosition = CGPoint(x: center.x - bounds.midX, y: center.y - bounds.midY)
            CTLineDraw(line, context)
        } else if let name = style.symbol, let glyph = mark(name, color: style.color.mark, height: s * 0.27) {
            let size = CGSize(width: CGFloat(glyph.width), height: CGFloat(glyph.height))
            let scale = min(s * 0.40 / size.width, s * 0.27 / size.height, 1)
            let box = CGRect(x: center.x - size.width * scale / 2, y: center.y - size.height * scale / 2, width: size.width * scale, height: size.height * scale)
            // A light edge under the symbol, so it looks pressed in.
            context.setShadow(offset: CGSize(width: 0, height: -s * 0.005), blur: s * 0.004, color: CGColor(gray: 1, alpha: 0.45))
            context.draw(glyph, in: box)
            context.setShadow(offset: .zero, blur: 0, color: nil)
        }
        return context.makeImage()
    }

    private static func canvas(_ width: Int, _ height: Int? = nil) -> CGContext? {
        CGContext(
            data: nil, width: width, height: height ?? width, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }

    /// A symbol in one color.
    private static func mark(_ name: String, color: CGColor, height: CGFloat) -> CGImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: height, weight: .semibold)
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(configuration) else { return nil }
        var rect = CGRect(origin: .zero, size: symbol.size)
        guard let shape = symbol.cgImage(forProposedRect: &rect, context: nil, hints: nil),
              let context = canvas(shape.width, shape.height)
        else { return nil }
        let full = CGRect(x: 0, y: 0, width: shape.width, height: shape.height)
        context.draw(shape, in: full)
        context.setBlendMode(.sourceIn)
        context.setFillColor(color)
        context.fill(full)
        return context.makeImage()
    }
}

// MARK: The picker window

@MainActor
final class IconPickerModel: ObservableObject {
    @Published var target = IconTarget(path: "/System/Library/CoreServices/Finder.app")
}

@MainActor
final class IconPicker: NSObject, NSWindowDelegate {
    static let shared = IconPicker()
    let model = IconPickerModel()
    private(set) var window: NSWindow?

    /// The window's size: an app has the header alone, a folder the folder maker under it too.
    static func size(for target: IconTarget) -> NSSize {
        NSSize(width: 620, height: target.isFolder ? 640 : 170)
    }

    /// Opens the picker for an app or folder.
    func open(_ path: String) {
        let target = IconTarget(path: path)
        model.target = target
        // The dock's own panels close, so the window is not under them.
        DockUI.shared.popover = nil
        FolderOverlay.shared.close()
        let window = self.window ?? makeWindow()
        window.title = "Icon for " + target.name
        window.setContentSize(Self.size(for: target))
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let hosting = NSHostingController(rootView: IconPickerView(model: model))
        hosting.sizingOptions = []
        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = Film.groundNS
        window.isReleasedWhenClosed = false
        window.setContentSize(Self.size(for: model.target))
        window.delegate = self
        window.center()
        self.window = window
        return window
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
    }
}

struct IconPickerView: View {
    @ObservedObject var model: IconPickerModel
    @ObservedObject private var studio = IconStudio.shared
    @ObservedObject private var dock = DockModel.shared
    @State private var folder = FolderStyle()
    @State private var folderPreview: NSImage?
    @State private var dropping = false

    private var target: IconTarget { model.target }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 24)
                .padding(.top, 40)
                .padding(.bottom, 18)
            // A folder can also be drawn here. An app takes a picture from a file or the clipboard.
            if target.isFolder {
                FilmRule()
                ScrollView {
                    maker
                        .padding(24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(width: IconPicker.size(for: target).width, height: IconPicker.size(for: target).height, alignment: .topLeading)
        .background { Film.ground.ignoresSafeArea() }
        .buttonStyle(FilmButtonStyle())
        .tint(.white)
        .environment(\.colorScheme, .dark)
        .onAppear { reset() }
        .onChange(of: model.target) { _, _ in reset() }
        .onChange(of: folder) { _, _ in drawFolder() }
    }

    private func reset() {
        folder = FolderStyle()
        drawFolder()
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 18) {
            Image(nsImage: PerchIcon.image(for: target.path))
                .resizable()
                .interpolation(.high)
                .frame(width: 88, height: 88)
                .overlay(Film.shape(Film.corner(96)).strokeBorder(dropping ? Film.ink : Color.clear, lineWidth: 1).padding(-4))
                .animation(Film.ease, value: dropping)
                .onDrop(of: [.fileURL], isTargeted: $dropping) { providers in
                    loadURLs(providers) { url in studio.apply(url: url, to: target, source: "file") }
                    return true
                }
                .id(dock.customIcons[target.path] ?? "own")
                .accessibilityLabel("Icon of " + target.name)
            VStack(alignment: .leading, spacing: 6) {
                Text(target.name)
                    .filmHeading(20)
                    .lineLimit(1)
                status
                HStack(spacing: 8) {
                    Button("Choose File…", action: chooseFile)
                    Button("Paste", action: paste)
                        .disabled(!NSPasteboard.general.canReadObject(forClasses: [NSImage.self], options: nil))
                    if studio.isCustom(target.path) {
                        Button("Reset") { studio.reset(target) }
                    }
                }
                .buttonStyle(FilmButtonStyle(height: 24))
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var status: some View {
        if let note = studio.note(target.path) {
            HStack(spacing: 8) {
                Label(note.text, systemImage: note.warning ? "exclamationmark.triangle.fill" : "checkmark")
                    .font(.system(size: 12))
                    .foregroundStyle(note.warning ? Film.ink : Film.secondary)
                if note.appManagement {
                    Button("App Management…") { IconStudio.openAppManagement() }
                        .buttonStyle(FilmButtonStyle(height: 24))
                }
            }
        } else {
            Text(studio.sourceTitle(target.path).map { "Custom · " + $0 } ?? (target.isApp ? "The app's own icon" : "The folder's own icon"))
                .font(.system(size: 12))
                .foregroundStyle(Film.secondary)
        }
    }

    // MARK: Folder maker

    private var maker: some View {
        HStack(alignment: .top, spacing: 26) {
            VStack(spacing: 14) {
                Image(nsImage: folderPreview ?? NSWorkspace.shared.icon(for: .folder))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 168, height: 168)
                    .accessibilityLabel("Folder preview")
                Button("Use This Folder") {
                    if let image = FolderArt.make(folder) { studio.apply(image, to: target, source: "folder") }
                }
                .disabled(folder.isPlain)
            }
            VStack(alignment: .leading, spacing: 16) {
                FilmLabel("Color")
                HStack(spacing: 10) {
                    ForEach(FolderColor.allCases) { color in
                        Button { folder.color = color } label: {
                            // The colors here are what the folder is painted with, so they stay.
                            Film.shape(Film.Radius.s)
                                .fill(color.swatch)
                                .frame(width: 22, height: 22)
                                .overlay(Film.shape(Film.Radius.s).strokeBorder(Film.hairline, lineWidth: 1))
                                .overlay(Film.shape(Film.Radius.s + 3).strokeBorder(Film.ink, lineWidth: folder.color == color ? 1 : 0).padding(-3))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(color.title)
                        .accessibilityAddTraits(folder.color == color ? .isSelected : [])
                    }
                }
                FilmLabel("Symbol")
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 6), count: 8), alignment: .leading, spacing: 6) {
                    SymbolChoice(name: nil, chosen: folder.symbol == nil) { folder.symbol = nil }
                    ForEach(FolderArt.symbols, id: \.self) { name in
                        SymbolChoice(name: name, chosen: folder.symbol == name) {
                            folder.symbol = name
                            folder.emoji = ""
                        }
                    }
                }
                HStack(spacing: 10) {
                    FilmLabel("Emoji")
                    TextField("", text: $folder.emoji, prompt: Text("😀"))
                        .textFieldStyle(PaneFieldStyle())
                        .frame(width: 56)
                        .onChange(of: folder.emoji) { _, new in
                            if !new.isEmpty { folder.symbol = nil }
                        }
                }
            }
        }
    }

    private func drawFolder() {
        folderPreview = FolderArt.make(folder, side: 512).map { NSImage(cgImage: $0, size: NSSize(width: 256, height: 256)) }
    }

    // MARK: Actions

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .icns]
        panel.prompt = "Use as Icon"
        panel.message = "A picture for " + target.name
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url { studio.apply(url: url, to: target, source: "file") }
    }

    private func paste() {
        let board = NSPasteboard.general
        if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let url = urls.first, IconStudio.image(at: url) != nil {
            studio.apply(url: url, to: target, source: "file")
        } else if let picture = board.readObjects(forClasses: [NSImage.self], options: nil)?.first as? NSImage {
            var rect = CGRect(x: 0, y: 0, width: 1024, height: 1024)
            if let image = picture.cgImage(forProposedRect: &rect, context: nil, hints: nil) {
                studio.apply(image, to: target, source: "file")
            } else {
                studio.warn("That picture cannot be used", for: target)
            }
        } else {
            studio.warn("Nothing to paste", for: target)
        }
    }
}

private struct SymbolChoice: View {
    let name: String?
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let name {
                    Image(systemName: name).font(.system(size: 13, weight: .semibold))
                } else {
                    Image(systemName: "nosign").font(.system(size: 13)).foregroundStyle(Film.secondary)
                }
            }
            .frame(width: 30, height: 30)
            .background(chosen ? Film.selected : Color.clear, in: Film.shape(Film.Radius.s))
            .overlay(Film.shape(Film.Radius.s).strokeBorder(chosen ? Film.ink : Film.hairline, lineWidth: 1))
            .contentShape(Film.shape(Film.Radius.s))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name ?? "No symbol")
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

// MARK: Settings > Icons

struct IconsPane: View {
    @ObservedObject private var studio = IconStudio.shared
    @ObservedObject private var dock = DockModel.shared
    @ObservedObject private var installed = InstalledApps.shared
    @ObservedObject private var store = LayoutStore.shared
    @State private var query = ""

    private var folders: [String] {
        let home = NSHomeDirectory()
        var out = ["Desktop", "Documents", "Downloads"].map { home + "/" + $0 }
        for tile in store.tiles where tile.kind == .folder {
            if let path = tile.path, !out.contains(path) { out.append(path) }
        }
        return out
    }

    private var rows: [IconTarget] {
        let text = query.trimmingCharacters(in: .whitespaces)
        let all = folders.map { IconTarget(path: $0) } + installed.apps.map { IconTarget(path: $0.path) }
        let shown = text.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(text) }
        // Changed icons first, in the order of the list.
        return shown.filter { studio.isCustom($0.path) } + shown.filter { !studio.isCustom($0.path) }
    }

    var body: some View {
        SettingsForm {
            SettingsSection {
                FeatureToggle("icons")
                ToggleRow(title: "Change icons in Finder too", isOn: $studio.finderToo)
                    .disabled(!studio.enabled)
            }
            SettingsSection("Apps and Folders") {
                Group {
                    TextField("Search", text: $query, prompt: Text("Search apps and folders"))
                        .textFieldStyle(PaneFieldStyle())
                        .labelsHidden()
                    list
                    SettingsRow("Another folder") {
                        Button("Choose Folder…", action: chooseFolder)
                    }
                }
                .disabled(!studio.enabled)
            }
        }
        .task { installed.load() }
    }

    private var list: some View {
        let shown = rows
        return List {
            ForEach(shown) { target in
                IconRow(target: target)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 34)
        .frame(height: 9 * 34 + 4)
        .overlay {
            if installed.apps.isEmpty {
                ProgressView().controlSize(.small).accessibilityLabel("Reading Applications")
            } else if shown.isEmpty {
                Text("No results").font(.system(size: 12)).foregroundStyle(Film.secondary)
            }
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.prompt = "Choose"
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url { IconPicker.shared.open(url.path) }
    }
}

/// One app or folder in Settings > Icons.
private struct IconRow: View {
    let target: IconTarget
    @ObservedObject private var studio = IconStudio.shared
    @ObservedObject private var dock = DockModel.shared

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: PerchIcon.image(for: target.path))
                .resizable()
                .interpolation(.high)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            Text(target.name).lineLimit(1)
            if let source = studio.sourceTitle(target.path) {
                Text(source).font(.system(size: 11.5)).foregroundStyle(Film.secondary)
            }
            Spacer(minLength: 8)
            if studio.isCustom(target.path) {
                Button {
                    studio.reset(target)
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 12))
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(PaneIconStyle())
                .help("Reset Icon")
                .accessibilityLabel("Reset the icon of " + target.name)
            }
            Button("Change…") { IconPicker.shared.open(target.path) }
                .buttonStyle(FilmButtonStyle(height: 22))
                .accessibilityLabel("Change the icon of " + target.name)
        }
        .font(.system(size: 13))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { IconPicker.shared.open(target.path) }
    }
}

// MARK: Checks

/// --icons-test <dir>: folder maker samples, a new icon written for Finder on a scratch folder and on
/// a scratch copy of an app (then taken off again), and pictures of the picker. Changes nothing
/// outside <dir>: no saved setting, no real app.
@MainActor
enum IconCheck {
    static func run() -> Bool {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--icons-test"), args.indices.contains(index + 1) else { return false }
        let directory = args[index + 1]
        // Nothing read here is ever saved back.
        LayoutStore.shared.persists = false

        let samples: [(String, FolderStyle)] = [
            ("plain", FolderStyle()),
            ("standard-star", FolderStyle(color: .standard, symbol: "star.fill")),
            ("blue-cloud", FolderStyle(color: .blue, symbol: "cloud.fill")),
            ("red-music", FolderStyle(color: .red, symbol: "music.note")),
            ("green-code", FolderStyle(color: .green, symbol: "chevron.left.forwardslash.chevron.right")),
            ("yellow-emoji", FolderStyle(color: .yellow, emoji: "🎮")),
            ("graphite-lock", FolderStyle(color: .graphite, symbol: "lock.fill")),
            ("purple-book", FolderStyle(color: .purple, symbol: "book.fill")),
        ]
        for (name, style) in samples {
            if let image = FolderArt.make(style, side: 512) {
                _ = savePNG(image, to: URL(fileURLWithPath: directory + "/folder-" + name + ".png"))
            }
        }

        // Finder: a scratch folder and a scratch copy of an app.
        let scratch = directory + "/scratch-folder"
        try? FileManager.default.createDirectory(atPath: scratch, withIntermediateDirectories: true)
        if let image = FolderArt.make(FolderStyle(color: .orange, symbol: "flame.fill")) {
            report("folder", path: scratch, image: image)
        }
        let app = directory + "/Scratch Calculator.app"
        if !FileManager.default.fileExists(atPath: app) {
            try? FileManager.default.copyItem(atPath: "/System/Applications/Calculator.app", toPath: app)
        }
        if let image = FolderArt.make(FolderStyle(color: .blue, symbol: "star.fill")) {
            report("app copy", path: app, image: image)
        }

        let picker = IconPicker.shared
        picker.open("/System/Library/CoreServices/Finder.app")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            MainActor.assumeIsolated {
                if let window = picker.window { AppDelegate.captureWindow(window, to: directory + "/icon-picker-app.png") }
                picker.open(NSHomeDirectory() + "/Downloads")
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    MainActor.assumeIsolated {
                        if let window = picker.window { AppDelegate.captureWindow(window, to: directory + "/icon-picker-folder.png") }
                        exit(0)
                    }
                }
            }
        }
        return true
    }

    private static func report(_ what: String, path: String, image: CGImage) {
        let url = URL(fileURLWithPath: path)
        let picture = DockModel.iconPicture(image, side: 1024).map { NSImage(cgImage: $0, size: NSSize(width: 512, height: 512)) }
        let wrote = picture.map { NSWorkspace.shared.setIcon($0, forFile: path, options: []) } ?? false
        let has = IconStudio.hasFinderIcon(path)
        var rect = CGRect(x: 0, y: 0, width: 512, height: 512)
        if let shown = NSWorkspace.shared.icon(forFile: url.path).cgImage(forProposedRect: &rect, context: nil, hints: nil) {
            _ = savePNG(shown, to: URL(fileURLWithPath: path + "-finder.png"))
        }
        NSWorkspace.shared.setIcon(nil, forFile: path, options: [])
        let after = IconStudio.hasFinderIcon(path)
        print("Finder " + what + ": written " + String(wrote) + ", custom icon seen " + String(has) + ", after reset " + String(after))
    }
}
