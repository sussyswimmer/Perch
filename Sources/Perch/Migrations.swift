import AppKit
import Carbon.HIToolbox
import Security

// Saved layouts outlive the tiles in them. layout.json and notch.json read through here: a tile of
// a kind Perch no longer has becomes the kept tile nearest to it or is left out, and a kind no
// Perch ever had is left out. One tile, or one value that cannot be read, never costs the rest of a
// layout, and the file as it was is kept beside the new one. At the end of the file, the heal that
// runs once at launch puts back what features that left Perch changed outside it.

/// What a saved tile of a retired kind becomes.
struct LegacyTile {
    /// The kept kind it becomes. Nil leaves the tile out.
    let becomes: TileKind?
    /// The tile's setting (its label) in the new kind, from the one it had.
    var label: (String?) -> String? = { _ in nil }
}

enum Migrations {
    /// The legacy table: every retired tile kind, by the name it was saved under. A kind leaves
    /// TileKind only once it is here, and nothing here becomes another kind of this table.
    static let legacyTiles: [String: LegacyTile] = [
        // A world clock becomes a Time Converter that shows the clock's city. When it joins a converter
        // already there, the city goes only to one the table made or one with cities of its own.
        "worldClock": LegacyTile(becomes: .timeConverter, label: { $0.flatMap { TimeZone(identifier: $0) == nil ? nil : $0 } }),
        // The analog face becomes the round Numerals face.
        "analogClock": LegacyTile(becomes: .numeralClock, label: { _ in "round" }),
        // The System Monitor shows graphics load, temperature and fan on one panel.
        "gpu": LegacyTile(becomes: .monitor),
        "thermal": LegacyTile(becomes: .monitor),
        "pet": LegacyTile(becomes: nil),
        "gif": LegacyTile(becomes: nil),
        "photo": LegacyTile(becomes: nil),
        "quote": LegacyTile(becomes: nil),
        "wallpaper": LegacyTile(becomes: nil),
        "habits": LegacyTile(becomes: nil),
    ]

    /// The kind a saved name reads as, and whether the legacy table chose it. A name TileKind still
    /// has reads as itself. Nil leaves the tile out.
    static func kind(named name: String, known: (String) -> TileKind? = { TileKind(rawValue: $0) }) -> (kind: TileKind, legacy: Bool)? {
        if let kind = known(name) { return (kind, false) }
        guard let kind = legacyTiles[name]?.becomes else { return nil }
        return (kind, true)
    }

    /// One saved tile as Perch reads it now, and whether the legacy table changed its kind. Nil
    /// leaves it out.
    static func tile(_ saved: SavedTile, known: (String) -> TileKind? = { TileKind(rawValue: $0) }) -> (spec: TileSpec, legacy: Bool)? {
        guard let name = saved.kind, let read = kind(named: name, known: known) else { return nil }
        var spec = TileSpec(read.kind, saved.size.flatMap { TileSize(rawValue: $0) }, path: saved.path, paths: saved.paths, label: saved.label)
        if let id = saved.id { spec.id = id }
        if read.legacy, let old = legacyTiles[name] {
            // The new kind may not come in the old size: a GPU tile could be compact, the monitor is wide.
            if !read.kind.sizes.contains(spec.size) { spec.size = read.kind.defaultSize }
            spec.path = nil
            spec.paths = nil
            spec.label = old.label(saved.label)
        }
        return (spec, read.legacy)
    }

    /// A saved list of tiles as Perch reads it now. A tile the table changed never adds a second
    /// tile of a kind the list already has: it joins the first one, one the user placed before one
    /// the table made. A world clock adds its city to that converter, up to three cities, when the
    /// table made it or it has saved cities. A converter the user placed and never set keeps the
    /// cities it shows.
    static func tiles(_ saved: [SavedTile], known: (String) -> TileKind? = { TileKind(rawValue: $0) }) -> [TileSpec] {
        let read = saved.compactMap { tile($0, known: known) }
        var tiles = read.map { $0.spec }
        var joined = Set<Int>()
        for (index, entry) in read.enumerated() where entry.legacy {
            let kind = entry.spec.kind
            guard let host = read.firstIndex(where: { !$0.legacy && $0.spec.kind == kind }) ?? read.firstIndex(where: { $0.spec.kind == kind }),
                  host != index else { continue }
            joined.insert(index)
            let cities = (tiles[host].label ?? "").split(separator: ",").map(String.init)
            if kind == .timeConverter, let city = entry.spec.label, read[host].legacy || !cities.isEmpty,
               cities.count < 3, !cities.contains(city) {
                tiles[host].label = (cities + [city]).joined(separator: ",")
            }
        }
        return tiles.indices.filter { !joined.contains($0) }.map { tiles[$0] }
    }

    /// True when saving a layout or a list of tiles as it was read would drop something its file holds: a
    /// tile that became another kind or was left out, a value that could not be read, a setting of a later Perch.
    static func changes<Read: Encodable>(_ data: Data, read: Read) -> Bool {
        guard let saved = try? JSONSerialization.jsonObject(with: data),
              let again = try? JSONEncoder().encode(read),
              let now = try? JSONSerialization.jsonObject(with: again) else { return true }
        return !holds(now, all: saved)
    }

    /// True when one piece of JSON holds everything another does. More is fine: a value that was
    /// missing got its usual one.
    private static func holds(_ now: Any?, all saved: Any) -> Bool {
        if saved is NSNull { return true }
        if let saved = saved as? [String: Any] {
            guard let now = now as? [String: Any] else { return false }
            return saved.allSatisfy { holds(now[$0.key], all: $0.value) }
        }
        if let saved = saved as? [Any] {
            guard let now = now as? [Any], now.count == saved.count else { return false }
            return zip(now, saved).allSatisfy { holds($0, all: $1) }
        }
        if let saved = saved as? String { return now as? String == saved }
        // One number can be written in two ways, 0.06 and 0.059999999999999998, by two versions of macOS.
        guard let saved = saved as? NSNumber, let now = now as? NSNumber else { return false }
        return abs(saved.doubleValue - now.doubleValue) < 1e-9
    }

    /// The copies of layout.json and notch.json as they were, by the name they are kept under.
    static let layoutCopy = "layout-with-retired-tiles.json"
    static let notchCopy = "notch-with-retired-tiles.json"
    /// Copies read at launch and not written yet, by name.
    @MainActor private static var waitingCopies: [String: Data] = [:]

    /// Keeps a saved file as it was beside the one Perch writes from now on, so the tiles the
    /// table changed or left out can still be found. Written a moment later, as the app rows are in
    /// Layout.swift: a snapshot run says only after launch that nothing may be saved. A save over
    /// the file before then writes the copy first (writeCopy), so a quit right after launch keeps it.
    @MainActor
    static func keepCopy(of data: Data, as name: String) {
        waitingCopies[name] = data
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            MainActor.assumeIsolated {
                guard LayoutStore.shared.persists, NotchStore.shared.persists else { return }
                writeCopy(name)
            }
        }
    }

    /// Writes the copy kept under a name if it still waits. Called by the stores before they save
    /// over the file it was read from, and never in a run that saves nothing. A copy from before
    /// stays: a second one, from a layout of another version, goes beside it with a number. False
    /// when it could not be written and still waits.
    @MainActor @discardableResult
    static func writeCopy(_ name: String) -> Bool {
        guard let data = waitingCopies[name] else { return true }
        try? FileManager.default.createDirectory(at: LayoutStore.directory, withIntermediateDirectories: true)
        if let url = freePlace(for: data, named: name, in: LayoutStore.directory) {
            do { try data.write(to: url, options: .atomic) } catch { return false }
        }
        waitingCopies[name] = nil
        return true
    }

    /// Where a file can be kept under a name without writing over one kept before: the name itself,
    /// or the name with the first free number. Nil when one kept before holds the same data.
    static func freePlace(for data: Data?, named name: String, in folder: URL) -> URL? {
        let first = folder.appendingPathComponent(name)
        var url = first
        var number = 1
        while FileManager.default.fileExists(atPath: url.path) {
            if let data, (try? Data(contentsOf: url)) == data { return nil }
            number += 1
            url = folder.appendingPathComponent("\(first.deletingPathExtension().lastPathComponent)-\(number).\(first.pathExtension)")
        }
        return url
    }
}

/// layout.json and notch.json on the disk: how one is put aside when it cannot be read, and how it is
/// saved over.
@MainActor
enum LayoutDisk {
    /// Files that can be neither read nor put aside now. This run saves nothing over them.
    private static var blocked = Set<URL>()
    /// Files that could not be saved. That is said once and not at every change, until a save works again.
    private static var unsaved = Set<URL>()
    /// What each file holds as far as this run knows: as it was read, or as it was last saved.
    private static var held: [URL: Data] = [:]
    /// When the next word is due. Two at once would cover each other.
    private static var turn = Date.distantPast

    /// The file itself. The layout may be a link to a file elsewhere, such as in a folder that is synced.
    static func target(of url: URL) -> URL {
        var file = url
        for _ in 0..<32 {
            guard let next = try? FileManager.default.destinationOfSymbolicLink(atPath: file.path) else { break }
            file = next.hasPrefix("/") ? URL(fileURLWithPath: next) : file.deletingLastPathComponent().appendingPathComponent(next)
        }
        return file
    }

    /// A file Perch may not open or cannot read is kept beside the new one, never overwritten. A link
    /// stays where it is: the file it leads to is moved, and a new one is written in its place.
    static func setAside(_ url: URL) {
        let file = target(of: url), folder = url.deletingLastPathComponent()
        guard FileManager.default.fileExists(atPath: file.path) else {
            // Nothing there: a first launch, or a link to a place that is not there now, such as a drive
            // that is not connected. The layout behind it is not written over when it comes back.
            let linked = file != url || target(of: folder) != folder
            if linked, !FileManager.default.fileExists(atPath: file.deletingLastPathComponent().path) {
                block(url, url.lastPathComponent + " links to a missing folder")
            }
            return
        }
        let name = url.deletingPathExtension().lastPathComponent + "-unreadable-\(Int(Date().timeIntervalSince1970)).json"
        guard let place = Migrations.freePlace(for: nil, named: name, in: folder),
              (try? FileManager.default.moveItem(at: file, to: place)) != nil else {
            block(url, "Perch cannot open or move " + url.lastPathComponent)
            return
        }
        // Without the ending, which a notice has no room for.
        say(url, "was not read", "Kept: " + place.deletingPathExtension().lastPathComponent)
    }

    private static func block(_ url: URL, _ why: String) {
        blocked.insert(url)
        say(url, "is not saved", why)
    }

    /// A file was read, and would be saved like this without a change.
    static func knows(_ data: Data?, of url: URL) { held[url] = data }

    /// Saves a file, after the copy of what it held (Migrations.keepCopy). Without a change nothing is
    /// written: a file that is synced can hold a newer layout by now, from Perch on another Mac.
    static func save(_ data: Data, to url: URL, copy: String) {
        guard !blocked.contains(url) else { return }
        if held[url] == data, FileManager.default.fileExists(atPath: url.path) { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard Migrations.writeCopy(copy) else { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: target(of: url), options: .atomic)
            unsaved.remove(url)
            held[url] = data
        } catch {
            NSLog("Perch: %@ could not be saved: %@", url.lastPathComponent, error.localizedDescription)
            if unsaved.insert(url).inserted { say(url, "is not saved", "Perch cannot write " + url.lastPathComponent) }
        }
    }

    /// Says what is wrong with the dock or the panel. In a notice, or in a box without the panel that shows
    /// notices. A moment later: at launch the panel is not there yet, and a check says only then that it saves nothing.
    private static func say(_ url: URL, _ what: String, _ why: String) {
        let due = max(Date(timeIntervalSinceNow: 3), turn)
        turn = due.addingTimeInterval(6.5)
        // A timer: an open box would hold up everything else that waits for the main queue.
        _ = Timer.scheduledTimer(withTimeInterval: due.timeIntervalSinceNow, repeats: false) { _ in
            MainActor.assumeIsolated {
                guard LayoutStore.shared.persists, NotchStore.shared.persists else { return }
                let title = (url.lastPathComponent == "notch.json" ? "The notch panel " : "The dock ") + what
                guard !NotchPrefs.shared.enabled else {
                    NoticeCenter.shared.post(.info(symbol: "exclamationmark.triangle.fill", title: title, detail: why), hold: 6)
                    return
                }
                let alert = NSAlert()
                alert.messageText = title
                alert.informativeText = why + "."
                // In front of everything, and without the keyboard: it comes in the middle of a sentence,
                // and Return or Space would answer it before it was read.
                alert.window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
                alert.runModal()
                WindowKeys.shared.answered()
            }
        }
    }
}

// MARK: - Reading saved tiles

/// Reads the fields of one saved thing. A field that holds something else than it should reads as
/// missing.
struct SavedFields<Key: CodingKey> {
    let saved: KeyedDecodingContainer<Key>

    init(_ decoder: Decoder, _ keys: Key.Type) throws { saved = try decoder.container(keyedBy: keys) }

    func read<Value: Decodable>(_ key: Key) -> Value? {
        (try? saved.decodeIfPresent(Value.self, forKey: key)) ?? nil
    }

    /// A list of texts, without the entries that are none.
    func texts(_ key: Key) -> [String]? {
        let list: SavedList<String>? = read(key)
        return list?.entries.compactMap { $0 }
    }
}

/// A saved list. Each entry reads on its own, so one that cannot be read is stepped over and the
/// rest stay.
struct SavedList<Entry: Decodable>: Decodable {
    /// Every entry in its place, nil for one that could not be read.
    let entries: [Entry?]

    init(from decoder: Decoder) throws {
        var list = try decoder.unkeyedContainer()
        var entries: [Entry?] = []
        while !list.isAtEnd {
            let at = list.currentIndex
            let entry = try? list.decode(Entry.self)
            if entry == nil, (try? list.decodeNil()) != true { _ = try? list.decode(Skipped.self) }
            // An entry nothing can read ends the list rather than stopping here for ever.
            if list.currentIndex == at { break }
            entries.append(entry)
        }
        self.entries = entries
    }
}

/// Reads any entry and keeps nothing of it.
private struct Skipped: Decodable {
    init(from decoder: Decoder) throws {}
}

/// A tile as it was saved, every field optional, so a tile from any version of Perch reads.
struct SavedTile: Decodable {
    let id: String?
    let kind: String?
    let size: String?
    let path: String?
    let paths: [String]?
    let label: String?

    private enum Key: CodingKey { case id, kind, size, path, paths, label }

    init(from decoder: Decoder) throws {
        let fields = try SavedFields(decoder, Key.self)
        id = fields.read(.id)
        kind = fields.read(.kind)
        size = fields.read(.size)
        path = fields.read(.path)
        paths = fields.texts(.paths)
        label = fields.read(.label)
    }
}

/// A saved list of tiles.
struct TileList: Decodable {
    /// The tiles as they were saved.
    let saved: [SavedTile]
    /// The tiles as Perch reads them now.
    var tiles: [TileSpec] { Migrations.tiles(saved) }

    init(from decoder: Decoder) throws {
        saved = try SavedList<SavedTile>(from: decoder).entries.compactMap { $0 }
    }
}

/// The tiles of each Space of a saved layout, the rest of it unread.
private struct SavedLayoutTiles: Decodable {
    struct Space: Decodable {
        var tiles: TileList?
    }
    var spaces: [Space]?
}

extension LayoutFile {
    private enum Key: CodingKey { case version, current, spaces, displays }

    /// Reads what can be read. A Space that is none is left out, and the current one stays the same
    /// Space.
    init(from decoder: Decoder) throws {
        let fields = try SavedFields(decoder, Key.self)
        let read = try fields.saved.decode(SavedList<DockSpace>.self, forKey: .spaces).entries
        let place: Int = fields.read(.current) ?? 0
        let leftOut = read.prefix(max(place, 0)).filter { $0 == nil }.count
        self.init(version: fields.read(.version) ?? 1, current: place - leftOut, spaces: read.compactMap { $0 }, displays: fields.read(.displays))
    }
}

extension DockSpace {
    private enum Key: CodingKey { case id, tiles, pinned, look }

    /// A Space without a look gets the usual one. Without tiles and a look it is no Space.
    init(from decoder: Decoder) throws {
        let fields = try SavedFields(decoder, Key.self)
        let list: TileList? = fields.read(.tiles)
        let look: Look? = fields.read(.look)
        guard list != nil || look != nil else {
            throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Not a Space"))
        }
        self.init(id: fields.read(.id) ?? UUID().uuidString, tiles: list?.tiles ?? [], pinned: fields.texts(.pinned) ?? [], look: look ?? Palette.all[0].look)
    }
}

extension Look {
    private enum Key: CodingKey {
        case palette, barHex, barOpacity, blur, tileHex, tileOpacity, accentHex, mono, radius, border, barImage, vivid, barHex2
    }

    /// A value that is missing or cannot be read comes from the palette the look names. The last
    /// three stay out when they are not there: a look saved before they came has none.
    init(from decoder: Decoder) throws {
        let fields = try SavedFields(decoder, Key.self)
        let palette: String = fields.read(.palette) ?? Palette.all[0].name
        let usual = Palette.named(palette).look
        self.init(
            palette: palette, barHex: fields.read(.barHex) ?? usual.barHex, barOpacity: fields.read(.barOpacity) ?? usual.barOpacity,
            blur: fields.read(.blur) ?? usual.blur, tileHex: fields.read(.tileHex) ?? usual.tileHex,
            tileOpacity: fields.read(.tileOpacity) ?? usual.tileOpacity, accentHex: fields.read(.accentHex) ?? usual.accentHex,
            mono: fields.read(.mono) ?? usual.mono, radius: fields.read(.radius) ?? usual.radius, border: fields.read(.border) ?? usual.border,
            barImage: fields.read(.barImage), vivid: fields.read(.vivid), barHex2: fields.read(.barHex2)
        )
    }
}

extension TileSpec {
    /// One tile read on its own, through the legacy table. A list reads through TileList, which
    /// also joins a tile the table made to one already there.
    init(from decoder: Decoder) throws {
        guard let read = Migrations.tile(try SavedTile(from: decoder)) else {
            throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "A tile kind Perch does not have"))
        }
        self = read.spec
    }
}

extension TileKind {
    /// A kind read on its own, through the legacy table.
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let name = try container.decode(String.self)
        guard let read = Migrations.kind(named: name) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "A tile kind Perch does not have: " + name)
        }
        self = read.kind
    }
}

// MARK: - The check

/// "Perch --layout-check" reads a made-up layout.json and notch.json that hold every kind of the
/// legacy table, a kind no Perch ever had and entries that are not tiles at all, and prints PASS or
/// FAIL for each thing a saved layout must survive. It reads them as Perch reads them now, then as
/// if every kind of the table were already gone. A second layout has damaged Spaces and values.
/// Nothing on disk is read or written.
enum LayoutCheck {
    static func run() -> Bool {
        guard CommandLine.arguments.contains("--layout-check") else { return false }
        var failures = 0
        func report(_ ok: Bool, _ title: String, _ detail: String = "") {
            if !ok { failures += 1 }
            print((ok ? "PASS " : "FAIL ") + title + (detail.isEmpty ? "" : " (" + detail + ")"))
        }
        func describe(_ tiles: [TileSpec]) -> String {
            tiles.map { $0.id + " " + $0.kind.rawValue + ":" + $0.size.rawValue + ($0.label.map { " " + $0 } ?? "") }.joined(separator: ", ")
        }
        func ids(_ tiles: [TileSpec]) -> [String] { tiles.map(\.id) }
        let decoder = JSONDecoder()

        print("As Perch reads a saved layout now")
        let layout = try? decoder.decode(LayoutFile.self, from: Data(layoutFixture.utf8))
        report(layout?.spaces.count == 2 && layout?.current == 1 && layout?.displays?["Studio Display"] == "space-1",
               "The layout reads, with both Spaces, the current one and the display's Space")
        let first = layout?.spaces.first?.tiles ?? []
        let second = layout?.spaces.last?.tiles ?? []
        report(!ids(first + second).contains { ["made-up", "no-kind", "bad-kind"].contains($0) },
               "A made-up kind, a tile with no kind and a kind that is not a name are left out", describe(first))
        let kept = ["keep-dot", "keep-app", "odd-size", "keep-trash"]
        report(ids(first).filter { kept.contains($0) } == kept && first.first { $0.id == "keep-app" }?.path == "/System/Applications/Notes.app",
               "The tiles Perch keeps stay, in order, with their paths")
        report(first.first { $0.id == "odd-size" }?.size == TileKind.cpu.defaultSize, "A size Perch does not know becomes the tile's usual size")
        // Each retired name reads as itself while TileKind still has it, else as the table says.
        let retired = ((try? decoder.decode(TileList.self, from: Data(firstTiles.utf8)))?.saved ?? []).filter { Migrations.legacyTiles[$0.kind ?? ""] != nil }
        var wrong: [String] = []
        for entry in retired {
            guard let id = entry.id, let name = entry.kind else { continue }
            let tile = first.first { $0.id == id }
            if TileKind(rawValue: name) != nil {
                if tile?.kind.rawValue != name { wrong.append(id) }
            } else if let becomes = Migrations.legacyTiles[name]?.becomes {
                if !first.contains(where: { $0.kind == becomes }) || tile.map({ $0.kind != becomes }) == true { wrong.append(id) }
            } else if tile != nil {
                wrong.append(id)
            }
        }
        report(!retired.isEmpty && wrong.isEmpty, "Every retired kind reads as itself while Perch has it, else as the table says", wrong.joined(separator: ", "))
        let notch = try? decoder.decode(TileList.self, from: Data(firstTiles.utf8))
        report(notch.map { ids($0.tiles) == ids(first) } ?? false, "The notch panel's tiles read the same way", notch.map { describe($0.tiles) } ?? "unreadable")
        let saved = layout.flatMap { try? JSONEncoder().encode($0) }
        let again = saved.flatMap { try? decoder.decode(LayoutFile.self, from: $0) }
        report(again != nil && again?.spaces.map(\.tiles) == layout?.spaces.map(\.tiles), "Saving the layout and reading it again gives the same tiles")
        report(layout.map { Migrations.changes(Data(layoutFixture.utf8), read: $0) } == true
                && again.map { Migrations.changes(saved ?? Data(), read: $0) } == false,
               "A layout with tiles Perch leaves out is kept as it was, and one Perch saved itself is not")
        let torn = try? decoder.decode(LayoutFile.self, from: Data(tornFixture.utf8))
        let plain = Palette.named("Sky").look
        report(torn.map { $0.spaces.map(\.id) } == ["no-look", "bad-values", "whole"] && torn?.current == 2,
               "Entries that are no Space are left out, and the current Space stays the same one", torn.map { $0.spaces.map(\.id).joined(separator: ", ") } ?? "unreadable")
        report(torn?.spaces.first?.look == Palette.all[0].look && torn?.spaces.first.map { ids($0.tiles) } == ["a"],
               "A Space without a look keeps its tiles and gets the usual look")
        let mended = torn?.spaces.dropFirst().first
        report(mended?.look.barHex == plain.barHex && mended?.look.radius == 12 && mended?.look.vivid == nil && mended?.look.barHex2 == nil,
               "A value of a look that cannot be read comes from its palette, and the others stay")
        report(mended.map { ids($0.tiles) } == ["b", "c"] && mended?.tiles.first?.label == nil && mended?.tiles.last?.paths == ["/System/Applications/Notes.app"],
               "A tile with one value that cannot be read stays, with its other values")
        let lone = try? decoder.decode(TileSpec.self, from: Data(#"{"id": "x", "kind": "teleporter", "size": "compact"}"#.utf8))
        let one = try? decoder.decode(TileSpec.self, from: Data(#"{"id": "y", "kind": "dotClock", "size": "wide"}"#.utf8))
        report(lone == nil && one?.kind == .dotClock && one?.size == .wide, "A tile read on its own goes through the table too")

        print("As if every kind of the table were gone")
        let gone: (String) -> TileKind? = { Migrations.legacyTiles[$0] == nil ? TileKind(rawValue: $0) : nil }
        let spaces = (try? decoder.decode(SavedLayoutTiles.self, from: Data(layoutFixture.utf8)))?.spaces ?? []
        let names = Set(spaces.flatMap { $0.tiles?.saved.compactMap(\.kind) ?? [] })
        let missing = Migrations.legacyTiles.keys.filter { !names.contains($0) }.sorted()
        report(spaces.count == 2 && missing.isEmpty, "The made-up layout holds every kind of the table", missing.joined(separator: ", "))
        let one1 = Migrations.tiles(spaces.first?.tiles?.saved ?? [], known: gone)
        let two = Migrations.tiles(spaces.last?.tiles?.saved ?? [], known: gone)
        report(!(one1 + two).contains { Migrations.legacyTiles[$0.kind.rawValue] != nil }, "No retired kind is left", describe(one1 + two))
        report(ids(one1) == ["keep-dot", "wc-tokyo", "analog", "gpu", "keep-app", "odd-size", "keep-trash"],
               "The first Space keeps its own tiles and gets one tile of each kind the table makes", describe(one1))
        let converter = one1.first { $0.kind == .timeConverter }
        report(converter?.id == "wc-tokyo" && converter?.label == "Asia/Tokyo,Europe/Paris" && converter?.size == .medium,
               "Two world clocks become one Time Converter with both cities", describe(converter.map { [$0] } ?? []))
        let numerals = one1.first { $0.kind == .numeralClock }
        report(numerals?.label == "round" && numerals?.size == .compact, "An analog clock becomes the round Numerals face")
        let monitors = one1.filter { $0.kind == .monitor }
        report(monitors.count == 1 && monitors.first?.size == .wide, "A GPU and a temperature tile become one System Monitor, wide", describe(monitors))
        report(ids(two) == ["keep-monitor", "keep-converter", "keep-numerals", "keep-music"]
                && two.first { $0.id == "keep-converter" }?.label == nil && two.first { $0.id == "keep-numerals" }?.label == nil,
               "Retired tiles join the ones the user placed, even later in the bar, and leave them as they were", describe(two))
        let cities = (try? decoder.decode(TileList.self, from: Data(#"[{"id": "mine", "kind": "timeConverter", "size": "wide", "label": "Europe/London"}, {"id": "wc", "kind": "worldClock", "size": "medium", "label": "America/Chicago"}]"#.utf8)))
            .map { Migrations.tiles($0.saved, known: gone) } ?? []
        report(ids(cities) == ["mine"] && cities.first?.label == "Europe/London,America/Chicago",
               "A world clock adds its city to a converter the user gave cities", describe(cities))
        report((one1 + two).allSatisfy { $0.kind.sizes.contains($0.size) }, "Every tile comes in a size its kind has")
        report(!Migrations.legacyTiles.values.compactMap(\.becomes).contains { Migrations.legacyTiles[$0.rawValue] != nil },
               "Nothing in the table becomes another retired kind")
        let reread = (try? JSONEncoder().encode(one1)).flatMap { try? decoder.decode(TileList.self, from: $0) }?.tiles
        report(reread == one1, "What the table made reads back the same once saved")

        print(failures == 0 ? "All layout checks passed" : String(failures) + " layout checks failed")
        exit(failures == 0 ? 0 : 1)
    }

    private static let look = """
    {"palette": "Dark", "barHex": "#1C1C1C", "barOpacity": 1, "blur": false, "tileHex": "#FFFFFF", "tileOpacity": 0.06,
     "accentHex": "#FFFFFF", "mono": true, "radius": 24, "border": 0.12}
    """

    /// The first Space, and the notch panel: kept tiles, every retired kind, a kind no Perch had, and
    /// entries that are not tiles.
    private static let firstTiles = """
    [
      {"id": "keep-dot", "kind": "dotClock", "size": "medium"},
      {"id": "wc-tokyo", "kind": "worldClock", "size": "medium", "label": "Asia/Tokyo"},
      {"id": "wc-paris", "kind": "worldClock", "size": "medium", "label": "Europe/Paris"},
      {"id": "analog", "kind": "analogClock", "size": "compact"},
      {"id": "gpu", "kind": "gpu", "size": "compact"},
      {"id": "thermal", "kind": "thermal", "size": "medium"},
      {"id": "pet", "kind": "pet", "size": "compact"},
      {"id": "gif", "kind": "gif", "size": "compact", "path": "sticker:cat"},
      {"id": "photo", "kind": "photo", "size": "wide", "path": "/Users/someone/Pictures/beach.jpg", "label": "scallop"},
      {"id": "quote", "kind": "quote", "size": "wide", "label": "Ship it"},
      {"id": "wallpaper", "kind": "wallpaper", "size": "medium"},
      {"id": "habits", "kind": "habits", "size": "medium"},
      {"id": "made-up", "kind": "teleporter", "size": "medium"},
      {"id": "no-kind", "size": "compact"},
      {"id": "bad-kind", "kind": 7, "size": "compact"},
      42, null, "loose words",
      {"id": "keep-app", "kind": "app", "size": "compact", "path": "/System/Applications/Notes.app"},
      {"id": "odd-size", "kind": "cpu", "size": "enormous"},
      {"id": "keep-trash", "kind": "trash", "size": "compact"}
    ]
    """

    /// The second Space: retired tiles beside the kinds they become, placed by the user, some before them.
    private static let secondTiles = """
    [
      {"id": "gpu-2", "kind": "gpu", "size": "medium"},
      {"id": "keep-monitor", "kind": "monitor", "size": "wide"},
      {"id": "wc-chicago", "kind": "worldClock", "size": "medium", "label": "America/Chicago"},
      {"id": "keep-converter", "kind": "timeConverter", "size": "wide"},
      {"id": "analog-2", "kind": "analogClock", "size": "compact"},
      {"id": "keep-numerals", "kind": "numeralClock", "size": "compact"},
      {"id": "wc-nowhere", "kind": "worldClock", "size": "medium", "label": "Not/A_Zone"},
      {"id": "keep-music", "kind": "music", "size": "wide"}
    ]
    """

    /// A layout with a Space without a look, one with values of the wrong kind, two entries that are
    /// no Space, and a whole one, the current Space.
    private static var tornFixture: String {
        """
        {"current": 4, "displays": 7, "spaces": [
          42,
          {"id": "no-look", "tiles": [{"id": "a", "kind": "date", "size": "compact"}]},
          {"id": "bad-values", "pinned": {}, "look": {"palette": "Sky", "barHex": 5, "radius": 12, "vivid": "yes"}, "tiles": [
            {"id": "b", "kind": "music", "size": "wide", "label": 9},
            {"id": "c", "kind": "appGroup", "size": "compact", "paths": [1, "/System/Applications/Notes.app"]}
          ]},
          {"id": "empty"},
          {"id": "whole", "pinned": [], "look": \(look), "tiles": []}
        ]}
        """
    }

    private static var layoutFixture: String {
        """
        {"version": 1, "current": 1, "displays": {"Studio Display": "space-1"}, "spaces": [
          {"id": "space-1", "pinned": [], "look": \(look), "tiles": \(firstTiles)},
          {"id": "space-2", "pinned": [], "look": \(look), "tiles": \(secondTiles)}
        ]}
        """
    }
}


// MARK: - Once, after the trim

// Some features left Perch when it became a productivity app. What they changed outside Perch is
// put back, and what the user set up for a feature that merged into another moves there. It runs
// once at launch, before any feature starts, and reads and writes the saved settings itself, so it
// needs none of the code that went. Each part can run again and changes nothing the second time.
extension Migrations {
    /// Raised when a part is added below. Then every part runs again, not only the new one, so each
    /// must be safe to repeat: the ones that move what the user set up (moveQuickPanel,
    /// moveDrawerApps) mark themselves done.
    static let healVersion = 3
    static let healKey = "migrations.heal"

    /// Puts back and moves everything below, once. Not in the checks and snapshots, which return
    /// before features start.
    @MainActor
    static func healOnce(defaults: UserDefaults = .standard) {
        guard defaults.integer(forKey: healKey) < healVersion else { return }
        healFinderIcons(defaults)
        healSidebarSpacers(defaults, folder: LayoutStore.directory.appendingPathComponent("Spacers", isDirectory: true))
        forgetIconSiteKey()
        moveDrawerApps(defaults)
        healSettings(defaults, directory: LayoutStore.directory)
        defaults.set(healVersion, forKey: healKey)
    }

    /// The parts that only move settings: the launcher's rows, the quick panel's tools, the
    /// scratchpad's key and the saved shortcuts. Nothing outside the defaults and shortcuts.json
    /// in the folder given is read or written.
    static func healSettings(_ defaults: UserDefaults, directory: URL) {
        moveLauncherRow(from: "act.color", to: "feature.tool.color", defaults)
        moveQuickPanel(defaults)
        for move in cleanerToolMoves { moveLauncherRow(from: "feature.tool." + move.from, to: "feature.tool." + move.to, defaults) }
        foldScratchKey(defaults)
        dropRetiredKeys(defaults, shortcuts: directory.appendingPathComponent("shortcuts.json"))
    }

    // MARK: Finder icons

    /// Custom icons are for the dock only now. Every icon Perch wrote into an app or folder for
    /// Finder, the Fur and Clay packs' among them, comes off again, so Finder, Launchpad and Open
    /// panels show the app's or folder's own icon. The dock keeps the icon the user chose. Only the
    /// hidden icon file Perch wrote goes, nothing of the user's. An icon macOS will not let Perch
    /// take off stays on the list, and Finder keeps showing it. So does one on a disk that is not
    /// connected now.
    @MainActor
    static func healFinderIcons(_ defaults: UserDefaults) {
        if defaults.object(forKey: "icons.finder") as? Bool != false { defaults.set(false, forKey: "icons.finder") }
        let written = defaults.stringArray(forKey: "icons.inFinder") ?? []
        guard !written.isEmpty else { return }
        var undone = 0
        var left: [String] = []
        var away = 0
        for path in written {
            // Not there now: a disk or server that is not connected, or an app that was deleted. It
            // stays on the list, so the icon can still come off when it is back.
            guard FileManager.default.fileExists(atPath: path) else {
                left.append(path)
                away += 1
                continue
            }
            // Taken off already: by the user, or by an app update that replaced the app.
            guard hasFinderIcon(path) else { continue }
            if NSWorkspace.shared.setIcon(nil, forFile: path, options: []) || !hasFinderIcon(path) {
                NSWorkspace.shared.noteFileSystemChanged(path)
                undone += 1
            } else {
                left.append(path)
            }
        }
        defaults.set(left, forKey: "icons.inFinder")
        let versions = defaults.dictionary(forKey: "icons.finderVersions") ?? [:]
        defaults.set(versions.filter { left.contains($0.key) }, forKey: "icons.finderVersions")
        NSLog("Perch: %d Finder icons Perch wrote were taken off, %d could not be, %d are not there now.", undone, left.count - away, away)
    }

    /// True when an app or folder has a custom icon in Finder: macOS keeps it in a hidden file
    /// named Icon and a return inside it.
    static func hasFinderIcon(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: (path as NSString).appendingPathComponent("Icon\r"))
    }

    // MARK: Sidebar spacers

    /// The blank-named folders Perch added to Finder's sidebar favorites leave it, and the empty
    /// folders behind them go. A folder with anything in it but Finder's own .DS_Store stays.
    @MainActor
    static func healSidebarSpacers(_ defaults: UserDefaults, folder: URL) {
        if defaults.bool(forKey: "finder.sidebarSpacers") { defaults.set(false, forKey: "finder.sidebarSpacers") }
        let added = defaults.integer(forKey: "finder.spacersAdded")
        guard added > 0 || FileManager.default.fileExists(atPath: folder.path) else { return }
        let removed = SidebarFavorites.remove(inside: folder)
        defaults.set(0, forKey: "finder.spacersAdded")
        let made = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var deleted = 0
        for url in made where url.lastPathComponent.allSatisfy({ $0 == "\u{00A0}" }) && isEmptyFolder(url) {
            if (try? FileManager.default.removeItem(at: url)) != nil { deleted += 1 }
        }
        if isEmptyFolder(folder) { try? FileManager.default.removeItem(at: folder) }
        NSLog("Perch: %d sidebar spacers left Finder's sidebar and %d of their empty folders were deleted.", removed, deleted)
    }

    /// True for a folder that holds nothing, or only the .DS_Store Finder leaves in it.
    static func isEmptyFolder(_ url: URL) -> Bool {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder), isFolder.boolValue,
              let names = try? FileManager.default.contentsOfDirectory(atPath: url.path) else { return false }
        return names.allSatisfy { $0 == ".DS_Store" }
    }

    // MARK: The macOSicons.com key

    /// The macOSicons.com search is gone, and the key the user saved for it leaves the login
    /// Keychain. Spotify's item stays: Up Next still uses it.
    static func forgetIconSiteKey() {
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "dev.perch.Perch.icons",
            kSecAttrAccount as String: "macosicons",
        ]
        if SecItemDelete(item as CFDictionary) == errSecSuccess { NSLog("Perch: the macOSicons.com key was taken out of the Keychain.") }
    }

    // MARK: The drawer's apps

    /// The drawer above the dock is gone. The apps the user put in it become App Group tiles
    /// named Drawer, nine to a group as a group holds, after the apps of the current Space. Only
    /// a list the user changed moves: the drawer's own starting apps were never picked. Read by
    /// key, as the drawer saved them. Marked done, so the groups are made once.
    @MainActor
    static func moveDrawerApps(_ defaults: UserDefaults) {
        let doneKey = "drawer.appsMoved"
        guard !defaults.bool(forKey: doneKey) else { return }
        defaults.set(true, forKey: doneKey)
        // The drawer was on unless switched off, and showed its apps unless that section was taken out.
        let enabled = defaults.object(forKey: "drawer.enabled") as? Bool ?? true
        let sections = defaults.string(forKey: "drawer.sections") ?? "emoji,controls,apps,shortcuts"
        guard enabled, sections.split(separator: ",").contains("apps"),
              let saved = defaults.stringArray(forKey: "drawer.apps") else { return }
        var seen = Set<String>()
        let apps = saved.filter { $0.hasSuffix(".app") && FileManager.default.fileExists(atPath: $0) && seen.insert($0).inserted }
        guard !apps.isEmpty else { return }
        let groups = stride(from: 0, to: apps.count, by: 9).map { TileSpec(.appGroup, paths: Array(apps[$0 ..< min($0 + 9, apps.count)]), label: "Drawer") }
        LayoutStore.shared.update { space in
            let appLike: Set<TileKind> = [.apps, .app, .link, .spacer, .appGroup]
            let utilities: Set<TileKind> = [.activeApps, .downloads, .shelf, .shortcuts, .trash]
            let at = space.tiles.lastIndex { appLike.contains($0.kind) }.map { $0 + 1 }
                ?? space.tiles.firstIndex { utilities.contains($0.kind) }
                ?? space.tiles.count
            space.tiles.insert(contentsOf: groups, at: at)
        }
        NSLog("Perch: %d apps of the drawer moved to %d app groups named Drawer.", apps.count, groups.count)
    }

    // MARK: Apps that macOS copied

    /// On macOS 26 a group took the copy that macOS makes for a drag in place of an app that came from
    /// Active Apps or another group. It gets the app itself back where that is certain (Support.swift).
    @MainActor
    static func healCopiedApps() {
        for tile in LayoutStore.shared.spaces.flatMap(\.tiles) + NotchStore.shared.tiles where tile.paths?.contains(where: LeavingFile.isCopy) == true {
            LayoutStore.shared.edit(tile.id) { tile in
                var seen = Set<String>()
                tile.paths = tile.paths?.map { LeavingFile.original(ofApp: $0) ?? $0 }.filter { seen.insert($0).inserted }
            }
        }
    }

    // MARK: Launcher rows

    /// Moves the launcher's favorite, alias and hot key of a row to the row that took its place.
    /// What the new row has of its own stays, and the old row's alias or hot key is then dropped.
    static func moveLauncherRow(from old: String, to new: String, _ defaults: UserDefaults) {
        var moved: [String] = []
        var dropped: [String] = []
        if let favorites = defaults.stringArray(forKey: "launcher.favorites"), let index = favorites.firstIndex(of: old) {
            var list = favorites
            list[index] = new
            var seen = Set<String>()
            list = list.filter { seen.insert($0).inserted }
            defaults.set(list, forKey: "launcher.favorites")
            moved.append("favorite")
        }
        if var aliases = defaults.dictionary(forKey: "launcher.aliases"), let alias = aliases.removeValue(forKey: old) {
            if aliases[new] == nil {
                aliases[new] = alias
                moved.append("alias")
            } else {
                dropped.append("alias")
            }
            defaults.set(aliases, forKey: "launcher.aliases")
        }
        if var keys = launcherHotkeys(defaults), let combo = keys.removeValue(forKey: old) {
            if keys[new] == nil {
                keys[new] = combo
                moved.append("hot key")
            } else {
                dropped.append("hot key")
            }
            setLauncherHotkeys(keys, defaults)
        }
        if !moved.isEmpty { NSLog("Perch: the launcher's %@ for %@ moved to %@.", moved.joined(separator: ", "), old, new) }
        if !dropped.isEmpty { NSLog("Perch: the launcher's %@ for %@ was dropped, as %@ has its own.", dropped.joined(separator: " and "), old, new) }
    }

    /// The launcher's hot keys by row, as saved. Nil when they cannot be read, so they are left alone.
    private static func launcherHotkeys(_ defaults: UserDefaults) -> [String: Any]? {
        guard let data = defaults.data(forKey: "launcher.hotkeys") else { return [:] }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func setLauncherHotkeys(_ keys: [String: Any], _ defaults: UserDefaults) {
        guard let data = try? JSONSerialization.data(withJSONObject: keys, options: [.sortedKeys]) else { return }
        defaults.set(data, forKey: "launcher.hotkeys")
    }

    // MARK: The quick panel

    /// Every tool the quick panel could show, in its order, as Perch had them before the trim.
    /// With none picked, the panel showed the first eight.
    static let panelTools = [
        "shot", "grab", "color", "colors", "record", "camera", "media", "scratch", "clipboard", "pastePlain", "cleanURL",
        "layout", "launcher", "quick", "ring", "cleanup", "scanEverything", "spaceLens", "appUpdates", "startupItems",
        "cleaner", "uninstaller", "brew", "images", "clean", "processes", "ports", "awake", "mic", "output",
    ]
    /// The panel's tools when the user never picked any.
    static let standardPanelFavorites = "color,grab,shot,scratch,awake,camera,clean,processes"

    /// A tool of the quick panel as a row of the launcher. Nil for a tool that is gone, and for the
    /// launcher itself. The Scratchpad tool stays and opens Tally's compact window, as the scratchpad
    /// did, and Perch Cleaner's tools that went become the ones that took their place.
    static func launcherRow(forTool tool: String) -> String? {
        switch tool {
        case "quick", "ring", "clean", "launcher", "startupItems": return nil
        default: return "feature.tool." + (cleanerToolMoves.first { $0.from == tool }?.to ?? tool)
        }
    }

    /// Perch Cleaner's tools that went, and the tool that took each one's place. Scan Everything,
    /// Space Lens and the panel's Cleaner page become Perch Cleaner, which opens on Cleanup, and the
    /// panel's Homebrew page becomes App Updates. Startup Items has none.
    static let cleanerToolMoves: [(from: String, to: String)] = [
        ("cleaner", "cleanup"), ("scanEverything", "cleanup"), ("spaceLens", "cleanup"), ("brew", "appUpdates"),
    ]

    /// The quick panel (⌃⌘V) and the tool ring showed the same favorite tools. For anyone who had
    /// either key on, or picked the tools themselves (the panel and the ring also opened from the
    /// launcher and the menu bar), those tools join the launcher's favorites in the same order,
    /// after the ones there already. Then both are off, and their keys are given back. Marked done,
    /// so a tool the user later takes out of the launcher's favorites stays out.
    static func moveQuickPanel(_ defaults: UserDefaults) {
        let doneKey = "tools.panelMoved"
        let moved = defaults.bool(forKey: doneKey)
        defaults.set(true, forKey: doneKey)
        let keyOn = defaults.bool(forKey: "tools.quickPanel") || defaults.bool(forKey: "tools.radial")
        let saved = defaults.string(forKey: "tools.favorites")
        if !moved, keyOn || saved != nil {
            let picked = (saved ?? standardPanelFavorites).split(whereSeparator: { $0 == "\n" || $0 == "," })
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { panelTools.contains($0) }
            var favorites = defaults.stringArray(forKey: "launcher.favorites") ?? []
            var added = 0
            // With none picked the panel showed its first eight, which only someone with a key saw.
            let tools = picked.isEmpty ? (keyOn ? Array(panelTools.prefix(8)) : []) : picked
            for tool in tools {
                guard let row = launcherRow(forTool: tool), !favorites.contains(row) else { continue }
                favorites.append(row)
                added += 1
            }
            if added > 0 {
                defaults.set(favorites, forKey: "launcher.favorites")
                NSLog("Perch: %d tools of the quick panel joined the launcher's favorites.", added)
            }
        }
        for key in ["tools.quickPanel", "tools.radial"] where defaults.bool(forKey: key) { defaults.set(false, forKey: key) }
        editToolKeys(defaults) { keys, cleared in
            for id in ["quickPanel", "radial"] {
                keys[id] = nil
                cleared.removeAll { $0 == id }
            }
        }
    }

    // MARK: The scratchpad's key

    /// The scratchpad's key as Perch set it when the user never changed it: ⌃⌥⌘N.
    static let standardScratchKey: [String: Any] = ["code": kVK_ANSI_N, "mods": controlKey | optionKey | cmdKey]

    /// The scratchpad's key becomes Tally's. Anyone who had it on, and Tally's key off, gets Tally's
    /// key on the keys the scratchpad had. The same keys then open Tally's full window, where the
    /// pads are sheets now; the compact window has no key of its own. Tally itself stays as the
    /// user left it.
    static func foldScratchKey(_ defaults: UserDefaults) {
        let on = defaults.bool(forKey: "tools.scratchKey")
        editToolKeys(defaults) { keys, cleared in
            let combo: Any? = keys["scratch"] ?? (cleared.contains("scratch") ? nil : standardScratchKey)
            if on, !defaults.bool(forKey: "tools.tallyKey"), let combo {
                keys["tally"] = combo
                cleared.removeAll { $0 == "tally" }
                defaults.set(true, forKey: "tools.tallyKey")
                NSLog("Perch: the scratchpad's key now opens the calculator.")
            }
            keys["scratch"] = nil
            cleared.removeAll { $0 == "scratch" }
        }
        if on { defaults.set(false, forKey: "tools.scratchKey") }
    }

    /// Changes the saved keys of the tools, and writes them back only when something changed.
    /// Keys that cannot be read count as none, as they do for the tools themselves (ToolPrefs.swift).
    private static func editToolKeys(_ defaults: UserDefaults, _ change: (inout [String: Any], inout [String]) -> Void) {
        let saved = defaults.data(forKey: "tools.keys").flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] } ?? [:]
        var keys = saved["keys"] as? [String: Any] ?? [:]
        var cleared = saved["cleared"] as? [String] ?? []
        let before = try? JSONSerialization.data(withJSONObject: ["keys": keys, "cleared": cleared], options: [.sortedKeys])
        change(&keys, &cleared)
        guard let after = try? JSONSerialization.data(withJSONObject: ["keys": keys, "cleared": cleared], options: [.sortedKeys]), after != before else { return }
        defaults.set(after, forKey: "tools.keys")
    }

    // MARK: Keys of features that are gone

    /// Launcher rows that are gone. Pick Color's row moved to the Pick a Color tool first. Cat Mode
    /// was listed twice: as a Perch feature and as a quick command.
    static let retiredLauncherRows: Set<String> = [
        "act.color", "act.confetti", "feature.tweak.catMode", "cmd.tweak.catMode", "feature.tool.clean", "feature.tool.quick", "feature.tool.ring",
        "page.snippets", "feature.glow", "feature.lyrics.toggle", "feature.lyrics.earlier", "feature.lyrics.later",
        "feature.tool.startupItems",
    ]
    /// Perch features a saved shortcut could start that are gone. Wallpaper Studio, the drawer, the
    /// opening animation and the stickers never had a shortcut or a launcher row.
    static let retiredFeatures: Set<String> = ["tweak.catMode", "glow", "lyrics.toggle", "lyrics.earlier", "lyrics.later"]
    /// Quick commands a saved shortcut could run that are gone. Cat Mode was one too.
    static let retiredCommands: Set<String> = ["tweak.catMode"]

    /// The launcher's hot keys and the custom shortcuts of features and quick commands that are
    /// gone are taken away, so no key is held for something that is not there.
    static func dropRetiredKeys(_ defaults: UserDefaults, shortcuts file: URL) {
        if var keys = launcherHotkeys(defaults) {
            let gone = keys.keys.filter { retiredLauncherRows.contains($0) }
            if !gone.isEmpty {
                for id in gone { keys[id] = nil }
                setLauncherHotkeys(keys, defaults)
                NSLog("Perch: the launcher's hot keys for %@ were taken away.", gone.sorted().joined(separator: ", "))
            }
        }
        guard let data = try? Data(contentsOf: file),
              let bindings = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return }
        let kept = bindings.filter { binding in
            guard let action = binding["action"] as? [String: Any], let value = action["value"] as? String else { return true }
            switch action["kind"] as? String {
            case "feature": return !retiredFeatures.contains(value)
            case "command": return !retiredCommands.contains(value)
            default: return true
            }
        }
        guard kept.count < bindings.count,
              let out = try? JSONSerialization.data(withJSONObject: kept, options: [.prettyPrinted, .sortedKeys]),
              (try? out.write(to: file, options: .atomic)) != nil else { return }
        // A script in this file runs when its keys are pressed. Only the user may change it.
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        NSLog("Perch: %d shortcuts of features that are gone were taken away.", bindings.count - kept.count)
    }
}

/// Finder's sidebar favorites, through the old LaunchServices list that is only looked up by name.
@MainActor
private enum SidebarFavorites {
    private typealias Create = @convention(c) (CFAllocator?, CFString, CFTypeRef?) -> Unmanaged<CFTypeRef>?
    private typealias Snapshot = @convention(c) (CFTypeRef, UnsafeMutablePointer<UInt32>?) -> Unmanaged<CFArray>?
    private typealias Resolve = @convention(c) (CFTypeRef, UInt32, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFURL>?
    private typealias Remove = @convention(c) (CFTypeRef, CFTypeRef) -> Int32

    private static let handle = dlopen("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/LaunchServices", RTLD_NOW)

    private static func symbol<T>(_ name: String, _ type: T.Type) -> T? {
        guard let handle, let found = dlsym(handle, name) else { return nil }
        return unsafeBitCast(found, to: type)
    }

    /// Takes every favorite that is inside a folder out of the sidebar, and says how many.
    static func remove(inside folder: URL) -> Int {
        guard let handle, let create = symbol("LSSharedFileListCreate", Create.self), let kind = dlsym(handle, "kLSSharedFileListFavoriteItems"),
              let snapshot = symbol("LSSharedFileListCopySnapshot", Snapshot.self), let resolve = symbol("LSSharedFileListItemCopyResolvedURL", Resolve.self),
              let remove = symbol("LSSharedFileListItemRemove", Remove.self) else { return 0 }
        let name = UnsafeRawPointer(kind).load(as: CFString.self)
        guard let list = create(nil, name, nil)?.takeRetainedValue(), let items = snapshot(list, nil)?.takeRetainedValue() as? [CFTypeRef] else { return 0 }
        let inside = folder.standardizedFileURL.path
        var removed = 0
        for item in items {
            guard let url = resolve(item, 0x3, nil)?.takeRetainedValue() as URL? else { continue }
            let path = url.standardizedFileURL.path
            guard path == inside || path.hasPrefix(inside + "/") else { continue }
            if remove(list, item) == 0 { removed += 1 }
        }
        return removed
    }
}
