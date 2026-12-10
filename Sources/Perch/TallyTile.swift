import SwiftUI

// The Calculator tile on the Dock: the total of one sheet, or its last lines with their answers. It
// shows the sheet chosen for it, or else the sheet edited last. A click opens that sheet.

@MainActor
enum TallyTileSource {
    /// The sheet the tile shows.
    static func sheet(_ store: TallyStore) -> TallySheet? { store.sheets.first(where: \.pinned) ?? store.ordered.first }

    private static var last: (sheet: TallySheet, stamp: Int, read: TallyReadSheet)?

    /// The sheet worked out. It is kept until the sheet, the rates, the definition sheet or the
    /// hour changes, so the Dock does not work it out again each time it is drawn.
    static func read(_ sheet: TallySheet) -> TallyReadSheet {
        var hasher = Hasher()
        hasher.combine(CurrencyRates.shared.rates)
        hasher.combine(ToolPrefs.shared.tallyDividers)
        hasher.combine(Int(Date().timeIntervalSince1970 / 3600))
        if let source = TallyStore.shared.sheets.first(where: \.defines), source.id != sheet.id {
            for line in source.lines { hasher.combine(line.text) }
        }
        let stamp = hasher.finalize()
        if let last, last.stamp == stamp, last.sheet == sheet { return last.read }
        let read = TallyReading.read(sheet)
        last = (sheet, stamp, read)
        return read
    }

    /// The last lines with answers, in the order of the sheet.
    static func lines(_ read: TallyReadSheet, count: Int) -> [TallyRow] {
        Array(read.rows.filter { $0.answer != nil && $0.kind != .heading && $0.kind != .divider }.suffix(count))
    }

    /// What a line is called in the little room of the tile: its label where it has one
    /// ("Flights" for "Flights: $1,240"), or else its text.
    static func label(_ row: TallyRow) -> String {
        let ns = row.text as NSString
        if let range = row.tokens.first(where: { $0.1 == .label })?.0, range.length > 0, NSMaxRange(range) <= ns.length {
            let label = ns.substring(with: range).trimmingCharacters(in: CharacterSet(charactersIn: ":").union(.whitespaces))
            if !label.isEmpty { return label }
        }
        return row.text.trimmingCharacters(in: .whitespaces)
    }
}

struct TallyTile: View {
    let spec: TileSpec
    @Environment(\.tile) private var t
    @ObservedObject private var prefs = ToolPrefs.shared

    var body: some View {
        if prefs.tally {
            TallyTileFace(spec: spec)
        } else {
            TileShell(spec.size) {
                Text("Off")
                    .font(t.text(9.5, .semibold))
                    .foregroundStyle(t.dim)
            }
            .help("The calculator is off. Turn it on in Settings, Calculator.")
            .contextMenu { TileMenu(spec: spec) }
        }
    }
}

private struct TallyTileFace: View {
    let spec: TileSpec
    @Environment(\.tile) private var t
    @ObservedObject private var store = TallyStore.shared
    @ObservedObject private var rates = CurrencyRates.shared

    var body: some View {
        let sheet = TallyTileSource.sheet(store)
        let read = sheet.map { TallyTileSource.read($0) }
        TileShell(spec.size) {
            switch spec.size {
            case .compact:
                figure(read, size: 12.5).padding(.horizontal, 5 * t.u)
            case .medium:
                lines(read).padding(.horizontal, 9 * t.u)
            case .wide:
                HStack(spacing: 9 * t.u) {
                    figure(read, size: 14, leading: true).frame(width: 78 * t.u, alignment: .leading)
                    Rectangle().fill(t.faint).frame(width: 1).padding(.vertical, 9 * t.u)
                    lines(read)
                }
                .padding(.horizontal, 10 * t.u)
            }
        }
        .onTapGesture {
            if let sheet { TallyWindow.shared.open(sheet.id) } else { TallyWindow.shared.show() }
        }
        .help(summary(read))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary(read))
        .accessibilityAddTraits(.isButton)
        .contextMenu {
            Toggle("Sheet Edited Last", isOn: Binding(
                get: { !store.sheets.contains(where: \.pinned) },
                set: { _ in if let pinned = store.sheets.first(where: \.pinned) { store.setPinned(false, of: pinned.id) } }
            ))
            ForEach(store.ordered.prefix(12)) { sheet in
                Toggle(sheet.title, isOn: Binding(get: { sheet.pinned }, set: { store.setPinned($0, of: sheet.id) }))
            }
            Divider()
            Button("New Sheet") { TallyWindow.shared.newSheet() }
            Divider()
            TileMenu(spec: spec)
        }
    }

    private func summary(_ read: TallyReadSheet?) -> String {
        guard let read else { return "Calculator" }
        guard let total = read.total else { return read.title }
        return read.title + ": " + total.name.lowercased() + " " + total.answer
    }

    /// The figure of the sheet over the sheet's name.
    private func figure(_ read: TallyReadSheet?, size: CGFloat, leading: Bool = false) -> some View {
        VStack(alignment: leading ? .leading : .center, spacing: 3 * t.u) {
            Text(read?.total?.answer ?? "–")
                .font(t.mono(size, .bold))
                .foregroundStyle(read?.total == nil ? t.dim : t.fg)
                .lineLimit(1)
                .minimumScaleFactor(0.45)
            Text(read?.title ?? "Calculator")
                .font(t.text(8.5, .semibold))
                .foregroundStyle(t.dim)
                .lineLimit(1)
        }
    }

    /// The last three lines with answers: what each is at the left, its answer at the right.
    private func lines(_ read: TallyReadSheet?) -> some View {
        let rows = read.map { TallyTileSource.lines($0, count: 3) } ?? []
        return VStack(alignment: .leading, spacing: 3.5 * t.u) {
            if rows.isEmpty {
                Text(read?.title ?? "Calculator")
                    .font(t.text(10, .semibold))
                    .lineLimit(1)
                Text("No answers yet")
                    .font(t.text(8.5, .semibold))
                    .foregroundStyle(t.dim)
                    .lineLimit(1)
            } else {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 6 * t.u) {
                        Text(TallyTileSource.label(row))
                            .font(t.text(9, .medium))
                            .foregroundStyle(t.dim)
                            .lineLimit(1)
                        Spacer(minLength: 2 * t.u)
                        Text(row.answer ?? "")
                            .font(t.mono(9, row.kind == .subtotal ? .bold : .semibold))
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
