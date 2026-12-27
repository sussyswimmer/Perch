import Foundation

/// A list Perch keeps as one JSON file: the snippets, the shortcuts and the floating notes. A file
/// that does not read as a whole (cut short, or with an entry only a later Perch knows) is put
/// aside under another name, never written over, and the entries in it that still read go on.
struct ListFile {
    let url: URL
    /// True when a file that did not read could not be put aside either. Nothing is saved then, so
    /// it is never written over. It is tried again before each save.
    private(set) var blocked = false
    /// The name the file was put aside under.
    private(set) var kept: String?

    init(url: URL) { self.url = url }

    /// The entries of the file, or nil when there is none.
    mutating func read<Entry: Decodable>(_ type: Entry.Type) -> [Entry]? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let data = try? Data(contentsOf: url)
        if let data, let whole = try? JSONDecoder().decode([Entry].self, from: data) { return whole }
        blocked = !putAside()
        let bytes = Array(data ?? Data())
        return JSONText.entries(of: bytes, at: JSONText.start(of: bytes)).compactMap { try? JSONDecoder().decode(Entry.self, from: Data(bytes[$0])) }
    }

    /// Before a save: puts the file aside that could not be before.
    mutating func tryAgain() {
        if blocked { blocked = !putAside() }
    }

    /// What Settings says about a file that did not read. Nothing about one that did.
    var note: String? {
        let name = url.lastPathComponent
        if blocked { return name + " cannot be read right now, so changes are not saved. Perch keeps trying." }
        return kept.map { name + " was damaged. What could still be read is here, and the file as it was is kept beside it as " + $0 + "." }
    }

    private mutating func putAside() -> Bool {
        let name = url.deletingPathExtension().lastPathComponent + "-unreadable-" + String(Int(Date().timeIntervalSince1970)) + ".json"
        guard FileManager.default.fileExists(atPath: url.path) else { return true }
        guard let place = Migrations.freePlace(for: nil, named: name, in: url.deletingLastPathComponent()) else { return false }
        do {
            try FileManager.default.moveItem(at: url, to: place)
        } catch {
            NSLog("Perch: %@ could not be read or moved: %@", url.lastPathComponent, error.localizedDescription)
            return false
        }
        kept = place.lastPathComponent
        NSLog("Perch: %@ could not be read. It was kept as %@", url.lastPathComponent, place.lastPathComponent)
        return true
    }
}
