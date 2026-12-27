import AppKit
import Carbon.HIToolbox
import SwiftUI

// What the launcher is made of: its pages, what a row is, what can be done with a row, and
// what it remembers about the rows (favorites, aliases, hot keys, how often each was used).

/// A command of the launcher that has a list of its own.
enum LauncherPage: String, CaseIterable, Identifiable {
    case clipboard, emoji, files, schedule, menu, windows, notes, quicklinks, sheets

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clipboard: return "Clipboard History"
        case .emoji: return "Search Emoji & Symbols"
        case .files: return "Search Files"
        case .schedule: return "My Schedule"
        case .menu: return "Search Menu Items"
        case .windows: return "Switch Windows"
        case .notes: return "Search Notes"
        case .quicklinks: return "Search Quicklinks"
        case .sheets: return "Search Sheets"
        }
    }

    var symbol: String {
        switch self {
        case .clipboard: return "doc.on.clipboard.fill"
        case .emoji: return "face.smiling.inverse"
        case .files: return "doc.text.magnifyingglass"
        case .schedule: return "calendar"
        case .menu: return "filemenu.and.selection"
        case .windows: return "macwindow.on.rectangle"
        case .notes: return "note.text"
        case .quicklinks: return "link"
        case .sheets: return "plus.forwardslash.minus"
        }
    }

    var tint: Color {
        switch self {
        case .clipboard: return Color(hex: "#E5484D")
        case .emoji: return Color(hex: "#F5A524")
        case .files: return Color(hex: "#3E63DD")
        case .schedule: return Color(hex: "#E5484D")
        case .menu: return Color(hex: "#8E4EC6")
        case .windows: return Color(hex: "#30A46C")
        case .notes: return Color(hex: "#F5A524")
        case .quicklinks: return Color(hex: "#0090FF")
        case .sheets: return Color(hex: "#12A594")
        }
    }

    var placeholder: String {
        switch self {
        case .clipboard: return "Type to filter what you copied"
        case .emoji: return "Search emoji and symbols"
        case .files: return "Search files by name"
        case .schedule: return "Filter events by title"
        case .menu: return "Search the menus of the app in front"
        case .windows: return "Search open windows"
        case .notes: return "Search notes"
        case .quicklinks: return "Search quicklinks"
        case .sheets: return "Search sheets"
        }
    }

    var keywords: [String] {
        switch self {
        case .clipboard: return ["clipboard", "paste", "history", "copied"]
        case .emoji: return ["emoji", "symbols", "smiley", "emoticon"]
        case .files: return ["files", "find", "documents", "folders"]
        case .schedule: return ["schedule", "calendar", "events", "meetings", "agenda"]
        case .menu: return ["menu", "menus", "items", "bar"]
        case .windows: return ["windows", "switch", "open"]
        case .notes: return ["notes", "floating"]
        case .quicklinks: return ["quicklinks", "links", "bookmarks", "web"]
        case .sheets: return ["tally", "sheets", "calculator", "sums"]
        }
    }

    /// True for the pages that show the chosen row in full beside the list.
    var split: Bool {
        switch self {
        case .clipboard, .files, .schedule, .notes: return true
        case .emoji, .menu, .windows, .quicklinks, .sheets: return false
        }
    }

}

enum LauncherIcon {
    /// The icon of an app or a file.
    case file(String)
    /// A symbol on a quiet tile.
    case symbol(String)
    /// A symbol on a tile of a color.
    case tile(String, Color)
    case image(NSImage)
    /// An emoji, or one character.
    case glyph(String)
    case swatch(Color)
}

/// What a row stands for.
enum LauncherTarget {
    case open(String)
    case command(String)
    case tile(WindowAction)
    case feature(String)
    case page(LauncherPage)
    /// A quicklink, with the words for its {query} when they were typed with it.
    case quicklink(WebShortcut, String?)
    case web(URL)
    case clip(Clip)
    case emoji(String, String)
    case answer(Calculator.Answer)
    case ask(String)
    case aiCommand(AICommand)
    case event(ScheduleEvent)
    case menu(MenuEntry)
    case window(SwitchEntry)
    case note(String)
    /// Something small the launcher does itself, such as opening Tally or a new note.
    case action(String)
}

struct LauncherItem: Identifiable {
    let id: String
    var section: String
    let title: String
    var detail = ""
    /// What kind of thing it is, shown at the right end of the row.
    var kind = ""
    let icon: LauncherIcon
    let target: LauncherTarget
    /// True for an app that is open.
    var running = false

    /// The file behind the row.
    var path: String? {
        if case .open(let path) = target { return path }
        return nil
    }
}

/// A key with its modifiers, for an action of a row.
struct LauncherKey: Equatable {
    let code: Int
    let flags: NSEvent.ModifierFlags

    init(_ code: Int, _ flags: NSEvent.ModifierFlags = []) {
        self.code = code
        self.flags = flags
    }

    static let all: NSEvent.ModifierFlags = [.command, .option, .control, .shift]
    static let enter = LauncherKey(kVK_Return)
    static let commandEnter = LauncherKey(kVK_Return, .command)

    func matches(_ event: NSEvent) -> Bool {
        let pressed = event.modifierFlags.intersection(Self.all)
        if code == kVK_Return, Int(event.keyCode) == kVK_ANSI_KeypadEnter { return pressed == flags }
        return Int(event.keyCode) == code && pressed == flags
    }

    /// The keys one by one, for drawing each in a cap of its own.
    @MainActor
    var caps: [String] {
        var out: [String] = []
        if flags.contains(.control) { out.append("⌃") }
        if flags.contains(.option) { out.append("⌥") }
        if flags.contains(.shift) { out.append("⇧") }
        if flags.contains(.command) { out.append("⌘") }
        switch code {
        case kVK_Return: out.append("↩")
        case kVK_Delete: out.append("⌫")
        case kVK_Tab: out.append("⇥")
        case kVK_Escape: out.append("esc")
        case kVK_Space: out.append("space")
        default: out.append(KeyNames.name(UInt32(code)).uppercased())
        }
        return out
    }
}

/// One thing that can be done with a row. The first of a row's actions is what Return does.
struct LauncherAction: Identifiable {
    let id: String
    let title: String
    let symbol: String
    var key: LauncherKey?
    var destructive = false
    let run: @MainActor () -> Void
}

/// A few fields to fill in, in place of the list: a new quicklink.
struct LauncherForm {
    struct Field: Identifiable {
        let id: String
        let label: String
        var placeholder = ""
        var value = ""
    }

    let title: String
    let symbol: String
    var fields: [Field]
    var error: String?
    var submitTitle = "Save"
    /// Saves what was typed, or says why it cannot.
    let submit: @MainActor ([String: String]) -> String?
}

/// One line typed in the search field for something other than a search: an alias, the words
/// for a quicklink.
struct LauncherPrompt {
    let title: String
    let symbol: String
    let placeholder: String
    var verb = "Save"
    let submit: @MainActor (String) -> Void
}

// MARK: What the launcher remembers

@MainActor
final class LauncherStore: ObservableObject {
    static let shared = LauncherStore()

    @Published private(set) var favorites: [String]
    @Published private(set) var aliases: [String: String]
    @Published private(set) var hotkeys: [String: KeyCombo]
    /// Ids of the commands that are switched off.
    @Published private(set) var disabled: Set<String>
    @Published private(set) var recentEmoji: [String]
    private var counts: [String: Int]
    private var last: [String: Double]

    private init() {
        let defaults = UserDefaults.standard
        favorites = defaults.stringArray(forKey: "launcher.favorites") ?? []
        aliases = defaults.dictionary(forKey: "launcher.aliases") as? [String: String] ?? [:]
        hotkeys = defaults.data(forKey: "launcher.hotkeys").flatMap { try? JSONDecoder().decode([String: KeyCombo].self, from: $0) } ?? [:]
        disabled = Set(defaults.stringArray(forKey: "launcher.disabled") ?? [])
        recentEmoji = defaults.stringArray(forKey: "launcher.emoji") ?? []
        counts = defaults.dictionary(forKey: "launcher.uses") as? [String: Int] ?? [:]
        last = defaults.dictionary(forKey: "launcher.last") as? [String: Double] ?? [:]
    }

    // MARK: Use

    /// Counts a use, so the thing comes higher next time.
    func used(_ id: String) {
        counts[id, default: 0] += 1
        last[id] = Date().timeIntervalSince1970
        if counts.count > 500 {
            counts = counts.filter { $0.value > 1 }
            last = last.filter { counts[$0.key] != nil }
        }
        UserDefaults.standard.set(counts, forKey: "launcher.uses")
        UserDefaults.standard.set(last, forKey: "launcher.last")
    }

    /// How far a thing moves up the results for being used often and lately.
    func weight(_ id: String) -> Int {
        // Apps were once counted by their path alone.
        let count = counts[id] ?? (id.hasPrefix("app.") ? counts[String(id.dropFirst(4))] ?? 0 : 0)
        guard count > 0 else { return 0 }
        var bonus = min(count, 12) * 2
        if let when = last[id] {
            let age = Date().timeIntervalSince1970 - when
            if age < 86_400 { bonus += 8 } else if age < 7 * 86_400 { bonus += 4 }
        }
        return bonus
    }

    /// The ids used most, the most used first.
    func mostUsed(_ limit: Int) -> [String] {
        counts.keys.filter { weight($0) > 0 }.sorted { (weight($0), $0) > (weight($1), $1) }.prefix(limit).map { $0 }
    }

    func usedEmoji(_ emoji: String) {
        recentEmoji.removeAll { $0 == emoji }
        recentEmoji.insert(emoji, at: 0)
        if recentEmoji.count > 24 { recentEmoji = Array(recentEmoji.prefix(24)) }
        UserDefaults.standard.set(recentEmoji, forKey: "launcher.emoji")
    }

    // MARK: Favorites, aliases, hot keys

    func isFavorite(_ id: String) -> Bool { favorites.contains(id) }

    func toggleFavorite(_ id: String) {
        if let index = favorites.firstIndex(of: id) { favorites.remove(at: index) } else { favorites.append(id) }
        UserDefaults.standard.set(favorites, forKey: "launcher.favorites")
    }

    func setAlias(_ alias: String?, for id: String) {
        let clean = (alias ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        aliases[id] = clean.isEmpty ? nil : String(clean.prefix(24))
        UserDefaults.standard.set(aliases, forKey: "launcher.aliases")
    }

    /// Keeps the hot key of a row. Giving the key to the system is the launcher's part.
    func setHotkey(_ combo: KeyCombo?, for id: String) {
        hotkeys[id] = combo
        if let data = try? JSONEncoder().encode(hotkeys) { UserDefaults.standard.set(data, forKey: "launcher.hotkeys") }
    }

    // MARK: Commands on and off

    func isOn(_ id: String) -> Bool { !disabled.contains(id) }
    func isOn(_ page: LauncherPage) -> Bool { !disabled.contains("page." + page.rawValue) }

    func setOn(_ on: Bool, _ id: String) {
        if on { disabled.remove(id) } else { disabled.insert(id) }
        UserDefaults.standard.set(Array(disabled).sorted(), forKey: "launcher.disabled")
    }
}

// MARK: Matching

enum LauncherMatch {
    /// How well a name answers what was typed, or nil when it does not. The typed text is in
    /// lower case already.
    static func score(_ query: String, title: String, keywords: [String] = [], alias: String? = nil) -> Int? {
        let found = asTyped(query, title: title, keywords: keywords, alias: alias)
        let accents = !isASCII(query)
        guard found ?? 0 < 50, accents || !isASCII(title) || !isASCII(alias ?? "") else { return found }
        // "resume" finds Résumé and "résumé" finds Resume. A name with the accents that were typed
        // comes before one without them.
        guard let plain = asTyped(plain(query), title: plain(title), keywords: keywords, alias: alias.map(plain)) else { return found }
        return max(found ?? 0, accents ? plain / 2 : plain)
    }

    private static func isASCII(_ text: String) -> Bool { text.utf8.allSatisfy { $0 < 128 } }

    /// In lower case and without accents.
    static func plain(_ text: String) -> String {
        isASCII(text) ? text.lowercased() : text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// The words of a name in lower case.
    static func words(_ name: String) -> [Substring] {
        name.split(whereSeparator: { $0 == " " || $0 == "-" || $0 == ":" || $0 == "." })
    }

    private static func asTyped(_ query: String, title: String, keywords: [String], alias: String?) -> Int? {
        guard !query.isEmpty else { return nil }
        if let alias, !alias.isEmpty {
            if alias == query { return 200 }
            if alias.hasPrefix(query) { return 140 }
        }
        let name = title.lowercased()
        if name == query { return 120 }
        if name.hasPrefix(query) { return 100 }
        let words = Self.words(name)
        if words.contains(where: { $0.hasPrefix(query) }) { return 80 }
        // "vsc" for Visual Studio Code.
        if query.count >= 2, String(words.compactMap(\.first)).hasPrefix(query) { return 70 }
        if keywords.contains(where: { $0.hasPrefix(query) }) { return 60 }
        if query.count >= 2, name.contains(query) { return 50 }
        // The letters in order with others between them: "sfri" for Safari.
        if query.count >= 3 {
            var rest = Substring(name)
            for letter in query {
                guard let found = rest.firstIndex(of: letter) else { return nil }
                rest = rest[rest.index(after: found)...]
            }
            return 30
        }
        return nil
    }
}

/// What was typed with a slip or two in it, for when no name answers it as it stands: "saffari",
/// "calender", "caclulator", and also "text edit" for TextEdit.
struct MistypedName {
    private let typed: [Character]
    /// The slips it may hold: one from four letters on, two from eight.
    private let most: Int

    init?(_ query: String) {
        typed = LauncherMatch.words(LauncherMatch.plain(query)).flatMap(Array.init)
        guard typed.count >= 4 else { return nil }
        most = typed.count >= 8 ? 2 : 1
    }

    /// How many letters are too many, missing, wrong or swapped with the next, against the name or
    /// one of its words and what follows. nil for more than there may be. The first letter counts
    /// as right, which keeps the names apart and the search quick.
    func slips(in title: String) -> Int? {
        let words = LauncherMatch.words(LauncherMatch.plain(title))
        guard words.contains(where: { $0.first == typed[0] }) else { return nil }
        var name: [Character] = []
        var starts: [Int] = []
        var ends: Set<Int> = []
        for word in words {
            starts.append(name.count)
            name += word
            ends.insert(name.count)
        }
        return starts.filter { name[$0] == typed[0] }.compactMap { slips(in: name, from: $0, ends: ends) }.min()
    }

    private func slips(in name: [Character], from start: Int, ends: Set<Int>) -> Int? {
        let width = min(name.count - start, typed.count + most)
        guard width >= typed.count - most else { return nil }
        // Each row is one more typed letter, each column one more letter of the name.
        var before: [Int] = []
        var last = Array(0...width)
        for row in 1...typed.count {
            var now = [row]
            for column in 1...width {
                let letter = name[start + column - 1]
                var count = min(last[column] + 1, now[column - 1] + 1, last[column - 1] + (typed[row - 1] == letter ? 0 : 1))
                if row > 1, column > 1, typed[row - 1] == name[start + column - 2], typed[row - 2] == letter { count = min(count, before[column - 2] + 1) }
                now.append(count)
            }
            if (now.min() ?? 0) > most { return nil }
            before = last
            last = now
        }
        // The name may go on after what was typed, when that is long enough to tell. A slip in the
        // last letter counts only at the end of a word: before that the word is still being typed.
        let found = (1...width).filter { column in
            ends.contains(start + column) || (typed.count >= 6 && name[start + column - 1] == typed[typed.count - 1])
        }
        return found.map { last[$0] }.filter { $0 <= most }.min()
    }
}

// MARK: Emoji and symbols

enum EmojiData {
    struct Entry {
        let char: String
        let name: String
        /// More words people type for it, each with a space in front. Found, never shown.
        var words = ""
    }

    /// Words people type for an emoji that its Unicode name does not hold.
    private static let extra: [String: String] = [
        "😂": "lol laugh crying", "🤣": "lol rofl laugh", "😀": "happy smile", "😊": "happy blush smile", "😍": "love heart eyes",
        "😭": "cry sob sad", "😢": "cry sad tear", "😡": "angry mad", "👍": "thumbs up yes like ok", "👎": "thumbs down no dislike",
        "🙏": "please thanks pray", "🔥": "fire lit hot", "🎉": "party tada celebrate", "❤️": "love heart red", "💯": "hundred perfect",
        "🤔": "think thinking hmm", "👀": "eyes look", "✅": "check done yes", "❌": "cross no wrong", "⭐": "star", "🚀": "rocket ship launch",
        "👋": "wave hello hi bye", "💀": "skull dead", "😎": "cool sunglasses", "🥲": "sad smile tear", "😅": "sweat nervous", "🙃": "upside down",
        "💪": "strong muscle flex", "👏": "clap applause", "🤝": "handshake deal", "😴": "sleep tired", "🤯": "mind blown", "🥳": "party celebrate",
    ]

    private static let symbols: [(String, String)] = [
        ("⌘", "command key"), ("⌥", "option alt key"), ("⌃", "control key"), ("⇧", "shift key"), ("↩", "return enter key"), ("⌫", "delete backspace key"),
        ("⇥", "tab key"), ("⎋", "escape key"), ("→", "arrow right"), ("←", "arrow left"), ("↑", "arrow up"), ("↓", "arrow down"), ("↔", "arrow left right"),
        ("⇒", "double arrow right implies"), ("✓", "check mark tick"), ("✗", "cross ballot x"), ("•", "bullet dot"), ("…", "ellipsis dots"), ("—", "em dash"),
        ("–", "en dash"), ("™", "trademark"), ("©", "copyright"), ("®", "registered"), ("°", "degree"), ("±", "plus minus"), ("×", "times multiply"),
        ("÷", "divide"), ("≠", "not equal"), ("≈", "almost equal approximately"), ("≤", "less or equal"), ("≥", "greater or equal"), ("∞", "infinity"),
        ("π", "pi"), ("√", "square root"), ("∑", "sum sigma"), ("∆", "delta"), ("µ", "micro mu"), ("€", "euro"), ("£", "pound sterling"), ("¥", "yen"),
        ("₫", "dong"), ("¢", "cent"), ("§", "section"), ("¶", "paragraph pilcrow"), ("†", "dagger"), ("‹", "single angle quote left"), ("›", "single angle quote right"),
        ("«", "angle quote left"), ("»", "angle quote right"), ("“", "left double quote"), ("”", "right double quote"), ("½", "one half"), ("¼", "one quarter"),
        ("¾", "three quarters"), ("²", "superscript two squared"), ("³", "superscript three cubed"), ("★", "star black"), ("☆", "star white"), ("♥", "heart suit"),
    ]

    /// Every emoji this Mac can name, then flags, then symbols. Made once, off the main thread.
    static let all: [Entry] = {
        var out: [Entry] = []
        var seen = Set<String>()
        let ranges: [ClosedRange<UInt32>] = [0x1F600...0x1F64F, 0x1F910...0x1F9FF, 0x1F440...0x1F4FF, 0x1F300...0x1F43F, 0x1F500...0x1F5FF, 0x1F680...0x1F6FF, 0x1FA70...0x1FAFF, 0x2600...0x27BF, 0x2B00...0x2BFF, 0x1F900...0x1F90F]
        for range in ranges {
            for value in range {
                guard !(0x1F3FB...0x1F3FF).contains(value), let scalar = Unicode.Scalar(value), scalar.properties.isEmoji else { continue }
                guard let name = scalar.properties.name?.lowercased() else { continue }
                // The ones that are text by default are asked for in their picture form.
                let char = scalar.properties.isEmojiPresentation ? String(Character(scalar)) : String(Character(scalar)) + "\u{FE0F}"
                guard seen.insert(char).inserted else { continue }
                let more = extra[char].map { " " + $0 } ?? ""
                out.append(Entry(char: char, name: name, words: more))
            }
        }
        for region in Locale.Region.isoRegions where region.identifier.count == 2 {
            let code = region.identifier.uppercased()
            var flag = String.UnicodeScalarView()
            for unit in code.unicodeScalars {
                guard let letter = Unicode.Scalar(0x1F1E6 + unit.value - 65) else { continue }
                flag.append(letter)
            }
            guard flag.count == 2 else { continue }
            let place = Locale.current.localizedString(forRegionCode: code)?.lowercased() ?? code.lowercased()
            out.append(Entry(char: String(flag), name: "flag " + place + " " + code.lowercased()))
        }
        for (char, name) in symbols { out.append(Entry(char: char, name: name)) }
        return out
    }()

    static func matching(_ typed: String, limit: Int) -> [Entry] {
        let query = typed.lowercased().trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return Array(all.prefix(limit)) }
        var starts: [Entry] = []
        var holds: [Entry] = []
        for entry in all {
            let text = entry.name + entry.words
            if text.hasPrefix(query) || text.split(separator: " ").contains(where: { $0.hasPrefix(query) }) {
                starts.append(entry)
            } else if query.count >= 3, text.contains(query) {
                holds.append(entry)
            }
            if starts.count >= limit { break }
        }
        return Array((starts + holds).prefix(limit))
    }
}
