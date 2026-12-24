import AppKit
import CoreLocation
import SwiftUI

// Weather from Open-Meteo, which needs no account or key. The only thing sent is the place:
// the city name once, to look up its coordinates, then the coordinates for each forecast.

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
        var imperial: Bool
        /// Percent. Nil where the forecast does not say, as for the three below it.
        var humidity: Double?
        /// The direction the wind comes from, in degrees from north.
        var windFrom: Double?
        /// The chance of rain this hour, in percent.
        var rain: Double?
        var uv: Double?
    }

    private struct Place: Codable {
        var query: String
        var name: String
        var latitude: Double
        var longitude: Double
    }

    @Published private(set) var report: Report?
    /// Why there is no report, in words for the tile.
    @Published private(set) var problem: String?
    private var timer: Timer?
    private var loading = false
    private var fetched = Date.distantPast
    private var fetchedFor = ""
    private var demo = false

    private init() {}

    /// The city to show: the one typed in Settings, else the city this Mac's time zone is named after.
    var cityQuery: String {
        let typed = Prefs.shared.weatherCity.trimmingCharacters(in: .whitespaces)
        if !typed.isEmpty { return typed }
        return TimeZone.current.identifier.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? ""
    }

    var imperial: Bool {
        switch Prefs.shared.weatherUnits {
        case "imperial": return true
        case "metric": return false
        default: return Locale.current.measurementSystem == .us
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

    /// Fetches when the report is older than 15 minutes, or made for another city or unit.
    func refresh(force: Bool = false) {
        guard !demo, !loading, Power.shared.awake, LayoutStore.shared.uses([.weather]) else { return }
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
        let key = (here.map { String(format: "@%.2f,%.2f", $0.latitude, $0.longitude) } ?? cityQuery) + (imperial ? "|i" : "|m")
        guard force || key != fetchedFor || Date().timeIntervalSince(fetched) > 900 else { return }
        loading = true
        let query = cityQuery
        let imperial = imperial
        Task {
            do {
                let place: Place
                if let here {
                    place = here
                } else {
                    place = try await Self.place(for: query)
                }
                let new = try await Self.forecast(place, imperial: imperial)
                self.report = new
                self.problem = nil
                self.fetched = Date()
                self.fetchedFor = key
            } catch let error as Failure {
                if self.fetchedFor != key { self.report = nil }
                self.problem = error.message
            } catch {
                if self.fetchedFor != key { self.report = nil }
                self.problem = "No connection"
                // Try again in a minute rather than in fifteen.
                self.fetched = .distantPast
            }
            self.loading = false
        }
    }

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
        return object
    }

    private static func place(for query: String) async throws -> Place {
        guard !query.isEmpty else { throw Failure(message: "Set a city in Settings") }
        if let data = UserDefaults.standard.data(forKey: "weather.place"),
           let saved = try? JSONDecoder().decode(Place.self, from: data), saved.query == query {
            return saved
        }
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        components.queryItems = [
            URLQueryItem(name: "name", value: query),
            URLQueryItem(name: "count", value: "1"),
        ]
        let root = try await json(components.url!)
        guard
            let first = (root["results"] as? [[String: Any]])?.first,
            let latitude = (first["latitude"] as? NSNumber)?.doubleValue,
            let longitude = (first["longitude"] as? NSNumber)?.doubleValue
        else { throw Failure(message: "City not found") }
        let place = Place(query: query, name: first["name"] as? String ?? query, latitude: latitude, longitude: longitude)
        if let data = try? JSONEncoder().encode(place) { UserDefaults.standard.set(data, forKey: "weather.place") }
        return place
    }

    private static func forecast(_ place: Place, imperial: Bool) async throws -> Report {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.3f", place.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.3f", place.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,weather_code,wind_speed_10m,wind_direction_10m,relative_humidity_2m,is_day"),
            URLQueryItem(name: "hourly", value: "temperature_2m,weather_code,is_day,precipitation_probability,uv_index"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min,sunrise,sunset"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "2"),
            URLQueryItem(name: "temperature_unit", value: imperial ? "fahrenheit" : "celsius"),
            URLQueryItem(name: "wind_speed_unit", value: imperial ? "mph" : "kmh"),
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
            guard hours.count < 7, let time = formatter.date(from: text), time > now,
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
            imperial: imperial,
            humidity: number(current["relative_humidity_2m"]),
            windFrom: number(current["wind_direction_10m"]),
            rain: hourNow("precipitation_probability"),
            uv: hourNow("uv_index")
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
            zone: .current, imperial: false, humidity: 60, windFrom: 270, rain: 10, uv: 3
        )
    }
}

struct WeatherTile: View {
    let spec: TileSpec
    @ObservedObject private var service = WeatherService.shared
    @ObservedObject private var prefs = Prefs.shared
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
        .onChange(of: prefs.weatherCity) { service.refresh() }
        .onChange(of: prefs.weatherUnits) { service.refresh() }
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
        .help(service.report.map { $0.city + ": " + WeatherService.condition($0.code, day: $0.day).name } ?? "Weather")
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
            + Text(" now in ").foregroundColor(t.dim)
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
                    Text("↑" + degrees(report.high) + " ↓" + degrees(report.low))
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
                Text(condition.name + " · Feels " + degrees(report.feels))
                    .font(t.text(8))
                    .foregroundStyle(t.dim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 2 * t.u) {
                SunArc(report: report).frame(width: 40 * t.u, height: 19 * t.u)
                Text(String(Int(report.wind.rounded())) + (report.imperial ? " mph" : " km/h"))
                    .font(t.mono(7.5, .semibold))
                    .foregroundStyle(t.dim)
                    .fixedSize()
            }
            HStack(spacing: 6 * t.u) {
                ForEach(report.hours.prefix(3)) { hour in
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
