import AppKit
import SwiftUI

// The dock's contents as data: tiles in order, grouped into Spaces, each Space with its own look.
// Saved as JSON in Application Support, so a later module (a notch panel, a launcher) can read
// the same file.

enum TileSize: String, Codable, CaseIterable, Identifiable {
    case compact, medium, wide
    var id: String { rawValue }

    var title: String {
        switch self {
        case .compact: return "Compact"
        case .medium: return "Medium"
        case .wide: return "Wide"
        }
    }

    var short: String {
        switch self {
        case .compact: return "S"
        case .medium: return "M"
        case .wide: return "L"
        }
    }

    /// Width in tile heights. Every tile is one height tall; only the width changes.
    var units: CGFloat {
        switch self {
        case .compact: return 1
        case .medium: return 2.3
        case .wide: return 4.2
        }
    }
}

enum TileCategory: String, CaseIterable, Identifiable {
    case clock, calendar, system, music, focus, weather, apps
    var id: String { rawValue }

    var title: String {
        switch self {
        case .clock: return "Clock"
        case .calendar: return "Calendar"
        case .system: return "System"
        case .music: return "Music"
        case .focus: return "Focus"
        case .weather: return "Weather"
        case .apps: return "Apps & Folders"
        }
    }

    var symbol: String {
        switch self {
        case .clock: return "clock"
        case .calendar: return "calendar"
        case .system: return "cpu"
        case .music: return "music.note"
        case .focus: return "moon"
        case .weather: return "cloud.sun"
        case .apps: return "square.grid.2x2"
        }
    }
}

/// A kind leaves this list only once Migrations.legacyTiles says what a saved tile of it becomes.
enum TileKind: String, Codable, CaseIterable, Identifiable {
    case dotClock, digitalClock, numeralClock, timeConverter
    case date, monthGrid, daysLeft, daylight, events
    case monitor, cpu, ram, network, disk, battery, topMemory, topCPU
    case music, pomodoro, sounds, weather
    case toggles, screenTime, listening, focus, tally
    case apps, app, link, spacer, activeApps, appGroup, folder, downloads, shelf, shortcuts, trash

    var id: String { rawValue }

    private var info: (title: String, blurb: String, category: TileCategory, sizes: [TileSize]) {
        switch self {
        case .dotClock: return ("Dot Clock", "The time on an LED dot matrix.", .clock, [.medium, .wide])
        case .digitalClock: return ("Digital Clock", "Plain numerals, 12 or 24 hour.", .clock, [.compact, .medium])
        case .numeralClock: return ("Numerals", "Four big numerals and broad hands, round or square.", .clock, [.compact])
        case .timeConverter: return ("Time Converter", "Your time in other cities, picked on a globe. Drag across it to try another time.", .clock, [.medium, .wide])
        case .date: return ("Date", "Weekday and day number.", .calendar, [.compact, .medium])
        case .monthGrid: return ("Month", "This month as a grid, today lit.", .calendar, [.compact, .medium])
        case .daysLeft: return ("Days Left", "One dot per day of the month or year.", .calendar, [.compact, .medium, .wide])
        case .daylight: return ("Daylight", "How much of your day or workday is done or left.", .calendar, [.compact, .medium, .wide])
        case .events: return ("Next Events", "The next events from Calendar.", .calendar, [.medium, .wide])
        case .monitor: return ("System Monitor", "CPU, GPU, memory, temperature and fan on one panel.", .system, [.wide])
        case .cpu: return ("CPU", "Processor load with a live graph.", .system, [.compact, .medium, .wide])
        case .ram: return ("Memory", "Memory in use.", .system, [.compact, .medium])
        case .network: return ("Network", "Download and upload speed.", .system, [.compact, .medium])
        case .disk: return ("Disk", "Free space on the startup disk.", .system, [.compact, .medium])
        case .battery: return ("Battery", "Charge level and charging state.", .system, [.compact, .medium])
        case .topMemory: return ("Memory by App", "The three apps using the most memory.", .system, [.medium])
        case .topCPU: return ("CPU by App", "The three apps using the most processor time.", .system, [.medium])
        case .music: return ("Now Playing", "Spotify and Music: artwork, progress and controls.", .music, [.compact, .medium, .wide])
        case .pomodoro: return ("Pomodoro", "Focus and break timer with a daily count.", .focus, [.medium, .wide])
        case .focus: return ("Focus", "One switch locks in for a set time and keeps chosen apps and sites away.", .focus, [.medium, .wide])
        case .sounds: return ("Background Sound", "Rain, waves, fire or wind, made as it plays.", .focus, [.medium])
        case .toggles: return ("Quick Toggles", "Round switches: Focus, dark mode, keep awake, desktop icons, microphone, brightness, volume, lock screen, Wi-Fi.", .system, [.medium, .wide])
        case .screenTime: return ("Screen Time", "The apps you had in front today, as bars.", .system, [.medium, .wide])
        case .tally: return ("Calculator", "The total of a sheet, or its last lines with their answers.", .system, [.compact, .medium, .wide])
        case .listening: return ("Listening", "This week's top artists and tracks, and the time you listened.", .music, [.medium, .wide])
        case .weather: return ("Weather", "Conditions now and for the next hours.", .weather, [.compact, .medium, .wide])
        case .apps: return ("App Row", "The row of apps of layouts saved before Perch 0.6.", .apps, [.compact])
        case .app: return ("App", "One app, placed anywhere in the bar.", .apps, [.compact])
        case .link: return ("Link", "A web address that opens with one click.", .apps, [.compact])
        case .spacer: return ("Spacer", "A gap between tiles, in three widths, with or without a line.", .apps, [.compact, .medium, .wide])
        case .activeApps: return ("Active Apps", "Open apps that are not in the dock, in one tile.", .apps, [.compact])
        case .appGroup: return ("App Group", "Up to nine apps behind one tile.", .apps, [.compact])
        case .folder: return ("Folder", "A Finder folder with thumbnails.", .apps, [.compact])
        case .downloads: return ("Downloads", "The Downloads folder, newest first.", .apps, [.compact])
        case .shelf: return ("File Shelf", "Park files here and drag them out later.", .apps, [.compact])
        case .shortcuts: return ("Shortcuts", "A menu of your chosen shortcuts.", .apps, [.compact])
        case .trash: return ("Trash", "Drop files to trash them. Click to open.", .apps, [.compact])
        }
    }

    var title: String { info.title }
    var blurb: String { info.blurb }
    var category: TileCategory { info.category }
    var sizes: [TileSize] { info.sizes }
    var defaultSize: TileSize { sizes.contains(.medium) ? .medium : sizes[0] }

    /// Kinds that keep the system sampler running while they are in the dock.
    static let stats: Set<TileKind> = [.monitor, .cpu, .ram, .network, .disk, .battery, .topMemory, .topCPU]
    /// Kinds that may appear once per Space.
    static let single: Set<TileKind> = [.apps, .activeApps, .downloads, .shelf, .shortcuts, .trash]
    /// Apps and the gaps between them. They are added and arranged in Settings, Apps, not in the
    /// widget library.
    static let appsAndGaps: Set<TileKind> = [.app, .spacer]
    /// The kinds the widget library offers. The old row of pinned apps is only read from saved files.
    static let library: [TileKind] = allCases.filter { !appsAndGaps.contains($0) && $0 != .apps }
}

/// One tile. A saved tile reads through Migrations.swift, so a kind Perch no longer has never
/// costs the rest of the layout.
struct TileSpec: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var kind: TileKind
    var size: TileSize
    /// The folder of a folder tile.
    var path: String?
    /// The apps of an app group.
    var paths: [String]?
    /// A name or a setting of the tile: the cities of a time converter, the name of a group.
    var label: String?

    init(_ kind: TileKind, _ size: TileSize? = nil, path: String? = nil, paths: [String]? = nil, label: String? = nil) {
        self.kind = kind
        self.size = size ?? kind.defaultSize
        self.path = path
        self.paths = paths
        self.label = label
    }
}

/// The colors and materials of one Space.
struct Look: Codable, Equatable {
    var palette: String
    var barHex: String
    var barOpacity: Double
    var blur: Bool
    var tileHex: String
    var tileOpacity: Double
    var accentHex: String
    /// True draws every gauge in the accent color; false gives each measurement its own color.
    var mono: Bool
    var radius: Double
    var border: Double
    /// The picture a layout once put in the bar, by file name. The bar shows no picture now; the
    /// name stays so a re-save drops nothing the user set, and the picture stays in Perch's folder.
    var barImage: String?
    /// True for a look that wears its colors. Without it the bar, the tiles and the accent are
    /// drawn as greys, as in every look saved before the colors came.
    var vivid: Bool?
    /// The color at the foot of the bar, when it runs from one color to another.
    var barHex2: String?
}

struct Palette: Identifiable {
    let look: Look
    var id: String { look.palette }
    var name: String { look.palette }

    private init(_ name: String, bar: String, _ barOpacity: Double, blur: Bool = false, tile: String, _ tileOpacity: Double,
                 accent: String, mono: Bool, radius: Double = 24, border: Double = 0.12) {
        look = Look(palette: name, barHex: bar, barOpacity: barOpacity, blur: blur, tileHex: tile, tileOpacity: tileOpacity,
                    accentHex: accent, mono: mono, radius: radius, border: border)
    }

    /// A look in color: the bar from one color to a deeper one, and an accent for every gauge.
    private init(_ name: String, _ top: String, _ foot: String, tile: String, _ tileOpacity: Double, accent: String, border: Double) {
        look = Look(palette: name, barHex: top, barOpacity: 1, blur: false, tileHex: tile, tileOpacity: tileOpacity,
                    accentHex: accent, mono: true, radius: 24, border: border, vivid: true, barHex2: foot)
    }

    /// The film's two looks come first and stay the defaults. Dark is the film, softened: a solid
    /// graphite bar, rounded panes of white at 6% with hairline edges, white ink. Light is its
    /// light theme: the warm light ground with black ink. After them the looks in color: six
    /// bright ones with black ink, then four deep ones with white ink. All are solid, without blur.
    static let all: [Palette] = [
        Palette("Dark", bar: "#1C1C1C", 1, tile: "#FFFFFF", 0.06, accent: "#FFFFFF", mono: true, radius: 24, border: 0.12),
        Palette("Light", bar: "#F4F3EF", 1, tile: "#000000", 0.05, accent: "#000000", mono: true, radius: 24, border: 0.12),
        Palette("Sky", "#D3E9FC", "#B4D6F7", tile: "#FFFFFF", 0.55, accent: "#0A5CC9", border: 0.1),
        Palette("Blossom", "#FCD9E5", "#F7BDD2", tile: "#FFFFFF", 0.55, accent: "#B5124F", border: 0.1),
        Palette("Mint", "#D3F3E3", "#B0E5CB", tile: "#FFFFFF", 0.55, accent: "#08693F", border: 0.1),
        Palette("Butter", "#FDEFBE", "#F9DF8C", tile: "#FFFFFF", 0.55, accent: "#8A4B00", border: 0.1),
        Palette("Lilac", "#E7DDFC", "#CFBFF6", tile: "#FFFFFF", 0.55, accent: "#5630BD", border: 0.1),
        Palette("Tangerine", "#FFDCC2", "#FFBE92", tile: "#FFFFFF", 0.55, accent: "#A33606", border: 0.1),
        Palette("Plum", "#6B2450", "#4B173A", tile: "#16040F", 0.36, accent: "#FF9BCF", border: 0.16),
        Palette("Ocean", "#15598C", "#0D3E66", tile: "#031626", 0.36, accent: "#7FD6FF", border: 0.16),
        Palette("Forest", "#22664B", "#164733", tile: "#04160E", 0.36, accent: "#93EFB8", border: 0.16),
        Palette("Ember", "#96371F", "#6E2414", tile: "#210803", 0.36, accent: "#FFC683", border: 0.16),
    ]

    /// A palette by name. Names of the palettes of earlier versions find the nearest of the two.
    static func named(_ name: String) -> Palette {
        if let palette = all.first(where: { $0.name == name }) { return palette }
        let light = ["Ice", "Vellum", "Mint Chrome", "Bubblegum", "Sunset"]
        return light.contains(name) ? all[1] : all[0]
    }

    /// A look built from a picture, in greys only: a dark bar as light as the picture is overall,
    /// tiles of white at a low opacity, and a light grey accent. No hue reaches the bar, the tiles
    /// or the accent, whatever the picture is.
    static func matching(_ image: NSImage) -> Look? {
        let side = 24
        guard
            let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
            let context = CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return nil }
        context.interpolationQuality = .medium
        context.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        var sum = (r: 0.0, g: 0.0, b: 0.0)
        var vivid = (r: 0.5, g: 0.8, b: 1.0)
        var best = -1.0
        for index in 0..<(side * side) {
            let r = Double(pixels[index * 4]) / 255
            let g = Double(pixels[index * 4 + 1]) / 255
            let b = Double(pixels[index * 4 + 2]) / 255
            sum.r += r; sum.g += g; sum.b += b
            let high = max(r, g, b)
            let score = (high - min(r, g, b)) * (0.4 + high)
            if score > best {
                best = score
                vivid = (r, g, b)
            }
        }
        let count = Double(side * side)
        func hex(_ r: Double, _ g: Double, _ b: Double) -> String {
            String(format: "#%02X%02X%02X", Int((min(max(r, 0), 1) * 255).rounded()), Int((min(max(g, 0), 1) * 255).rounded()), Int((min(max(b, 0), 1) * 255).rounded()))
        }
        func level(_ r: Double, _ g: Double, _ b: Double) -> Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }
        let mean = level(sum.r / count, sum.g / count, sum.b / count)
        // The bar: a dark grey, from graphite for a dark picture to a deep grey for a bright one.
        let bar = 0.09 + min(mean * 0.2, 0.09)
        // The accent: the brightness of the picture's most vivid color, lifted to a light grey.
        let accent = min(max(level(vivid.r, vivid.g, vivid.b) + 0.45, 0.8), 1)
        return Look(
            palette: "Wallpaper",
            barHex: hex(bar, bar, bar), barOpacity: 1, blur: false,
            tileHex: "#FFFFFF", tileOpacity: 0.06,
            accentHex: hex(accent, accent, accent), mono: true, radius: 24, border: 0.12
        )
    }
}

extension Palette {
    /// A look in the hue of a picture: a deep one with white ink, or a bright one with black ink.
    /// A picture without color of its own gives a bar that is nearly grey.
    static func tinted(_ image: NSImage, bright: Bool) -> Look? {
        let side = 24
        guard
            let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
            let context = CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return nil }
        context.interpolationQuality = .medium
        context.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        // The hue most of the picture's color is in. An average of all of them could be one that is
        // not in the picture at all, such as green for a blue sky over orange sand.
        let bins = 24
        var weights = [Double](repeating: 0, count: bins), xs = weights, ys = weights
        var strength = 0.0
        for index in 0..<(side * side) {
            let color = NSColor(
                srgbRed: CGFloat(pixels[index * 4]) / 255, green: CGFloat(pixels[index * 4 + 1]) / 255,
                blue: CGFloat(pixels[index * 4 + 2]) / 255, alpha: 1
            )
            let weight = Double(color.saturationComponent * color.brightnessComponent)
            let angle = Double(color.hueComponent) * 2 * .pi
            let bin = min(Int(color.hueComponent * CGFloat(bins)), bins - 1)
            weights[bin] += weight
            xs[bin] += cos(angle) * weight
            ys[bin] += sin(angle) * weight
            strength += weight
        }
        func around(_ values: [Double], _ bin: Int) -> Double { values[(bin + bins - 1) % bins] + values[bin] + values[(bin + 1) % bins] }
        let main = (0..<bins).max { around(weights, $0) < around(weights, $1) } ?? 0
        let turn = atan2(around(ys, main), around(xs, main)) / (2 * .pi)
        let hue = CGFloat(turn < 0 ? turn + 1 : turn)
        let share = CGFloat(min(strength / Double(side * side) * 2.2, 1))
        // Without color to darken it, a deep bar would be a middle grey, so it goes darker instead.
        let pale = 1 - share
        func hex(_ saturation: CGFloat, _ brightness: CGFloat) -> String {
            let color = NSColor(colorSpace: .sRGB, hue: hue, saturation: saturation * share, brightness: brightness, alpha: 1)
            return Color(nsColor: color).hexString
        }
        return Look(
            palette: bright ? "Wallpaper Bright" : "Wallpaper Deep",
            barHex: bright ? hex(0.18, 0.99) : hex(0.66, 0.36 - 0.1 * pale), barOpacity: 1, blur: false,
            tileHex: bright ? "#FFFFFF" : hex(0.8, 0.08), tileOpacity: bright ? 0.55 : 0.36,
            accentHex: bright ? hex(0.9, 0.42) : hex(0.38, 1), mono: true, radius: 24, border: bright ? 0.1 : 0.16,
            vivid: true, barHex2: bright ? hex(0.3, 0.96) : hex(0.7, 0.26 - 0.08 * pale)
        )
    }
}

struct DockSpace: Codable, Identifiable {
    var id: String = UUID().uuidString
    var tiles: [TileSpec]
    /// App bundle paths and spacer markers of the pinned-apps row, in order.
    var pinned: [String]
    var look: Look
}

/// A ready-made set of tiles and colors.
struct Preset: Identifiable {
    let name: String
    let categories: [TileCategory]
    let palette: String
    let tiles: [TileSpec]
    var id: String { name }

    /// One line that lists what the preset holds.
    var summary: String {
        tiles.filter { $0.kind != .apps && $0.kind != .trash }.map { $0.kind.title }.joined(separator: " · ")
    }

    private static let tail: [TileSpec] = [TileSpec(.activeApps), TileSpec(.downloads), TileSpec(.trash)]

    static let all: [Preset] = [
        Preset(name: "Control Room", categories: [.system, .clock], palette: "Dark",
               tiles: [TileSpec(.dotClock), TileSpec(.monitor), TileSpec(.network)] + tail),
        Preset(name: "Activity", categories: [.system, .clock], palette: "Dark",
               tiles: [TileSpec(.dotClock, .wide), TileSpec(.cpu), TileSpec(.ram), TileSpec(.topCPU)] + tail),
        Preset(name: "Deep Work", categories: [.focus, .calendar], palette: "Dark",
               tiles: [TileSpec(.digitalClock), TileSpec(.pomodoro, .wide), TileSpec(.events, .wide)] + tail),
        Preset(name: "Daybreak", categories: [.weather, .calendar, .music], palette: "Light",
               tiles: [TileSpec(.weather, .wide), TileSpec(.date, .compact), TileSpec(.monthGrid), TileSpec(.music)] + tail),
        Preset(name: "Listening Room", categories: [.music, .clock], palette: "Dark",
               tiles: [TileSpec(.numeralClock, label: "round"), TileSpec(.music, .wide), TileSpec(.daysLeft)] + tail),
        Preset(name: "Millennium", categories: [.clock, .system, .music], palette: "Light",
               tiles: [TileSpec(.digitalClock), TileSpec(.date, .compact), TileSpec(.cpu, .compact), TileSpec(.ram, .compact),
                       TileSpec(.battery, .compact), TileSpec(.music)] + tail),
        Preset(name: "Thermals", categories: [.system], palette: "Dark",
               tiles: [TileSpec(.dotClock), TileSpec(.monitor), TileSpec(.topCPU), TileSpec(.disk)] + tail),
        Preset(name: "Countdown", categories: [.calendar, .focus], palette: "Dark",
               tiles: [TileSpec(.daysLeft, .wide), TileSpec(.daylight), TileSpec(.date), TileSpec(.pomodoro)] + tail),
        Preset(name: "World Desk", categories: [.clock, .weather, .calendar], palette: "Sky",
               tiles: [TileSpec(.timeConverter, .wide), TileSpec(.weather), TileSpec(.date, .compact)] + tail),
        Preset(name: "Garden Party", categories: [.music, .weather, .calendar], palette: "Blossom",
               tiles: [TileSpec(.date, .compact), TileSpec(.weather), TileSpec(.music, .wide)] + tail),
        Preset(name: "Night Swim", categories: [.system, .music], palette: "Ocean",
               tiles: [TileSpec(.digitalClock), TileSpec(.cpu), TileSpec(.ram), TileSpec(.music)] + tail),
        Preset(name: "Bare Minimum", categories: [.clock], palette: "Dark",
               tiles: [TileSpec(.dotClock), TileSpec(.activeApps), TileSpec(.trash)]),
    ]
}

struct LayoutFile: Codable {
    var version = 1
    var current: Int
    var spaces: [DockSpace]
    /// The Space each display other than the main one shows: display name to Space id.
    var displays: [String: String]?
}

@MainActor
final class LayoutStore: ObservableObject {
    static let shared = LayoutStore()

    @Published private(set) var spaces: [DockSpace]
    @Published private(set) var current: Int
    /// The Space each display other than the main one shows.
    @Published private(set) var displays: [String: String] = [:]
    /// Displays that are connected now and have a dock, so the tiles of their Spaces get data.
    private var liveDisplays = Set<String>()
    /// The Space as it was before the last preset, for one step of undo.
    @Published private(set) var beforePreset: DockSpace?
    /// True while the widget library is open, so its previews get live data.
    @Published var previewing = false
    /// Colors taken from the artwork of the playing track. Never saved.
    @Published var songLook: Look?
    /// False in snapshot runs, so trying a layout there never changes the saved one.
    var persists = true
    private var saveWork: DispatchWorkItem?

    nonisolated static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support")
        return base.appendingPathComponent("Perch", isDirectory: true)
    }

    private static var fileURL: URL { directory.appendingPathComponent("layout.json") }

    private init() {
        let url = Self.fileURL
        if let data = try? Data(contentsOf: url), let file = try? JSONDecoder().decode(LayoutFile.self, from: data), !file.spaces.isEmpty {
            spaces = file.spaces
            current = min(max(file.current, 0), file.spaces.count - 1)
            // Only Spaces that exist, each on one display, none of them the current one.
            let known = Set(file.spaces.map(\.id))
            var taken: Set<String> = [file.spaces[current].id]
            displays = (file.displays ?? [:]).filter { known.contains($0.value) && taken.insert($0.value).inserted }
            // A layout that held tiles Perch no longer has is kept as it was (Migrations.swift).
            if Migrations.changes(layout: data, read: file) { Migrations.keepCopy(of: data, as: Migrations.layoutCopy) }
            separateAppRows(original: data)
            adoptFilmLooks()
            adoptSoftLooks()
            return
        }
        spaces = [Self.firstSpace()]
        current = 0
        // A file Perch may not open or cannot read is kept beside the new one, never overwritten. If
        // it cannot be moved, this run saves no layout over it.
        if FileManager.default.fileExists(atPath: url.path) { persists = Self.setAside(url) }
        // A new layout starts in the film's look: there is nothing to carry over.
        UserDefaults.standard.set(true, forKey: Self.filmLookKey)
        UserDefaults.standard.set(true, forKey: Self.softLookKey)
    }

    private static func setAside(_ url: URL) -> Bool {
        let name = "layout-unreadable-\(Int(Date().timeIntervalSince1970)).json"
        guard let place = Migrations.freePlace(for: nil, named: name, in: url.deletingLastPathComponent()) else { return false }
        do { try FileManager.default.moveItem(at: url, to: place) } catch { return false }
        return true
    }

    // MARK: The softened look

    private static let softLookKey = "soft.lookMigrated"

    /// Once, for layouts saved with the first film look (a black bar and square tiles): every Space
    /// takes the softened look of the same kind, graphite or light, with rounded corners. A
    /// wallpaper look keeps its own greys, lifted off black. Saved a moment later and marked done
    /// only once it is saved, as with the film look below.
    private func adoptSoftLooks() {
        guard !UserDefaults.standard.bool(forKey: Self.softLookKey) else { return }
        spaces = spaces.map { old in
            var space = old
            space.look = Self.softLook(for: old.look)
            return space
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) {
            MainActor.assumeIsolated {
                let store = LayoutStore.shared
                guard store.persists else { return }
                store.saveNow()
                UserDefaults.standard.set(true, forKey: Self.softLookKey)
            }
        }
    }

    /// The softened look that takes the place of a saved film look. A border or a tile strength
    /// moved off the film's own value in Settings stays as it was set.
    static func softLook(for old: Look) -> Look {
        let filmBorder = 0.14
        func moved(_ value: Double, from start: Double) -> Bool { abs(value - start) > 0.0005 }
        if old.palette == "Wallpaper" {
            var look = old
            look.radius = Palette.all[0].look.radius
            if !moved(old.border, from: filmBorder) { look.border = Palette.all[0].look.border }
            if !moved(old.tileOpacity, from: 0.05) { look.tileOpacity = 0.06 }
            if Color(hex: old.barHex).luminance < 0.008 { look.barHex = Palette.all[0].look.barHex }
            return look
        }
        // A Space saved as Dark stays dark, however strong its tiles were set.
        let light = old.palette == "Light" || (old.palette != "Dark" && TileStyle(look: old).isLight)
        var look = (light ? Palette.all[1] : Palette.all[0]).look
        if moved(old.border, from: filmBorder) { look.border = old.border }
        if moved(old.tileOpacity, from: 0.04) { look.tileOpacity = old.tileOpacity }
        return look
    }

    // MARK: The film look

    private static let filmLookKey = "film.lookMigrated"

    /// Once, for layouts saved before the film's look: every Space takes the film's Dark look, or
    /// its Light look where the Space was light. The accent becomes the film's ink (white on Dark).
    /// Saved a moment later, as with the app rows above, and marked done only once it is saved.
    private func adoptFilmLooks() {
        guard !UserDefaults.standard.bool(forKey: Self.filmLookKey) else { return }
        spaces = spaces.map { old in
            var space = old
            space.look = Self.filmLook(for: old.look)
            return space
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            MainActor.assumeIsolated {
                let store = LayoutStore.shared
                guard store.persists else { return }
                store.saveNow()
                UserDefaults.standard.set(true, forKey: Self.filmLookKey)
            }
        }
    }

    /// The film look that takes the place of a saved one.
    static func filmLook(for old: Look) -> Look {
        let lightNames: Set<String> = ["Light", "Ice", "Vellum", "Mint Chrome", "Bubblegum", "Sunset"]
        let light = lightNames.contains(old.palette) || (old.palette != "Dark" && TileStyle(look: old).isLight)
        return (light ? Palette.all[1] : Palette.all[0]).look
    }

    /// The layout of a first launch: a plain dock, like the one macOS starts with. The apps of the
    /// Mac's own Dock, each a tile of its own, then Downloads and the Trash, and no widgets. People
    /// add their own. The old "showShortcuts" and "showShelf" settings only matter to copies from
    /// before 0.3.
    private static func firstSpace() -> DockSpace {
        let defaults = UserDefaults.standard
        let saved = defaults.stringArray(forKey: "pinned") ?? []
        var tiles = soloTiles(saved.isEmpty ? DockModel.importSystemDock() : saved)
        if defaults.bool(forKey: "showShortcuts") { tiles.append(TileSpec(.shortcuts)) }
        if defaults.bool(forKey: "showShelf") { tiles.append(TileSpec(.shelf)) }
        tiles.append(TileSpec(.downloads))
        if defaults.object(forKey: "showTrash") as? Bool ?? true { tiles.append(TileSpec(.trash)) }
        return DockSpace(tiles: tiles, pinned: [], look: Palette.all[0].look)
    }

    /// Turns the row of pinned apps of every Space into tiles of their own, in the same order and
    /// in the row's place. Done once, for layouts saved before Perch 0.6. The file as it was is
    /// kept beside the new one.
    private func separateAppRows(original: Data) {
        guard spaces.contains(where: { $0.tiles.contains { $0.kind == .apps } || !$0.pinned.isEmpty }) else { return }
        spaces = spaces.map { old in
            var space = old
            if let at = space.tiles.firstIndex(where: { $0.kind == .apps }) {
                space.tiles.remove(at: at)
                space.tiles.insert(contentsOf: Self.soloTiles(space.pinned), at: at)
            }
            space.tiles.removeAll { $0.kind == .apps }
            space.pinned = []
            return space
        }
        // Written a moment later: a snapshot run says only after launch that nothing may be saved.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            MainActor.assumeIsolated {
                let store = LayoutStore.shared
                guard store.persists else { return }
                let backup = Self.directory.appendingPathComponent("layout-before-0.6.json")
                if !FileManager.default.fileExists(atPath: backup.path) { try? original.write(to: backup, options: .atomic) }
                store.saveNow()
            }
        }
    }

    // MARK: Reading

    var space: DockSpace { spaces[current] }
    var tiles: [TileSpec] { space.tiles }
    /// The colors in use: those of the album art while the song-tinted mode is on, else the Space's own.
    var look: Look { songLook ?? space.look }

    /// True when the current Space shows one of these kinds, so their data source should run.
    func uses(_ kinds: Set<TileKind>) -> Bool {
        if previewing || space.tiles.contains(where: { kinds.contains($0.kind) }) || NotchStore.shared.uses(kinds) { return true }
        return liveDisplays.contains { key in space(onDisplay: key)?.tiles.contains { kinds.contains($0.kind) } ?? false }
    }

    func has(_ kind: TileKind) -> Bool { space.tiles.contains { $0.kind == kind } }

    // MARK: Changing the current Space

    func update(_ change: (inout DockSpace) -> Void) {
        update(at: current, change)
    }

    private func update(at index: Int, _ change: (inout DockSpace) -> Void) {
        var copy = spaces[index]
        change(&copy)
        spaces[index] = copy
        changed()
    }

    /// The Space a tile is in. A tile of a Space on another display is changed where it is.
    private func home(of id: String) -> Int? {
        if tiles.contains(where: { $0.id == id }) { return current }
        return spaces.firstIndex { $0.tiles.contains { $0.id == id } }
    }

    /// A tile of any Space. The dock of another display shows a Space that is not the current one.
    func tile(_ id: String) -> TileSpec? {
        home(of: id).flatMap { at in spaces[at].tiles.first { $0.id == id } }
    }

    /// Takes an app out of a group and gives it a tile of its own, in the dock the group is in.
    func ungroup(_ path: String, from id: String) {
        edit(id) { $0.paths?.removeAll { $0 == path } }
        placeApp(path, after: home(of: id) == current ? nil : id)
    }

    /// Gives an app a tile of its own unless it has one there, whatever groups it is in: after the
    /// tile given, in the dock that tile is in, or after the other apps of the main dock.
    func placeApp(_ path: String, after id: String? = nil) {
        guard path.hasSuffix(".app") else { return }
        guard let id, let at = home(of: id) else {
            if appTile(for: path) == nil { add(.app, path: path) }
            return
        }
        guard appTile(for: path, in: spaces[at]) == nil else { return }
        update(at: at) { space in
            guard let index = space.tiles.firstIndex(where: { $0.id == id }) else { return }
            space.tiles.insert(TileSpec(.app, path: path), at: index + 1)
        }
    }

    // MARK: Other displays

    /// The Spaces that are on a display now, the one on the main display first.
    var shown: [DockSpace] { [space] + liveDisplays.sorted().compactMap { space(onDisplay: $0) } }

    /// The Space a display other than the main one shows, if it has one.
    func space(onDisplay key: String) -> DockSpace? {
        guard let id = displays[key], id != space.id else { return nil }
        return spaces.first { $0.id == id }
    }

    /// Gives a display a Space of its own the first time it is seen: a copy of the current one.
    func ensureSpace(forDisplay key: String) {
        guard space(onDisplay: key) == nil else { return }
        // A Space that no display shows is used before a new one is made.
        let taken = Set(displays.values).union([space.id])
        if let free = spaces.first(where: { !taken.contains($0.id) }) {
            displays[key] = free.id
        } else {
            var copy = space
            copy.id = UUID().uuidString
            copy.tiles = copy.tiles.map { var tile = $0; tile.id = UUID().uuidString; return tile }
            spaces.append(copy)
            displays[key] = copy.id
            Hotkeys.shared.apply(Prefs.shared.spaceKeys)
        }
        changed()
    }

    func showSpaces(onDisplays keys: Set<String>) {
        liveDisplays = keys
    }

    /// Shows a Space on a display. A Space is on one display at a time, so the two trade places.
    func show(spaceID: String, onDisplay key: String) {
        guard let here = displays[key], here != spaceID, spaces.contains(where: { $0.id == spaceID }) else { return }
        if spaceID == space.id {
            // Without a Space to give the main display in return, nothing changes.
            guard let index = spaces.firstIndex(where: { $0.id == here }) else { return }
            // It is on the main display: the main display takes this display's Space.
            displays[key] = spaceID
            current = index
            beforePreset = nil
            DockModel.shared.adoptPinned(space.pinned)
        } else if let other = displays.first(where: { $0.value == spaceID })?.key {
            displays[other] = here
            displays[key] = spaceID
        } else {
            displays[key] = spaceID
        }
        changed()
    }

    func add(_ kind: TileKind, toSpace id: String) {
        guard let index = spaces.firstIndex(where: { $0.id == id }) else { return }
        if TileKind.single.contains(kind), spaces[index].tiles.contains(where: { $0.kind == kind }) { return }
        update(at: index) { $0.tiles.append(TileSpec(kind)) }
    }

    private func changed() {
        Prefs.shared.objectWillChange.send()
        // Which open apps the bar shows depends on the tiles (Active Apps, app groups).
        DockModel.shared.rebuild()
        guard persists else { return }
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.saveNow() }
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func saveNow() {
        guard persists else { return }
        saveWork?.cancel()
        saveWork = nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(LayoutFile(current: current, spaces: spaces, displays: displays.isEmpty ? nil : displays)) else { return }
        // The layout as it was before the trim is kept before it is first saved over.
        guard Migrations.writeCopy(Migrations.layoutCopy) else { return }
        try? FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
        try? data.write(to: Self.fileURL, options: .atomic)
    }

    @discardableResult
    func add(_ kind: TileKind, size: TileSize? = nil, path: String? = nil, paths: [String]? = nil, label: String? = nil) -> TileSpec? {
        if TileKind.single.contains(kind), has(kind) { return nil }
        let spec = TileSpec(kind, size, path: path, paths: paths, label: label)
        update { space in
            let utilities: Set<TileKind> = [.activeApps, .downloads, .shelf, .shortcuts, .trash]
            let appLike: Set<TileKind> = [.apps, .app, .spacer]
            let lastApp = space.tiles.lastIndex { appLike.contains($0.kind) }
            if [.app, .link, .spacer].contains(kind), let lastApp {
                // Apps, links and gaps join the apps, at their end.
                space.tiles.insert(spec, at: lastApp + 1)
            } else if [.app, .link, .spacer].contains(kind), let end = space.tiles.firstIndex(where: { utilities.contains($0.kind) }) {
                // With no apps yet, in front of the utilities at the end.
                space.tiles.insert(spec, at: end)
            } else if kind.category != .apps, let apps = space.tiles.firstIndex(where: { $0.kind == .apps || $0.kind == .app }) {
                // Widgets go in front of the apps.
                space.tiles.insert(spec, at: apps)
            } else {
                space.tiles.append(spec)
            }
        }
        return spec
    }

    // A tile that is not in the dock is in the notch panel, which keeps its own list.

    func remove(_ id: String) {
        guard let at = home(of: id) else {
            NotchStore.shared.remove(id)
            return
        }
        update(at: at) { $0.tiles.removeAll { $0.id == id } }
    }

    func edit(_ id: String, _ change: (inout TileSpec) -> Void) {
        guard let at = home(of: id) else {
            NotchStore.shared.edit(id, change)
            return
        }
        update(at: at) { space in
            guard let index = space.tiles.firstIndex(where: { $0.id == id }) else { return }
            change(&space.tiles[index])
        }
    }

    func move(_ id: String, by offset: Int) {
        guard let at = home(of: id), let from = spaces[at].tiles.firstIndex(where: { $0.id == id }) else {
            NotchStore.shared.move(id, by: offset)
            return
        }
        let to = from + offset
        guard spaces[at].tiles.indices.contains(to) else { return }
        update(at: at) { $0.tiles.swapAt(from, to) }
    }

    /// Live drag reorder, the same way the pinned apps do it: swaps the tile with its neighbor
    /// once it is dragged past most of it, and returns how far the tile's own slot moved.
    func reorderStep(_ id: String, offset: CGFloat, spacing: CGFloat, width: (TileSpec) -> CGFloat) -> CGFloat {
        guard offset != 0, let index = tiles.firstIndex(where: { $0.id == id }) else { return 0 }
        let direction = offset > 0 ? 1 : -1
        let neighbor = index + direction
        guard tiles.indices.contains(neighbor) else { return 0 }
        let slot = width(tiles[neighbor]) + spacing
        guard abs(offset) > slot * 0.6 else { return 0 }
        update { $0.tiles.swapAt(index, neighbor) }
        return CGFloat(direction) * slot
    }

    func setPinned(_ pinned: [String]) {
        guard pinned != space.pinned else { return }
        update { $0.pinned = pinned }
    }

    func setLook(_ change: (inout Look) -> Void) {
        update { change(&$0.look) }
    }

    func apply(_ palette: Palette) {
        update { $0.look = palette.look }
    }

    // MARK: Presets

    /// The tiles a preset gives the current Space: its own, with the tiles that hold the user's own
    /// things (apps, gaps, links, folders, groups) kept in front of the open apps. With fresh, the
    /// preset's tiles get new ids, as they do when it is applied.
    func presetTiles(_ preset: Preset, fresh: Bool = false) -> [TileSpec] {
        let kept = space.tiles.filter { [.folder, .appGroup, .app, .link, .spacer].contains($0.kind) }
        var tiles = fresh ? preset.tiles.map { TileSpec($0.kind, $0.size, path: $0.path, paths: $0.paths, label: $0.label) } : preset.tiles
        let at = tiles.firstIndex { $0.kind == .activeApps } ?? tiles.count
        tiles.insert(contentsOf: kept, at: at)
        return tiles
    }

    func apply(_ preset: Preset) {
        beforePreset = space
        let tiles = presetTiles(preset, fresh: true)
        update { space in
            space.tiles = tiles
            space.look = Palette.named(preset.palette).look
        }
    }

    func undoPreset() {
        guard let before = beforePreset else { return }
        beforePreset = nil
        update { space in
            space.tiles = before.tiles
            space.look = before.look
        }
    }

    // MARK: Spaces

    func select(_ index: Int) {
        guard spaces.indices.contains(index), index != current else { return }
        HoverCards.shared.close()
        // A Space is on one display at a time: the display that showed it takes the one the main display leaves.
        if let other = displays.first(where: { $0.value == spaces[index].id })?.key { displays[other] = space.id }
        current = index
        beforePreset = nil
        DockModel.shared.adoptPinned(space.pinned)
        changed()
    }

    func cycle(by offset: Int) {
        guard spaces.count > 1 else { return }
        select((current + offset + spaces.count) % spaces.count)
    }

    func addSpace(duplicate: Bool) {
        var new: DockSpace
        if duplicate {
            new = space
            new.id = UUID().uuidString
            new.tiles = new.tiles.map { var tile = $0; tile.id = UUID().uuidString; return tile }
        } else {
            // A new Space starts with the apps of this one.
            let apps = space.tiles.filter { TileKind.appsAndGaps.contains($0.kind) }.map { tile -> TileSpec in
                var copy = tile
                copy.id = UUID().uuidString
                return copy
            }
            new = DockSpace(tiles: [TileSpec(.dotClock)] + apps + [TileSpec(.activeApps), TileSpec(.trash)],
                            pinned: [], look: space.look)
        }
        spaces.insert(new, at: current + 1)
        select(current + 1)
        Hotkeys.shared.apply(Prefs.shared.spaceKeys)
    }

    func removeSpace(_ index: Int) {
        guard spaces.count > 1, spaces.indices.contains(index) else { return }
        let gone = spaces[index].id
        displays = displays.filter { $0.value != gone }
        spaces.remove(at: index)
        current = min(current > index ? current - 1 : current, spaces.count - 1)
        beforePreset = nil
        // The main display takes a Space no other display shows, where there is one, so no
        // display loses its own.
        if displays.values.contains(space.id) {
            let shown = Set(displays.values)
            if let free = spaces.firstIndex(where: { !shown.contains($0.id) }) {
                current = free
            } else {
                displays = displays.filter { $0.value != space.id }
            }
        }
        DockModel.shared.adoptPinned(space.pinned)
        changed()
        Hotkeys.shared.apply(Prefs.shared.spaceKeys)
        // A display that showed the removed Space gets another one.
        SecondaryDocks.shared.apply()
    }
}
