import Foundation

// The units Tally reads and shows. Each unit is a scale on a base (metres, kilograms, seconds,
// kelvin, bytes, radians, pixels, US dollars) and a dimension that says which bases it is made of,
// so the engine can multiply metres by metres and find square metres. Nothing here knows about
// sheets or windows, so the engine can be checked on its own.

/// Which bases a quantity is made of, each with its power: square metres are length 2.
struct TallyDims: Hashable {
    private(set) var powers: [String: Int]

    init(_ powers: [String: Int] = [:]) { self.powers = powers.filter { $0.value != 0 } }

    static let none = TallyDims()
    static let length = TallyDims(["length": 1])
    static let mass = TallyDims(["mass": 1])
    static let time = TallyDims(["time": 1])
    static let temperature = TallyDims(["temperature": 1])
    static let data = TallyDims(["data": 1])
    static let angle = TallyDims(["angle": 1])
    static let pixel = TallyDims(["pixel": 1])
    static let money = TallyDims(["money": 1])

    /// A unit made up in a sheet, such as the "operations" of "3 operations/second".
    static func custom(_ name: String) -> TallyDims { TallyDims(["custom:" + name: 1]) }

    var isNone: Bool { powers.isEmpty }

    /// The name of a made-up unit, when this is one on its own.
    var customName: String? {
        guard powers.count == 1, let (key, power) = powers.first, power == 1, key.hasPrefix("custom:") else { return nil }
        return String(key.dropFirst(7))
    }

    static func * (a: TallyDims, b: TallyDims) -> TallyDims {
        var sum = a.powers
        for (key, power) in b.powers { sum[key, default: 0] += power }
        return TallyDims(sum)
    }

    static func / (a: TallyDims, b: TallyDims) -> TallyDims { a * b.raised(to: -1) }

    func raised(to power: Int) -> TallyDims { TallyDims(powers.mapValues { $0 * power }) }
}

/// One unit: how it shows in an answer, and how many base units one of it is.
struct TallyUnit: Hashable {
    /// What an answer shows: "km", "m²", "$".
    var symbol: String
    /// Shown instead of the symbol when the amount is not one: "days".
    var plural: String? = nil
    /// The full name, for menus: "kilometres".
    var name: String
    var dims: TallyDims
    /// How many base units one of this is. For money it is per US dollar, and the rate of the day is applied on top.
    var scale: Double
    /// Temperatures only: base = value × scale + offset.
    var offset: Double = 0
    /// The ISO code, for money and rates of money.
    var currency: String? = nil
    /// Shown as hours, minutes and seconds: "6h 0m 0s".
    var clock = false

    func label(for amount: Double) -> String { abs(amount) == 1 ? symbol : (plural ?? symbol) }
    var isMoney: Bool { currency != nil && dims == .money }
    var isTemperature: Bool { dims == .temperature }
}

enum TallyUnits {
    private struct Entry {
        let unit: TallyUnit
        /// Matched in any case, plurals with an s found on their own.
        let names: [String]
        /// Matched only as written: "m" is metres, "M" is a million; "Mb" is megabits, "MB" megabytes.
        let exact: [String]
    }

    private static let entries: [Entry] = {
        var list: [Entry] = []
        func add(_ symbol: String, _ plural: String? = nil, _ name: String, _ dims: TallyDims, _ scale: Double, offset: Double = 0, names: [String] = [], exact: [String] = []) {
            list.append(Entry(unit: TallyUnit(symbol: symbol, plural: plural, name: name, dims: dims, scale: scale, offset: offset), names: names, exact: exact))
        }
        let L = TallyDims.length, M = TallyDims.mass, T = TallyDims.time, D = TallyDims.data
        let area = L.raised(to: 2), volume = L.raised(to: 3), speed = L / T
        let energy = M * area / T.raised(to: 2), power = energy / T, force = M * L / T.raised(to: 2), pressure = force / area

        // Length. The first unit of each dimension is the one an answer falls back to.
        add("m", nil, "metres", L, 1, names: ["meter", "metre"], exact: ["m"])
        add("km", nil, "kilometres", L, 1000, names: ["km", "kms", "kilometer", "kilometre"])
        add("cm", nil, "centimetres", L, 0.01, names: ["cm", "centimeter", "centimetre"])
        add("mm", nil, "millimetres", L, 0.001, names: ["mm", "millimeter", "millimetre"])
        add("µm", nil, "micrometres", L, 1e-6, names: ["µm", "micrometer", "micrometre", "micron"])
        add("nm", nil, "nanometres", L, 1e-9, names: ["nm", "nanometer", "nanometre"])
        add("in", nil, "inches", L, 0.0254, names: ["inch", "inches"])
        add("ft", nil, "feet", L, 0.3048, names: ["ft", "foot", "feet"])
        add("yd", nil, "yards", L, 0.9144, names: ["yd", "yds", "yard"])
        add("mi", nil, "miles", L, 1609.344, names: ["mi", "mile"])
        add("nmi", nil, "nautical miles", L, 1852, names: ["nmi", "nautical mile"])
        add("ly", nil, "light years", L, 9.4607304725808e15, names: ["ly", "light year", "lightyear"])
        add("au", nil, "astronomical units", L, 1.495978707e11, names: ["au", "astronomical unit"])
        // Area and volume.
        add("m²", nil, "square metres", area, 1, names: ["m²", "m2", "sq m", "sqm", "square meter", "square metre"])
        add("km²", nil, "square kilometres", area, 1e6, names: ["km²", "km2", "sq km", "square kilometer", "square kilometre"])
        add("cm²", nil, "square centimetres", area, 1e-4, names: ["cm²", "cm2", "sq cm", "square centimeter", "square centimetre"])
        add("mm²", nil, "square millimetres", area, 1e-6, names: ["mm²", "mm2", "sq mm", "square millimeter", "square millimetre"])
        add("ft²", nil, "square feet", area, 0.09290304, names: ["ft²", "ft2", "sq ft", "sqft", "square foot", "square feet"])
        add("in²", nil, "square inches", area, 0.00064516, names: ["in²", "in2", "sq in", "square inch", "square inches"])
        add("yd²", nil, "square yards", area, 0.83612736, names: ["yd²", "yd2", "sq yd", "square yard"])
        add("mi²", nil, "square miles", area, 2589988.110336, names: ["mi²", "mi2", "sq mi", "square mile"])
        add("acre", "acres", "acres", area, 4046.8564224, names: ["acre", "ac"])
        add("ha", nil, "hectares", area, 10000, names: ["ha", "hectare"])
        add("m³", nil, "cubic metres", volume, 1, names: ["m³", "m3", "cubic meter", "cubic metre"])
        add("cm³", nil, "cubic centimetres", volume, 1e-6, names: ["cm³", "cm3", "cc", "cubic centimeter", "cubic centimetre"])
        add("L", nil, "litres", volume, 0.001, names: ["liter", "litre", "ltr"], exact: ["L", "l"])
        add("mL", nil, "millilitres", volume, 1e-6, names: ["ml", "milliliter", "millilitre"])
        add("ft³", nil, "cubic feet", volume, 0.028316846592, names: ["ft³", "ft3", "cubic foot", "cubic feet"])
        add("gal", nil, "gallons", volume, 0.003785411784, names: ["gal", "gallon"])
        add("qt", nil, "quarts", volume, 0.000946352946, names: ["qt", "quart"])
        add("pint", "pints", "pints", volume, 0.000473176473, names: ["pint"])
        add("cup", "cups", "cups", volume, 0.0002365882365, names: ["cup"])
        add("fl oz", nil, "fluid ounces", volume, 2.95735295625e-5, names: ["fl oz", "floz", "fluid ounce"])
        add("tbsp", nil, "tablespoons", volume, 1.478676478125e-5, names: ["tbsp", "tablespoon"])
        add("tsp", nil, "teaspoons", volume, 4.92892159375e-6, names: ["tsp", "teaspoon"])
        // Mass.
        add("kg", nil, "kilograms", M, 1, names: ["kg", "kgs", "kilogram", "kilo"])
        add("g", nil, "grams", M, 0.001, names: ["gram", "gramme"], exact: ["g"])
        add("mg", nil, "milligrams", M, 1e-6, names: ["mg", "milligram"])
        add("t", nil, "tonnes", M, 1000, names: ["tonne", "metric ton"], exact: ["t"])
        add("lb", nil, "pounds", M, 0.45359237, names: ["lb", "lbs", "pound"])
        add("oz", nil, "ounces", M, 0.028349523125, names: ["oz", "ounce"])
        add("stone", nil, "stone", M, 6.35029318, names: ["stone"])
        add("ton", "tons", "short tons", M, 907.18474, names: ["ton"])
        // Time. Days and longer show as words, as people write them.
        add("s", nil, "seconds", T, 1, names: ["sec", "secs", "second"], exact: ["s"])
        add("ms", nil, "milliseconds", T, 0.001, names: ["ms", "millisecond"])
        add("µs", nil, "microseconds", T, 1e-6, names: ["µs", "microsecond"])
        add("ns", nil, "nanoseconds", T, 1e-9, names: ["ns", "nanosecond"])
        add("min", nil, "minutes", T, 60, names: ["min", "mins", "minute"])
        add("h", nil, "hours", T, 3600, names: ["hr", "hrs", "hour"], exact: ["h"])
        add("day", "days", "days", T, 86400, names: ["day", "days"], exact: ["d"])
        add("week", "weeks", "weeks", T, 604_800, names: ["week", "wk", "wks"])
        add("month", "months", "months", T, 2_628_000, names: ["month", "mo", "mos"])
        add("year", "years", "years", T, 31_536_000, names: ["year", "yr", "yrs"], exact: ["y"])
        add("decade", "decades", "decades", T, 315_360_000, names: ["decade"])
        add("century", "centuries", "centuries", T, 3_153_600_000, names: ["century", "centuries"])
        // Temperature.
        add("K", nil, "kelvin", .temperature, 1, names: ["kelvin"], exact: ["K", "k"])
        add("°C", nil, "degrees Celsius", .temperature, 1, offset: 273.15, names: ["celsius", "°c", "ºc", "℃", "degc", "deg c", "degree celsius", "degrees celsius"], exact: ["C", "c"])
        add("°F", nil, "degrees Fahrenheit", .temperature, 5.0 / 9.0, offset: 459.67 * 5.0 / 9.0, names: ["fahrenheit", "°f", "ºf", "℉", "degf", "deg f", "degree fahrenheit", "degrees fahrenheit"], exact: ["F", "f"])
        // Data: a gigabyte is 1000 megabytes, a gibibyte 1024 mebibytes.
        add("B", nil, "bytes", D, 1, names: ["byte"])
        add("bit", "bits", "bits", D, 0.125, names: ["bit"])
        add("kB", nil, "kilobytes", D, 1e3, names: ["kilobyte"], exact: ["kB", "KB", "kb"])
        add("MB", nil, "megabytes", D, 1e6, names: ["megabyte"], exact: ["MB", "mb"])
        add("GB", nil, "gigabytes", D, 1e9, names: ["gigabyte"], exact: ["GB", "gb"])
        add("TB", nil, "terabytes", D, 1e12, names: ["terabyte"], exact: ["TB", "tb"])
        add("PB", nil, "petabytes", D, 1e15, names: ["petabyte"], exact: ["PB", "pb"])
        add("KiB", nil, "kibibytes", D, 1024, names: ["kib", "kibibyte"])
        add("MiB", nil, "mebibytes", D, 1_048_576, names: ["mib", "mebibyte"])
        add("GiB", nil, "gibibytes", D, 1_073_741_824, names: ["gib", "gibibyte"])
        add("TiB", nil, "tebibytes", D, 1_099_511_627_776, names: ["tib", "tebibyte"])
        add("kbit", nil, "kilobits", D, 125, names: ["kbit", "kilobit"], exact: ["Kb"])
        add("Mbit", nil, "megabits", D, 125_000, names: ["mbit", "megabit"], exact: ["Mb"])
        add("Gbit", nil, "gigabits", D, 1.25e8, names: ["gbit", "gigabit"], exact: ["Gb"])
        add("B/s", nil, "bytes per second", D / T, 1)
        add("bps", nil, "bits per second", D / T, 0.125, names: ["bps"])
        add("kbps", nil, "kilobits per second", D / T, 125, names: ["kbps"])
        add("Mbps", nil, "megabits per second", D / T, 125_000, names: ["mbps"])
        add("Gbps", nil, "gigabits per second", D / T, 1.25e8, names: ["gbps"])
        add("kB/s", nil, "kilobytes per second", D / T, 1e3)
        add("MB/s", nil, "megabytes per second", D / T, 1e6)
        add("GB/s", nil, "gigabytes per second", D / T, 1e9)
        // Speed.
        add("m/s", nil, "metres per second", speed, 1, names: ["mps"])
        add("km/h", nil, "kilometres per hour", speed, 1000.0 / 3600.0, names: ["kmh", "kph", "kmph"])
        add("mph", nil, "miles per hour", speed, 1609.344 / 3600.0, names: ["mph"])
        add("kn", nil, "knots", speed, 1852.0 / 3600.0, names: ["kn", "knot"])
        add("ft/s", nil, "feet per second", speed, 0.3048, names: ["fps"])
        // Angles.
        add("°", nil, "degrees", .angle, Double.pi / 180, names: ["°", "deg", "degree"])
        add("rad", nil, "radians", .angle, 1, names: ["rad", "radian"])
        // Pixels, and pixels per inch for "1 cm in px at 326 ppi".
        add("px", nil, "pixels", .pixel, 1, names: ["px", "pixel"])
        add("ppi", nil, "pixels per inch", TallyDims.pixel / L, 1 / 0.0254, names: ["ppi", "dpi"])
        // Energy, power, force, pressure, frequency.
        add("J", nil, "joules", energy, 1, names: ["joule"], exact: ["J"])
        add("kJ", nil, "kilojoules", energy, 1000, names: ["kj", "kilojoule"])
        add("cal", nil, "calories", energy, 4.184, names: ["cal", "calorie"])
        add("kcal", nil, "kilocalories", energy, 4184, names: ["kcal", "kilocalorie"])
        add("Wh", nil, "watt hours", energy, 3600, names: ["wh", "watt hour"])
        add("kWh", nil, "kilowatt hours", energy, 3.6e6, names: ["kwh", "kilowatt hour"])
        add("W", nil, "watts", power, 1, names: ["watt"], exact: ["W"])
        add("kW", nil, "kilowatts", power, 1000, names: ["kw", "kilowatt"])
        add("MW", nil, "megawatts", power, 1e6, names: ["megawatt"], exact: ["MW"])
        add("hp", nil, "horsepower", power, 745.69987158227, names: ["hp", "horsepower"])
        add("N", nil, "newtons", force, 1, names: ["newton"], exact: ["N"])
        add("Pa", nil, "pascals", pressure, 1, names: ["pascal"], exact: ["Pa"])
        add("kPa", nil, "kilopascals", pressure, 1000, names: ["kpa", "kilopascal"])
        add("bar", nil, "bar", pressure, 100_000, names: ["bar"])
        add("psi", nil, "pounds per square inch", pressure, 6894.757293168, names: ["psi"])
        add("atm", nil, "atmospheres", pressure, 101_325, names: ["atm", "atmosphere"])
        add("Hz", nil, "hertz", TallyDims.none / T, 1, names: ["hz", "hertz"])
        add("kHz", nil, "kilohertz", TallyDims.none / T, 1e3, names: ["khz", "kilohertz"])
        add("MHz", nil, "megahertz", TallyDims.none / T, 1e6, names: ["mhz", "megahertz"])
        add("GHz", nil, "gigahertz", TallyDims.none / T, 1e9, names: ["ghz", "gigahertz"])
        return list
    }()

    private static let lower: [String: TallyUnit] = {
        var map: [String: TallyUnit] = [:]
        for entry in entries { for name in entry.names where map[name] == nil { map[name] = entry.unit } }
        return map
    }()

    private static let exact: [String: TallyUnit] = {
        var map: [String: TallyUnit] = [:]
        for entry in entries { for name in entry.exact { map[name] = entry.unit } }
        return map
    }()

    private static let byDims: [TallyDims: [TallyUnit]] = {
        var map: [TallyDims: [TallyUnit]] = [:]
        for entry in entries { map[entry.unit.dims, default: []].append(entry.unit) }
        return map
    }()

    /// The longest name in words, so the reader knows how far to look ahead ("degrees celsius").
    static let longestName = 3

    static let inch = lower["inch"]!
    static let hour = lower["hour"]!
    static let pixel = lower["px"]!

    /// The unit a word names, or nil. Plurals with an s are found without being listed.
    static func find(_ word: String) -> TallyUnit? {
        if let unit = exact[word] { return unit }
        let low = word.lowercased()
        if let unit = lower[low] { return unit }
        guard low.count >= 4 else { return nil }
        if low.hasSuffix("s"), let unit = lower[String(low.dropLast())] { return unit }
        if low.hasSuffix("es"), let unit = lower[String(low.dropLast(2))] { return unit }
        return nil
    }

    /// The unit to show an amount of these dimensions in: the one of this exact size if there is
    /// one, otherwise the first of its kind. Nil when Tally has no name for such a product.
    static func shown(for dims: TallyDims, scale: Double) -> TallyUnit? {
        guard let list = byDims[dims] else { return nil }
        return list.first { abs($0.scale - scale) <= abs(scale) * 1e-9 } ?? list.first
    }

    // MARK: Money

    /// Signs written before or after an amount. "$" is the US dollar.
    static let currencySigns: [String: String] = [
        "$": "USD", "US$": "USD", "€": "EUR", "£": "GBP", "¥": "JPY", "₫": "VND", "₹": "INR", "₩": "KRW",
        "₽": "RUB", "₺": "TRY", "₱": "PHP", "฿": "THB", "₪": "ILS", "₴": "UAH", "₦": "NGN",
        "A$": "AUD", "AU$": "AUD", "C$": "CAD", "CA$": "CAD", "HK$": "HKD", "S$": "SGD", "NZ$": "NZD",
        "R$": "BRL", "MX$": "MXN", "CN¥": "CNY",
    ]

    /// Currency names as words. "pounds" stays a weight; "pounds sterling" is money.
    static let currencyWords: [String: String] = [
        "dollar": "USD", "dollars": "USD", "bucks": "USD", "euro": "EUR", "euros": "EUR", "yen": "JPY", "dong": "VND",
        "rupee": "INR", "rupees": "INR", "won": "KRW", "yuan": "CNY", "renminbi": "CNY", "rmb": "CNY", "baht": "THB",
        "peso": "MXN", "pesos": "MXN", "ruble": "RUB", "rubles": "RUB", "rouble": "RUB", "roubles": "RUB",
        "franc": "CHF", "francs": "CHF", "sterling": "GBP", "pound sterling": "GBP", "pounds sterling": "GBP", "quid": "GBP",
    ]

    /// ISO codes taken in lower case too. Codes that are also English words ("try", "all", "cup") are left out.
    static let everydayCodes: Set<String> = [
        "usd", "eur", "gbp", "jpy", "vnd", "cny", "aud", "cad", "chf", "hkd", "sgd", "krw", "inr", "thb", "nzd", "sek",
        "nok", "dkk", "mxn", "brl", "zar", "rub", "idr", "myr", "php", "twd", "pln", "czk", "huf", "ils", "aed", "sar",
        "egp", "ngn", "uah", "khr", "lak",
    ]

    static let isoCodes: Set<String> = Set(Locale.commonISOCurrencyCodes)

    private static let shownSigns: [String: String] = [
        "USD": "$", "EUR": "€", "GBP": "£", "JPY": "¥", "CNY": "CN¥", "VND": "₫", "INR": "₹", "KRW": "₩", "RUB": "₽",
        "TRY": "₺", "PHP": "₱", "THB": "฿", "ILS": "₪", "UAH": "₴", "NGN": "₦", "AUD": "A$", "CAD": "CA$", "HKD": "HK$",
        "SGD": "S$", "NZD": "NZ$", "BRL": "R$", "MXN": "MX$",
    ]

    /// Currencies shown without cents.
    private static let wholeCurrencies: Set<String> = ["JPY", "KRW", "VND", "CLP", "ISK", "IDR", "UGX", "PYG"]

    /// The sign an answer shows for a currency: "$", "€", or the code and a space ("CHF ").
    static func sign(for code: String) -> String { shownSigns[code] ?? code + " " }

    static func decimals(for code: String) -> Int { wholeCurrencies.contains(code) ? 0 : 2 }

    static func money(_ code: String) -> TallyUnit {
        TallyUnit(symbol: sign(for: code), name: code, dims: .money, scale: 1, currency: code)
    }
}
