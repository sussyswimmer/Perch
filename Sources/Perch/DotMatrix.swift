import SwiftUI

// The dot-matrix renderer. One component draws every LED-style thing in the dock: the clock,
// the day grids and the dot glyphs. Dots are drawn in the ink only (white, black or a grey), and
// never glow.

enum DotFont {
    /// 5-by-7 glyphs, one string per row. Narrow glyphs use fewer columns.
    private static let glyphs: [Character: [String]] = [
        "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
        "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
        "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
        "3": ["11111", "00010", "00100", "00010", "00001", "10001", "01110"],
        "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
        "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
        "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
        "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
        "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
        "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
        "A": ["01110", "10001", "10001", "10001", "11111", "10001", "10001"],
        "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
        "C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
        "D": ["11100", "10010", "10001", "10001", "10001", "10010", "11100"],
        "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
        "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
        "G": ["01110", "10001", "10000", "10111", "10001", "10001", "01111"],
        "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
        "I": ["111", "010", "010", "010", "010", "010", "111"],
        "J": ["00111", "00010", "00010", "00010", "00010", "10010", "01100"],
        "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
        "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
        "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
        "N": ["10001", "10001", "11001", "10101", "10011", "10001", "10001"],
        "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
        "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
        "Q": ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
        "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
        "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
        "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
        "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
        "V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
        "W": ["10001", "10001", "10001", "10101", "10101", "10101", "01010"],
        "X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
        "Y": ["10001", "10001", "10001", "01010", "00100", "00100", "00100"],
        "Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
        ":": ["0", "0", "1", "0", "1", "0", "0"],
        ".": ["0", "0", "0", "0", "0", "0", "1"],
        "-": ["000", "000", "000", "111", "000", "000", "000"],
        "+": ["000", "000", "010", "111", "010", "000", "000"],
        "/": ["00001", "00010", "00010", "00100", "01000", "01000", "10000"],
        "%": ["11000", "11001", "00010", "00100", "01000", "10011", "00011"],
        "°": ["010", "101", "010", "000", "000", "000", "000"],
        "!": ["1", "1", "1", "1", "1", "0", "1"],
        "?": ["01110", "10001", "00001", "00010", "00100", "00000", "00100"],
        ",": ["00", "00", "00", "00", "00", "01", "10"],
        "'": ["1", "1", "0", "0", "0", "0", "0"],
        "&": ["01100", "10010", "10100", "01000", "10101", "10010", "01101"],
        " ": ["00", "00", "00", "00", "00", "00", "00"],
    ]

    static let rows = 7

    /// The lit cells of a line of text: seven rows, one empty column between glyphs.
    static func cells(_ text: String) -> [[Bool]] {
        var out = Array(repeating: [Bool](), count: rows)
        var first = true
        for character in text.uppercased() {
            guard let glyph = glyphs[character] else { continue }
            for row in 0..<rows {
                if !first { out[row].append(false) }
                out[row].append(contentsOf: glyph[row].map { $0 == "1" })
            }
            first = false
        }
        return out
    }
}

/// Text on a full field of LED dots: the unlit dots stay faintly visible, like a real panel.
struct DotDisplay: View {
    let text: String
    var lit: Color
    var unlit: Color
    /// Kept for callers. The film draws no glow, so it does nothing.
    var glow = false
    /// False draws only the lit dots, for small labels on a plain background.
    var field = true
    @Environment(\.tile) private var t

    var body: some View {
        let lit = self.lit.unhued(t.fg)
        let unlit = self.unlit.unhued(t.fg)
        Canvas { context, size in
            let cells = DotFont.cells(text)
            let columns = cells.first?.count ?? 0
            guard columns > 0, size.width > 4, size.height > 4 else { return }
            // The pitch that fits the text with a one-dot margin in both directions.
            let pitch = min(size.height / CGFloat(DotFont.rows + 2), size.width / CGFloat(columns + 2))
            let totalColumns = field ? max(columns, Int(size.width / pitch)) : columns
            let totalRows = field ? max(DotFont.rows, Int(size.height / pitch)) : DotFont.rows
            let originX = (size.width - CGFloat(totalColumns) * pitch) / 2
            let originY = (size.height - CGFloat(totalRows) * pitch) / 2
            let startColumn = (totalColumns - columns) / 2
            let startRow = (totalRows - DotFont.rows) / 2
            let diameter = pitch * 0.72
            var on = Path()
            var off = Path()
            for row in 0..<totalRows {
                for column in 0..<totalColumns {
                    let rect = CGRect(
                        x: originX + CGFloat(column) * pitch + (pitch - diameter) / 2,
                        y: originY + CGFloat(row) * pitch + (pitch - diameter) / 2,
                        width: diameter, height: diameter
                    )
                    let r = row - startRow
                    let c = column - startColumn
                    if r >= 0, r < DotFont.rows, c >= 0, c < columns, cells[r][c] {
                        on.addEllipse(in: rect)
                    } else if field {
                        off.addEllipse(in: rect)
                    }
                }
            }
            context.fill(off, with: .color(unlit))
            context.fill(on, with: .color(lit))
        }
        .accessibilityLabel(text)
    }
}

/// A grid of dots where the first ones are filled: days gone by, sessions done.
struct DotField: View {
    let columns: Int
    let rows: Int
    /// Dots filled, counting along rows from the top left.
    let filled: Int
    /// Dots that exist. Cells past this stay empty, so a short last row is possible.
    let total: Int
    var lit: Color
    var unlit: Color
    /// The dot drawn in the highlight color (today), if any.
    var marked: Int?
    var mark: Color = .white
    /// True fills column by column, for a year laid out in weeks.
    var byColumn = false
    @Environment(\.tile) private var t

    var body: some View {
        let lit = self.lit.unhued(t.fg)
        let unlit = self.unlit.unhued(t.fg)
        let mark = self.mark.unhued(t.fg)
        Canvas { context, size in
            guard columns > 0, rows > 0 else { return }
            let pitch = min(size.width / CGFloat(columns), size.height / CGFloat(rows))
            let originX = (size.width - CGFloat(columns) * pitch) / 2
            let originY = (size.height - CGFloat(rows) * pitch) / 2
            let diameter = pitch * 0.7
            var on = Path()
            var off = Path()
            var today = Path()
            for index in 0..<min(total, columns * rows) {
                let column = byColumn ? index / rows : index % columns
                let row = byColumn ? index % rows : index / columns
                let rect = CGRect(
                    x: originX + CGFloat(column) * pitch + (pitch - diameter) / 2,
                    y: originY + CGFloat(row) * pitch + (pitch - diameter) / 2,
                    width: diameter, height: diameter
                )
                if index == marked {
                    today.addEllipse(in: rect)
                } else if index < filled {
                    on.addEllipse(in: rect)
                } else {
                    off.addEllipse(in: rect)
                }
            }
            context.fill(off, with: .color(unlit))
            context.fill(on, with: .color(lit))
            context.fill(today, with: .color(mark))
        }
    }
}

/// A small picture made of dots, from rows of "1" and "0".
struct DotGlyph: View {
    let rows: [String]
    var color: Color
    @Environment(\.tile) private var t

    var body: some View {
        let color = self.color.unhued(t.fg)
        Canvas { context, size in
            let columns = rows.map(\.count).max() ?? 0
            guard columns > 0, !rows.isEmpty else { return }
            let pitch = min(size.width / CGFloat(columns), size.height / CGFloat(rows.count))
            let originX = (size.width - CGFloat(columns) * pitch) / 2
            let originY = (size.height - CGFloat(rows.count) * pitch) / 2
            let diameter = pitch * 0.74
            var path = Path()
            for (r, line) in rows.enumerated() {
                for (c, cell) in line.enumerated() where cell == "1" {
                    path.addEllipse(in: CGRect(
                        x: originX + CGFloat(c) * pitch + (pitch - diameter) / 2,
                        y: originY + CGFloat(r) * pitch + (pitch - diameter) / 2,
                        width: diameter, height: diameter
                    ))
                }
            }
            context.fill(path, with: .color(color))
        }
    }

    static let arrowDown = ["0001000", "0001000", "0001000", "1001001", "0101010", "0011100", "0001000", "0000000", "1111111"]
    static let grid = ["11011", "11011", "00000", "11011", "11011"]
}
