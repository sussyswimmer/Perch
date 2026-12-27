import AppKit
import CoreLocation
import SwiftUI

// Weather from Open-Meteo, which needs no account or key. The only thing sent is the place:
// a typed city once, to look up its coordinates, then the coordinates for each forecast.

@MainActor
final class WeatherService: ObservableObject {
    static let shared = WeatherService()

    struct Hour: Identifiable {
        let time: Date
        let temp: Double
        let code: Int
        let day: Bool
        var id: Date { time }
    }

    struct Report {
        var city: String
        var temp: Double
        var feels: Double
        var wind: Double
        var code: Int
        var day: Bool
        var high: Double
        var low: Double
        var sunrise: Date?
        var sunset: Date?
        var hours: [Hour]
        var zone: TimeZone
        /// The wind is in miles an hour.
        var miles: Bool
        /// Percent. Nil where the forecast does not say, as for the three below it.
        var humidity: Double?
        /// The direction the wind comes from, in degrees from north.
        var windFrom: Double?
        /// The chance of rain this hour, in percent.
        var rain: Double?
        var uv: Double?
        /// The state and the country, where they are known.
        var area: String?
        var made = Date()

        /// The hours that are still to come.
        func ahead(at now: Date = Date()) -> [Hour] { hours.filter { $0.time > now } }

        /// How long ago this was the weather. Nil while it still passes for the weather now.
        func age(at now: Date = Date(), short: Bool = false) -> String? {
            let hours = Int(now.timeIntervalSince(made) / 3600)
            guard hours >= 2 else { return nil }
            if hours < 48 { return String(hours) + (short ? "h ago" : " hours ago") }
            return String(hours / 24) + (short ? "d ago" : " days ago")
        }
    }

    private struct Place: Codable {
        var query: String
        var name: String
        var latitude: Double
        var longitude: Double
        var area: String?
        /// The places with the typed name, to choose from in Settings. Nil in a place saved by
        /// Perch 0.19.0 or older, which took the first answer.
        var choices: [CityHit]?

        init(query: String, name: String, latitude: Double, longitude: Double, area: String? = nil) {
            self.query = query
            self.name = name
            self.latitude = latitude
            self.longitude = longitude
            self.area = area
        }

        init(query: String, hit: CityHit) {
            self.init(query: query, name: hit.name, latitude: hit.latitude, longitude: hit.longitude, area: hit.area)
        }
    }

    @Published private(set) var report: Report?
    /// Why there is no report, in words for the tile.
    @Published private(set) var problem: String?
    private var timer: Timer?
    private var loading = false
    private var fetched = Date.distantPast
    private var fetchedFor = ""
    private var demo = false
    /// Asked to refresh while a report was loading.
    private var again = false
    private var typing: Task<Void, Never>?
    /// The typed city that nobody knows.
    private var missing: String?

    private init() {}

    /// The city typed in Settings. Empty for the one of the time zone.
    private var typedCity: String { Prefs.shared.weatherCity.trimmingCharacters(in: .whitespaces) }

    /// The city this Mac's time zone is named after, from the list of the globe. Nil for a zone
    /// that has none, such as GMT.
    private var zoneCity: Place? {
        guard let city = Globe.mainCity(ofZone: TimeZone.current.identifier) else { return nil }
        // Singapore needs no country behind it.
        let area = city.country.hasPrefix(city.name) ? nil : city.country
        return Place(query: "", name: city.name, latitude: city.latitude, longitude: city.longitude, area: area)
    }

    /// What Settings shows in the empty field.
    var usualCity: String { zoneCity?.name ?? "" }

    /// The place found for the typed city, for Settings.
    var cityNote: String? {
        let typed = typedCity
        guard !typed.isEmpty else { return nil }
        guard let place = Self.saved(typed) else { return missing == typed ? Self.notFound : nil }
        return [place.name, place.area].compactMap { $0 }.joined(separator: ", ")
    }

    /// The places with the typed name.
    var choices: [CityHit] { Self.saved(typedCity)?.choices ?? [] }

    func isChosen(_ hit: CityHit) -> Bool {
        Self.saved(typedCity).map { hit.isAt($0.latitude, $0.longitude) } ?? false
    }

    /// Shows another of the places with the typed name.
    func choose(_ hit: CityHit) {
        let typed = typedCity
        guard let old = Self.saved(typed) else { return }
        var place = Place(query: typed, hit: hit)
        place.choices = old.choices
        Self.save(place)
        // The report on show is for the other place.
        fetchedFor = ""
        objectWillChange.send()
        refresh(force: true)
    }

    /// Called with every letter typed: looks the city up once the typing has paused.
    func cityTyped() {
        typing?.cancel()
        typing = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            self?.typing = nil
            self?.refresh()
        }
    }

    /// Set to System, degrees are what System Settings says for temperatures. The region alone does
    /// not tell: Celsius can be chosen in the United States.
    private var fahrenheit: Bool {
        Self.fahrenheit(units: Prefs.shared.weatherUnits, chosen: UserDefaults.standard.string(forKey: "AppleTemperatureUnit"), american: american)
    }
    private var miles: Bool { Prefs.shared.weatherUnits == "imperial" || Prefs.shared.weatherUnits != "metric" && american }
    private var american: Bool { Locale.current.measurementSystem == .us }

    nonisolated static func fahrenheit(units: String, chosen: String?, american: Bool) -> Bool {
        switch units {
        case "imperial": return true
        case "metric": return false
        default: return chosen.map { $0 == "Fahrenheit" } ?? american
        }
    }

    /// Called by a weather tile when it appears. Nothing is fetched until one does.
    func start() {
        guard !demo else { return }
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
            timer?.tolerance = 10
        }
        refresh()
    }

    /// The place and the units a report is made for.
    private var wanted: String {
        let place: String
        if Prefs.shared.weatherUseLocation, let fix = Locator.shared.fix {
            place = String(format: "@%.2f,%.2f", fix.latitude, fix.longitude)
        } else {
            place = typedCity.isEmpty ? "zone " + TimeZone.current.identifier : typedCity
        }
        return place + (fahrenheit ? "|f" : "|c") + (miles ? "|mph" : "|km")
    }

    /// Fetches when the report is older than 15 minutes, or made for another city or unit.
    func refresh(force: Bool = false) {
        guard !demo, Power.shared.awake, LayoutStore.shared.uses([.weather]) else { return }
        guard !loading else {
            if force { again = true }
            return
        }
        // With the location setting on, the city is used only until the Mac knows where it is.
        var here: Place?
        if Prefs.shared.weatherUseLocation {
            if let fix = Locator.shared.fix {
                here = Place(query: "@here", name: fix.name, latitude: fix.latitude, longitude: fix.longitude)
                // The Mac may have moved since: ask again every half hour.
                if Date().timeIntervalSince(Locator.shared.fixedAt) > 1800 { Locator.shared.request() }
            } else {
                Locator.shared.request()
            }
        }
        let key = wanted
        guard force || key != fetchedFor || Date().timeIntervalSince(fetched) > 900 else { return }
        loading = true
        let query = typedCity, zoneCity = zoneCity
        let fahrenheit = fahrenheit, miles = miles
        Task {
            do {
                let place: Place
                if let here {
                    place = here
                } else if query.isEmpty {
                    guard let zoneCity else { throw Failure(message: "Set a city in Settings") }
                    place = zoneCity
                } else {
                    place = try await Self.place(for: query)
                }
                let new = try await Self.forecast(place, fahrenheit: fahrenheit, miles: miles)
                self.report = new
                self.problem = nil
                self.fetched = Date()
                self.fetchedFor = key
            } catch let error as Failure {
                if self.fetchedFor != key { self.report = nil }
                if error.message == Self.notFound {
                    // Asking again in a minute would not find it either.
                    self.missing = query
                    self.fetched = Date()
                    self.fetchedFor = key
                }
                self.problem = error.message
            } catch {
                if self.fetchedFor != key { self.report = nil }
                self.problem = "No connection"
                // Try again in a minute rather than in fifteen.
                self.fetched = .distantPast
            }
            self.loading = false
            // Another city or unit was chosen meanwhile. One that is still being typed waits for the pause.
            if self.again || self.wanted != key && self.typing == nil {
                let force = self.again
                self.again = false
                self.refresh(force: force)
            }
        }
    }

    private static let notFound = "City not found"

    private struct Failure: Error {
        let message: String
    }

    private static func json(_ url: URL) async throws -> [String: Any] {
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        let (data, _) = try await URLSession.shared.data(for: request)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Failure(message: "No weather data")
        }
        // Too many questions, for one. Taken for an answer it would say that nobody knows the city.
        if object["error"] as? Bool == true { throw Failure(message: "No weather data") }
        return object
    }

    private static func saved(_ query: String) -> Place? {
        guard !query.isEmpty, let data = UserDefaults.standard.data(forKey: "weather.place"),
              let place = try? JSONDecoder().decode(Place.self, from: data), place.query == query
        else { return nil }
        return place
    }

    private static func save(_ place: Place) {
        if let data = try? JSONEncoder().encode(place) { UserDefaults.standard.set(data, forKey: "weather.place") }
    }

    /// The place of a typed city. It is looked up once and then kept.
    private static func place(for query: String) async throws -> Place {
        let old = saved(query)
        if let old, old.choices != nil { return old }
        let home = Locale.current.region?.identifier
        let hits: [CityHit]
        do {
            hits = try await CityLookup.find(query, home: home, languages: CityLookup.languages) { name, language, count in
                var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
                components.queryItems = [
                    URLQueryItem(name: "name", value: name),
                    URLQueryItem(name: "count", value: String(count)),
                    URLQueryItem(name: "language", value: language),
                ]
                return CityLookup.hits(try await json(components.url!))
            }
        } catch {
            // Without a connection the place of an older Perch serves as it is.
            guard let old else { throw error }
            return old
        }
        let hit: CityHit?
        if let old {
            hit = CityLookup.kept(old.latitude, old.longitude, for: query, in: hits, home: home)
        } else {
            hit = hits.first
        }
        guard var place = hit.map({ Place(query: query, hit: $0) }) ?? old else { throw Failure(message: notFound) }
        // Hamlets nobody has counted would only make the list long.
        place.choices = Array(hits.filter { $0.people > 0 || $0.isAt(place.latitude, place.longitude) }.prefix(8))
        save(place)
        return place
    }

    private static func forecast(_ place: Place, fahrenheit: Bool, miles: Bool) async throws -> Report {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.3f", place.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.3f", place.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,weather_code,wind_speed_10m,wind_direction_10m,relative_humidity_2m,is_day"),
            URLQueryItem(name: "hourly", value: "temperature_2m,weather_code,is_day,precipitation_probability,uv_index"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min,sunrise,sunset"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "2"),
            URLQueryItem(name: "temperature_unit", value: fahrenheit ? "fahrenheit" : "celsius"),
            URLQueryItem(name: "wind_speed_unit", value: miles ? "mph" : "kmh"),
        ]
        let root = try await json(components.url!)
        func number(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue }
        // A whole number from the answer. A value that is not a sane number counts as zero.
        func whole(_ value: Any?) -> Int {
            guard let number = number(value), number.isFinite, abs(number) < 1_000_000 else { return 0 }
            return Int(number)
        }
        guard let current = root["current"] as? [String: Any], let temp = number(current["temperature_2m"]) else {
            throw Failure(message: "No weather data")
        }
        let zone = TimeZone(secondsFromGMT: whole(root["utc_offset_seconds"])) ?? .current
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"

        let daily = root["daily"] as? [String: Any] ?? [:]
        func firstDate(_ key: String) -> Date? {
            (daily[key] as? [String])?.first.flatMap { formatter.date(from: $0) }
        }
        func firstNumber(_ key: String) -> Double? {
            (daily[key] as? [Any])?.first.flatMap { number($0) }
        }

        var hours: [Hour] = []
        let hourly = root["hourly"] as? [String: Any] ?? [:]
        let times = hourly["time"] as? [String] ?? []
        let temps = hourly["temperature_2m"] as? [Any] ?? []
        let codes = hourly["weather_code"] as? [Any] ?? []
        let days = hourly["is_day"] as? [Any] ?? []
        let now = Date()
        for (index, text) in times.enumerated() {
            // More than are shown, for as long as no newer report can be had.
            guard hours.count < 24, let time = formatter.date(from: text), time > now,
                  index < temps.count, let value = number(temps[index])
            else { continue }
            hours.append(Hour(
                time: time, temp: value,
                code: index < codes.count ? whole(codes[index]) : 0,
                day: index < days.count ? number(days[index]) != 0 : true
            ))
        }
        // The chance of rain and the UV index are given for the hour that ends at their time, so
        // the hour going on now is in the first entry still to come.
        let present = times.firstIndex { formatter.date(from: $0).map { $0 > now } ?? false }
        func hourNow(_ key: String) -> Double? {
            guard let present, let values = hourly[key] as? [Any], values.indices.contains(present) else { return nil }
            return number(values[present])
        }
        return Report(
            city: place.name,
            temp: temp,
            feels: number(current["apparent_temperature"]) ?? temp,
            wind: number(current["wind_speed_10m"]) ?? 0,
            code: whole(current["weather_code"]),
            day: number(current["is_day"]) != 0,
            high: firstNumber("temperature_2m_max") ?? temp,
            low: firstNumber("temperature_2m_min") ?? temp,
            sunrise: firstDate("sunrise"),
            sunset: firstDate("sunset"),
            hours: hours,
            zone: zone,
            miles: miles,
            humidity: number(current["relative_humidity_2m"]),
            windFrom: number(current["wind_direction_10m"]),
            rain: hourNow("precipitation_probability"),
            uv: hourNow("uv_index"),
            area: place.area
        )
    }

    /// The name and SF Symbol of a WMO weather code.
    static func condition(_ code: Int, day: Bool) -> (name: String, symbol: String) {
        switch code {
        case 0: return ("Clear", day ? "sun.max.fill" : "moon.stars.fill")
        case 1, 2: return ("Partly cloudy", day ? "cloud.sun.fill" : "cloud.moon.fill")
        case 3: return ("Cloudy", "cloud.fill")
        case 45, 48: return ("Fog", "cloud.fog.fill")
        case 51...57: return ("Drizzle", "cloud.drizzle.fill")
        case 61...67: return ("Rain", "cloud.rain.fill")
        case 71...77: return ("Snow", "cloud.snow.fill")
        case 80...82: return ("Showers", "cloud.heavyrain.fill")
        case 85, 86: return ("Snow showers", "cloud.snow.fill")
        case 95...99: return ("Thunder", "cloud.bolt.rain.fill")
        default: return ("Cloudy", "cloud.fill")
        }
    }

    /// A fixed report for the --snapshot development aid.
    func showDemo() {
        demo = true
        let now = Date()
        report = Report(
            city: UserDefaults.standard.string(forKey: "demoCity") ?? "Lisbon", temp: 17, feels: 16, wind: 12, code: 1, day: true, high: 19, low: 12,
            sunrise: Calendar.current.date(bySettingHour: 7, minute: 32, second: 0, of: now),
            sunset: Calendar.current.date(bySettingHour: 17, minute: 16, second: 0, of: now),
            hours: (1...7).map { Hour(time: now.addingTimeInterval(Double($0) * 3600), temp: 17 - Double($0), code: $0 > 2 ? 61 : 2, day: $0 < 3) },
            zone: .current, miles: false, humidity: 60, windFrom: 270, rain: 10, uv: 3
        )
    }
}

struct WeatherTile: View {
    let spec: TileSpec
    @ObservedObject private var service = WeatherService.shared
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var watch = DayWatch.shared
    @Environment(\.tile) private var t

    var body: some View {
        TileShell(spec.size) {
            if let report = service.report {
                if spec.label == "sentence", spec.size != .compact {
                    sentence(report)
                } else {
                    switch spec.size {
                    case .compact: compact(report)
                    case .medium: medium(report)
                    case .wide: wide(report)
                    }
                }
            } else {
                VStack(spacing: 2 * t.u) {
                    Image(systemName: "cloud").font(.system(size: 13 * t.u)).foregroundStyle(t.dim)
                    Text(service.problem ?? "Loading…")
                        .font(t.text(8.5, .semibold))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .padding(.horizontal, 4 * t.u)
                }
            }
        }
        .onAppear { service.start() }
        .onChange(of: prefs.weatherCity) { service.cityTyped() }
        .onChange(of: prefs.weatherUnits) { service.refresh() }
        // Awake again, or in another time zone.
        .onChange(of: watch.turns) { service.refresh() }
        .onTapGesture {
            if service.report == nil {
                AppDelegate.shared?.showSettings(pane: .widgets)
            } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.weather") {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
            }
        }
        .contextMenu {
            Button("Refresh Now") { service.refresh(force: true) }
            Button("Choose City…") { AppDelegate.shared?.showSettings(pane: .widgets) }
            if spec.size != .compact {
                Button(spec.label == "sentence" ? "Standard Style" : "Sentence Style") {
                    let sentence = spec.label == "sentence"
                    LayoutStore.shared.edit(spec.id) { $0.label = sentence ? nil : "sentence" }
                }
            }
            Divider()
            TileMenu(spec: spec)
        }
        .help(service.report.map(summary) ?? "Weather")
    }

    /// "Lisbon, Portugal: Clear", with its age when it is old.
    private func summary(_ report: WeatherService.Report) -> String {
        [report.city, report.area].compactMap { $0 }.joined(separator: ", ") + ": "
            + [WeatherService.condition(report.code, day: report.day).name, report.age()].compactMap { $0 }.joined(separator: ", ")
    }

    private func degrees(_ value: Double) -> String { String(Int(value.rounded())) + "°" }

    private func icon(_ code: Int, day: Bool, size: CGFloat) -> some View {
        // One ink, in layers of its opacity: never the system's colored weather symbols.
        Image(systemName: WeatherService.condition(code, day: day).symbol)
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(t.fg)
            .font(.system(size: size * t.u))
    }

    /// The weather as one sentence: the readings in the text color, the words between them dimmer.
    private func sentence(_ report: WeatherService.Report) -> some View {
        let condition = WeatherService.condition(report.code, day: report.day)
        let line = Text(degrees(report.temp)).foregroundColor(t.fg)
            + Text(" " + (report.age() ?? "now") + " in ").foregroundColor(t.dim)
            + Text(report.city).foregroundColor(t.fg)
            + Text(" feels ").foregroundColor(t.dim)
            + Text(degrees(report.feels) + " " + condition.name).foregroundColor(t.fg)
        return HStack(spacing: 6 * t.u) {
            line
                .font(t.text(spec.size == .wide ? 14 : 11.5, .bold))
                .lineLimit(3)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
            icon(report.code, day: report.day, size: spec.size == .wide ? 20 : 14)
        }
        .padding(.horizontal, 10 * t.u)
        .padding(.vertical, 6 * t.u)
    }

    /// The place, on one line. A long name is cut short instead of pushing the readings out of the tile.
    private func cityLabel(_ city: String) -> some View {
        Text(city)
            .font(t.text(9.5, .semibold))
            .foregroundStyle(t.dim)
            .lineLimit(1)
            .truncationMode(.tail)
    }

    private func compact(_ report: WeatherService.Report) -> some View {
        VStack(spacing: 1 * t.u) {
            icon(report.code, day: report.day, size: 15)
            Text(degrees(report.temp)).font(t.text(15, .bold))
        }
        // There is no room here to say how old it is.
        .opacity(report.age() == nil ? 1 : 0.5)
    }

    private func medium(_ report: WeatherService.Report) -> some View {
        // The place has a line of its own, so a long name never takes room from the readings.
        VStack(alignment: .leading, spacing: 0) {
            cityLabel(report.city)
            HStack(alignment: .center, spacing: 6 * t.u) {
                Text(degrees(report.temp)).font(t.text(23, .bold)).fixedSize()
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 1 * t.u) {
                    icon(report.code, day: report.day, size: 14)
                    Text(report.age(short: true) ?? "↑" + degrees(report.high) + " ↓" + degrees(report.low))
                        .font(t.mono(8, .semibold))
                        .foregroundStyle(t.dim)
                        .fixedSize()
                }
            }
        }
        .padding(.horizontal, 10 * t.u)
    }

    private func wide(_ report: WeatherService.Report) -> some View {
        let condition = WeatherService.condition(report.code, day: report.day)
        return HStack(spacing: 7 * t.u) {
            VStack(alignment: .leading, spacing: -1 * t.u) {
                cityLabel(report.city)
                HStack(spacing: 4 * t.u) {
                    Text(degrees(report.temp)).font(t.text(21, .bold)).fixedSize()
                    icon(report.code, day: report.day, size: 13)
                }
                Text(condition.name + " · " + (report.age(short: true) ?? "Feels " + degrees(report.feels)))
                    .font(t.text(8))
                    .foregroundStyle(t.dim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 2 * t.u) {
                SunArc(report: report).frame(width: 40 * t.u, height: 19 * t.u)
                Text(String(Int(report.wind.rounded())) + (report.miles ? " mph" : " km/h"))
                    .font(t.mono(7.5, .semibold))
                    .foregroundStyle(t.dim)
                    .fixedSize()
            }
            HStack(spacing: 6 * t.u) {
                ForEach(report.ahead().prefix(3)) { hour in
                    VStack(spacing: 2 * t.u) {
                        Text(hourLabel(hour.time, zone: report.zone))
                            .font(t.mono(7, .semibold))
                            .foregroundStyle(t.dim)
                        icon(hour.code, day: hour.day, size: 10).frame(height: 12 * t.u)
                        Text(degrees(hour.temp)).font(t.mono(9, .bold))
                    }
                    .fixedSize()
                }
            }
        }
        .padding(.horizontal, 9 * t.u)
    }

    private func hourLabel(_ date: Date, zone: TimeZone) -> String {
        let p = ClockText.parts(date, zone: zone, twentyFour: ClockText.twentyFour)
        return p.meridiem.isEmpty ? p.hour : p.hour + p.meridiem
    }
}

/// The sun's path from sunrise to sunset as a dotted arc, with the sun where it is now.
private struct SunArc: View {
    let report: WeatherService.Report
    @Environment(\.tile) private var t

    var body: some View {
        TimelineView(.periodic(from: .now, by: 600)) { context in
            Canvas { canvas, size in
                let radius = min(size.width / 2, size.height) - 2
                let center = CGPoint(x: size.width / 2, y: size.height - 1)
                var arc = Path()
                arc.addArc(center: center, radius: radius, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                canvas.stroke(arc, with: .color(t.dim), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [0.1, 3]))
                var horizon = Path()
                horizon.move(to: CGPoint(x: 0, y: center.y))
                horizon.addLine(to: CGPoint(x: size.width, y: center.y))
                canvas.stroke(horizon, with: .color(t.faint), lineWidth: 1)
                guard let rise = report.sunrise, let set = report.sunset, set > rise else { return }
                let part = context.date.timeIntervalSince(rise) / set.timeIntervalSince(rise)
                guard part > 0, part < 1 else { return }
                let angle = Double.pi * (1 - part)
                let sun = CGPoint(x: center.x + CGFloat(cos(angle)) * radius, y: center.y - CGFloat(sin(angle)) * radius)
                let d: CGFloat = 5 * t.u
                canvas.fill(Path(ellipseIn: CGRect(x: sun.x - d / 2, y: sun.y - d / 2, width: d, height: d)),
                            with: .color(t.fg))
            }
        }
        .accessibilityLabel("Daylight")
    }
}

// MARK: Finding a typed city

/// A place that has a typed name.
struct CityHit: Codable, Hashable {
    var name: String
    /// The state or province.
    var region: String?
    var country: String?
    /// The country in two letters.
    var code: String?
    var latitude: Double
    var longitude: Double
    /// How many people live there. 0 when nobody has counted.
    var people: Int
    /// What it is, in the letters of GeoNames: PPL and what begins with it is a town, PPLC a capital.
    var kind: String
    /// Its name in the Mac's own language, or the other name it was asked for by.
    var alias: String?

    /// "Texas, United States". A state named after its city is left out.
    var area: String? {
        let parts = [region.flatMap { $0.contains(name) ? nil : $0 }, country == name ? nil : country].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    var title: String { [name, area].compactMap { $0 }.joined(separator: ", ") }

    func isAt(_ latitude: Double, _ longitude: Double) -> Bool {
        abs(self.latitude - latitude) < 0.02 && abs(self.longitude - longitude) < 0.02
    }
}

/// Works out which place someone means by a typed city.
@MainActor
enum CityLookup {
    /// Asks for the places with a name, in a language, at most so many.
    typealias Ask = (_ name: String, _ language: String, _ count: Int) async throws -> [CityHit]

    /// The languages of this Mac apart from English, which is always asked first.
    static var languages: [String] {
        var out: [String] = []
        for id in Locale.preferredLanguages {
            guard let code = Locale(identifier: id).language.languageCode?.identifier, code != "en", !out.contains(code) else { continue }
            out.append(code)
        }
        return Array(out.prefix(2))
    }

    /// The places meant by what was typed, the likeliest first. "Paris, Texas" and "London UK" say
    /// where the city is.
    static func find(_ text: String, home: String?, languages: [String], ask: Ask) async throws -> [CityHit] {
        let parts = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let name = parts.first else { return [] }
        let areas = parts.dropFirst().map(Globe.fold)
        let hits = try await look(name, areas: areas, home: home, languages: languages, ask: ask)
        guard hits.isEmpty else { return hits }
        // Nothing has the whole name: the word in front may only say that it is a city.
        if let rest = afterPrefix(name) {
            return try await find(([rest] + parts.dropFirst()).joined(separator: ","), home: home, languages: languages, ask: ask)
        }
        let words = name.split(separator: " ")
        guard areas.isEmpty, words.count > 1 else { return [] }
        // Or the last word or two are the country, without a comma.
        for tail in 1...min(2, words.count - 1) {
            let area = Globe.fold(words.suffix(tail).joined(separator: " "))
            let some = try await look(words.dropLast(tail).joined(separator: " "), areas: [area], home: home, languages: [], ask: ask)
                .filter { isIn($0, area) }
            if !some.isEmpty { return some }
        }
        return []
    }

    /// Huế for TP Huế and Thành phố Huế, Perth for City of Perth. Nil for a name without such words.
    private static func afterPrefix(_ name: String) -> String? {
        let words = name.split { $0 == " " || $0 == "." }, keys = words.map { Globe.fold(String($0)) }
        let front = keys.first == "tp" ? 1 : ["thanh pho", "city of"].contains(keys.prefix(2).joined(separator: " ")) ? 2 : 0
        return front > 0 && words.count > front ? words.dropFirst(front).joined(separator: " ") : nil
    }

    /// The language spoken in a country, in two letters. Nil for English, which is asked anyway.
    static func language(of country: String?) -> String? {
        guard let country else { return nil }
        let code = Locale.Language(identifier: "und-" + country).maximalIdentifier.split { "-_".contains($0) }.first.map(String.init)
        return code == "en" || code == "und" ? nil : code
    }

    /// The ways to read a folded word as Vietnamese syllables, those with the fewest first: Da Lat for Dalat, Hoi An for Hoian.
    static func syllables(_ word: String) -> [String] {
        let shape = "^(ngh?|nh|gh?|gi|ch?|kh?|ph?|th?|tr|qu|[bdhlmnrsvx])?[aeiouy]{1,3}(ch|nh|ng|[cmnpt])?$"
        func ways(_ rest: Substring) -> [[Substring]] {
            guard !rest.isEmpty else { return [[]] }
            // No syllable is longer than seven letters.
            return (1...min(7, rest.count)).flatMap { length -> [[Substring]] in
                let first = rest.prefix(length)
                return first.range(of: shape, options: .regularExpression) == nil ? [] : ways(rest.dropFirst(length)).map { [first] + $0 }
            }
        }
        guard word.count <= 14 else { return [] }
        return ways(word[...]).filter { $0.count > 1 }.sorted { $0.count < $1.count }.map { $0.joined(separator: " ") }
    }

    private static func look(_ name: String, areas: [String], home: String?, languages: [String], ask: Ask) async throws -> [CityHit] {
        let count = areas.isEmpty ? 20 : 100, key = Globe.fold(name)
        var hits: [CityHit] = []
        func add(_ more: [CityHit]) {
            for hit in more {
                if let at = hits.firstIndex(where: { $0.isAt(hit.latitude, hit.longitude) }) {
                    // The town counts and not a quarter or the zoo in the middle of it, as in the Bronx.
                    let old = hits[at]
                    if hit.kind.hasPrefix("PPL"), hit.people > old.people || !old.kind.hasPrefix("PPL") { hits[at] = hit }
                    if hits[at].alias == nil || Globe.fold(hit.name) == key { hits[at].alias = hit.name }
                } else {
                    hits.append(hit)
                }
            }
        }
        add(try await ask(name, "en", count))
        // The service tells "St. Petersburg" from "St Petersburg", which people do not.
        if name.contains(".") { add(try await ask(name.replacingOccurrences(of: ".", with: ""), "en", count)) }
        // A city of the globe's list, which has the typed name too.
        func add(_ city: GlobeCity) async throws {
            add(try await ask(city.name, "en", count))
            // The suburbs are near as well, so it is the largest there.
            let near = hits.indices.filter { abs(hits[$0].latitude - city.latitude) < 0.3 && abs(hits[$0].longitude - city.longitude) < 0.3 }
            if let at = near.max(by: { hits[$0].people < hits[$1].people }) {
                hits[at].alias = name
            } else {
                hits.append(CityHit(
                    name: city.name, country: city.country, latitude: city.latitude, longitude: city.longitude, people: 100_000, kind: "PPL", alias: name
                ))
            }
        }
        if let city = Globe.city(alsoNamed: name) { try await add(city) }
        // A name in the person's own language is often known in that language only: in English
        // Straßburg is a hamlet in Hesse.
        for language in languages { add(try await ask(name, language, count)) }
        /// Whether a town with people in it has the very name, or a large one begins with it, where the
        /// city was said to be.
        var known: Bool {
            hits.contains { hit in
                let match = match(hit, key)
                return (match == 2 && hit.people >= 1000 || match == 1 && hit.people >= 100_000) && areas.allSatisfy { isIn(hit, $0) }
            }
        }
        // Then it is a short form, such as LA or HCMC, for which the service knows a hamlet or an airfield.
        if !known, let city = Globe.city(shortened: name, country: home.flatMap(english)) { try await add(city) }
        // Or a name from around here on a Mac set to English, such as Quy Nhơn.
        if !known, let local = language(of: home), !languages.contains(local) { add(try await ask(name, local, count)) }
        // Or a Vietnamese one in one word, as other languages write it: Dalat, Hoian, Phuquoc.
        let there = home == "VN" || areas.contains { $0 == "vn" || (Globe.countryNames[$0] ?? $0) == "vietnam" }
        if there, !hits.contains(where: { match($0, key) == 2 && $0.people >= ($0.code == "VN" ? 1000 : 100_000) }) {
            for way in syllables(key).prefix(3) {
                let found = try await ask(way, "en", count).filter { $0.code == "VN" && $0.people >= 1000 && match($0, way) > 0 }
                add(found.map { calling($0, name) })
                if !found.isEmpty { break }
            }
        }
        // Or one that people leave the article out of, as in Bronx, NY.
        if !known, afterPrefix(name) == nil {
            add(try await ask("The " + name, "en", count).filter { Globe.fold($0.name) == "the " + key }.map { calling($0, name) })
        }
        return ranked(hits, name: key, areas: areas, home: home)
    }

    /// The place with the typed name as its other one.
    private static func calling(_ hit: CityHit, _ name: String) -> CityHit {
        var hit = hit
        hit.alias = name
        return hit
    }

    /// How well a place answers to a folded name: 2 for the very name, 1 for a name that goes on
    /// after it, as Frankfurt am Main does.
    private static func match(_ hit: CityHit, _ name: String) -> Double {
        let keys = [hit.name, hit.alias].compactMap { $0.map(Globe.fold) }
        // Panama is Panama City, and Washington is Washington D.C.
        if keys.contains(name) || hit.kind == "PPLC" && keys.contains(where: { $0 == name + " city" || $0 == name + " dc" }) { return 2 }
        return keys.contains { $0.hasPrefix(name + " ") } ? 1 : 0
    }

    /// Best first: in the named country, then large, with that name, near home, a capital.
    static func ranked(_ hits: [CityHit], name: String, areas: [String], home: String?) -> [CityHit] {
        let capital = hits.filter { $0.kind == "PPLC" && $0.code != home && match($0, name) == 2 }.map(\.people).max() ?? 0
        func score(_ hit: CityHit) -> Double {
            // A place the service answers with under another name has the typed one too, only unseen:
            // Baroda is Vadodara as well as a small town.
            var score = log10(Double(max(hit.people, 1))) + max(match(hit, name), 0.5)
            // A town of some size in the person's own country is meant before one abroad up to some fifty
            // times larger, as Perth in Scotland before the one in Australia, but not before a larger capital.
            // It has to have the name: Braga is in Portugal, also for someone in Brazil, where there is a Bragança.
            if let home, hit.code == home { score += match(hit, name) > 0 && hit.people >= max(30_000, capital) ? 1.75 : 1 }
            if hit.kind == "PPLC" { score += 0.5 }
            // A country, an island or an airport is meant only when no town of the name is large.
            if !hit.kind.hasPrefix("PPL") { score -= 1.5 }
            return score + 100 * Double(areas.filter { isIn(hit, $0) }.count)
        }
        return hits.map { ($0, score($0)) }.enumerated()
            .sorted { $0.element.1 != $1.element.1 ? $0.element.1 > $1.element.1 : $0.offset < $1.offset }
            .map(\.element.0)
    }

    /// The place to go on showing for a city an older Perch looked up. It took the first answer,
    /// and that one stays unless it is plainly not what was meant: far smaller than the city of
    /// that name, or not called by it at all. A town in the Mac's own country always stays. Nil
    /// when it is not among the answers.
    static func kept(_ latitude: Double, _ longitude: Double, for text: String, in hits: [CityHit], home: String?) -> CityHit? {
        guard let best = hits.first, let old = hits.first(where: { $0.isAt(latitude, longitude) }) else { return nil }
        if let home, old.code == home, old.people >= 1000 { return old }
        let name = Globe.fold(text)
        let small = best.people >= 100_000 && best.people >= 50 * old.people
        let other = match(old, name) == 0 && match(best, name) > 0 && best.people >= 10_000
        return small || other ? best : old
    }

    /// Whether a place is in a country, state or province named in one of the usual ways. The name is folded.
    private static func isIn(_ hit: CityHit, _ area: String) -> Bool {
        let region = Globe.fold(hit.region ?? ""), country = Globe.fold(hit.country ?? "")
        if area == region || area == country || area == hit.code?.lowercased() { return true }
        if hit.code == "US" || hit.code == "CA", states[area] == region { return true }
        // Parts of the United Kingdom, which are in the answers as regions.
        if ["england", "scotland", "wales", "northern ireland"].contains(area) { return false }
        if Globe.countryNames[area] ?? area == Globe.countryNames[country] ?? country { return true }
        guard let code = hit.code else { return false }
        return english(code) == area || Locale.current.localizedString(forRegionCode: code).map(Globe.fold) == area
    }

    /// The English name of a country in two letters, folded.
    private static func english(_ code: String) -> String? {
        Locale(identifier: "en_US").localizedString(forRegionCode: code).map(Globe.fold)
    }

    /// The states and provinces people write in two letters after a city.
    private static let states: [String: String] = {
        let text = """
        al alabama,ak alaska,az arizona,ar arkansas,ca california,co colorado,ct connecticut,de delaware,dc district of columbia,fl florida,
        ga georgia,hi hawaii,id idaho,il illinois,in indiana,ia iowa,ks kansas,ky kentucky,la louisiana,me maine,md maryland,ma massachusetts,
        mi michigan,mn minnesota,ms mississippi,mo missouri,mt montana,ne nebraska,nv nevada,nh new hampshire,nj new jersey,nm new mexico,
        ny new york,nc north carolina,nd north dakota,oh ohio,ok oklahoma,or oregon,pa pennsylvania,ri rhode island,sc south carolina,
        sd south dakota,tn tennessee,tx texas,ut utah,vt vermont,va virginia,wa washington,wv west virginia,wi wisconsin,wy wyoming,
        ab alberta,bc british columbia,mb manitoba,nb new brunswick,nl newfoundland and labrador,ns nova scotia,on ontario,
        pe prince edward island,qc quebec,sk saskatchewan
        """
        var out: [String: String] = [:]
        for entry in text.split(separator: ",") {
            let entry = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            out[String(entry.prefix(2))] = String(entry.dropFirst(3))
        }
        return out
    }()

    /// The places in an answer of the service.
    static func hits(_ root: [String: Any]) -> [CityHit] {
        (root["results"] as? [[String: Any]] ?? []).compactMap { entry in
            guard let name = entry["name"] as? String, let latitude = (entry["latitude"] as? NSNumber)?.doubleValue,
                  let longitude = (entry["longitude"] as? NSNumber)?.doubleValue
            else { return nil }
            return CityHit(
                name: name, region: entry["admin1"] as? String, country: entry["country"] as? String, code: entry["country_code"] as? String,
                latitude: latitude, longitude: longitude, people: (entry["population"] as? NSNumber)?.intValue ?? 0, kind: entry["feature_code"] as? String ?? ""
            )
        }
    }
}

// MARK: Where the Mac is

/// Where this Mac is, for the weather. Asked only with the location setting on.
@MainActor
final class Locator: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = Locator()

    struct Fix: Equatable {
        var name: String
        var latitude: Double
        var longitude: Double
    }

    @Published private(set) var fix: Fix?
    /// Why there is no place, in words for Settings.
    @Published private(set) var problem: String?
    /// When the place was last confirmed.
    private(set) var fixedAt = Date.distantPast
    private let manager = CLLocationManager()
    private var asked = Date.distantPast
    private static let refused = "Location is off for Perch in System Settings, Privacy & Security. The city below is used instead."

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func request() {
        guard Date().timeIntervalSince(asked) > 60 else { return }
        asked = Date()
        switch manager.authorizationStatus {
        case .denied, .restricted: problem = Self.refused
        case .notDetermined: manager.requestWhenInUseAuthorization()
        default: manager.requestLocation()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            switch status {
            case .denied, .restricted: self.problem = Self.refused
            case .notDetermined: break
            default:
                self.problem = nil
                self.manager.requestLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        // Rounded to about a kilometer: enough for the weather, and all that leaves this Mac.
        let latitude = (location.coordinate.latitude * 100).rounded() / 100
        let longitude = (location.coordinate.longitude * 100).rounded() / 100
        Task { @MainActor in
            self.fixedAt = Date()
            // Still in the same place: nothing to name again, and no new forecast to fetch.
            if let fix = self.fix, fix.latitude == latitude, fix.longitude == longitude { return }
            let marks = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: latitude, longitude: longitude))
            let name = marks?.first?.locality ?? marks?.first?.name ?? "Here"
            self.fix = Fix(name: name, latitude: latitude, longitude: longitude)
            self.problem = nil
            WeatherService.shared.refresh(force: true)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            if self.fix == nil { self.problem = "Perch could not find where this Mac is. The city below is used instead." }
        }
    }
}
