import AppKit
import Combine
import SwiftUI

/// How much room a spacer takes, or a thin line instead of empty room.
enum SpacerStyle: String, CaseIterable, Identifiable {
    case small, medium, large, line
    var id: String { rawValue }

    var title: String {
        switch self {
        case .small: return "Small"
        case .medium: return "Medium"
        case .large: return "Large"
        case .line: return "Line"
        }
    }

    /// Width as a share of the icon size.
    var fraction: CGFloat {
        switch self {
        case .small, .line: return 0.2
        case .medium: return 0.45
        case .large: return 0.9
        }
    }

    func width(iconSize: CGFloat) -> CGFloat {
        self == .line ? max(6, iconSize * fraction) : iconSize * fraction
    }
}

struct DockItem: Identifiable, Hashable {
    enum Kind: Hashable { case app, spacer, divider }
    let id: String
    let kind: Kind
    let path: String
    let pinned: Bool
    var spacer: SpacerStyle = .medium
    var url: URL { URL(fileURLWithPath: path) }
}

@MainActor
final class DockModel: ObservableObject {
    static let shared = DockModel()
    static let spacerPrefix = "spacer:"

    @Published private(set) var items: [DockItem] = []
    /// Open apps that are not pinned: the contents of the Active Apps tile.
    @Published private(set) var unpinnedRunning: [DockItem] = []
    /// Width of the "Drop an app here" text that stands in for an empty row of apps.
    static let emptyAppsWidth: CGFloat = 110
    @Published private(set) var frontmostBundleID: String?
    @Published private(set) var launching: Set<String> = []
    @Published var draggingID: String?
    /// App path to the file name of the picture that replaces its icon.
    @Published private(set) var customIcons: [String: String] = UserDefaults.standard.dictionary(forKey: "customIcons") as? [String: String] ?? [:] {
        didSet { UserDefaults.standard.set(customIcons, forKey: "customIcons") }
    }
    /// The pictures in customIcons that have a film beside them: icons that move (IconFilm.swift).
    private var filmed = IconFilm.filmed()
    /// App bundle paths and spacer markers, in dock order.
    @Published var pinned: [String] {
        didSet {
            UserDefaults.standard.set(pinned, forKey: "pinned")
            LayoutStore.shared.setPinned(pinned)
            rebuild()
        }
    }

    private var running: [NSRunningApplication] = []
    private var iconCache: [String: NSImage] = [:]
    private var places: [String: String] = [:]
    private var bundleIDCache: [String: String] = [:]
    private var noBundleID = Set<String>()
    private var timer: Timer?
    private var days: AnyCancellable?
    private var style = DockModel.style()

    private init() {
        // Each Space has its own pinned apps; the layout store knows the current ones.
        pinned = LayoutStore.shared.space.pinned

        let center = NSWorkspace.shared.notificationCenter
        let names = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification,
        ]
        for name in names {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshRunning() }
            }
        }
        // Apps can change activation policy after launch, so also poll slowly.
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshRunning()
                self?.refreshStyle()
            }
        }
        refreshRunning(force: true)
        days = DayWatch.shared.$turns.dropFirst().sink { [weak self] _ in self?.dayTurned() }
    }

    /// The style of the icons can be another one from now on: in the settings of macOS 26, and with some
    /// styles by the time of day.
    private func refreshStyle() {
        let now = Self.style()
        guard now != style else { return }
        style = now
        forgetIcons()
        IconStudio.shared.objectWillChange.send()
    }

    private static func style() -> [String?] {
        guard #available(macOS 26, *) else { return [] }
        return ["AppleIconAppearanceTheme", "AppleInterfaceStyle"].map { UserDefaults.standard.string(forKey: $0) }
    }

    /// Calendar shows the day on its icon.
    private func dayTurned() {
        for path in iconCache.keys where CalendarIcon.isCalendar(path) { iconCache[path] = nil }
        objectWillChange.send()
        IconStudio.shared.objectWillChange.send()
    }

    // MARK: Import

    /// Reads the apps pinned in the system Dock, so the first launch starts with a familiar layout.
    static func importSystemDock() -> [String] {
        var out = ["/System/Library/CoreServices/Finder.app"]
        let apps = UserDefaults(suiteName: "com.apple.dock")?.array(forKey: "persistent-apps") as? [[String: Any]] ?? []
        for app in apps {
            guard
                let tile = app["tile-data"] as? [String: Any],
                let file = tile["file-data"] as? [String: Any],
                let string = file["_CFURLString"] as? String,
                let url = URL(string: string) ?? Optional(URL(fileURLWithPath: string))
            else { continue }
            let path = url.path
            if FileManager.default.fileExists(atPath: path), !out.contains(path) {
                out.append(path)
            }
        }
        if out.count == 1 {
            for fallback in ["/Applications/Safari.app", "/System/Applications/System Settings.app"]
            where FileManager.default.fileExists(atPath: fallback) {
                out.append(fallback)
            }
        }
        return out
    }

    // MARK: State

    func refreshRunning(force: Bool = false) {
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.bundleURL != nil
        }
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if force || apps.map(\.processIdentifier) != running.map(\.processIdentifier) {
            running = apps
            rebuild()
        }
        if front != frontmostBundleID { frontmostBundleID = front }
    }

    func rebuild() {
        var out: [DockItem] = []
        var seen = Set<String>()
        var pinnedBundleIDs = Set<String>()
        var pinnedPaths = Set<String>()

        for entry in pinned where !seen.contains(entry) {
            seen.insert(entry)
            if entry.hasPrefix(DockModel.spacerPrefix) {
                let style = DockModel.spacerStyle(of: entry) ?? .medium
                out.append(DockItem(id: entry, kind: .spacer, path: "", pinned: true, spacer: style))
            } else {
                out.append(DockItem(id: entry, kind: .app, path: entry, pinned: true))
                pinnedPaths.insert(entry)
                if let id = bundleID(for: entry) { pinnedBundleIDs.insert(id) }
            }
        }

        // Apps in an app group count as pinned: they have their place in the dock already.
        // So do apps that are tiles of their own.
        for path in LayoutStore.shared.tiles.flatMap({ ($0.paths ?? []) + ($0.kind == .app ? [$0.path].compactMap { $0 } : []) }) {
            pinnedPaths.insert(path)
            if let id = bundleID(for: path) { pinnedBundleIDs.insert(id) }
        }
        var extras: [DockItem] = []
        for app in running {
            guard let path = app.bundleURL?.path, !seen.contains(path) else { continue }
            if let id = app.bundleIdentifier, pinnedBundleIDs.contains(id) { continue }
            if pinnedPaths.contains(path) { continue }
            seen.insert(path)
            extras.append(DockItem(id: path, kind: .app, path: path, pinned: false))
        }
        if extras != unpinnedRunning { unpinnedRunning = extras }
        // With an Active Apps tile, open apps collect there and the bar keeps its width.
        if Prefs.shared.showRunning, !LayoutStore.shared.has(.activeApps), !extras.isEmpty {
            out.append(DockItem(id: "divider:running", kind: .divider, path: "", pinned: false))
            out.append(contentsOf: extras)
        }

        if out != items { items = out }
        let stillLaunching = launching.filter { id in
            !running.contains { $0.bundleURL?.path == id || $0.bundleIdentifier == bundleID(for: id) }
        }
        if stillLaunching != launching { launching = stillLaunching }
    }

    func bundleID(for path: String) -> String? {
        if let cached = bundleIDCache[path] { return cached }
        // Paths without one are remembered too: the Apps pane asks for every app on each redraw.
        if noBundleID.contains(path) { return nil }
        let id = Bundle(url: URL(fileURLWithPath: path))?.bundleIdentifier
        if let id { bundleIDCache[path] = id } else { noBundleID.insert(path) }
        return id
    }

    func runningApp(for item: DockItem) -> NSRunningApplication? {
        guard item.kind == .app else { return nil }
        let id = bundleID(for: item.path)
        return running.first { ($0.bundleIdentifier != nil && $0.bundleIdentifier == id) || $0.bundleURL?.path == item.path }
    }

    func isRunning(_ item: DockItem) -> Bool { runningApp(for: item) != nil }

    /// Open apps the bar shows after the last app: those not in the dock, while there is no Active
    /// Apps tile to hold them and no old row of pinned apps that shows them itself.
    var looseRunning: [DockItem] {
        let store = LayoutStore.shared
        guard Prefs.shared.showRunning, !store.has(.activeApps), !store.has(.apps) else { return [] }
        return unpinnedRunning
    }

    /// Takes the pinned apps of the Space that was just switched to.
    func adoptPinned(_ new: [String]) {
        if pinned != new { pinned = new }
    }

    func open(path: String) {
        open(DockItem(id: path, kind: .app, path: path, pinned: false))
    }

    func quit(path: String) {
        quit(DockItem(id: path, kind: .app, path: path, pinned: false))
    }

    /// Width of the row of pinned apps at an icon size.
    func appsWidth(size: CGFloat, spacing: CGFloat) -> CGFloat {
        guard !items.isEmpty else { return DockModel.emptyAppsWidth }
        let widths = items.reduce(CGFloat(0)) { total, item in
            switch item.kind {
            case .app: return total + size
            case .spacer: return total + item.spacer.width(iconSize: size)
            case .divider: return total + 5.5
            }
        }
        return widths + spacing * CGFloat(items.count - 1)
    }

    func isFrontmost(_ item: DockItem) -> Bool {
        guard let front = frontmostBundleID else { return false }
        return bundleID(for: item.path) == front
    }

    func icon(for path: String) -> NSImage {
        if let cached = iconCache[path] { return cached }
        var image = NSWorkspace.shared.icon(forFile: path)
        if IconStudio.shared.enabled, let name = customIcon(for: path), let custom = NSImage(contentsOf: IconFilm.folder.appendingPathComponent(name)) {
            image = custom
        } else if CalendarIcon.isCalendar(path), let today = CalendarIcon.today(on: image) {
            image = today
        }
        iconCache[path] = image
        return image
    }

    /// Forgets every icon read so far, after custom icons were switched on or off.
    func forgetIcons() {
        iconCache.removeAll()
        places.removeAll()
        objectWillChange.send()
    }

    // MARK: Custom icons

    /// The path a changed icon is kept under. An app can have two paths: Safari is a link in
    /// Applications, and once it is open it goes by the place that link leads to.
    func customKey(for path: String) -> String? {
        if customIcons[path] != nil { return path }
        guard path.hasSuffix(".app") else { return nil }
        let keys = customIcons.keys.filter { $0.hasSuffix(".app") }
        guard !keys.isEmpty else { return nil }
        let own = place(path)
        return keys.sorted().first { place($0) == own }
    }

    /// The file name of the picture that replaces an app's or folder's icon.
    func customIcon(for path: String) -> String? { customKey(for: path).flatMap { customIcons[$0] } }

    /// Where a path leads, past any link.
    private func place(_ path: String) -> String {
        if let known = places[path] { return known }
        let found = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        places[path] = found
        return found
    }

    /// Reads an icon again the next time it is drawn, under each path of the app.
    private func forgetIcon(_ path: String) {
        let own = place(path)
        for key in iconCache.keys where key == path || key.hasSuffix(".app") && place(key) == own { iconCache[key] = nil }
    }

    /// The film of an app's or folder's icon, when it has one that moves.
    func film(for path: String) -> URL? {
        guard IconStudio.shared.enabled, let name = customIcon(for: path), filmed.contains(name) else { return nil }
        return IconFilm.folder.appendingPathComponent(IconFilm.film(of: name))
    }

    /// Replaces an app's icon in the dock with a picture.
    @discardableResult
    func setCustomIcon(_ picture: URL, for path: String) -> Bool {
        guard
            let source = CGImageSourceCreateWithURL(picture as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return false }
        return setCustomIcon(image: image, for: path)
    }

    @discardableResult
    func setCustomIcon(image: CGImage, for path: String) -> Bool {
        guard let result = Self.iconPicture(image, side: IconFilm.stillSide, cut: !IconFilm.isClear(image)) else { return false }
        try? FileManager.default.createDirectory(at: IconFilm.folder, withIntermediateDirectories: true)
        let name = UUID().uuidString + ".png"
        guard savePNG(result, to: IconFilm.folder.appendingPathComponent(name)) else { return false }
        adoptIcon(name, moves: false, for: path)
        return true
    }

    /// Takes an icon that is already written in the icons folder (IconFilm.make).
    func adoptIcon(_ name: String, moves: Bool, for path: String) {
        clearCustomIcon(for: path)
        if moves { filmed.insert(name) }
        customIcons[path] = name
        forgetIcon(path)
    }

    /// A picture placed as a Mac icon on a square of side pixels: as it is, or cut to the rounded
    /// square of a Mac app icon when nothing can be seen through it (a JPEG, say).
    nonisolated static func iconPicture(_ image: CGImage, side: Int, cut: Bool) -> CGImage? {
        let unit = CGFloat(side) / 512
        guard
            let context = CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return nil }
        context.interpolationQuality = .high
        let canvas = CGRect(x: 0, y: 0, width: side, height: side)
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        if cut {
            let box = canvas.insetBy(dx: 50 * unit, dy: 50 * unit)
            context.addPath(CGPath(roundedRect: box, cornerWidth: 92 * unit, cornerHeight: 92 * unit, transform: nil))
            context.clip()
            let scale = max(box.width / width, box.height / height)
            context.draw(image, in: CGRect(x: box.midX - width * scale / 2, y: box.midY - height * scale / 2, width: width * scale, height: height * scale))
        } else {
            let scale = min(canvas.width / width, canvas.height / height)
            context.draw(image, in: CGRect(x: canvas.midX - width * scale / 2, y: canvas.midY - height * scale / 2, width: width * scale, height: height * scale))
        }
        return context.makeImage()
    }

    func clearCustomIcon(for path: String) {
        while let key = customKey(for: path), let name = customIcons[key] {
            IconFilm.remove(name)
            filmed.remove(name)
            customIcons[key] = nil
        }
        forgetIcon(path)
    }

    func name(for path: String) -> String {
        let name = FileManager.default.displayName(atPath: path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    /// The tile height (and icon size) that keeps the dock inside the main display (BarLoad).
    func iconSize(preferred: Double, spacing: Double) -> CGFloat {
        let screenWidth = NSScreen.screens.first?.frame.width ?? 1440
        var load = BarLoad()
        for tile in LayoutStore.shared.visibleTiles(editing: DockUI.shared.editing, playing: MediaController.shared.now != nil) {
            load.add(tile, row: items)
        }
        load.add(open: looseRunning.count)
        return load.iconSize(preferred: preferred, spacing: spacing, screenWidth: screenWidth)
    }

    // MARK: Actions

    func open(_ item: DockItem) {
        guard item.kind == .app else { return }
        PreviewController.shared.close()
        // With the dock-click switches on, a click on the app in front minimizes or goes round its windows.
        if DockExtras.click(item, app: runningApp(for: item)) { return }
        if let app = runningApp(for: item), DockClicks.handle(app) { return }
        if runningApp(for: item) == nil {
            launching.insert(item.id)
            let id = item.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
                MainActor.assumeIsolated { _ = self?.launching.remove(id) }
            }
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        let url = location(of: item)
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
            guard error != nil else { return }
            // The words of macOS are longer than the line, and begin with the name that stands over them.
            let detail = FileManager.default.fileExists(atPath: url.path) ? "macOS could not open it" : "Not opened: it was moved or deleted"
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.launching.remove(item.id)
                    NoticeCenter.shared.post(.info(symbol: "exclamationmark.triangle.fill", title: self.name(for: item.path), detail: detail), hold: 5)
                }
            }
        }
    }

    /// Where an app is now: one that is gone from its path is looked for by its bundle identifier.
    private func location(of item: DockItem) -> URL {
        guard !FileManager.default.fileExists(atPath: item.path), let id = bundleID(for: item.path) else { return item.url }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) ?? item.url
    }

    func open(files: [URL], with item: DockItem) {
        guard item.kind == .app, !files.isEmpty else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open(files, withApplicationAt: item.url, configuration: config) { _, _ in }
    }

    func quit(_ item: DockItem) { runningApp(for: item)?.terminate() }
    func hide(_ item: DockItem) { runningApp(for: item)?.hide() }
    func revealInFinder(_ item: DockItem) { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }

    func pin(_ path: String) {
        guard path.hasSuffix(".app"), !pinned.contains(path) else { return }
        if let id = bundleID(for: path), pinned.contains(where: { bundleID(for: $0) == id }) { return }
        pinned.append(path)
    }

    func unpin(_ id: String) {
        pinned.removeAll { $0 == id }
    }

    /// Spacer entries read "spacer:<style>:<uuid>". Entries from older versions have no style.
    static func spacerStyle(of entry: String) -> SpacerStyle? {
        guard entry.hasPrefix(spacerPrefix) else { return nil }
        let parts = entry.split(separator: ":")
        if parts.count >= 3, let style = SpacerStyle(rawValue: String(parts[1])) { return style }
        return .medium
    }

    @discardableResult
    func addSpacer(after id: String?, style: SpacerStyle = .medium) -> String {
        let spacer = DockModel.spacerPrefix + style.rawValue + ":" + UUID().uuidString
        if let id, let index = pinned.firstIndex(of: id) {
            pinned.insert(spacer, at: index + 1)
        } else {
            pinned.append(spacer)
        }
        return spacer
    }

    /// Changes a spacer's style in place and returns its new entry.
    @discardableResult
    func setSpacerStyle(_ id: String, _ style: SpacerStyle) -> String {
        guard id.hasPrefix(DockModel.spacerPrefix), let index = pinned.firstIndex(of: id) else { return id }
        let unique = id.split(separator: ":").last.map(String.init) ?? UUID().uuidString
        let entry = DockModel.spacerPrefix + style.rawValue + ":" + unique
        guard entry != id else { return id }
        pinned[index] = entry
        return entry
    }

    func move(_ id: String, by offset: Int) {
        guard let from = pinned.firstIndex(of: id) else { return }
        let to = from + offset
        guard pinned.indices.contains(to) else { return }
        var copy = pinned
        copy.swapAt(from, to)
        pinned = copy
    }

    /// Live drag reorder. Swaps the dragged entry with its neighbor once it has been dragged past
    /// most of that neighbor, and returns how far the entry's own slot moved (0 for no swap), so
    /// the caller can keep the tile under the pointer.
    func reorderStep(_ id: String, offset: CGFloat, iconSize: CGFloat, spacing: CGFloat) -> CGFloat {
        guard offset != 0, let index = pinned.firstIndex(of: id) else { return 0 }
        let direction = offset > 0 ? 1 : -1
        let neighbor = index + direction
        guard pinned.indices.contains(neighbor) else { return 0 }
        let width = DockModel.spacerStyle(of: pinned[neighbor])?.width(iconSize: iconSize) ?? iconSize
        let slot = width + spacing
        // Past the middle by a margin, so the two do not swap back and forth at the boundary.
        guard abs(offset) > slot * 0.6 else { return 0 }
        var copy = pinned
        copy.swapAt(index, neighbor)
        pinned = copy
        return CGFloat(direction) * slot
    }

    /// Drag reorder: puts the dragged entry at the position of the entry under the pointer.
    func move(_ id: String, onto target: String) {
        guard
            let from = pinned.firstIndex(of: id),
            let to = pinned.firstIndex(of: target),
            from != to
        else { return }
        var copy = pinned
        copy.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        pinned = copy
    }
}
