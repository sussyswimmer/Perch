import Foundation

// Which keys type something with ⌥ that the keyboard has nowhere without it: @ on a Spanish keyboard,
// } on a French one, ż on a Polish one. While right ⌥ is held the window ring leaves these keys to
// the app. This is plain calculation; KeyNames gives it the layout in use.

/// One press of a key, with Shift or without.
struct TypedKey: Hashable, Sendable {
    let code: UInt16
    let shift: Bool
}

enum KeySigns {
    /// What a key types: its code, the modifiers in the bits UCKeyTranslate takes, and the dead key pressed
    /// before it. A dead key types nothing and leaves its own number there.
    typealias Reader = (_ code: UInt16, _ mods: UInt32, _ dead: inout UInt32) -> String

    /// The keys that type. The ones after them are the keypad, the arrows and the function keys.
    static let codes: Range<UInt16> = 0..<51
    private static let space: UInt16 = 49
    static let command: UInt32 = 0x01
    private static let shift: UInt32 = 0x02
    /// ⌥, and right ⌥ for the layouts that tell the two apart.
    private static let options: [UInt32] = [0x08, 0x40]

    /// The keys with a sign the person needs and gets only with ⌥. That is a sign or digit a US keyboard has
    /// printed on its keys, €, or a letter of the person's languages. The marks of ⌥ that every keyboard has
    /// (™ £ ∞ …) do not count: they lie on the ring's keys in the US too, and there the ring takes them.
    /// A letter that is there twice counts where its plain letter is: on a Polish keyboard ń on N, not on F.
    static func onlyWithOption(languages: [CharacterSet], read: Reader) -> Set<TypedKey> {
        let plain = codes.flatMap { texts($0, 0, read) }
        let without = Set((plain + codes.flatMap { texts($0, shift, read) }).map { $0.lowercased() })
        // A language counts where the keyboard has its alphabet. For a Mac in Greek, Ω on a U.S. keyboard is a mark.
        let written = languages.filter { letters in plain.contains { $0.unicodeScalars.contains { letters.contains($0) } } }
        var signs: [TypedKey: Set<String>] = [:]
        var atHome = Set<String>()
        for code in codes {
            for shifted in [false, true] {
                let typed = options.flatMap { texts(code, shifted ? $0 | shift : $0, read) }
                let needed = Set(typed.filter { isNeeded($0, written) }.map { $0.lowercased() }).subtracting(without)
                guard !needed.isEmpty else { continue }
                signs[TypedKey(code: code, shift: shifted)] = needed
                atHome.formUnion(needed.filter { isHome(code, of: $0, read) })
            }
        }
        return Set(signs.filter { key, needed in needed.contains { !atHome.contains($0) || isHome(key.code, of: $0, read) } }.keys)
    }

    /// True for the key that types the letter without its accent: N for ń.
    private static func isHome(_ code: UInt16, of sign: String, _ read: Reader) -> Bool {
        guard let base = sign.decomposedStringWithCanonicalMapping.unicodeScalars.first else { return false }
        return texts(code, 0, read).first?.lowercased() == String(base)
    }

    /// Everything a press can lead to. For a dead key that is the accent alone, which Space gives, and the
    /// accent on every letter that takes it.
    private static func texts(_ code: UInt16, _ mods: UInt32, _ read: Reader) -> [String] {
        var dead: UInt32 = 0
        let own = read(code, mods, &dead)
        guard own.isEmpty, dead != 0 else { return [own] }
        var out: [String] = []
        for next in codes {
            for mods in [0, shift] {
                var state = dead
                let text = read(next, mods, &state)
                // Some layouts give the space with the accent.
                out.append(next == space ? text.trimmingCharacters(in: .whitespaces) : text)
            }
        }
        return out
    }

    private static func isNeeded(_ text: String, _ languages: [CharacterSet]) -> Bool {
        let scalars = text.precomposedStringWithCanonicalMapping.unicodeScalars
        guard scalars.count == 1, let one = scalars.first else { return false }
        if one == "€" { return true }
        if one.isASCII { return one.value > 0x20 && one.value < 0x7F && !one.properties.isAlphabetic }
        return one.properties.isAlphabetic && languages.contains { $0.contains(one) }
    }
}
