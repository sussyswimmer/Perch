import Foundation

// The functions of a sheet, behind their phrases in TallyEngine.swift: "larger of 100 and
// 200", "gcd of 20 and 30", "25 combination 3", "clamp 26 between 5 and 25".

extension TallyEngine {
    /// Two amounts as numbers that can be set side by side: both of one kind.
    private func sideBySide(_ a: TallyAmount, _ b: TallyAmount) -> (Double, Double)? {
        guard a.form == b.form, a.text == nil, b.text == nil, (a.moment == nil) == (b.moment == nil), a.dims == b.dims,
              a.base.isFinite, b.base.isFinite else { return nil }
        return (a.base, b.base)
    }

    /// The larger or the smaller of two amounts, as it was written.
    func pick(_ a: TallyAmount, _ b: TallyAmount, larger: Bool) -> TallyAmount? {
        guard let (x, y) = sideBySide(a, b) else { return nil }
        return (x >= y) == larger ? a : b
    }

    /// An amount kept between two others.
    func clamp(_ a: TallyAmount, _ low: TallyAmount, _ high: TallyAmount) -> TallyAmount? {
        guard let (x, least) = sideBySide(a, low), let (_, most) = sideBySide(a, high) else { return nil }
        let (bottom, top) = least <= most ? (low, high) : (high, low)
        if x < min(least, most) { return bottom }
        if x > max(least, most) { return top }
        return a
    }

    private func whole(_ a: TallyAmount) -> Int64? {
        guard a.isBare, a.text == nil, a.base == a.base.rounded(), abs(a.base) < 9e15 else { return nil }
        return Int64(a.base)
    }

    /// A whole number between two whole numbers, both included.
    func random(_ a: TallyAmount, _ b: TallyAmount) -> TallyAmount? {
        guard let x = whole(a), let y = whole(b) else { return nil }
        return TallyAmount(base: Double(Int64.random(in: min(x, y)...max(x, y))))
    }

    /// The greatest common divisor of two whole numbers, or their least common multiple.
    func divisor(_ a: TallyAmount, _ b: TallyAmount, multiple: Bool) -> TallyAmount? {
        guard let first = whole(a), let second = whole(b) else { return nil }
        var (x, y) = (abs(first), abs(second))
        while y != 0 { (x, y) = (y, x % y) }
        guard multiple else { return TallyAmount(base: Double(x)) }
        guard x != 0 else { return TallyAmount(base: 0) }
        let (product, overflow) = (abs(first) / x).multipliedReportingOverflow(by: abs(second))
        return overflow ? nil : TallyAmount(base: Double(product))
    }

    /// The ways to pick some of a number of things: in order (permutations) or not (combinations).
    func arrangements(_ a: TallyAmount, _ b: TallyAmount, ordered: Bool) -> TallyAmount? {
        guard let n = whole(a), let r = whole(b), r >= 0, n >= r, n <= 10_000 else { return nil }
        var result = 1.0
        if ordered {
            for k in 0..<r { result *= Double(n - k) }
        } else {
            let few = min(r, n - r)
            for k in 0..<few { result = result * Double(n - k) / Double(k + 1) }
            result = result.rounded()
        }
        return result.isFinite ? TallyAmount(base: result) : nil
    }
}
