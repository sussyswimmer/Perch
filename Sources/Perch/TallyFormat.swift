import Foundation

// How Tally's answers read: the locale's separators, two places for money, other numbers trimmed,
// and suffixes for large numbers (1.2M) while notation is on.

struct TallyFormat {
    let grouping: String
    let decimal: String
    /// Large numbers as 1.2M, 3.4B and 5T.
    var notation: Bool
    /// Decimal places chosen for one line, shown in full: 2 gives 3.30. Nil leaves them to each kind of answer.
    var places: Int? = nil

    init(locale: Locale = .current, notation: Bool = true) {
        grouping = locale.groupingSeparator ?? ","
        decimal = locale.decimalSeparator ?? "."
        self.notation = notation
    }

    /// A number with at most this many decimals. Trailing zeros go unless the places are fixed.
    /// A number too small to show in two places keeps two significant digits instead of reading 0.
    func number(_ value: Double, places: Int = 2, fixed: Bool = false, grouped: Bool = true) -> String {
        guard value.isFinite else { return value.isNaN ? "?" : (value < 0 ? "-∞" : "∞") }
        let size = abs(value)
        if size >= 1e15 {
            let text = String(format: "%.4g", value)
            return decimal == "." ? text : text.replacingOccurrences(of: ".", with: decimal)
        }
        var places = min(max(self.places ?? places, 0), 12)
        let fixed = fixed || self.places != nil
        if !fixed, size > 0, size < 0.01 { places = min(12, Int(-floor(log10(size))) + 1) }
        var whole: String
        var fraction: String
        if size == size.rounded(.towardZero) {
            // A whole number needs no rounding, and most numbers on a sheet are whole.
            whole = String(UInt64(size))
            fraction = fixed ? String(repeating: "0", count: places) : ""
        } else {
            let parts = String(format: "%.\(places)f", size).split(separator: ".", maxSplits: 1).map(String.init)
            whole = parts[0]
            fraction = parts.count > 1 ? parts[1] : ""
            if !fixed { while fraction.hasSuffix("0") { fraction.removeLast() } }
        }
        let zero = whole.allSatisfy { $0 == "0" } && fraction.allSatisfy { $0 == "0" }
        if grouped, whole.count > 3 {
            var out = ""
            for (index, digit) in whole.enumerated() {
                if index > 0, (whole.count - index) % 3 == 0 { out += grouping }
                out.append(digit)
            }
            whole = out
        }
        return (value < 0 && !zero ? "-" : "") + whole + (fraction.isEmpty ? "" : decimal + fraction)
    }

    /// 1.2M, 3.4B, 5T; nil when notation is off or the number is under a million.
    func compact(_ value: Double) -> String? {
        guard notation, value.isFinite else { return nil }
        let size = abs(value)
        guard size < 1e15, let step = [(1e12, "T"), (1e9, "B"), (1e6, "M")].first(where: { size >= $0.0 }) else { return nil }
        return number(value / step.0) + step.1
    }

    func plain(_ value: Double) -> String { compact(value) ?? number(value) }

    func money(_ value: Double, code: String) -> String {
        let body = compact(abs(value)) ?? number(abs(value), places: TallyUnits.decimals(for: code), fixed: true)
        let zero = body.allSatisfy { !$0.isNumber || $0 == "0" }
        return (value < 0 && !zero ? "-" : "") + TallyUnits.sign(for: code) + body
    }

    /// A share as a percentage: 0.1667 reads 16.67%.
    func percent(_ share: Double) -> String { number(share * 100) + "%" }

    func multiplier(_ value: Double) -> String { number(value) + "x" }

    func quantity(_ value: Double, unit: TallyUnit) -> String {
        if unit.clock { return clock(seconds: value * unit.scale) }
        let shown = compact(value) ?? number(value)
        // The label follows the number as shown, so 1.000001 days reads "1 day".
        let label = unit.label(for: (value * 100).rounded() / 100)
        return shown + (unit.symbol == "°" ? "" : " ") + label
    }

    /// Hours, minutes and seconds: "6h 0m 0s".
    func clock(seconds: Double) -> String {
        let total = Int(abs(seconds).rounded())
        let text = String(total / 3600) + "h " + String(total % 3600 / 60) + "m " + String(total % 60) + "s"
        return seconds < 0 ? "-" + text : text
    }

    /// The simplest fraction for a number, from its continued fraction: 0.5 reads 1/2.
    func fraction(_ value: Double) -> String? {
        guard value.isFinite else { return nil }
        let target = abs(value)
        var x = target
        var (h1, h0, k1, k0) = (1.0, 0.0, 0.0, 1.0)
        for _ in 0..<40 {
            let a = floor(x)
            (h1, h0) = (a * h1 + h0, h1)
            (k1, k0) = (a * k1 + k0, k1)
            if abs(target - h1 / k1) <= 1e-9 * max(1, target) { break }
            let rest = x - a
            guard rest > 1e-12, k1 < 1e6 else { break }
            x = 1 / rest
        }
        guard k1 > 0, k1 <= 1e6, abs(target - h1 / k1) <= 1e-6 * max(1, target) else { return nil }
        let sign = value < 0 ? "-" : ""
        return k1 == 1 ? sign + number(h1, grouped: false) : sign + number(h1, grouped: false) + "/" + number(k1, grouped: false)
    }
}
