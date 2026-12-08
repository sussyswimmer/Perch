import AppKit
import CoreText
import CryptoKit
import SwiftUI
import UniformTypeIdentifiers

// Icons: a new picture for any app or folder. Perch's dock shows it at once, and where macOS
// lets Perch write to the app or folder, Finder, Launchpad and every Open panel show it too.
// The pictures come from Perch's own packs (Fur and Clay, Resources/IconPacks), from
// macOSicons.com with the user's own free key, from a file, or, for folders, from the folder
// maker at the end of this file. Entry points: "Customize Icon…" on app and folder tiles,
// Settings > Icons, and IconPicker.shared.open(path).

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

    var bundleID: String? { isApp ? Bundle(path: path)?.bundleIdentifier : nil }

    /// The name of this app or folder in Perch's packs: an app's bundle identifier, or folder.*.
    var packKey: String? {
        if isApp { return bundleID }
        let home = NSHomeDirectory()
        switch (path as NSString).standardizingPath {
        case home + "/Downloads": return "folder.downloads"
        case home + "/Documents": return "folder.documents"
        case home + "/Desktop": return "folder.desktop"
        default: return "folder"
        }
    }

    /// On the system volume, which macOS never lets anyone change: only Perch shows a new icon.
    var isSealed: Bool { URL(fileURLWithPath: path).resolvingSymlinksInPath().path.hasPrefix("/System/") }
}

// MARK: Packs

enum IconPack: String, CaseIterable, Identifiable {
    case fur, clay

    var id: String { rawValue }
    var title: String { self == .fur ? "Fur" : "Clay" }

    private var folder: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("IconPacks", isDirectory: true).appendingPathComponent(rawValue, isDirectory: true)
    }

    /// The names of the pictures in the pack: bundle identifiers and folder.* names.
    var keys: [String] {
        guard let folder, let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return [] }
        return names.filter { $0.hasSuffix(".heic") }.map { String($0.dropLast(5)) }.sorted()
    }

    func url(forKey key: String) -> URL? {
        guard let url = folder?.appendingPathComponent(key + ".heic"), FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    /// The pack's picture for an app or folder. A folder without one of its own takes the plain folder.
    func url(for target: IconTarget) -> URL? {
        guard let key = target.packKey else { return nil }
        return url(forKey: key) ?? (target.isFolder ? url(forKey: "folder") : nil)
    }

    /// A few pictures of the pack, for its row in Settings.
    var samples: [URL] {
        ["com.apple.finder", "com.apple.Safari", "com.apple.MobileSMS", "com.apple.Photos", "com.apple.Music", "com.apple.Maps", "folder.downloads"]
            .compactMap { url(forKey: $0) }
    }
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
    /// Where each new icon came from, by path: "fur", "clay", "web", "file" or "folder".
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
    @Published private(set) var working: IconPack?
    @Published private(set) var report: String?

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
        case "fur": return "Fur"
        case "clay": return "Clay"
        case "web": return "macOSicons.com"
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
            _ = WallpaperArt.png(picture, to: finderCopy(target.path))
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

    // MARK: Packs

    /// Everything here a pack has a picture for: the apps by bundle identifier, the Desktop,
    /// Documents and Downloads folders, and the folders in the dock.
    func targets(for pack: IconPack) -> [IconTarget] {
        var out: [IconTarget] = []
        var seen = Set<String>()
        func add(_ path: String) {
            guard seen.insert(path).inserted, FileManager.default.fileExists(atPath: path) else { return }
            let target = IconTarget(path: path)
            if pack.url(for: target) != nil { out.append(target) }
        }
        for key in pack.keys where !key.hasPrefix("folder") {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: key) { add(url.path) }
        }
        let home = NSHomeDirectory()
        for name in ["Desktop", "Documents", "Downloads"] { add(home + "/" + name) }
        for tile in LayoutStore.shared.tiles where tile.kind == .folder {
            if let path = tile.path { add(path) }
        }
        return out
    }

    func uses(_ pack: IconPack) -> Bool { sources.values.contains(pack.rawValue) }

    func apply(_ pack: IconPack) async {
        guard working == nil else { return }
        working = pack
        report = nil
        var changed = 0
        var perchOnly = 0
        for target in targets(for: pack) {
            guard let url = pack.url(for: target), let image = Self.image(at: url) else { continue }
            // A folder of the dock gets the pack's plain folder in Perch only: no file is written
            // into folders such as projects. The Desktop, Documents and Downloads get it in Finder too.
            if apply(image, to: target, source: pack.rawValue, finder: target.isApp || target.packKey != "folder") {
                changed += 1
                if finderToo, !inFinder.contains(target.path) { perchOnly += 1 }
            }
            // One icon at a time, with a frame drawn between them.
            await Task.yield()
        }
        working = nil
        var text = pack.title + ": " + String(changed) + (changed == 1 ? " icon" : " icons")
        if perchOnly > 0 { text += ", " + String(perchOnly) + " in Perch only" }
        report = text
    }

    func remove(_ pack: IconPack) {
        for (path, source) in sources where source == pack.rawValue {
            reset(IconTarget(path: path))
        }
        report = nil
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

    /// A picture from the web: none larger than maxSide on a side is decoded.
    nonisolated static func image(data: Data, maxSide: Int = 4096) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return largest(in: source, maxSide: maxSide)
    }

    nonisolated private static func largest(in source: CGImageSource, maxSide: Int? = nil) -> CGImage? {
        var best: CGImage?
        for index in 0..<CGImageSourceGetCount(source) {
            if let maxSide {
                let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
                let width = properties?[kCGImagePropertyPixelWidth] as? Int ?? 0
                let height = properties?[kCGImagePropertyPixelHeight] as? Int ?? 0
                guard width > 0, height > 0, width <= maxSide, height <= maxSide else { continue }
            }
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

// MARK: macOSicons.com

/// The user's macOSicons.com key, in the login Keychain and nowhere else.
enum IconKeyVault {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "dev.perch.Perch.icons",
        kSecAttrAccount as String: "macosicons",
    ]

    static func has() -> Bool {
        var ask = query
        ask[kSecReturnAttributes as String] = true
        ask[kSecMatchLimit as String] = kSecMatchLimitOne
        return SecItemCopyMatching(ask as CFDictionary, nil) == errSecSuccess
    }

    static func read() -> String? {
        var ask = query
        ask[kSecReturnData as String] = true
        ask[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(ask as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func save(_ key: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let data = Data(trimmed.utf8)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecSuccess { return true }
        guard status == errSecItemNotFound else { return false }
        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrLabel as String] = "Perch macOSicons.com key"
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func remove() {
        SecItemDelete(query as CFDictionary)
    }
}

struct WebIcon: Identifiable, Hashable, Decodable {
    let objectID: String
    let appName: String?
    let icnsUrl: String?
    let lowResPngUrl: String?
    let usersName: String?
    let downloads: Int?
    var id: String { objectID }

    var thumbnail: URL? { WebIcons.safe(lowResPngUrl) ?? WebIcons.safe(icnsUrl) }
    var full: URL? { WebIcons.safe(icnsUrl) ?? WebIcons.safe(lowResPngUrl) }
}

/// Search of macOSicons.com, the big library of Mac icons people made. Its API needs a key of
/// the user's own (free, from docs.macosicons.com); without one this does nothing.
@MainActor
final class WebIcons: ObservableObject {
    static let keyPage = URL(string: "https://docs.macosicons.com/api-management")!

    @Published private(set) var results: [WebIcon] = []
    @Published private(set) var searching = false
    @Published private(set) var problem: String?
    @Published private(set) var page = 0
    @Published private(set) var pages = 0
    @Published private(set) var applying: String?
    private var query = ""
    private var task: Task<Void, Never>?

    private struct Answer: Decodable {
        let hits: [WebIcon]?
        let totalPages: Int?
        let page: Int?
        let message: String?
    }

    /// Downloads at most limit bytes; nil past that, or on any failure.
    nonisolated static func download(_ url: URL, limit: Int) async -> Data? {
        guard let answer = try? await URLSession.shared.bytes(from: url) else { return nil }
        let (bytes, response) = answer
        guard (response as? HTTPURLResponse)?.statusCode == 200, response.expectedContentLength <= Int64(limit) else {
            bytes.task.cancel()
            return nil
        }
        var data = Data()
        do {
            for try await byte in bytes {
                data.append(byte)
                if data.count > limit {
                    bytes.task.cancel()
                    return nil
                }
            }
        } catch {
            return nil
        }
        return data
    }

    nonisolated static func safe(_ text: String?) -> URL? {
        guard let text, let url = URL(string: text), url.scheme == "https", url.host != nil else { return nil }
        return url
    }

    func clear() {
        task?.cancel()
        results = []
        problem = nil
        page = 0
        pages = 0
        searching = false
    }

    func search(_ text: String) {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        query = words
        results = []
        page = 0
        pages = 0
        load(page: 1)
    }

    func more() {
        guard !searching, page < pages else { return }
        load(page: page + 1)
    }

    private func load(page number: Int) {
        guard let key = IconKeyVault.read() else {
            problem = "Add a macOSicons.com key first"
            return
        }
        task?.cancel()
        searching = true
        problem = nil
        let words = query
        task = Task {
            do {
                let answer = try await Self.fetch(words, page: number, key: key)
                guard !Task.isCancelled else { return }
                let seen = Set(results.map(\.id))
                results += (answer.hits ?? []).filter { $0.thumbnail != nil && !seen.contains($0.id) }
                page = answer.page ?? number
                pages = answer.totalPages ?? number
                if results.isEmpty { problem = "No icons for " + words }
            } catch {
                if !Task.isCancelled { problem = (error as? WebIconError)?.text ?? "macOSicons.com did not answer" }
            }
            if !Task.isCancelled { searching = false }
        }
    }

    private struct WebIconError: Error { let text: String }

    private static func fetch(_ query: String, page: Int, key: String) async throws -> Answer {
        var request = URLRequest(url: URL(string: "https://api.macosicons.com/api/search")!, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1"
        request.setValue("Perch/" + version, forHTTPHeaderField: "User-Agent")
        let body: [String: Any] = ["query": query, "searchOptions": ["hitsPerPage": 40, "page": page]]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let answer = try? JSONDecoder().decode(Answer.self, from: data)
        switch status {
        case 200..<300:
            guard let answer else { throw WebIconError(text: "macOSicons.com sent something Perch cannot read") }
            return answer
        case 401, 403:
            throw WebIconError(text: "macOSicons.com did not take the key")
        case 429:
            throw WebIconError(text: "Too many searches for now. Try again later.")
        default:
            throw WebIconError(text: answer?.message.map { String($0.prefix(120)) } ?? "macOSicons.com answered " + String(status))
        }
    }

    /// Downloads one icon and gives it to the target.
    func apply(_ icon: WebIcon, to target: IconTarget) {
        guard applying == nil, let url = icon.full else { return }
        applying = icon.id
        Task {
            var image: CGImage?
            if let data = await Self.download(url, limit: 20_000_000) {
                image = IconStudio.image(data: data)
            }
            if let image {
                IconStudio.shared.apply(image, to: target, source: "web")
            } else {
                problem = "That icon did not download"
            }
            applying = nil
        }
    }
}

/// A picture from the web, kept in memory once loaded.
struct RemoteThumb: View {
    let url: URL?
    @State private var image: NSImage?

    private static let cache = NSCache<NSURL, NSImage>()

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: url) {
            guard let url else { return }
            if let cached = Self.cache.object(forKey: url as NSURL) {
                image = cached
                return
            }
            guard let data = await WebIcons.download(url, limit: 6_000_000),
                  let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let small = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                      kCGImageSourceCreateThumbnailFromImageAlways: true,
                      kCGImageSourceThumbnailMaxPixelSize: 256,
                  ] as CFDictionary)
            else { return }
            let loaded = NSImage(cgImage: small, size: NSSize(width: 128, height: 128))
            Self.cache.setObject(loaded, forKey: url as NSURL)
            image = loaded
        }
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

enum IconPickerTab: String, CaseIterable, Identifiable {
    case packs, web, folder
    var id: String { rawValue }
    var title: String {
        switch self {
        case .packs: return "Perch"
        case .web: return "macOSicons.com"
        case .folder: return "Folder"
        }
    }
}

@MainActor
final class IconPickerModel: ObservableObject {
    @Published var target = IconTarget(path: "/System/Library/CoreServices/Finder.app")
    @Published var tab: IconPickerTab = .packs
}

@MainActor
final class IconPicker: NSObject, NSWindowDelegate {
    static let shared = IconPicker()
    let model = IconPickerModel()
    private(set) var window: NSWindow?

    /// Opens the picker for an app or folder.
    func open(_ path: String, tab: IconPickerTab? = nil) {
        let target = IconTarget(path: path)
        model.target = target
        model.tab = tab ?? Self.firstTab(for: target)
        // The dock's own panels close, so the window is not under them.
        DockUI.shared.popover = nil
        FolderOverlay.shared.close()
        let window = self.window ?? makeWindow()
        window.title = "Icon for " + target.name
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private static func firstTab(for target: IconTarget) -> IconPickerTab {
        if IconPack.allCases.contains(where: { $0.url(for: target) != nil }), target.isApp { return .packs }
        return target.isFolder ? .folder : .web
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
        window.setContentSize(NSSize(width: 620, height: 640))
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
    @StateObject private var web = WebIcons()
    @State private var query = ""
    @State private var key = ""
    @State private var hasKey = IconKeyVault.has()
    @State private var keyProblem: String?
    @State private var folder = FolderStyle()
    @State private var folderPreview: NSImage?
    @State private var dropping = false

    private var target: IconTarget { model.target }
    private var tabs: [IconPickerTab] { target.isFolder ? IconPickerTab.allCases : [.packs, .web] }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 24)
                .padding(.top, 40)
                .padding(.bottom, 18)
            FilmSegments("Source", selection: $model.tab, options: Array(tabs)) { $0.title }
            .padding(.horizontal, 24)
            .padding(.bottom, 14)
            FilmRule()
            ScrollView {
                Group {
                    switch model.tab {
                    case .packs: packs
                    case .web: webTab
                    case .folder: maker
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(minWidth: 620, minHeight: 640)
        .background { Film.ground.ignoresSafeArea() }
        .buttonStyle(FilmButtonStyle())
        .tint(.white)
        .environment(\.colorScheme, .dark)
        .onAppear { reset() }
        .onChange(of: model.target) { _, _ in reset() }
        .onChange(of: folder) { _, _ in drawFolder() }
    }

    private func reset() {
        query = target.name
        folder = FolderStyle()
        drawFolder()
        web.clear()
        if model.tab == .web, hasKey { web.search(query) }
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

    // MARK: Packs

    @ViewBuilder
    private var packs: some View {
        let choices = IconPack.allCases.filter { $0.url(for: target) != nil }
        if choices.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("No Fur or Clay icon for " + target.name)
                    .foregroundStyle(Film.secondary)
                Button("Search macOSicons.com") { model.tab = .web }
            }
        } else {
            HStack(spacing: 20) {
                ForEach(choices) { pack in
                    let url = pack.url(for: target)
                    IconChoice(title: pack.title, chosen: studio.sources[target.path] == pack.rawValue && studio.isCustom(target.path)) {
                        Image(nsImage: url.flatMap { NSImage(contentsOf: $0) } ?? NSImage())
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 128, height: 128)
                    } action: {
                        if let url { studio.apply(url: url, to: target, source: pack.rawValue) }
                    }
                }
            }
        }
    }

    // MARK: macOSicons.com

    @ViewBuilder
    private var webTab: some View {
        if !hasKey {
            VStack(alignment: .leading, spacing: 12) {
                FilmLabel("macOSicons.com key")
                HStack(spacing: 8) {
                    SecureField("API key", text: $key)
                        .textFieldStyle(PaneFieldStyle())
                        .frame(width: 280)
                        .onSubmit(saveKey)
                    Button("Save", action: saveKey)
                        .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty)
                    Button("Get a Free Key…") { NSWorkspace.shared.open(WebIcons.keyPage) }
                }
                if let keyProblem {
                    Label(keyProblem, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Film.ink)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    TextField("Search", text: $query, prompt: Text("Search macOSicons.com"))
                        .textFieldStyle(PaneFieldStyle())
                        .onSubmit { web.search(query) }
                    Button("Search") { web.search(query) }
                    if web.searching { ProgressView().controlSize(.small) }
                }
                if let problem = web.problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Film.ink)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96, maximum: 120), spacing: 14)], spacing: 14) {
                    ForEach(web.results) { icon in
                        IconChoice(title: icon.appName ?? "", chosen: false, busy: web.applying == icon.id) {
                            RemoteThumb(url: icon.thumbnail).frame(width: 80, height: 80)
                        } action: {
                            web.apply(icon, to: target)
                        }
                        .help(icon.usersName.map { "By " + $0 } ?? "")
                    }
                }
                if web.page < web.pages {
                    Button("More") { web.more() }.disabled(web.searching)
                }
            }
            .onAppear {
                if web.results.isEmpty, !web.searching, web.problem == nil { web.search(query) }
            }
        }
    }

    private func saveKey() {
        if IconKeyVault.save(key) {
            key = ""
            keyProblem = nil
            hasKey = true
            web.search(query)
        } else {
            keyProblem = "The Keychain did not take the key"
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

/// One picture to pick, with its name under it.
private struct IconChoice<Picture: View>: View {
    let title: String
    let chosen: Bool
    var busy = false
    @ViewBuilder let picture: () -> Picture
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                picture()
                    .overlay {
                        if busy { ProgressView().controlSize(.small) }
                    }
                Text(title)
                    .font(.system(size: 11.5, weight: chosen ? .semibold : .regular))
                    .foregroundStyle(chosen ? Film.ink : Film.secondary)
                    .lineLimit(1)
            }
            .padding(8)
            .background(chosen ? Film.selected : hovering ? Film.hover : Color.clear, in: Film.shape(Film.Radius.l))
            .overlay(Film.shape(Film.Radius.l).strokeBorder(chosen ? Film.strong : Color.clear, lineWidth: 1))
            .contentShape(Film.shape(Film.Radius.l))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Film.ease, value: hovering)
        .accessibilityLabel(title.isEmpty ? "Icon" : title)
        .accessibilityAddTraits(chosen ? .isSelected : [])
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
    @State private var key = ""
    @State private var hasKey = IconKeyVault.has()
    @State private var keyProblem: String?
    @State private var asking: IconPack?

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
            SettingsSection("Packs") {
                Group {
                    ForEach(IconPack.allCases) { pack in packRow(pack) }
                    if let report = studio.report {
                        SettingsStatus(text: report, symbol: "checkmark")
                    }
                }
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
            SettingsSection("macOSicons.com") {
                if hasKey {
                    SettingsRow("API key") {
                        Text("In the Keychain").foregroundStyle(Film.secondary)
                        Button("Remove") {
                            IconKeyVault.remove()
                            hasKey = false
                        }
                    }
                } else {
                    SettingsRow("API key") {
                        SecureField("Key", text: $key)
                            .textFieldStyle(PaneFieldStyle())
                            .frame(width: 200)
                            .onSubmit(saveKey)
                        Button("Save", action: saveKey)
                            .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    SettingsRow("Free key") {
                        Button("Get a Key…") { NSWorkspace.shared.open(WebIcons.keyPage) }
                    }
                    if let keyProblem {
                        SettingsStatus(text: keyProblem, symbol: "exclamationmark.triangle.fill")
                    }
                }
            }
        }
        .task { installed.load() }
        .confirmationDialog(
            asking.map { "Give every app and folder it has a " + $0.title + " icon?" } ?? "",
            isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }),
            presenting: asking
        ) { pack in
            Button("Change " + String(studio.targets(for: pack).count) + " Icons") {
                Task { await studio.apply(pack) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text(studio.finderToo ? "In Perch and in Finder. Remove puts the old icons back." : "In Perch. Remove puts the old icons back.")
        }
    }

    private func packRow(_ pack: IconPack) -> some View {
        LabeledContent {
            HStack(spacing: 8) {
                if studio.working == pack { ProgressView().controlSize(.small) }
                if studio.uses(pack) {
                    Button("Remove") { studio.remove(pack) }
                        .disabled(studio.working != nil)
                }
                Button("Apply to All") { asking = pack }
                    .disabled(studio.working != nil)
            }
        } label: {
            HStack(spacing: 12) {
                Text(pack.title).frame(width: 44, alignment: .leading)
                HStack(spacing: 3) {
                    ForEach(pack.samples, id: \.self) { url in
                        Image(nsImage: NSImage(contentsOf: url) ?? NSImage())
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 30, height: 30)
                    }
                }
                .accessibilityHidden(true)
            }
        }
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

    private func saveKey() {
        if IconKeyVault.save(key) {
            key = ""
            keyProblem = nil
            hasKey = true
        } else {
            keyProblem = "The Keychain did not take the key"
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

/// --icons-test <dir>: what the packs hold and find on this Mac, folder maker samples, a new icon
/// written for Finder on a scratch folder and on a scratch copy of an app (then taken off again),
/// and pictures of the picker. Changes nothing outside <dir>: no saved setting, no real app.
@MainActor
enum IconCheck {
    static func run() -> Bool {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--icons-test"), args.indices.contains(index + 1) else { return false }
        let directory = args[index + 1]
        // Nothing read here is ever saved back.
        LayoutStore.shared.persists = false
        let studio = IconStudio.shared
        for pack in IconPack.allCases {
            let found = studio.targets(for: pack)
            print(pack.title + ": " + String(pack.keys.count) + " pictures, " + String(found.count) + " things here: " + found.map(\.name).joined(separator: ", "))
        }
        print("macOSicons.com key " + (IconKeyVault.has() ? "saved" : "not saved"))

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
                _ = WallpaperArt.png(image, to: URL(fileURLWithPath: directory + "/folder-" + name + ".png"))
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
        if let url = IconPack.clay.url(forKey: "com.apple.finder"), let image = IconStudio.image(at: url) {
            report("app copy", path: app, image: image)
        }

        let picker = IconPicker.shared
        picker.open("/System/Library/CoreServices/Finder.app", tab: .packs)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            MainActor.assumeIsolated {
                if let window = picker.window { AppDelegate.captureWindow(window, to: directory + "/icon-picker-app.png") }
                picker.open(NSHomeDirectory() + "/Downloads", tab: .folder)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    MainActor.assumeIsolated {
                        if let window = picker.window { AppDelegate.captureWindow(window, to: directory + "/icon-picker-folder.png") }
                        picker.open(NSHomeDirectory() + "/Downloads", tab: .web)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                            MainActor.assumeIsolated {
                                if let window = picker.window { AppDelegate.captureWindow(window, to: directory + "/icon-picker-web.png") }
                                exit(0)
                            }
                        }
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
            _ = WallpaperArt.png(shown, to: URL(fileURLWithPath: path + "-finder.png"))
        }
        NSWorkspace.shared.setIcon(nil, forFile: path, options: [])
        let after = IconStudio.hasFinderIcon(path)
        print("Finder " + what + ": written " + String(wrote) + ", custom icon seen " + String(has) + ", after reset " + String(after))
    }
}
