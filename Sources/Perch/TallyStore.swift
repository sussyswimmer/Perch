import AppKit
import SwiftUI

// Tally's sheets: one file in Perch's folder on this Mac, saved a moment after typing stops. A
// file that cannot be read is put aside under another name and never written over.

/// What the total of a sheet shows.
enum TallyTotalMode: String, Codable, CaseIterable {
    case sum, average, count, median
}

struct TallyLine: Codable, Identifiable, Equatable {
    /// Stays with the line while lines above and below it change, so a reference can point here.
    var id = UUID()
    /// Plain text. A reference to another line is kept as {ref:<UUID>}.
    var text: String
    /// Decimal places for this line alone; nil follows the sheet.
    var decimals: Int?

    init(id: UUID = UUID(), text: String, decimals: Int? = nil) {
        self.id = id
        self.text = text
        self.decimals = decimals
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? ""
        decimals = try? c.decodeIfPresent(Int.self, forKey: .decimals)
    }
}

/// One element of a list that may fail to read without failing the rest.
private struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

struct TallySheet: Codable, Identifiable, Equatable {
    var id = UUID()
    /// The sheet is its lines, in order. There is always at least one.
    var lines: [TallyLine] = [TallyLine(text: "")]
    var created = Date()
    var edited = Date()
    /// The Dock tile shows a pinned sheet.
    var pinned = false
    var totalMode: TallyTotalMode = .sum
    /// Large numbers as 1.2M.
    var notation = true
    /// The definition sheet: its names and units are known in every other sheet.
    var defines = false

    init(text: String = "") {
        lines = text.components(separatedBy: "\n").map { TallyLine(text: $0) }
    }

    // Read field by field, so a file from an older or newer Perch still opens.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        lines = try c.decodeIfPresent([TallyLine].self, forKey: .lines) ?? []
        if lines.isEmpty { lines = [TallyLine(text: "")] }
        created = try c.decodeIfPresent(Date.self, forKey: .created) ?? Date()
        edited = try c.decodeIfPresent(Date.self, forKey: .edited) ?? created
        pinned = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        totalMode = (try? c.decodeIfPresent(TallyTotalMode.self, forKey: .totalMode)) ?? .sum
        notation = try c.decodeIfPresent(Bool.self, forKey: .notation) ?? true
        defines = (try? c.decodeIfPresent(Bool.self, forKey: .defines)) ?? false
    }

    var text: String { lines.map(\.text).joined(separator: "\n") }

    /// The first line with something on it, without the marks of a heading.
    var title: String {
        for line in lines {
            let clean = TallyRefs.split(line.text).text.replacingOccurrences(of: TallyRefs.mark, with: "")
                .trimmingCharacters(in: CharacterSet(charactersIn: "#").union(.whitespaces))
            if !clean.isEmpty { return String(clean.prefix(60)) }
        }
        return "New Sheet"
    }

    /// Lines with something on them.
    var filledLines: Int { lines.reduce(0) { $0 + ($1.text.trimmingCharacters(in: .whitespaces).isEmpty ? 0 : 1) } }
    var isBlank: Bool { filledLines == 0 }
}

@MainActor
final class TallyStore: ObservableObject {
    static let shared = TallyStore()
    /// True once the sheets were read, so quitting does not read them only to save them again.
    private(set) static var loaded = false
    /// Set before the first use for the screenshots: the file on this Mac is not even read.
    static var startsEmpty = false

    @Published private(set) var sheets: [TallySheet]
    /// The sheet the window shows.
    @Published private(set) var current: UUID?
    private var pending: DispatchWorkItem?
    /// When the first change not yet on disk was made. Saving waits for a pause in typing, but
    /// never more than a few seconds, so a long stretch of typing is not all held in memory.
    private var dirtySince: Date?
    /// True when a file that could not be read could not be put aside either. Nothing is saved
    /// then, so it is never written over. It is looked at again before each save.
    private var blocked = false
    /// The sheets the file held when it was read, so one deleted since does not come back from it.
    private var loadedIDs: Set<UUID> = []
    /// What keeps the sheets from being saved, for as long as it does. The window says it.
    @Published private(set) var trouble: Trouble?

    enum Trouble {
        /// The file can be neither read nor put aside.
        case unread
        /// The file cannot be written.
        case unsaved

        var text: String {
            switch self {
            case .unread: return "Your saved sheets cannot be read right now, so nothing is saved. Perch keeps trying."
            case .unsaved: return "Not saved. Perch cannot write your sheets to the disk and keeps trying."
            }
        }
    }
    /// Fixed sheets for the screenshots of the window. They are never written to the file.
    private(set) var demo = false

    static var folder: URL { LayoutStore.directory.appendingPathComponent("tally", isDirectory: true) }
    private static var fileURL: URL { folder.appendingPathComponent("sheets.json") }
    /// Where the old Scratchpad window kept its pads. Tally takes in what is left there for one
    /// release after that window went.
    static var scratchURL: URL { LayoutStore.directory.appendingPathComponent("scratch.json") }

    private init() {
        if Self.startsEmpty {
            sheets = []
        } else {
            let read = Self.read(Self.fileURL)
            sheets = read.sheets
            loadedIDs = Set(read.sheets.map(\.id))
            blocked = !read.safe
        }
        current = sheets.max { $0.edited < $1.edited }?.id
        Self.loaded = true
        if blocked {
            trouble = .unread
            tryAgain()
        }
    }

    /// The sheets in a file. A file that cannot be read is put beside it under another name; a
    /// file with some sheets that cannot be read is copied there first, so saving the others never
    /// loses them. Not safe means the file could be neither read nor put aside.
    static func read(_ url: URL) -> (sheets: [TallySheet], safe: Bool) {
        guard FileManager.default.fileExists(atPath: url.path) else { return ([], true) }
        let stamp = "sheets-unreadable-" + String(Int(Date().timeIntervalSince1970))
        var kept = url.deletingLastPathComponent().appendingPathComponent(stamp + ".json")
        var n = 2
        while FileManager.default.fileExists(atPath: kept.path) {
            kept = url.deletingLastPathComponent().appendingPathComponent(stamp + "-" + String(n) + ".json")
            n += 1
        }
        if let data = try? Data(contentsOf: url), let list = try? JSONDecoder().decode([Lossy<TallySheet>].self, from: data) {
            let sheets = list.compactMap(\.value)
            guard sheets.count < list.count else { return (sheets, true) }
            do {
                try FileManager.default.copyItem(at: url, to: kept)
                NSLog("Perch: some Calculator sheets could not be read. The file was copied to %@", kept.lastPathComponent)
                return (sheets, true)
            } catch {
                NSLog("Perch: some Calculator sheets could not be read, and the file could not be copied: %@", error.localizedDescription)
                return (sheets, false)
            }
        }
        do {
            try FileManager.default.moveItem(at: url, to: kept)
            NSLog("Perch: tally/sheets.json could not be read. It was kept as %@", kept.lastPathComponent)
            return ([], true)
        } catch {
            NSLog("Perch: tally/sheets.json could not be read or moved: %@", error.localizedDescription)
            return ([], false)
        }
    }

    /// The sheets with the one edited last first, as the sidebar lists them.
    var ordered: [TallySheet] { sheets.sorted { $0.edited > $1.edited } }
    /// The sheets oldest first, as the compact window numbers them, so a number stays with its
    /// sheet while the sheets are edited.
    var byCreation: [TallySheet] { Self.oldestFirst(sheets) }

    static func oldestFirst(_ sheets: [TallySheet]) -> [TallySheet] {
        sheets.sorted { $0.created != $1.created ? $0.created < $1.created : $0.id.uuidString < $1.id.uuidString }
    }
    var shown: TallySheet? { current.flatMap(sheet) }

    func sheet(_ id: UUID) -> TallySheet? { sheets.first { $0.id == id } }

    /// The lines that left each sheet since Perch opened, so they come back as the lines they were.
    private var memories: [UUID: TallyMemory] = [:]
    func memory(of id: UUID) -> TallyMemory { memories[id] ?? TallyMemory() }

    // MARK: Changes

    /// A new text for a sheet: where it was changed, and the lines a paste brought with it.
    func setText(_ text: String, of id: UUID, edit: TallyEdit? = nil, back: [TallyLine] = []) {
        guard let index = sheets.firstIndex(where: { $0.id == id }) else { return }
        let lines = TallySheet.lines(for: text, keeping: sheets[index].lines, memory: memory(of: id), edit: edit, back: back)
        guard lines != sheets[index].lines else { return }
        memories[id, default: TallyMemory()].note(from: sheets[index].lines, to: lines, text: text)
        sheets[index].lines = lines
        sheets[index].edited = Date()
        saveSoon()
    }

    /// A new sheet, shown at once. An empty sheet that is already there is used again, so empty
    /// sheets do not pile up.
    @discardableResult
    func add() -> UUID {
        if let blank = sheets.filter(\.isBlank).max(by: { $0.edited < $1.edited }) {
            current = blank.id
            return blank.id
        }
        let sheet = TallySheet()
        sheets.append(sheet)
        current = sheet.id
        save()
        return sheet.id
    }

    /// A new sheet that holds a text, shown at once. Always a sheet of its own, so an open window
    /// takes it up as it takes up any other sheet it is given.
    @discardableResult
    func add(text: String) -> UUID {
        let sheet = TallySheet(text: text)
        sheets.append(sheet)
        current = sheet.id
        save()
        return sheet.id
    }

    func choose(_ id: UUID) {
        if sheets.contains(where: { $0.id == id }) { current = id }
    }

    func delete(_ id: UUID) {
        sheets.removeAll { $0.id == id }
        memories[id] = nil
        if current == id { current = ordered.first?.id }
        if sheets.isEmpty { add() }
        save()
    }

    // MARK: The file

    private func saveSoon() {
        pending?.cancel()
        let now = Date()
        let since = dirtySince ?? now
        dirtySince = since
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.save() }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + min(0.6, max(0, since.timeIntervalSince(now) + 5)), execute: work)
    }

    /// Saves only what is not on disk yet, as when Perch quits.
    func saveIfNeeded() {
        guard pending != nil || dirtySince != nil else { return }
        save()
    }

    func save() {
        pending?.cancel()
        pending = nil
        guard !demo else {
            dirtySince = nil
            return
        }
        if blocked { readAgain() }
        guard !blocked, Self.write(sheets, to: Self.fileURL) else {
            if blocked { NSLog("Perch: the Calculator sheets were not saved, so the file that could not be read is not written over.") }
            // Still to be saved: with the next change, when Perch quits, or in a moment by itself.
            dirtySince = Date()
            let now: Trouble = blocked ? .unread : .unsaved
            if trouble != now { trouble = now }
            tryAgain()
            return
        }
        dirtySince = nil
        if trouble != nil { trouble = nil }
    }

    private func tryAgain() {
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.save() }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: work)
    }

    /// The file that could be neither read nor put aside, once more. When it can be, the sheets in
    /// it join the ones made meanwhile.
    private func readAgain() {
        let read = Self.read(Self.fileURL)
        guard read.safe else { return }
        blocked = false
        let known = loadedIDs.union(sheets.map(\.id))
        sheets.append(contentsOf: read.sheets.filter { !known.contains($0.id) })
    }

    @discardableResult
    static func write(_ sheets: [TallySheet], to url: URL) -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(sheets) else { return false }
        let folder = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Written under another name, readable by this user only from its first byte, then given
        // the real name in one step: the sheets are never half written or open to others.
        let temp = folder.appendingPathComponent(".sheets-" + UUID().uuidString + ".tmp")
        guard FileManager.default.createFile(atPath: temp.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            NSLog("Perch: the Calculator sheets could not be saved.")
            // A full disk can leave a part of it.
            try? FileManager.default.removeItem(at: temp)
            return false
        }
        if rename(temp.path, url.path) != 0 {
            NSLog("Perch: the Calculator sheets could not be saved (%d).", errno)
            try? FileManager.default.removeItem(at: temp)
            return false
        }
        return true
    }

    // MARK: Scratchpad

    /// What became of Scratchpad's file.
    enum Adoption: Equatable {
        /// There was no file.
        case none
        /// Its pads with something on them became sheets, and the file was renamed to kept. Kept
        /// is nil when the file could not be renamed; it is read again next time, and a pad already
        /// taken in is not taken twice.
        case adopted(sheets: Int, kept: String?)
        /// It could not be read, so it was left as it is.
        case unreadable
        /// The sheets could not be saved, so the file was left as it is.
        case notSaved
    }

    /// A pad as Scratchpad saved it, read field by field.
    private struct OldPad: Decodable {
        let id: UUID?
        let text: String
        let edited: Date?

        enum Keys: String, CodingKey { case id, text, edited }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            id = try? c.decodeIfPresent(UUID.self, forKey: .id)
            text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? ""
            edited = try? c.decodeIfPresent(Date.self, forKey: .edited)
        }
    }

    /// Scratchpad's pads as sheets: one for each pad with something on it, keeping the pad's id,
    /// its number (the sheets are made one after another in the pads' order) and when it was last
    /// edited. A pad already taken in is taken again, as a new sheet, only when it was edited since.
    /// The sheets are saved first; only then is the file renamed scratch-migrated.json beside
    /// them. It is never deleted, and a file that cannot be read, or sheets that cannot be saved,
    /// leave it as it is.
    static func adoptScratch(at file: URL, into sheets: inout [TallySheet], save: ([TallySheet]) -> Bool) -> Adoption {
        let manager = FileManager.default
        guard manager.fileExists(atPath: file.path) else { return .none }
        guard let data = try? Data(contentsOf: file), let pads = try? JSONDecoder().decode([Lossy<OldPad>].self, from: data) else {
            NSLog("Perch: scratch.json could not be read, so it was left as it is.")
            return .unreadable
        }
        var list = sheets
        var added = 0
        var last: Date?
        for pad in pads.compactMap(\.value) {
            let text = TallyLines.clean(pad.text)
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            var sheet = TallySheet(text: text)
            if let id = pad.id, let taken = list.first(where: { $0.id == id }) {
                guard let edited = pad.edited, edited > taken.created.addingTimeInterval(1), text != taken.text else { continue }
            } else if let id = pad.id {
                sheet.id = id
            }
            let when = pad.edited ?? Date()
            let created = last.map { max(when, $0.addingTimeInterval(0.001)) } ?? when
            last = created
            sheet.created = created
            sheet.edited = when
            list.append(sheet)
            added += 1
        }
        if added > 0 {
            guard save(list) else {
                NSLog("Perch: Scratchpad's pads were not taken into the calculator, because the sheets could not be saved. scratch.json is left as it is.")
                return .notSaved
            }
            sheets = list
        }
        let folder = file.deletingLastPathComponent()
        var kept = folder.appendingPathComponent("scratch-migrated.json")
        var n = 2
        while manager.fileExists(atPath: kept.path) {
            kept = folder.appendingPathComponent("scratch-migrated-" + String(n) + ".json")
            n += 1
        }
        do {
            try manager.moveItem(at: file, to: kept)
            return .adopted(sheets: added, kept: kept.lastPathComponent)
        } catch {
            NSLog("Perch: scratch.json could not be renamed: %@", error.localizedDescription)
            return .adopted(sheets: added, kept: nil)
        }
    }

    /// Scratchpad hands over to Tally: the first time Perch runs with Tally on, the pads become
    /// sheets and scratch.json is kept beside them as scratch-migrated.json.
    func adoptScratchpad() {
        guard !demo, !blocked, !Self.startsEmpty else { return }
        var list = sheets
        let result = Self.adoptScratch(at: Self.scratchURL, into: &list) { Self.write($0, to: Self.fileURL) }
        guard case .adopted(let count, let kept) = result else { return }
        if count > 0 {
            sheets = list
            if current == nil { current = ordered.first?.id }
        }
        NSLog("Perch: Scratchpad handed %d pads to the calculator; its file is now %@.", count, kept ?? "scratch.json, which could not be renamed")
    }

    // MARK: Screenshots

    /// What the foot of a sheet shows. Not an edit: the sheet keeps its place in the list.
    func setTotalMode(_ mode: TallyTotalMode, of id: UUID) {
        guard let index = sheets.firstIndex(where: { $0.id == id }), sheets[index].totalMode != mode else { return }
        sheets[index].totalMode = mode
        saveSoon()
    }

    /// Large numbers as 1.2M on this sheet, or written out in full.
    func setNotation(_ on: Bool, of id: UUID) {
        guard let index = sheets.firstIndex(where: { $0.id == id }), sheets[index].notation != on else { return }
        sheets[index].notation = on
        saveSoon()
    }

    /// Decimal places for one line's answer; nil leaves them to the engine.
    func setDecimals(_ places: Int?, ofLine line: UUID, in id: UUID) {
        guard let index = sheets.firstIndex(where: { $0.id == id }), let row = sheets[index].lines.firstIndex(where: { $0.id == line }),
              sheets[index].lines[row].decimals != places else { return }
        sheets[index].lines[row].decimals = places
        saveSoon()
    }

    /// One sheet at a time gives its names and units to all the others.
    func setDefines(_ on: Bool, of id: UUID) {
        for index in sheets.indices { sheets[index].defines = on && sheets[index].id == id }
        saveSoon()
    }

    /// The Dock tile shows the pinned sheet. One sheet at a time is pinned.
    func setPinned(_ on: Bool, of id: UUID) {
        for index in sheets.indices { sheets[index].pinned = on && sheets[index].id == id }
        saveSoon()
    }

    // MARK: Definitions

    /// The definition sheet as it was last read, so it is not read again for every answer.
    private var definitionCache: (key: Int, all: Definitions, units: Definitions)?

    /// The names and units of the definition sheet, for a sheet or for the Launcher (nil). The
    /// definition sheet itself gets only its units: its names are its own lines.
    func definitions(for id: UUID?) -> Definitions {
        guard let source = sheets.first(where: \.defines) else { return .none }
        var hasher = Hasher()
        hasher.combine(source.id)
        for line in source.lines { hasher.combine(line.text) }
        // A name may be worth an amount in another currency, so new rates read the sheet again.
        hasher.combine(CurrencyRates.shared.rates)
        let key = hasher.finalize()
        if definitionCache?.key != key {
            let engine = TallyEngine(rates: CurrencyRates.shared.rates)
            let lines = source.lines.map { line -> LineInput in
                let split = TallyRefs.split(line.text)
                return LineInput(id: line.id, text: split.text, references: split.refs)
            }
            definitionCache = (key, engine.definitions(from: lines), engine.unitDefinitions(from: lines))
        }
        guard let cache = definitionCache else { return .none }
        return source.id == id ? cache.units : cache.all
    }

    func showDemo() {
        demo = true
        pending?.cancel()
        let now = Date()
        var trip = TallySheet(text: """
        # Trip to Da Nang
        Flights: $1,240
        nights = 4
        hotel nights x $180
        food $60 x nights
        subtotal
        + 8% tax
        ---
        taxi from the airport €45 in USD
        // the visa is paid at the border
        Visa: $25
        rental 20% off $350
        beach run 5 km in miles

        """)
        trip.edited = now
        var groceries = TallySheet(text: """
        # Groceries
        eggs 2 x $3.20
        coffee 1.5 lb in kg
        oat milk 3 x $2.79
        """)
        groceries.edited = now.addingTimeInterval(-26 * 3_600)
        var long = TallySheet(text: (["# Long sheet"] + (1...48).map { i in
            i % 7 == 0 ? "---" : "row \(i): \(i) x 12.5"
        }).joined(separator: "\n"))
        long.edited = now.addingTimeInterval(-4 * 86_400)
        sheets = [trip, groceries, long]
        current = trip.id
    }

    func chooseDemo(_ index: Int) {
        guard demo, index < sheets.count else { return }
        current = sheets[index].id
    }
}
