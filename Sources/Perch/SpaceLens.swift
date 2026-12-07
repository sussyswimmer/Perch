import AppKit
import SwiftUI

// Space Lens: a map of what takes the room on a disk or in a folder. The walk keeps a node for
// every folder and for every file of 1 MB or more; smaller files fold into one "Smaller items"
// node per folder, so a home folder of a million files stays small in memory. Nothing here
// deletes: ticked items go to the basket, and from there to the Trash after the same question
// as the cleanup.

final class LensNode: Identifiable, @unchecked Sendable {
    enum Kind: Sendable { case folder, package, file, smaller }

    let id: Int
    let name: String
    /// Only the top of a map keeps its address; every other node takes its parent's and its own
    /// name, so a million nodes do not hold a million paths.
    private let base: URL?
    let kind: Kind
    var bytes: Int64
    var files: Int
    var children: [LensNode] = []
    weak var parent: LensNode?
    /// A folder Perch could not look into. It counts as empty.
    var locked = false
    /// True when this folder or one below it is locked, so a small folder keeps what is inside.
    var hasLock = false

    init(id: Int, name: String, url: URL?, kind: Kind, bytes: Int64 = 0, files: Int = 0) {
        self.id = id
        self.name = name
        self.base = url
        self.kind = kind
        self.bytes = bytes
        self.files = files
    }

    var url: URL {
        if let base { return base }
        guard let parent else { return URL(fileURLWithPath: "/") }
        return kind == .smaller ? parent.url : parent.url.appendingPathComponent(name, isDirectory: isFolder)
    }

    var isFolder: Bool { kind == .folder || kind == .package }

    /// From the top of the map down to this node.
    var trail: [LensNode] {
        var out: [LensNode] = []
        var at: LensNode? = self
        while let node = at {
            out.insert(node, at: 0)
            at = node.parent
        }
        return out
    }

    /// True for this node and everything below it.
    func holds(_ other: LensNode) -> Bool {
        var at: LensNode? = other
        while let node = at {
            if node === self { return true }
            at = node.parent
        }
        return false
    }

    /// The biggest single files below, from the tree as it is, with no new walk.
    func largestFiles(_ limit: Int) -> [LensNode] {
        var all: [LensNode] = []
        collect(&all)
        return Array(all.sorted { $0.bytes > $1.bytes }.prefix(limit))
    }

    private func collect(_ into: inout [LensNode]) {
        for child in children {
            if child.kind == .file { into.append(child) } else if child.isFolder { child.collect(&into) }
        }
    }

    var count: Int { 1 + children.reduce(0) { $0 + $1.count } }
}

struct LensProgress: Equatable {
    var bytes: Int64 = 0
    var files = 0
    var path = ""
}

/// One walk of a folder or a disk. The first two levels are walked on several threads at once.
final class LensWalk: @unchecked Sendable {
    static let keys: [URLResourceKey] = [
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isDirectoryKey, .isSymbolicLinkKey, .isPackageKey,
        .volumeIdentifierKey, .fileResourceIdentifierKey, .linkCountKey,
    ]
    private static let keySet = Set(keys)
    /// Files below this size fold into their folder's "Smaller items".
    static let fold: Int64 = 1_000_000

    private let lock = NSLock()
    private var ids = 0
    private var bytes: Int64 = 0
    private var files = 0
    private var path = ""
    private var stopped = false
    private var links = Set<AnyHashable>()
    let root: URL
    private let volume: AnyHashable?
    private let wholeDisk: Bool

    init(root: URL) {
        self.root = root.standardizedFileURL
        wholeDisk = self.root.path == "/"
        let id = (try? root.resourceValues(forKeys: [.volumeIdentifierKey]))?.volumeIdentifier as? NSObject
        volume = id.map { AnyHashable($0) }
    }

    var progress: LensProgress { lock.withLock { LensProgress(bytes: bytes, files: files, path: path) } }
    var cancelled: Bool { lock.withLock { stopped } }
    func cancel() { lock.withLock { stopped = true } }

    private func nextID() -> Int {
        lock.withLock {
            ids += 1
            return ids
        }
    }

    func run() -> LensNode {
        let name = root.path == "/" ? "This Mac" : FileManager.default.displayName(atPath: root.path)
        return walk(root, name: name, kind: .folder, depth: 0)
    }

    private final class Slots: @unchecked Sendable {
        private let lock = NSLock()
        private var nodes: [LensNode?]
        init(_ count: Int) { nodes = Array(repeating: nil, count: count) }
        func set(_ at: Int, _ node: LensNode) { lock.withLock { nodes[at] = node } }
        var all: [LensNode] { lock.withLock { nodes.compactMap { $0 } } }
    }

    private func walk(_ url: URL, name: String, kind: LensNode.Kind, depth: Int) -> LensNode {
        let node = LensNode(id: nextID(), name: name, url: depth == 0 ? url : nil, kind: kind)
        if cancelled { return node }
        // Far down, a folder is measured as one, so the walk never runs out of stack.
        if depth > 120 {
            node.bytes = DiskSize.of(url)
            return node
        }
        var folders: [(url: URL, kind: LensNode.Kind)] = []
        var small: Int64 = 0
        var smallCount = 0
        // Foundation hands back its addresses and their values for the pool to free, and on these
        // threads the pool would drain only at the end of the walk.
        let opened: Bool = autoreleasepool {
            guard let entries = try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: Self.keys, options: []) else { return false }
            lock.withLock { path = url.path }
            self.read(entries, into: node, folders: &folders, small: &small, smallCount: &smallCount)
            return true
        }
        guard opened else {
            node.locked = true
            node.hasLock = true
            return node
        }
        if depth < 3, folders.count > 1 {
            let slots = Slots(folders.count)
            DispatchQueue.concurrentPerform(iterations: folders.count) { at in
                let folder = folders[at]
                slots.set(at, self.walk(folder.url, name: folder.url.lastPathComponent, kind: folder.kind, depth: depth + 1))
            }
            node.children += slots.all
        } else {
            for folder in folders {
                node.children.append(walk(folder.url, name: folder.url.lastPathComponent, kind: folder.kind, depth: depth + 1))
            }
        }
        if small > 0 {
            node.children.append(LensNode(id: nextID(), name: "Smaller items", url: nil, kind: .smaller, bytes: small, files: smallCount))
        }
        node.bytes = node.children.reduce(0) { $0 + $1.bytes }
        node.files = node.children.reduce(0) { $0 + $1.files }
        node.hasLock = node.children.contains { $0.hasLock }
        // A folder under 1 MB keeps its size and count but lets go of what is inside: nothing in it
        // would show on the rings, and the map stays small.
        if depth > 0, node.bytes < Self.fold, !node.hasLock {
            node.children = []
            return node
        }
        node.children.sort { $0.bytes > $1.bytes }
        for child in node.children { child.parent = node }
        return node
    }

    private func read(_ entries: [URL], into node: LensNode, folders: inout [(url: URL, kind: LensNode.Kind)], small: inout Int64, smallCount: inout Int) {
        var own: Int64 = 0
        for entry in entries {
            guard let values = try? entry.resourceValues(forKeys: Self.keySet), values.isSymbolicLink != true else { continue }
            if values.isDirectory == true {
                if !skips(entry, values) { folders.append((entry, values.isPackage == true ? .package : .folder)) }
                continue
            }
            var size = Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
            // A file with more than one name counts once.
            if let names = values.linkCount, names > 1, let key = values.fileResourceIdentifier as? NSObject {
                let first = lock.withLock { links.insert(AnyHashable(key)).inserted }
                if !first { size = 0 }
            }
            own += size
            if size >= Self.fold {
                node.children.append(LensNode(id: nextID(), name: entry.lastPathComponent, url: nil, kind: .file, bytes: size, files: 1))
            } else {
                small += size
                smallCount += 1
            }
        }
        let count = entries.count - folders.count
        lock.withLock {
            bytes += own
            files += count
        }
    }

    /// Another disk is left out. On the whole disk, /System/Volumes and /Volumes are left out,
    /// so the data volume, which is also reached through /Users and the rest, counts once.
    private func skips(_ url: URL, _ values: URLResourceValues) -> Bool {
        if wholeDisk {
            return ["/System/Volumes", "/Volumes", "/dev", "/net", "/home"].contains(url.path)
        }
        guard let volume, let other = values.volumeIdentifier as? NSObject else { return false }
        return AnyHashable(other) != volume
    }
}

/// One segment of the ring map: a node, its ring, and the angles it runs between.
struct LensSegment {
    let node: LensNode
    let depth: Int
    let start: Double
    let end: Double
    let shade: Double
}

enum LensGeometry {
    static let rings = 3

    /// The rings around a folder: its children, their children, and theirs, each as wide as its
    /// share of the room, starting at twelve o'clock. Built once each time the map moves.
    static func segments(_ focus: LensNode) -> [LensSegment] {
        var out: [LensSegment] = []
        let shades: [Double] = [0.84, 0.62, 0.74, 0.52, 0.68, 0.46]
        func lay(_ node: LensNode, depth: Int, start: Double, span: Double, shade: Double?) {
            guard depth < rings, node.bytes > 0 else { return }
            var at = start
            for (index, child) in node.children.enumerated() {
                let part = span * Double(child.bytes) / Double(node.bytes)
                defer { at += part }
                guard part > 0.004 else { continue }
                let tone = child.kind == .smaller ? 0.16 : child.locked ? 0.1 : shade.map { $0 * 0.8 } ?? shades[index % shades.count]
                out.append(LensSegment(node: child, depth: depth, start: at, end: at + part, shade: tone))
                if child.isFolder { lay(child, depth: depth + 1, start: at, span: part, shade: tone) }
            }
        }
        lay(focus, depth: 0, start: -Double.pi / 2, span: 2 * Double.pi, shade: nil)
        return out
    }

    static func frame(_ size: CGSize) -> (center: CGPoint, inner: CGFloat, ring: CGFloat) {
        let radius = max(min(size.width, size.height) / 2 - 4, 40)
        let inner = radius * 0.36
        return (CGPoint(x: size.width / 2, y: size.height / 2), inner, (radius - inner) / CGFloat(rings))
    }

    /// The segment under a point, and whether the point is in the middle circle.
    static func hit(_ point: CGPoint, size: CGSize, segments: [LensSegment]) -> (segment: LensSegment?, center: Bool) {
        let shape = frame(size)
        let dx = Double(point.x - shape.center.x), dy = Double(point.y - shape.center.y)
        let distance = CGFloat((dx * dx + dy * dy).squareRoot())
        if distance < shape.inner { return (nil, true) }
        let depth = Int((distance - shape.inner) / shape.ring)
        guard depth < rings else { return (nil, false) }
        var angle = atan2(dy, dx)
        if angle < -Double.pi / 2 { angle += 2 * Double.pi }
        return (segments.first { $0.depth == depth && angle >= $0.start && angle < $0.end }, false)
    }
}

@MainActor
final class SpaceLens: ObservableObject {
    static let shared = SpaceLens()

    struct Place: Identifiable {
        let id: String
        let title: String
        let url: URL
    }

    @Published private(set) var root = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL
    @Published private(set) var tree: LensNode?
    @Published private(set) var focus: LensNode? {
        didSet { segments = focus.map(LensGeometry.segments) ?? [] }
    }
    @Published private(set) var segments: [LensSegment] = []
    @Published private(set) var scanning = false
    @Published private(set) var progress = LensProgress()
    @Published private(set) var scannedAt: Date?
    /// Every ticked item, from any level.
    @Published private(set) var basket: [LensNode] = []
    /// The 50 biggest files below the map's middle, in place of its folders.
    @Published var largest = false
    @Published var selected: LensNode?
    /// The file Quick Look shows.
    @Published var preview: URL?
    @Published private(set) var note: String?
    @Published private(set) var moving = false
    /// Folders the last map could not look into.
    @Published private(set) var locked = 0

    private var cache: [String: (tree: LensNode, date: Date)] = [:]
    private var walk: LensWalk?
    private var timer: Timer?
    private let context = CleanupContext(home: FileManager.default.homeDirectoryForCurrentUser, root: URL(fileURLWithPath: "/"))

    private init() {}

    var home: URL { context.home }

    func title(of url: URL) -> String {
        let path = url.standardizedFileURL.path
        if path == home.path { return "Home Folder" }
        if path == "/" { return "This Mac" }
        return FileManager.default.displayName(atPath: path)
    }

    func shows(_ url: URL) -> String { context.shows(url) }

    func places() -> [Place] {
        var out = [Place(id: home.path, title: "Home Folder", url: home), Place(id: "/", title: "This Mac", url: URL(fileURLWithPath: "/"))]
        // Other disks a person can write to; a mounted installer is read-only and has nothing to clear.
        let keys: [URLResourceKey] = [.volumeLocalizedNameKey, .volumeIsReadOnlyKey, .volumeIsBrowsableKey]
        for volume in FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? [] where volume.path != "/" {
            guard let values = try? volume.resourceValues(forKeys: Set(keys)), values.volumeIsReadOnly != true, values.volumeIsBrowsable != false else { continue }
            out.append(Place(id: volume.path, title: values.volumeLocalizedName ?? volume.lastPathComponent, url: volume))
        }
        return out
    }

    /// Maps a folder or a disk. A map made before is shown again unless \`again\` is set.
    func scan(_ url: URL? = nil, again: Bool = true) {
        let target = (url ?? root).standardizedFileURL
        if !again, let hit = cache[target.path] {
            cancel()
            root = target
            tree = hit.tree
            focus = hit.tree
            scannedAt = hit.date
            return
        }
        walk?.cancel()
        let walk = LensWalk(root: target)
        self.walk = walk
        root = target
        tree = nil
        focus = nil
        basket = []
        selected = nil
        largest = false
        note = nil
        progress = LensProgress()
        locked = 0
        scanning = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
            MainActor.assumeIsolated { SpaceLens.shared.tick() }
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let node = walk.run()
            DispatchQueue.main.async {
                MainActor.assumeIsolated { SpaceLens.shared.finished(node, walk: walk) }
            }
        }
    }

    private func tick() {
        guard let walk else { return }
        progress = walk.progress
    }

    private func finished(_ node: LensNode, walk: LensWalk) {
        guard walk === self.walk else { return }
        timer?.invalidate()
        timer = nil
        self.walk = nil
        scanning = false
        guard !walk.cancelled else { return }
        let now = Date()
        tree = node
        focus = node
        scannedAt = now
        locked = Self.lockedCount(node)
        cache[node.url.path] = (node, now)
    }

    private static func lockedCount(_ node: LensNode) -> Int {
        (node.locked ? 1 : 0) + node.children.reduce(0) { $0 + lockedCount($1) }
    }

    /// The place the next scan maps.
    func choose(_ url: URL) {
        guard !scanning else { return }
        root = url.standardizedFileURL
    }

    var hasAccess: Bool { FullDiskAccess.granted(home: home) }

    func cancel() {
        walk?.cancel()
        walk = nil
        timer?.invalidate()
        timer = nil
        scanning = false
    }

    // MARK: Moving about the map

    func open(_ node: LensNode) {
        guard node.isFolder, !node.children.isEmpty else { return }
        focus = node
        largest = false
    }

    func up() {
        if let parent = focus?.parent { focus = parent }
    }

    /// Back to the first screen. The map stays cached for "Scan Again" on the same place.
    func close() {
        cancel()
        tree = nil
        focus = nil
        basket = []
        selected = nil
        note = nil
    }

    func go(_ node: LensNode) { focus = node }

    // MARK: The basket

    func inBasket(_ node: LensNode) -> Bool { basket.contains { $0 === node } }

    /// Why a row's box is off, or nil when it can be ticked. The folders that hold a person's
    /// things stay whatever is ticked: the home folder, its Library and the folders macOS makes in
    /// it, the top of every disk, and every path the cleanup never moves.
    func lock(_ node: LensNode) -> String? {
        if node.kind == .smaller || node.parent == nil { return "" }
        let path = node.url.standardizedFileURL.path
        let standard = ["Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures", "Public", "Library", "Applications"]
        if standard.contains(where: { path == home.path + "/" + $0 }) || node.url.pathComponents.count <= 2 || !CleanupGuard.movable(node.url, in: context) {
            return "Perch keeps this"
        }
        let parent = node.url.deletingLastPathComponent().path
        if FileManager.default.fileExists(atPath: parent), !FileManager.default.isWritableFile(atPath: parent) { return "Needs an administrator" }
        return nil
    }

    func canTick(_ node: LensNode) -> Bool { lock(node) == nil }

    /// Ticks or unticks. Outside the home folder Perch asks once more, naming the path. A ticked
    /// folder holds what is below it, so what was ticked inside it leaves the basket.
    func tick(_ node: LensNode, _ on: Bool) {
        guard on else {
            basket.removeAll { $0 === node }
            return
        }
        guard canTick(node), !inBasket(node), !basket.contains(where: { $0.holds(node) }) else { return }
        if !context.isAtHome(node.url) {
            let alert = NSAlert()
            alert.messageText = "Tick " + node.name + "?"
            alert.informativeText = node.url.path + " is outside your home folder."
            alert.addButton(withTitle: "Tick It")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        basket.removeAll { node.holds($0) }
        basket.append(node)
    }

    func clear() { basket = [] }

    var basketBytes: Int64 { basket.reduce(0) { $0 + $1.bytes } }

    func review() {
        guard !basket.isEmpty, !moving else { return }
        let context = CleanupContext.live()
        let rows = basket.map { node in
            CleanupItem(node.url, title: node.name, detail: context.shows(node.url), bytes: node.bytes, chosen: true, confidence: .certain, category: .lens)
        }
        CleanupRouter.shared.review = CleanupReview(rows: rows, context: context) { review in
            SpaceLens.shared.move(review.rows, context: review.context)
        }
    }

    private func move(_ rows: [CleanupItem], context: CleanupContext) {
        moving = true
        let nodes = basket
        DispatchQueue.global(qos: .userInitiated).async {
            let result = CleanupTrash.move(rows, context: context)
            let gone = Set(rows.filter { !FileManager.default.fileExists(atPath: $0.url.path) }.map { $0.url.path })
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let lens = SpaceLens.shared
                    lens.moving = false
                    lens.remove(nodes.filter { gone.contains($0.url.path) })
                    lens.basket = []
                    lens.note = result.summary
                }
            }
        }
    }

    /// Takes moved items off the map and their room off every folder above them.
    private func remove(_ nodes: [LensNode]) {
        for node in nodes {
            guard let parent = node.parent else { continue }
            parent.children.removeAll { $0 === node }
            var at: LensNode? = parent
            while let folder = at {
                folder.bytes -= node.bytes
                folder.files -= node.files
                at = folder.parent
            }
        }
        if let focus { segments = LensGeometry.segments(focus) }
        objectWillChange.send()
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Map"
        if panel.runModal() == .OK, let url = panel.url { scan(url) }
    }

    /// A folder or a disk dropped on the window.
    func dropped(_ url: URL) {
        var folder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &folder), folder.boolValue else { return }
        CleanupRouter.shared.section = .lens
        scan(url)
    }

    // MARK: Pictures

    func showDemo() {
        var next = 0
        let top = URL(fileURLWithPath: "/Users/you")
        func node(_ name: String, _ gigabytes: Double, _ kind: LensNode.Kind = .folder, in folder: URL, _ children: [(URL) -> LensNode] = []) -> LensNode {
            next += 1
            let url = folder.appendingPathComponent(name)
            let made = LensNode(id: next, name: name, url: url, kind: kind, bytes: Int64(gigabytes * 1_000_000_000), files: kind == .file ? 1 : Int(gigabytes * 2_400))
            made.children = children.map { $0(url) }.sorted { $0.bytes > $1.bytes }
            if !made.children.isEmpty {
                made.bytes = made.children.reduce(0) { $0 + $1.bytes }
                made.files = made.children.reduce(0) { $0 + $1.files }
            }
            for child in made.children { child.parent = made }
            return made
        }
        func n(_ name: String, _ gigabytes: Double, _ kind: LensNode.Kind = .folder, _ children: [(URL) -> LensNode] = []) -> (URL) -> LensNode {
            { folder in node(name, gigabytes, kind, in: folder, children) }
        }
        let tree = node("you", 0, in: URL(fileURLWithPath: "/Users"), [
            n("Library", 0, .folder, [
                n("Application Support", 0, .folder, [n("Steam", 12), n("Google", 9.1), n("Code", 4.2), n("Slack", 2.1), n("Smaller items", 3.9, .smaller)]),
                n("Developer", 0, .folder, [n("Xcode", 0, .folder, [n("DerivedData", 11.4), n("iOS DeviceSupport", 8.2)]), n("CoreSimulator", 3.1)]),
                n("Caches", 0, .folder, [n("com.spotify.client", 6.2), n("Google", 4.1), n("Homebrew", 3.3), n("Smaller items", 4.8, .smaller)]),
                n("Containers", 0, .folder, [n("com.docker.docker", 0, .folder, [n("Docker.raw", 9.3, .file)]), n("Smaller items", 1.1, .smaller)]), n("Group Containers", 4.4),
            ]),
            n("Movies", 0, .folder, [n("Trip.fcpbundle", 38.2, .package), n("Interview raw.mov", 9.6, .file), n("Screen Recordings", 0, .folder, [n("Recording 2026-11-02.mov", 4.1, .file), n("Recording 2026-10-19.mov", 2.7, .file), n("Smaller items", 1.3, .smaller)])]),
            n("Pictures", 0, .folder, [n("Photos Library.photoslibrary", 27.6, .package), n("Smaller items", 0.6, .smaller)]),
            n("Downloads", 0, .folder, [n("Install macOS.app", 13.4, .package), n("Xcode_16.xip", 7.8, .file), n("Smaller items", 1.2, .smaller)]),
            n("code", 0, .folder, [n("perch", 6.4), n("site", 0, .folder, [n("node_modules", 3.9), n("dist", 0.4)]), n("game", 0, .folder, [n("build.zip", 2.3, .file), n("assets", 5.9)])]),
            n("Documents", 14.1), n("Music", 6.3), n(".npm", 4.2), n("Desktop", 2.2), n("Smaller items", 0.4, .smaller),
        ])
        _ = top
        self.tree = tree
        focus = tree
        scannedAt = Date()
        scanning = false
        let derived = tree.children.first { $0.name == "Library" }?.children.first { $0.name == "Developer" }?.children.first { $0.name == "Xcode" }?.children.first { $0.name == "DerivedData" }
        let xip = tree.children.first { $0.name == "Downloads" }?.children.first { $0.name == "Xcode_16.xip" }
        basket = [derived, xip].compactMap { $0 }
    }
}
