import Foundation

// How the lines of a sheet keep their ids while the text around them changes. A reference points at
// the id of a line. So a line that is cut and pasted back, moved, or brought back by Undo comes back
// as the line it was, and lines copied together find each other where they land.

/// What is remembered of the lines of a sheet while Perch runs. None of it is saved.
struct TallyMemory {
    /// Lines that left the sheet, as they read then, the last to leave at the end.
    private(set) var gone: [TallyLine] = []
    /// The lines that came in with the last change.
    private(set) var arrived: Set<UUID> = []
    /// The line written in last, as it read before that writing began, and where in it the writing
    /// stands. Words put in front of a line may get a return after them.
    private(set) var written: (line: TallyLine, at: Int)?
    /// The ids of the lines for each text the sheet has had, by the hash of the text. Undo and Redo
    /// bring back a text the sheet had, and with it every line it was made of.
    private var states: [Int: [UUID]] = [:]
    /// The ids of the last text. Typing in a line changes none, so its texts all share one list.
    private var latest: [UUID] = []
    private static let limit = 2_000

    /// The ids the lines had when the sheet last read like this.
    func ids(of text: String) -> [UUID]? { states[text.hashValue] }

    /// Notes what a change took away and what it brought.
    mutating func note(from old: [TallyLine], to new: [TallyLine], text: String) {
        if states.count > Self.limit { states = [:] }
        if states.isEmpty { states[old.map(\.text).joined(separator: "\n").hashValue] = old.map(\.id) }
        let ids = new.map(\.id)
        if ids != latest { latest = ids }
        states[text.hashValue] = latest
        arrived = []
        follow(old, to: new)
        // Typing in a line: every line is still there.
        if old.count == new.count, zip(old, new).allSatisfy({ $0.id == $1.id && ($0.text == $1.text || !$1.isBlank) }) { return }
        let before = Set(old.map(\.id))
        var filled = Set<UUID>()
        for line in new {
            if !line.isBlank { filled.insert(line.id) }
            if !before.contains(line.id) { arrived.insert(line.id) }
        }
        // A line emptied of its words counts as gone too: they may come back on another line.
        let left = old.filter { !$0.isBlank && !filled.contains($0.id) }
        gone.removeAll { line in left.contains(line) }
        gone.append(contentsOf: left)
        if gone.count > Self.limit { gone.removeFirst(gone.count - Self.limit) }
    }

    /// Notes which line the change wrote in. Letters typed one after the other are one writing.
    private mutating func follow(_ old: [TallyLine], to new: [TallyLine]) {
        let head = zip(old, new).prefix { $0 == $1 }.count
        let tail = zip(old.dropFirst(head).reversed(), new.dropFirst(head).reversed()).prefix { $0 == $1 }.count
        guard let line = old.dropFirst(head).dropLast(tail).last(where: { !$0.isBlank }),
              let now = new.dropFirst(head).dropLast(tail).first(where: { $0.id == line.id && $0.text != line.text }) else { return }
        let same = zip(line.text, now.text).prefix { $0 == $1 }.count
        if let last = written, last.line.id == line.id, abs(last.at - same) < 2 { written = (last.line, same) } else { written = (line, same) }
        written?.at += max(0, now.text.count - line.text.count)
    }
}

/// Where one change of the text was made, counted in lines: the most it can have left alone above
/// it and below it. Two lines that read the same are told apart by it.
struct TallyEdit: Equatable {
    var above: Int
    var below: Int

    /// A change of a range of the text, given where each of its lines started and its length.
    init(of range: NSRange, starts: [Int], length: Int) {
        let first = Self.line(at: range.location, starts: starts)
        let last = Self.line(at: NSMaxRange(range), starts: starts)
        // A line is left alone when the change begins at its end, or ends at its start.
        let end = first + 1 < starts.count ? starts[first + 1] - 1 : length
        above = range.location == end ? first + 1 : first
        below = NSMaxRange(range) == starts[last] ? starts.count - last : starts.count - last - 1
    }

    /// The line a place in the text falls on.
    static func line(at offset: Int, starts: [Int]) -> Int {
        var low = 0
        var high = starts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if starts[mid] <= offset { low = mid } else { high = mid - 1 }
        }
        return low
    }
}

/// What goes along with lines copied out of a sheet, for a paste into any sheet.
struct TallyCopied: Codable {
    /// Each copied line as it was; nil where only a part of a line was copied.
    var lines: [TallyLine?]
    /// The figure behind each reference in the copied text, by the id of the line it points at.
    var figures: [String: String]
}

/// Where a paste goes: from a place in one line to a place in the same line or a later one. The
/// text of those lines that stays, before and after the paste, is as stored.
struct TallyPlace {
    var first: Int
    var before: String
    var last: Int
    var after: String
}

extension TallyLine {
    var isBlank: Bool { text.unicodeScalars.allSatisfy { CharacterSet.whitespaces.contains($0) } }
}

extension TallySheet {
    /// The lines of a new text. Lines before the change and after it keep their ids, and so does
    /// each changed line that still stands where it stood, so a reference survives typing anywhere
    /// else in the sheet. A line that comes back with the words it had takes its id back, and a
    /// text the sheet has had before is made of the lines it was made of then.
    static func lines(for text: String, keeping old: [TallyLine], memory: TallyMemory = TallyMemory(), edit: TallyEdit? = nil,
                      back: [TallyLine] = []) -> [TallyLine] {
        let parts = text.components(separatedBy: "\n")
        if let ids = memory.ids(of: text), ids.count == parts.count { return lines(parts, ids: ids, decimals: memory.gone + old + back) }
        var head = 0
        let above = min(parts.count, old.count, edit?.above ?? .max)
        while head < above, parts[head] == old[head].text { head += 1 }
        var tail = 0
        let below = min(parts.count - head, old.count - head, edit?.below ?? .max)
        while tail < below, parts[parts.count - 1 - tail] == old[old.count - 1 - tail].text { tail += 1 }
        let before = Array(old[head..<(old.count - tail)])
        let now = Array(parts[head..<(parts.count - tail)])
        // A letter more or less in one line is typing, not a line that comes back.
        if before.count == 1, now.count == 1, back.isEmpty, abs(before[0].text.count - now[0].count) < 2 {
            var out = old
            out[head].text = now[0]
            return out
        }
        var top = Array(old[..<head])
        var bottom = Array(old[(old.count - tail)...])
        let staying = Set((top + bottom).filter { !$0.isBlank }.map(\.id))
        let used = references(in: parts)
        var found = returning(now, before: before, memory: memory, back: back, staying: staying)
        // A reference to the line that stood here goes on reading what stands here now, unless the
        // line went elsewhere, or the one that comes back here is referred to as well.
        var returned = Set(found.compactMap { $0?.id })
        while let i = found.indices.first(where: { i in
            guard i < before.count, let line = found[i], line.id != before[i].id else { return false }
            return used.contains(before[i].id) && !used.contains(line.id) && !returned.contains(before[i].id)
        }) {
            found[i] = nil
            returned = Set(found.compactMap { $0?.id })
        }
        // The line each new one stands in the place of.
        var stood = now.indices.map { $0 < before.count && !returned.contains(before[$0].id) ? before[$0] : nil }
        // Text put in right before the words of a line leaves them at the end of the last new line,
        // so that one is the line it was, unless it stands for another that is referred to.
        if let line = before.last, let end = now.indices.last, end != before.count - 1, found[end] == nil, !line.isBlank, !returned.contains(line.id),
           now[end].hasSuffix(line.text), edit.map({ tail < $0.below }) ?? !now[..<min(end, before.count)].contains(where: { $0.contains(line.text) }),
           stood[end].map({ used.contains(line.id) && !used.contains($0.id) }) ?? true {
            if before.count <= end { stood[before.count - 1] = nil }
            stood[end] = line
        }
        var middle: [TallyLine] = []
        middle.reserveCapacity(now.count)
        for (i, part) in now.enumerated() {
            let here = stood[i]
            if let line = found[i] {
                middle.append(TallyLine(id: line.id, text: part, decimals: line.decimals))
            } else if let here, used.contains(here.id) || here.isBlank || !part.trimmingCharacters(in: .whitespaces).isEmpty {
                middle.append(TallyLine(id: here.id, text: part, decimals: here.decimals))
            } else {
                // A line emptied of its words, and referred to by none, leaves its id to them.
                middle.append(TallyLine(text: part, decimals: here?.decimals))
            }
        }
        // An empty line gives up the id of a line that came back somewhere else.
        let taken = Set(middle.map(\.id))
        for i in top.indices where taken.contains(top[i].id) { top[i].id = UUID() }
        for i in bottom.indices where taken.contains(bottom[i].id) { bottom[i].id = UUID() }
        var out = top + middle + bottom
        // A line put in by the change before this one, whose twin leaves now, is that line moved,
        // as long as what refers to it still stands below.
        if !memory.arrived.isEmpty {
            let filled = Set(out.filter { !$0.isBlank }.map(\.id))
            for line in before where !line.isBlank && !filled.contains(line.id) && used.contains(line.id) {
                guard let at = out.firstIndex(where: { $0.text == line.text && memory.arrived.contains($0.id) && !used.contains($0.id) }),
                      let user = out.firstIndex(where: { $0.text.contains(TallyRefs.stored(line.id)) }), at < user else { continue }
                for i in out.indices where out[i].id == line.id { out[i].id = UUID() }
                out[at] = line
            }
        }
        return out
    }

    /// Lines with given ids, and the decimal places last chosen for each.
    private static func lines(_ parts: [String], ids: [UUID], decimals: [TallyLine]) -> [TallyLine] {
        var places: [UUID: Int?] = [:]
        for line in decimals { places[line.id] = line.decimals }
        return zip(parts, ids).map { TallyLine(id: $1, text: $0, decimals: places[$1] ?? nil) }
    }

    /// For each new line, the line it is again: one that a paste brings, one this change touches,
    /// or one that left before. Of lines that read the same, the last ones to leave come back, in
    /// the order they stood in.
    private static func returning(_ now: [String], before: [TallyLine], memory: TallyMemory, back: [TallyLine], staying: Set<UUID>) -> [TallyLine?] {
        let wanted = Set(now.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
        let brought = Set(back.map(\.id))
        let near = before.filter { !$0.isBlank && !brought.contains($0.id) } + back
        let nearIDs = Set(near.map(\.id))
        var known: [String: [TallyLine]] = [:]
        for line in memory.gone where wanted.contains(line.text) && !nearIDs.contains(line.id) && !staying.contains(line.id) {
            known[line.text, default: []].append(line)
        }
        // The words of a line that was written in, with a return put between them and what was written.
        if let line = memory.written?.line, wanted.contains(line.text), !brought.contains(line.id), let now = before.first(where: { $0.id == line.id }), now.text != line.text {
            known[line.text, default: []].append(TallyLine(id: line.id, text: line.text, decimals: now.decimals))
        }
        for line in near where wanted.contains(line.text) { known[line.text, default: []].append(line) }
        var left: [String: Int] = [:]
        for part in now { left[part, default: 0] += 1 }
        for (text, lines) in known { known[text] = Array(lines.suffix(left[text] ?? 0)) }
        var taken = Set<UUID>()
        return now.map { part in
            while let line = known[part]?.first {
                known[part]?.removeFirst()
                if taken.insert(line.id).inserted { return line }
            }
            return nil
        }
    }

    /// The lines that references in a text point at.
    private static func references(in parts: [String]) -> Set<UUID> {
        var out = Set<UUID>()
        for part in parts where part.contains("{ref:") { out.formUnion(TallyRefs.split(part).refs) }
        return out
    }

    /// Text copied from a sheet as it goes into this one, and the lines it brings with the ids they
    /// take. Lines copied together go on referring to each other. A reference to a line above where
    /// the text lands stays a reference. Any other becomes the figure it stood for, and one with no
    /// figure stays, shown as a dash.
    static func pasting(_ stored: String, copied: TallyCopied?, into lines: [TallyLine], at place: TallyPlace, memory: TallyMemory, edit: TallyEdit?,
                        figure: (UUID) -> String?) -> (text: String, back: [TallyLine]) {
        var pieces = stored.components(separatedBy: "\n")
        let end = pieces.count - 1
        // Lines that stay, so a pasted line cannot have their ids.
        var staying = lines[..<place.first] + lines[(place.last + 1)...]
        if !place.before.isEmpty { staying.append(lines[place.first]) }
        if !place.after.isEmpty { staying.append(lines[place.last]) }
        let ids = Set(staying.filter { !$0.isBlank }.map(\.id))
        let used = references(in: staying.map(\.text))
        var from = copied?.lines ?? []
        if from.count != pieces.count { from = Array(repeating: nil, count: pieces.count) }
        let own = Set(from.compactMap { $0?.id })
        var renamed: [UUID: UUID] = [:]
        var back: [Int: TallyLine] = [:]
        for i in pieces.indices {
            pieces[i] = TallyRefs.changed(pieces[i]) { renamed[$0].map(TallyRefs.stored) }
            // A piece that joins text already there is a part of that line.
            guard i > 0 || place.before.isEmpty, i < end || place.after.isEmpty, var line = from[i], !line.isBlank else { continue }
            // Put over a line that others refer to, it takes that line's place for them.
            let row = place.first + i
            let over = row <= place.last ? lines[row].id : nil
            if let over, used.contains(over), !used.contains(line.id), !ids.contains(over), !own.contains(over) {
                renamed[line.id] = over
            } else if ids.contains(line.id) {
                renamed[line.id] = UUID()
            }
            line.id = renamed[line.id] ?? line.id
            line.text = pieces[i]
            back[i] = line
        }
        while true {
            var parts = pieces
            parts[0] = place.before + parts[0]
            parts[end] += place.after
            let whole = (lines[..<place.first].map(\.text) + parts + lines[(place.last + 1)...].map(\.text)).joined(separator: "\n")
            let brought = pieces.indices.compactMap { back[$0] }
            var rows: [UUID: Int] = [:]
            for (row, line) in Self.lines(for: whole, keeping: lines, memory: memory, edit: edit, back: brought).enumerated() { rows[line.id] = row }
            var settled = true
            for i in pieces.indices {
                let text = TallyRefs.changed(pieces[i]) { id in
                    if let row = rows[id], row < place.first + i { return nil }
                    return figure(id)
                }
                guard text != pieces[i] else { continue }
                pieces[i] = text
                back[i]?.text = text
                settled = false
            }
            if settled { return (pieces.joined(separator: "\n"), brought) }
        }
    }
}
