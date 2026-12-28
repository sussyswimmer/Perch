import CoreText
import Foundation
// Temporary: for each script the font macOS takes for it when the text is in the font of the system, and whether that one has its letters itself.
let base = CTFontCreateUIFontForLanguage(.system, 14, nil)!
print("the font of the system is", CTFontCopyPostScriptName(base), "of the family", CTFontCopyFamilyName(base))
let signs: [(String, String)] = [("Latin", "a"), ("Vietnamese", "\u{1EC7}"), ("Greek", "\u{3B1}"), ("Cyrillic", "\u{436}"), ("CyrillicSupplement", "\u{501}"), ("CyrillicLast", "\u{52F}"), ("ArmenianFirst", "\u{531}"), ("Armenian", "\u{561}"), ("Hebrew", "\u{5D0}"), ("Arabic", "\u{627}"), ("Hindi", "\u{915}"), ("Thai", "\u{E01}"), ("Georgian", "\u{10D0}"),
    ("Korean", "\u{AC00}"), ("Chinese", "\u{4E2D}"), ("Japanese", "\u{3042}"), ("emoji", "\u{1F4F7}"), ("arrow", "\u{2192}"), ("bullet", "\u{2022}"), ("dash", "\u{2014}"), ("box", "\u{2500}"), ("check", "\u{2713}"), ("star", "\u{2605}")]
for (name, sign) in signs {
    let units = Array(sign.utf16); var glyphs = [CGGlyph](repeating: 0, count: units.count)
    let own = CTFontGetGlyphsForCharacters(base, units, &glyphs, units.count)
    let taken = CTFontCreateForString(base, sign as CFString, CFRange(location: 0, length: units.count)), other = CTFontCopyPostScriptName(taken) as String != CTFontCopyPostScriptName(base) as String
    print("FONT \(name) U+\(String(sign.unicodeScalars.first!.value, radix: 16, uppercase: true)): \(CTFontCopyPostScriptName(taken)), \(other ? "borrowed" : "of the system"), the system's font has it: \(own)")
}
