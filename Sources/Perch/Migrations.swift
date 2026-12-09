import Foundation

// Saved layouts outlive the tiles in them. layout.json and notch.json read through here: a tile of
// a kind Perch no longer has becomes the kept tile nearest to it or is left out, and a kind no
// Perch ever had is left out. One tile never costs the rest of a layout.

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
        // The world clock's city becomes the converter's first city.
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
    /// the table made. A world clock adds its city to that converter, up to three cities.
    static func tiles(_ saved: [SavedTile], known: (String) -> TileKind? = { TileKind(rawValue: $0) }) -> [TileSpec] {
        let read = saved.compactMap { tile($0, known: known) }
        var tiles = read.map { $0.spec }
        var joined = Set<Int>()
        for (index, entry) in read.enumerated() where entry.legacy {
            let kind = entry.spec.kind
            guard let host = read.firstIndex(where: { !$0.legacy && $0.spec.kind == kind }) ?? read.firstIndex(where: { $0.spec.kind == kind }),
                  host != index else { continue }
            joined.insert(index)
            if kind == .timeConverter, let city = entry.spec.label {
                var cities = (tiles[host].label ?? "").split(separator: ",").map(String.init)
                if cities.count < 3, !cities.contains(city) { cities.append(city) }
                tiles[host].label = cities.joined(separator: ",")
            }
        }
        return tiles.indices.filter { !joined.contains($0) }.map { tiles[$0] }
    }

    /// True when a saved layout.json holds a tile that becomes another kind or is left out.
    static func changes(layout data: Data) -> Bool {
        let read = try? JSONDecoder().decode(SavedLayoutTiles.self, from: data)
        return read?.spaces?.contains { $0.tiles?.changed ?? false } ?? false
    }

    /// Keeps a saved file as it was, once, beside the one Perch writes from now on, so the tiles the
    /// table changed or left out can still be found. Written a moment later, as the app rows are in
    /// Layout.swift: a snapshot run says only after launch that nothing may be saved.
    @MainActor
    static func keepCopy(of data: Data, as name: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            MainActor.assumeIsolated {
                guard LayoutStore.shared.persists, NotchStore.shared.persists else { return }
                let url = LayoutStore.directory.appendingPathComponent(name)
                guard !FileManager.default.fileExists(atPath: url.path) else { return }
                try? data.write(to: url, options: .atomic)
            }
        }
    }
}

// MARK: - Reading saved tiles

/// A tile as it was saved, every field optional, so a tile from any version of Perch reads.
struct SavedTile: Decodable {
    var id: String?
    var kind: String?
    var size: String?
    var path: String?
    var paths: [String]?
    var label: String?
}

/// A saved list of tiles. Each entry reads on its own, so one that is not a tile is stepped over
/// and the rest stay.
struct TileList: Decodable {
    /// The tiles as they were saved.
    let saved: [SavedTile]
    /// The tiles as Perch reads them now.
    var tiles: [TileSpec] { Migrations.tiles(saved) }
    /// True when a tile became another kind or was left out as it was read.
    var changed: Bool {
        saved.contains { tile in tile.kind.flatMap { Migrations.kind(named: $0) }?.legacy ?? true }
    }

    init(from decoder: Decoder) throws {
        var list = try decoder.unkeyedContainer()
        var saved: [SavedTile] = []
        while !list.isAtEnd {
            let at = list.currentIndex
            if let tile = try? list.decode(SavedTile.self) {
                saved.append(tile)
            } else if (try? list.decodeNil()) != true {
                _ = try? list.decode(Skipped.self)
            }
            // An entry nothing can read ends the list rather than stopping here for ever.
            if list.currentIndex == at { break }
        }
        self.saved = saved
    }
}

/// Reads any entry and keeps nothing of it.
private struct Skipped: Decodable {
    init(from decoder: Decoder) throws {}
}

/// A Space as it was saved. Its tiles read through the legacy table.
private struct SavedSpace: Decodable {
    var id: String?
    var tiles: TileList?
    var pinned: [String]?
    var look: Look
}

/// The tiles of each Space of a saved layout, the rest of it unread.
private struct SavedLayoutTiles: Decodable {
    struct Space: Decodable {
        var tiles: TileList?
    }
    var spaces: [Space]?
}

extension DockSpace {
    init(from decoder: Decoder) throws {
        let saved = try SavedSpace(from: decoder)
        self.init(id: saved.id ?? UUID().uuidString, tiles: saved.tiles?.tiles ?? [], pinned: saved.pinned ?? [], look: saved.look)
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
/// if every kind of the table were already gone. Nothing on disk is read or written.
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
                && two.first { $0.id == "keep-converter" }?.label == "America/Chicago" && two.first { $0.id == "keep-numerals" }?.label == nil,
               "Retired tiles join the ones the user placed, even later in the bar: only the converter takes a city", describe(two))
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

    private static var layoutFixture: String {
        """
        {"version": 1, "current": 1, "displays": {"Studio Display": "space-1"}, "spaces": [
          {"id": "space-1", "pinned": [], "look": \(look), "tiles": \(firstTiles)},
          {"id": "space-2", "pinned": [], "look": \(look), "tiles": \(secondTiles)}
        ]}
        """
    }
}
