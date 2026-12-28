import AppKit

/// The icon of Calendar with today's date on it. macOS gives every app the picture in the app: a page
/// of July 17, or since macOS 26 a page without a day. In the Dock, Calendar draws the day itself.
/// Perch cannot ask it to, so it takes macOS's picture, which has the look the Mac is set to, clears
/// the page and writes the day on it as Calendar does.
enum CalendarIcon {
    /// What is written on the page: the month, or since macOS 26 the day of the week, and the day.
    struct Words: Equatable {
        var head: String
        var day: String
    }

    /// True for Calendar itself. Other apps can have the same name.
    static func isCalendar(_ path: String) -> Bool {
        path.hasSuffix("/Calendar.app") && Bundle(path: path)?.bundleIdentifier == "com.apple.iCal"
    }

    /// Today's picture, or nil when macOS's cannot be drawn on: the app then keeps that one.
    static func today(on plain: NSImage) -> NSImage? {
        var weekly = false
        if #available(macOS 26, *) { weekly = true }
        return draw(words(Date(), locale: locale, weekly: weekly), on: plain, weekly: weekly)
    }

    /// The first language of the Mac, also where Perch itself does not speak it, with the calendar the
    /// Mac is set to: it need not be the usual one of that language. The digits are those of the
    /// language: macOS tells an app that only speaks English the digits of English.
    static var locale: Locale {
        let now = Locale.current
        var parts = Locale.Components(locale: now)
        parts.languageComponents = Locale.Language.Components(identifier: Locale.preferredLanguages.first ?? "en")
        parts.calendar = now.calendar.identifier
        return Locale(components: parts)
    }

    static func words(_ date: Date, locale: Locale, weekly: Bool) -> Words {
        func text(_ format: String) -> String {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.formattingContext = .beginningOfSentence
            formatter.dateFormat = format
            return formatter.string(from: date)
        }
        return Words(head: weekly ? text("ccc") : text("LLL").uppercased(with: locale), day: text("d"))
    }

    static func draw(_ words: Words, on plain: NSImage, weekly: Bool) -> NSImage? {
        let side = 512
        var box = CGRect(x: 0, y: 0, width: side, height: side)
        guard let picture = plain.cgImage(forProposedRect: &box, context: nil, hints: nil),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ),
              let data = context.data
        else { return nil }
        context.interpolationQuality = .high
        context.draw(picture, in: CGRect(x: 0, y: 0, width: side, height: side))
        let pixels = UnsafeMutableBufferPointer(start: data.bindMemory(to: UInt32.self, capacity: side * side), count: side * side)
        guard let page = CalendarPage(pixels, side: side, weekly: weekly) else { return nil }

        // The Dock writes on a tile of 128 points, and the letters of the Mac's font are wider and
        // stronger at a small size than at a large one. So the text is set at that size and drawn larger.
        let scale = CGFloat(side) / 128
        context.scaleBy(x: scale, y: scale)
        let (left, top, across, down) = (page.left / scale, page.top / scale, page.width / scale, page.height / scale)
        /// A line of text with its middle at a height of the page, 0 to 1 from the top.
        func write(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight, at y: CGFloat, _ tone: CalendarPage.Tone) {
            let color = CGColor(srgbRed: CGFloat(tone.x) / 255, green: CGFloat(tone.y) / 255, blue: CGFloat(tone.z) / 255, alpha: 1)
            func line(_ font: NSFont) -> CTLine {
                CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
                    .font: font, NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
                ]))
            }
            var font = NSFont.systemFont(ofSize: size * down, weight: weight)
            var width = CGFloat(CTLineGetTypographicBounds(line(font), nil, nil, nil))
            if width > across * 0.8 {
                font = NSFont.systemFont(ofSize: font.pointSize * across * 0.8 / width, weight: weight)
                width = across * 0.8
            }
            context.textPosition = CGPoint(x: left + (across - width) / 2, y: 128 - top - down * y - font.capHeight / 2)
            CTLineDraw(line(font), context)
        }
        write(words.head, weekly ? 0.201 : 0.203, .semibold, at: weekly ? 0.225 : 0.168, page.head)
        write(words.day, weekly ? 0.625 : 0.618, weekly ? .regular : .light, at: weekly ? 0.615 : 0.62, page.ink)
        return context.makeImage().map { NSImage(cgImage: $0, size: NSSize(width: side / 2, height: side / 2)) }
    }
}

/// The page in the picture of Calendar's icon: where it is, and what was on it cleared away. There is
/// none in a picture that looks another way than it does on macOS 15 and 26.
/// Pixels are read as red, green, blue and alpha, premultiplied, from the top left.
struct CalendarPage {
    /// Red, green and blue, 0 to 255.
    typealias Tone = SIMD3<Float>

    let left: CGFloat, top: CGFloat, width: CGFloat, height: CGFloat
    /// The colors of the two lines: the month or the weekday, and the day.
    let head: Tone, ink: Tone

    init?(_ pixels: UnsafeMutableBufferPointer<UInt32>, side: Int, weekly: Bool) {
        func alpha(_ x: Int, _ y: Int) -> Float { Float(pixels[y * side + x] >> 24) }
        func tone(_ x: Int, _ y: Int) -> Tone {
            let p = pixels[y * side + x]
            return Tone(Float(p & 255), Float(p >> 8 & 255), Float(p >> 16 & 255)) * (255 / max(alpha(x, y), 1))
        }
        func set(_ x: Int, _ y: Int, _ tone: Tone) {
            let c = (tone.clamped(lowerBound: Tone(repeating: 0), upperBound: Tone(repeating: 255)) * (alpha(x, y) / 255)).rounded(.toNearestOrEven)
            pixels[y * side + x] = pixels[y * side + x] & 0xFF00_0000 | UInt32(c.x) | UInt32(c.y) << 8 | UInt32(c.z) << 16
        }
        func far(_ a: Tone, _ b: Tone) -> Float { let d = a - b; return max(abs(d.x), abs(d.y), abs(d.z)) }

        let half = side / 2
        guard let left = (0..<half).first(where: { alpha($0, half) > 127 }), let right = (half..<side).last(where: { alpha($0, half) > 127 }),
              let top = (0..<half).first(where: { alpha(half, $0) > 127 }), let bottom = (half..<side).last(where: { alpha(half, $0) > 127 }),
              right - left > half, bottom - top > half
        else { return nil }
        let (width, height) = (right - left + 1, bottom - top + 1)
        (self.left, self.top, self.width, self.height) = (CGFloat(left), CGFloat(top), CGFloat(width), CGFloat(height))
        // Beside what is on the page a column of it is free, from the band at the top to near the foot.
        let free = left + width / 10
        let foot = bottom - height / 8
        guard let edge = (top + height / 10...top + height * 2 / 5).first(where: { far(tone(free, $0), tone(free, $0 - height / 40)) > 40 }) else { return nil }
        let band = tone(free, edge - height / 20)
        let red = band.x - max(band.y, band.z) > 60

        guard weekly else {
            // The band stays, the month and the day go. The paper on their left is laid over them, turned
            // over again and again: it has a fine grain and grows darker toward the foot. On the way
            // it takes on the light of the paper on their right.
            guard red else { return nil }
            (head, ink) = (Tone(repeating: 250), Tone(repeating: 34))
            let start = left + width / 5, end = right - width / 5, strip = width / 8
            for y in top + height / 12...bottom - height / 8 {
                func light(_ from: Int) -> Tone { (from..<from + strip).map { tone($0, y) }.reduce(Tone(repeating: 0), +) / Float(strip) }
                let change = (light(end + 1) - light(start - strip)) / Float(end - start)
                for x in start...end {
                    let along = (x - start) % (strip * 2)
                    set(x, y, tone(start - 1 - min(along, strip * 2 - 1 - along), y) + change * Float(x - start))
                }
            }
            return
        }

        // The band goes too. Up there the page goes on as it does in the middle, where it grows lighter
        // toward the top, and its rim is that of the foot, seen from the other side.
        let middle = top + height * 2 / 5
        func even(_ y: Int) -> Tone { (y - 4..<y + 4).map { tone(free, $0) }.reduce(Tone(repeating: 0), +) / 8 }
        let light = even(middle)
        guard far(band, light) > 40 else { return nil }
        let step = (light - even(foot)) / Float(foot - middle)
        func clean(_ y: Int) -> Tone { y < middle || y > foot ? light + step * Float(middle - y) : tone(free, y) }
        // The dots of the month have the color to write in: another one with every style of the icons.
        var (dot, most) = (light, Float(0))
        for y in middle...foot {
            for x in left + width / 7...right - width / 7 where far(tone(x, y), clean(y)) > most {
                (dot, most) = (tone(x, y), far(tone(x, y), clean(y)))
            }
        }
        guard most > 60 else { return nil }
        let dark = light.x < 128
        ink = red ? Tone(repeating: dark ? 236 : 28) : dot
        head = red ? Tone(255, 56, 60) : (dot + light) / 2
        let rim = height / 40
        for y in max(top - 2, 0)...foot {
            let start = (left...right).first { alpha($0, y) > 127 } ?? right, end = (left...right).last { alpha($0, y) > 127 } ?? left
            for x in max(left - 2, 0)...min(right + 2, side - 1) {
                if y >= top + rim, x >= start + rim, x <= end - rim {
                    set(x, y, clean(y))
                } else if y < edge + rim {
                    let (across, below) = (left + right - x, bottom + top - y)
                    set(x, y, clean(y) + tone(across, below) - clean(below))
                }
            }
        }
    }
}
