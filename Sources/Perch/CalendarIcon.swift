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
        // The first language of the Mac, also where Perch itself does not speak it.
        let locale = Locale(identifier: Locale.preferredLanguages.first ?? "en")
        var weekly = false
        if #available(macOS 26, *) { weekly = true }
        return draw(words(Date(), locale: locale, weekly: weekly), on: plain, weekly: weekly)
    }

    static func words(_ date: Date, locale: Locale, weekly: Bool) -> Words {
        func text(_ format: String) -> String {
            let formatter = DateFormatter()
            formatter.locale = locale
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

        /// A line of text with its middle at a place of the page: 0 to 1 from the left and from the top.
        func write(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight, at y: CGFloat, _ color: CGColor) {
            var font = NSFont.systemFont(ofSize: size * page.height, weight: weight)
            func line() -> CTLine {
                CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
                    .font: font, NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
                ]))
            }
            let width = CTLineGetBoundsWithOptions(line(), .useGlyphPathBounds).width
            if width > page.width * 0.8 { font = NSFont.systemFont(ofSize: size * page.height * page.width * 0.8 / width, weight: weight) }
            let made = line()
            let bounds = CTLineGetBoundsWithOptions(made, .useGlyphPathBounds)
            context.textPosition = CGPoint(
                x: page.left + page.width / 2 - bounds.midX,
                y: CGFloat(side) - page.top - page.height * y - font.capHeight / 2
            )
            CTLineDraw(made, context)
        }
        let ink = page.dark ? CGColor(gray: 1, alpha: 0.95) : CGColor(gray: weekly ? 0.1 : 0.2, alpha: 1)
        let red = page.colored ? CGColor(srgbRed: 1, green: 0.23, blue: 0.19, alpha: 1) : ink
        write(words.head, weekly ? 0.2 : 0.17, .semibold, at: weekly ? 0.22 : 0.17, weekly ? red : CGColor(gray: 1, alpha: 1))
        write(words.day, weekly ? 0.6 : 0.56, weekly ? .regular : .light, at: weekly ? 0.62 : 0.62, ink)
        return context.makeImage().map { NSImage(cgImage: $0, size: NSSize(width: side / 2, height: side / 2)) }
    }
}

/// The page in the picture of Calendar's icon: where it is, and what was on it cleared away.
/// Pixels are read as red, green, blue and alpha, premultiplied, from the top left.
struct CalendarPage {
    let left: CGFloat, top: CGFloat, width: CGFloat, height: CGFloat
    /// The page is dark, as with the dark icons of macOS 26.
    let dark: Bool
    /// The top of the page is red. The clear and the tinted icons have no color of their own.
    let colored: Bool

    init?(_ pixels: UnsafeMutableBufferPointer<UInt32>, side: Int, weekly: Bool) {
        func alpha(_ x: Int, _ y: Int) -> Int { Int(pixels[y * side + x] >> 24) }
        func part(_ x: Int, _ y: Int, _ shift: UInt32) -> Int { Int(pixels[y * side + x] >> shift & 255) }
        let half = side / 2
        guard let left = (0..<half).first(where: { alpha($0, half) > 127 }), let right = (half..<side).last(where: { alpha($0, half) > 127 }),
              let top = (0..<half).first(where: { alpha(half, $0) > 127 }), let bottom = (half..<side).last(where: { alpha(half, $0) > 127 }),
              right - left > side / 2, bottom - top > side / 2
        else { return nil }
        let (width, height) = (right - left + 1, bottom - top + 1)
        // Beside the words, in the band at the top and under it.
        let free = left + width / 10
        func red(_ y: Int) -> Bool { part(free, y, 0) - max(part(free, y, 8), part(free, y, 16)) > 60 }
        let foot = bottom - height / 10
        colored = red(top + height / 8)
        dark = part(free, foot, 0) + part(free, foot, 8) + part(free, foot, 16) < 3 * 128
        (self.left, self.top, self.width, self.height) = (CGFloat(left), CGFloat(top), CGFloat(width), CGFloat(height))
        // Every row takes the color it has there. A page that has no band has the color under the band all over.
        let start = weekly ? (top + height / 8...foot).first { !red($0) }.map { $0 + height / 25 } ?? top : top
        for y in top...bottom {
            if !weekly, y < top + height / 16 || y > bottom - height / 16 { continue }
            let clean = pixels[min(max(y, start), foot) * side + free]
            for x in weekly ? left...right : free...(right - width / 10) where alpha(x, y) > 127 {
                pixels[y * side + x] = alpha(x, y) == 255 ? clean : Self.faded(clean, alpha(x, y))
            }
        }
    }

    /// A color at the edge of the picture, where less of it is seen.
    private static func faded(_ color: UInt32, _ alpha: Int) -> UInt32 {
        [0, 8, 16, 24].reduce(UInt32(0)) { $0 | (color >> $1 & 255) * UInt32(alpha) / 255 << $1 }
    }
}
