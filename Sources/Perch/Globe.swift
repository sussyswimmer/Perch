import Foundation

// Places in the world and the time there, worked out from GlobeData.swift. Everything here runs
// inside the app and uses only Foundation, so choosing a place never touches the network.

/// A place of the world clock. It is saved in the label of a Time Converter tile as
/// "zone|name|latitude|longitude"; labels from before the globe hold the zone alone.
struct WorldPlace: Hashable, Identifiable {
    var zone: String
    var name: String
    var latitude: Double
    var longitude: Double

    var id: String { coded }
    var timeZone: TimeZone { TimeZone(identifier: zone) ?? .current }

    var coded: String {
        func clean(_ text: String) -> String {
            text.replacingOccurrences(of: ",", with: " ").replacingOccurrences(of: "|", with: " ")
        }
        return clean(zone) + "|" + clean(name) + "|" + Self.degrees(latitude) + "|" + Self.degrees(longitude)
    }

    /// Two decimals, written the same in every language.
    private static func degrees(_ value: Double) -> String {
        String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    init(zone: String, name: String, latitude: Double, longitude: Double) {
        self.zone = zone
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
    }

    init?(coded: String) {
        let parts = coded.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard let zone = parts.first, TimeZone(identifier: zone) != nil else { return nil }
        if parts.count == 4, !parts[1].isEmpty, let latitude = Double(parts[2]), let longitude = Double(parts[3]),
           abs(latitude) <= 90, abs(longitude) <= 180 {
            self.init(zone: zone, name: parts[1], latitude: latitude, longitude: longitude)
        } else {
            self = Globe.city(inZone: zone)
        }
    }

    /// The places of a saved label. Entries that name no zone are left out.
    static func list(_ label: String?) -> [WorldPlace] {
        (label ?? "").split(separator: ",").compactMap { WorldPlace(coded: String($0)) }
    }

    static func label(_ places: [WorldPlace]) -> String { places.map(\.coded).joined(separator: ",") }
}

struct GlobeCity {
    let name: String
    let country: String
    let latitude: Double
    let longitude: Double
    let zone: String
    /// The name without accents, in lower case, to search in.
    let key: String
    /// The country's name, folded the same way.
    let countryKey: String

    var place: WorldPlace { WorldPlace(zone: zone, name: name, latitude: latitude, longitude: longitude) }
}

/// A point on a sphere of radius 1: x toward 90 E, y toward the north pole, z toward 0 N 0 E.
struct GlobePoint {
    var x: Double
    var y: Double
    var z: Double

    init(latitude: Double, longitude: Double) {
        let a = latitude * .pi / 180, b = longitude * .pi / 180
        x = cos(a) * sin(b)
        y = sin(a)
        z = cos(a) * cos(b)
    }

    func dot(_ other: GlobePoint) -> Double { x * other.x + y * other.y + z * other.z }
}

/// The globe as seen from far away, with one place in the middle.
struct GlobeCamera: Equatable {
    var latitude: Double
    var longitude: Double

    /// Where a point stands on a disk of radius 1, x to the right and y up. Nil on the far side.
    func project(_ p: GlobePoint) -> (x: Double, y: Double)? {
        let a = latitude * .pi / 180, b = longitude * .pi / 180
        let side = p.x * cos(b) - p.z * sin(b)
        let front = p.x * sin(b) + p.z * cos(b)
        guard p.y * sin(a) + front * cos(a) > 0 else { return nil }
        return (side, p.y * cos(a) - front * sin(a))
    }

    /// The place under a point of the disk. Nil outside it.
    func place(x: Double, y: Double) -> (latitude: Double, longitude: Double)? {
        let squared = x * x + y * y
        guard squared <= 1 else { return nil }
        let depth = (1 - squared).squareRoot()
        let a = latitude * .pi / 180
        let up = y * cos(a) + depth * sin(a)
        let front = depth * cos(a) - y * sin(a)
        let longitude = Globe.wrap(self.longitude + atan2(x, front) * 180 / .pi)
        return (asin(min(max(up, -1), 1)) * 180 / .pi, longitude)
    }
}

enum Globe {
    // MARK: The data, read once

    private static let landBits: [UInt8] = {
        let text = GlobeData.land.filter { !$0.isWhitespace }
        return Data(base64Encoded: text).map { [UInt8]($0) } ?? []
    }()

    private static let zoneNames = GlobeData.zones.split(whereSeparator: \.isWhitespace).map(String.init)

    private static let zoneGrid: [UInt16] = {
        var out: [UInt16] = []
        out.reserveCapacity(360 * 180)
        for run in GlobeData.grid.split(whereSeparator: \.isWhitespace) {
            let parts = run.split(separator: "*")
            guard let zone = UInt16(parts[0]) else { continue }
            out.append(contentsOf: repeatElement(zone, count: parts.count > 1 ? Int(parts[1]) ?? 1 : 1))
        }
        return out
    }()

    static let cities: [GlobeCity] = {
        let countries = GlobeData.countries.split(separator: "|").map(String.init)
        let countryKeys = countries.map { fold($0) }
        let zones = GlobeData.cityZones.split(whereSeparator: \.isWhitespace).map(String.init)
        return GlobeData.cities.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 5, let country = Int(parts[1]), let latitude = Double(parts[2]), let longitude = Double(parts[3]),
                  let zone = Int(parts[4]), countries.indices.contains(country), zones.indices.contains(zone)
            else { return nil }
            return GlobeCity(
                name: parts[0], country: countries[country], latitude: latitude, longitude: longitude, zone: zones[zone],
                key: fold(parts[0]), countryKey: countryKeys[country]
            )
        }
    }()

    /// The square degree a place is in, counted from 90 N 180 W, row by row.
    private static func cell(_ latitude: Double, _ longitude: Double) -> Int {
        let row = min(max(Int((90 - latitude).rounded(.down)), 0), 179)
        let column = min(max(Int((wrap(longitude) + 180).rounded(.down)), 0), 359)
        return row * 360 + column
    }

    static func isLand(latitude: Double, longitude: Double) -> Bool {
        let at = cell(latitude, longitude)
        guard landBits.indices.contains(at / 8) else { return false }
        return landBits[at / 8] & (0x80 >> UInt8(at % 8)) != 0
    }

    /// Dots spread evenly over the land, about so many degrees apart.
    private static func dots(every step: Double) -> [GlobePoint] {
        var out: [GlobePoint] = []
        for row in 0..<Int(180 / step) {
            let latitude = 90 - (Double(row) + 0.5) * step
            let around = max(Int((360 * cos(latitude * .pi / 180) / step).rounded()), 1)
            for index in 0..<around {
                let longitude = (Double(index) + (row % 2 == 0 ? 0.25 : 0.75)) * 360 / Double(around) - 180
                if isLand(latitude: latitude, longitude: longitude) { out.append(GlobePoint(latitude: latitude, longitude: longitude)) }
            }
        }
        return out
    }

    static let coarseDots = dots(every: 2.4)
    static let fineDots = dots(every: 1.3)

    // MARK: Finding places

    /// A longitude between -180 and 180.
    static func wrap(_ longitude: Double) -> Double {
        let turned = (longitude + 180).truncatingRemainder(dividingBy: 360)
        return (turned < 0 ? turned + 360 : turned) - 180
    }

    /// The angle between two places, in degrees.
    static func distance(_ a: GlobePoint, _ b: GlobePoint) -> Double {
        acos(min(max(a.dot(b), -1), 1)) * 180 / .pi
    }

    /// The time zone of any place: the one of its square degree, or at sea the one its longitude gives.
    static func zone(latitude: Double, longitude: Double) -> (id: String, sea: Bool) {
        let at = cell(latitude, longitude)
        if zoneGrid.indices.contains(at), zoneNames.indices.contains(Int(zoneGrid[at])) {
            let name = zoneNames[Int(zoneGrid[at])]
            if name != "-", TimeZone(identifier: name) != nil { return (name, false) }
        }
        let hours = Int((wrap(longitude) / 15).rounded())
        return (String(format: "GMT%@%02d00", hours < 0 ? "-" : "+", abs(hours)), true)
    }

    /// The place someone means by a point on the globe: the city near it, larger ones first, or
    /// the bare spot when no city is within reach (degrees).
    static func place(latitude: Double, longitude: Double, reach: Double) -> WorldPlace {
        let here = GlobePoint(latitude: latitude, longitude: longitude)
        var best: (city: GlobeCity, score: Double)?
        for (rank, city) in cities.enumerated() {
            guard abs(city.latitude - latitude) <= reach, TimeZone(identifier: city.zone) != nil else { continue }
            let away = distance(here, GlobePoint(latitude: city.latitude, longitude: city.longitude))
            guard away <= reach else { continue }
            // A small city must be a good deal nearer than a large one to be the one meant. The nearer
            // the globe, the less so: then there is room to point at the small one itself.
            let score = away + reach * reach * 0.09 * Double(rank) / Double(cities.count)
            if score < (best?.score ?? .infinity) { best = (city, score) }
        }
        if let best { return best.city.place }
        let found = zone(latitude: latitude, longitude: longitude)
        // Named after its time and not after the zone's city, which may be a thousand kilometers away.
        // Only Antarctica has land without a zone.
        let bare = latitude < -60 && isLand(latitude: latitude, longitude: longitude) ? "Antarctica" : "At sea"
        let name = found.sea ? bare : zoneName(found.id) + " time"
        return WorldPlace(zone: found.id, name: name, latitude: latitude, longitude: longitude)
    }

    /// Zones that people know by another name than the one in the identifier.
    private static let known = [
        "Asia/Kolkata": "Mumbai", "Asia/Calcutta": "Mumbai", "Asia/Saigon": "Ho Chi Minh City", "Asia/Ho_Chi_Minh": "Ho Chi Minh City",
        "Europe/Kiev": "Kyiv", "Asia/Katmandu": "Kathmandu", "Asia/Rangoon": "Yangon",
        "Africa/Asmera": "Asmara", "America/Godthab": "Nuuk", "Asia/Ashkhabad": "Ashgabat", "Asia/Chungking": "Chongqing", "Asia/Dacca": "Dhaka",
        "Asia/Macao": "Macau", "Asia/Thimbu": "Thimphu", "Asia/Ujung_Pandang": "Makassar", "Asia/Ulan_Bator": "Ulaanbaatar",
        "Atlantic/Faeroe": "Faroe Islands", "Europe/Zaporozhye": "Zaporizhzhya", "Pacific/Enderbury": "Kanton", "Pacific/Ponape": "Palikir",
        "Pacific/Truk": "Chuuk",
    ]

    /// The towns zones are named after that are too small for the list of cities.
    private static let towns: [GlobeCity] = {
        let list: [(zone: String, name: String, country: String, latitude: Double, longitude: Double)] = [
            ("America/Araguaina", "Araguaína", "Brazil", -7.19, -48.21), ("America/Argentina/Catamarca", "Catamarca", "Argentina", -28.47, -65.79),
            ("America/Atka", "Atka", "United States of America", 52.20, -174.20), ("America/Catamarca", "Catamarca", "Argentina", -28.47, -65.79),
            ("America/Coral_Harbour", "Coral Harbour", "Canada", 64.14, -83.17), ("America/Coyhaique", "Coyhaique", "Chile", -45.57, -72.07),
            ("America/Ensenada", "Ensenada", "Mexico", 31.87, -116.60), ("America/Fort_Wayne", "Fort Wayne", "United States of America", 41.13, -85.13),
            ("America/Goose_Bay", "Goose Bay", "Canada", 53.30, -60.33), ("America/Inuvik", "Inuvik", "Canada", 68.36, -133.72),
            ("America/Nipigon", "Nipigon", "Canada", 49.02, -88.27), ("America/Pangnirtung", "Pangnirtung", "Canada", 66.15, -65.70),
            ("America/Porto_Acre", "Porto Acre", "Brazil", -9.59, -67.53), ("America/Rainy_River", "Rainy River", "Canada", 48.72, -94.57),
            ("America/Rankin_Inlet", "Rankin Inlet", "Canada", 62.81, -92.09), ("America/Shiprock", "Shiprock", "United States of America", 36.79, -108.69),
            ("Asia/Srednekolymsk", "Srednekolymsk", "Russia", 67.46, 153.71), ("Atlantic/Jan_Mayen", "Jan Mayen", "Norway", 70.98, -8.50),
            ("Australia/Currie", "Currie", "Australia", -39.93, 143.85), ("Europe/Tiraspol", "Tiraspol", "Moldova", 46.84, 29.63),
            ("Europe/Uzhgorod", "Uzhhorod", "Ukraine", 48.62, 22.29),
        ]
        return list.map {
            GlobeCity(name: $0.name, country: $0.country, latitude: $0.latitude, longitude: $0.longitude, zone: $0.zone, key: fold($0.name), countryKey: fold($0.country))
        }
    }()

    /// The last part of a zone's identifier, as words.
    static func zoneName(_ id: String) -> String {
        if let name = known[id] { return name }
        return id.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? id
    }

    /// The city a time zone is known by: the one it is named after, else its largest. Nil for a
    /// zone that stands for no city, such as GMT.
    static func mainCity(ofZone id: String) -> GlobeCity? {
        let key = fold(zoneName(id))
        // An older name of a zone, such as Asia/Calcutta, is not in the data: the city is, with the same time.
        return cities.first { $0.zone == id && $0.key == key } ?? towns.first { $0.zone == id } ?? cities.first { $0.zone == id }
            ?? cities.first { $0.key == key && sameTime($0.zone, id) }
    }

    /// The place that stands for a time zone. A zone without a city, such as US/Eastern, is put where the same time is kept.
    static func city(inZone id: String) -> WorldPlace {
        if let city = mainCity(ofZone: id) {
            return WorldPlace(zone: id, name: city.name, latitude: city.latitude, longitude: city.longitude)
        }
        let name = zoneName(id)
        let near = cities.first { sameTime($0.zone, id) }
        let hours = Double((TimeZone(identifier: id) ?? .current).secondsFromGMT()) / 3600
        return WorldPlace(zone: id, name: name, latitude: near?.latitude ?? 0, longitude: near?.longitude ?? wrap(hours * 15))
    }

    /// True when two zones show the same time in the middle of winter and of summer.
    private static func sameTime(_ a: String, _ b: String) -> Bool {
        guard let a = TimeZone(identifier: a), let b = TimeZone(identifier: b) else { return false }
        return [1_768_478_400.0, 1_784_116_800.0].allSatisfy {
            a.secondsFromGMT(for: Date(timeIntervalSince1970: $0)) == b.secondsFromGMT(for: Date(timeIntervalSince1970: $0))
        }
    }

    /// Text to compare names by: no case, accents or points, and one space between words.
    static func fold(_ text: String) -> String {
        var plain = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        // Letters of their own, which folding leaves as they are.
        for (letter, base) in [("ø", "o"), ("ł", "l"), ("đ", "d"), ("ı", "i"), ("æ", "ae"), ("ß", "ss")] {
            plain = plain.replacingOccurrences(of: letter, with: base)
        }
        plain = plain.replacingOccurrences(of: "-", with: " ").filter { !".,'’‘`".contains($0) }
        return plain.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Other names a city is looked for by, by its name in the data: old ones, short ones, and what
    /// the city is called where it is.
    private static let otherNames: [String: [String]] = [
        "St. Petersburg": "Saint Petersburg|Санкт-Петербург", "St. Paul": "Saint Paul", "St. Louis": "Saint Louis", "St. John's": "Saint Johns",
        "Kyiv": "Kiev|Київ|Киев", "Mumbai": "Bombay", "Kolkata": "Calcutta", "Ho Chi Minh City": "Saigon|Sài Gòn|Thành phố Hồ Chí Minh|TPHCM|HCM|HCM City",
        "Beijing": "Peking|北京", "Copenhagen": "København", "Gothenburg": "Göteborg", "New York": "NYC", "Yangon": "Rangoon",
        "Washington D.C.": "DC",
        "Fort Worth": "Ft Worth", "Denpasar": "Bali", "Panaji": "Goa", "Bengaluru": "Bangalore",
        "Cologne": "Köln|Koeln", "Munich": "München|Muenchen", "Düsseldorf": "Duesseldorf", "Zürich": "Zuerich", "Nürnberg": "Nuremberg|Nuernberg",
        "Hanover": "Hannover", "Vienna": "Wien", "Geneva": "Genève|Genf", "Basel": "Basle", "Bern": "Berne", "Warsaw": "Warszawa|Warschau",
        "Kraków": "Cracow|Krakau", "Gdańsk": "Danzig", "Wrocław": "Breslau", "Prague": "Praha|Prag", "Rome": "Roma|Rom", "Milan": "Milano|Mailand",
        "Naples": "Napoli|Neapel", "Turin": "Torino", "Florence": "Firenze|Florenz", "Genoa": "Genova", "Venice": "Venezia|Venedig",
        "Seville": "Sevilla", "Lisbon": "Lisboa|Lissabon", "Brussels": "Bruxelles|Brussel|Brüssel", "Antwerpen": "Antwerp|Anvers", "Gent": "Ghent|Gand",
        "The Hague": "Den Haag", "Helsinki": "Helsingfors", "Athens": "Athina|Αθήνα", "Thessaloniki": "Saloniki|Θεσσαλονίκη", "Bucharest": "București",
        "Belgrade": "Beograd|Београд", "Sofia": "София", "Moscow": "Moskva|Moskau|Москва", "Lviv": "Lvov|Львів", "Odessa": "Odesa|Одеса", "Chișinău": "Kishinev",
        "Nur-Sultan": "Astana", "Makkah": "Mecca", "Marrakesh": "Marrakech", "Cairo": "القاهرة", "Tel Aviv": "תל אביב", "Hanoi": "Hà Nội|HN",
        "Tokyo": "東京|東京都", "Osaka": "大阪", "Kyoto": "京都", "Yokohama": "横浜", "Nagoya": "名古屋", "Fukuoka": "福岡", "Sapporo": "札幌", "Kobe": "神戸",
        "Seoul": "서울", "Busan": "Pusan|부산", "Incheon": "인천", "Shanghai": "上海", "Guangzhou": "广州", "Shenzhen": "深圳", "Chengdu": "成都",
        "Taipei": "台北|臺北", "Hong Kong": "香港", "Singapore": "新加坡",
    ].mapValues { $0.split(separator: "|").map { fold(String($0)) } }

    /// The city someone means by another name than the one in the data, such as Vienna by Wien.
    static func city(alsoNamed text: String) -> GlobeCity? {
        let key = fold(text)
        return cities.first { otherNames[$0.name]?.contains(key) == true }
    }

    /// The city someone means by a short form of its name: Los Angeles by LA, Las Vegas by Vegas, Haiphong
    /// by Hai Phong. First letters stand only for a large city. One in the country, given folded, comes
    /// before a larger one.
    static func city(shortened text: String, country: String? = nil) -> GlobeCity? {
        func tight(_ name: String) -> String { name.filter { $0 != " " } }
        let key = fold(text), whole = tight(key)
        guard whole.count > 1 else { return nil }
        let found = cities.enumerated().filter { index, city in
            if tight(city.key) == whole || otherNames[city.name]?.contains(where: { tight($0) == whole }) == true { return true }
            let words = city.key.split(separator: " ")
            guard words.count > 1 else { return false }
            if ["the", "las", "los", "la", "le", "el"].contains(words[0]), city.key.dropFirst(words[0].count + 1) == key { return true }
            return index < 700 && String(words.compactMap(\.first)) == whole
        }.map(\.element)
        return found.first { city in country.map { city.countryKey.hasPrefix($0) } ?? false } ?? found.first
    }

    /// Short and everyday names of countries, folded, with the start of the name they stand for.
    static let countryNames = [
        "us": "united states", "usa": "united states", "america": "united states", "united states of america": "united states",
        "uk": "united kingdom", "gb": "united kingdom", "britain": "united kingdom", "great britain": "united kingdom",
        "england": "united kingdom", "scotland": "united kingdom", "wales": "united kingdom", "northern ireland": "united kingdom",
        "uae": "united arab emirates", "emirates": "united arab emirates", "holland": "netherlands", "the netherlands": "netherlands",
        "korea": "south korea", "czech republic": "czechia", "burma": "myanmar", "turkiye": "turkey", "republic of turkiye": "turkey",
        "deutschland": "germany", "espana": "spain", "italia": "italy", "osterreich": "austria", "schweiz": "switzerland", "suisse": "switzerland",
        "viet nam": "vietnam", "polska": "poland", "sverige": "sweden", "norge": "norway", "danmark": "denmark", "suomi": "finland", "brasil": "brazil",
    ]

    /// Cities for typed text: those of a country by its everyday name, then names that start with
    /// it, then names with a word that does, then the small main places of the time zones, then
    /// the other countries.
    static func search(_ text: String, limit: Int) -> [GlobeCity] {
        let key = fold(text)
        guard !key.isEmpty else { return [] }
        let country = countryNames[key]
        var ranked: [[GlobeCity]] = [[], [], [], [], []]
        for (index, city) in cities.enumerated() where TimeZone(identifier: city.zone) != nil {
            if let country, city.countryKey.hasPrefix(country) {
                ranked[0].append(city)
            } else if city.key.hasPrefix(key) || otherNames[city.name]?.contains(where: { $0.hasPrefix(key) }) == true {
                ranked[index < GlobeData.sized ? 1 : 3].append(city)
            } else if city.key.contains(" " + key) {
                ranked[2].append(city)
            } else if city.countryKey.hasPrefix(key) {
                ranked[4].append(city)
            }
        }
        var found = Array(ranked.joined())
        // What is typed in full comes before what only starts with it: LA before Lagos.
        if country == nil, let city = Self.city(shortened: text), TimeZone(identifier: city.zone) != nil {
            found.removeAll { $0.name == city.name && $0.latitude == city.latitude }
            found.insert(city, at: 0)
        }
        return Array(found.prefix(limit))
    }

    // MARK: Daylight

    /// The place where the sun stands overhead, near enough for shading the night side.
    static func sun(at date: Date) -> GlobePoint {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let day = Double(calendar.ordinality(of: .day, in: .year, for: date) ?? 1)
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hours = Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
        return GlobePoint(latitude: -23.44 * cos(2 * .pi / 365 * (day + 10)), longitude: wrap((12 - hours) * 15))
    }

    /// True when the sun is up at a place.
    static func isDay(_ place: WorldPlace, at date: Date) -> Bool {
        sun(at: date).dot(GlobePoint(latitude: place.latitude, longitude: place.longitude)) > -0.0145
    }
}
