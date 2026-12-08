import AppKit
import Carbon.HIToolbox
import ScreenCaptureKit
import SwiftUI
import Vision

// Text out of pictures, and answers in the search field: sums, units and currencies.

// MARK: 8. Text in pictures

enum TextReader {
    /// The lines of text in a picture, in English, Vietnamese and Chinese where this macOS reads them.
    nonisolated static func lines(in image: CGImage) -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let wanted = ["en-US", "vi-VT", "zh-Hans", "zh-Hant"]
        let known = (try? request.supportedRecognitionLanguages()) ?? ["en-US"]
        let usable = wanted.filter(known.contains)
        request.recognitionLanguages = usable.isEmpty ? ["en-US"] : usable
        guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil else { return [] }
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }

    @MainActor
    static func copyText(from urls: [URL]) {
        Task.detached(priority: .userInitiated) {
            var all: [String] = []
            for url in urls {
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { continue }
                all += lines(in: image)
            }
            let found = all
            await MainActor.run { finish(found) }
        }
    }

    @MainActor
    static func copyText(in image: CGImage) {
        Task.detached(priority: .userInitiated) {
            let found = lines(in: image)
            await MainActor.run { finish(found) }
        }
    }

    @MainActor
    private static func finish(_ lines: [String]) {
        // A notice does not show while the panel is open, so the panel closes to make room for it.
        NotchController.shared.collapseAll()
        guard !lines.isEmpty else {
            NoticeCenter.shared.post(.info(symbol: "text.viewfinder", title: "No text found", detail: "Nothing was copied"))
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
        NoticeCenter.shared.post(.info(symbol: "text.viewfinder", title: "Copied " + String(lines.count) + (lines.count == 1 ? " line" : " lines"), detail: lines[0]))
    }
}

private final class GrabWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { MainActor.assumeIsolated { TextGrab.shared.cancel() } } else { super.keyDown(with: event) }
    }
}

/// Drag a box anywhere on the screen and the text in it is copied. Control-Option-Command-T starts it.
@MainActor
final class TextGrab {
    static let shared = TextGrab()
    private var window: GrabWindow?
    private var key: EventHotKeyRef?
    private var handles = false
    /// What happens to the picture of the box. Nil copies its text.
    private var after: ((CGImage) -> Void)?
    fileprivate var hint = "Drag over text · Esc to cancel"

    private init() {}

    /// Takes the shortcut while its switch in Settings is on, and gives it back when it is off.
    func apply() {
        if NotchPrefs.shared.grabKey {
            registerKey()
        } else if let old = key {
            UnregisterEventHotKey(old)
            key = nil
        }
    }

    /// Registers the shortcut. A handler of its own takes key 3 and lets every other key pass on.
    func registerKey() {
        guard key == nil else { return }
        defer { RegisterEventHotKey(UInt32(kVK_ANSI_T), UInt32(controlKey | optionKey | cmdKey), EventHotKeyID(signature: 0x5052_4348, id: 3), GetApplicationEventTarget(), 0, &key) }
        // The handler is installed once; the key can come and go.
        guard !handles else { return }
        handles = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard id.id == 3 else { return OSStatus(eventNotHandledErr) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { TextGrab.shared.begin() }
            }
            return noErr
        }, 1, &spec, nil, nil)
    }

    func begin() {
        begin(hint: "Drag over text · Esc to cancel", then: nil)
    }

    /// The same box, for another use of what is in it: translating it, reading codes.
    func begin(hint: String, then: ((CGImage) -> Void)?) {
        guard window == nil else { return }
        self.hint = hint
        after = then
        // The panel closes first: a notice does not show while it is open, and the box is drawn on the whole screen.
        NotchController.shared.collapseAll()
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            NoticeCenter.shared.post(.info(symbol: "text.viewfinder", title: "Screen Recording needed", detail: "Allow Perch in the window that opened, then quit and reopen Perch"), hold: 7)
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(url) }
            return
        }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let made = GrabWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        made.level = .screenSaver
        made.backgroundColor = .clear
        made.isOpaque = false
        made.isReleasedWhenClosed = false
        made.contentView = NSHostingView(rootView: GrabView { rect in TextGrab.shared.finish(rect, on: screen) })
        window = made
        NSApp.activate(ignoringOtherApps: true)
        made.makeKeyAndOrderFront(nil)
        NSCursor.crosshair.push()
    }

    func cancel() {
        guard let old = window else { return }
        window = nil
        old.orderOut(nil)
        NSCursor.pop()
    }

    /// The box, in points from the top left of the screen it was drawn on.
    fileprivate func finish(_ rect: CGRect, on screen: NSScreen) {
        let then = after
        after = nil
        cancel()
        guard rect.width > 6, rect.height > 6,
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        else { return }
        let scale = screen.backingScaleFactor
        Task {
            // A moment for the box to leave the screen before the picture is taken.
            try? await Task.sleep(for: .milliseconds(120))
            guard let content = try? await SCShareableContent.current, let display = content.displays.first(where: { $0.displayID == number }) else {
                NoticeCenter.shared.post(.info(symbol: "text.viewfinder", title: "Could not read the screen", detail: "Check Screen Recording for Perch, then reopen Perch"), hold: 6)
                return
            }
            let setup = SCStreamConfiguration()
            setup.sourceRect = rect
            setup.width = Int(rect.width * scale)
            setup.height = Int(rect.height * scale)
            setup.showsCursor = false
            guard let image = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: display, excludingWindows: []), configuration: setup) else {
                NoticeCenter.shared.post(.info(symbol: "text.viewfinder", title: "Could not read the screen", detail: "Nothing was copied"))
                return
            }
            if let then { then(image) } else { TextReader.copyText(in: image) }
        }
    }
}

private struct GrabView: View {
    let done: (CGRect) -> Void
    @State private var from: CGPoint?
    @State private var to = CGPoint.zero

    var body: some View {
        let box = from.map { CGRect(x: min($0.x, to.x), y: min($0.y, to.y), width: abs($0.x - to.x), height: abs($0.y - to.y)) }
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.25)
            if let box {
                Rectangle().fill(Color.white.opacity(0.12)).overlay(Rectangle().strokeBorder(Color.white, lineWidth: 1.5))
                    .frame(width: box.width, height: box.height).offset(x: box.minX, y: box.minY)
            } else {
                Text(TextGrab.shared.hint).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 14).frame(height: 32).background(Film.ground, in: Film.shape(Film.Radius.m)).overlay(Film.shape(Film.Radius.m).strokeBorder(Film.hairline, lineWidth: 1))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 2)
            .onChanged { value in
                if from == nil { from = value.startLocation }
                to = value.location
            }
            .onEnded { _ in if let box { done(box) } })
        .ignoresSafeArea()
    }
}

// MARK: 9. Answers in search

/// Exchange rates against the US dollar, from a free service, kept for twelve hours.
@MainActor
final class CurrencyRates: ObservableObject {
    static let shared = CurrencyRates()
    @Published private(set) var rates: [String: Double]
    @Published private(set) var time: Date
    private var loading = false

    private init() {
        rates = UserDefaults.standard.dictionary(forKey: "rates.values") as? [String: Double] ?? [:]
        time = Date(timeIntervalSince1970: UserDefaults.standard.double(forKey: "rates.time"))
    }

    /// Fetches when there are no rates or they are older than twelve hours. Sends nothing but the request.
    func refreshIfOld() {
        guard !loading, rates.isEmpty || Date().timeIntervalSince(time) > 43_200, let url = URL(string: "https://open.er-api.com/v6/latest/USD") else { return }
        loading = true
        Task {
            defer { loading = false }
            var request = URLRequest(url: url)
            request.timeoutInterval = 10
            guard let (data, _) = try? await URLSession.shared.data(for: request),
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let found = root["rates"] as? [String: Any]
            else { return }
            let numbers = found.compactMapValues { ($0 as? NSNumber)?.doubleValue }.filter { $0.value.isFinite && $0.value > 0 }
            guard !numbers.isEmpty else { return }
            rates = numbers
            time = Date(timeIntervalSince1970: (root["time_last_update_unix"] as? NSNumber)?.doubleValue ?? Date().timeIntervalSince1970)
            UserDefaults.standard.set(numbers, forKey: "rates.values")
            UserDefaults.standard.set(time.timeIntervalSince1970, forKey: "rates.time")
        }
    }
}

enum Calculator {
    struct Answer: Equatable {
        let text: String
        let detail: String
        /// What Return puts on the pasteboard.
        let copy: String
    }

    private static let units: [String: Dimension] = [
        "km": UnitLength.kilometers, "m": UnitLength.meters, "cm": UnitLength.centimeters, "mm": UnitLength.millimeters,
        "mi": UnitLength.miles, "mile": UnitLength.miles, "miles": UnitLength.miles, "ft": UnitLength.feet, "feet": UnitLength.feet, "foot": UnitLength.feet,
        "in": UnitLength.inches, "inch": UnitLength.inches, "inches": UnitLength.inches, "yd": UnitLength.yards,
        "kg": UnitMass.kilograms, "g": UnitMass.grams, "lb": UnitMass.pounds, "lbs": UnitMass.pounds, "pound": UnitMass.pounds, "pounds": UnitMass.pounds, "oz": UnitMass.ounces,
        "c": UnitTemperature.celsius, "°c": UnitTemperature.celsius, "celsius": UnitTemperature.celsius,
        "f": UnitTemperature.fahrenheit, "°f": UnitTemperature.fahrenheit, "fahrenheit": UnitTemperature.fahrenheit, "k": UnitTemperature.kelvin,
        "l": UnitVolume.liters, "ml": UnitVolume.milliliters, "gal": UnitVolume.gallons, "cup": UnitVolume.cups, "cups": UnitVolume.cups,
        "kmh": UnitSpeed.kilometersPerHour, "km/h": UnitSpeed.kilometersPerHour, "mph": UnitSpeed.milesPerHour, "m/s": UnitSpeed.metersPerSecond,
        "kb": UnitInformationStorage.kilobytes, "mb": UnitInformationStorage.megabytes, "gb": UnitInformationStorage.gigabytes, "tb": UnitInformationStorage.terabytes,
        "h": UnitDuration.hours, "hr": UnitDuration.hours, "hour": UnitDuration.hours, "hours": UnitDuration.hours,
        "min": UnitDuration.minutes, "s": UnitDuration.seconds, "sec": UnitDuration.seconds,
    ]

    static func show(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = abs(value) >= 100 ? 2 : 6
        formatter.usesGroupingSeparator = true
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    private static func number(_ text: String) -> Double? { Double(text.replacingOccurrences(of: ",", with: "")) }

    @MainActor
    static func answer(for typed: String) -> Answer? {
        let query = typed.lowercased().trimmingCharacters(in: .whitespaces)
        guard query.contains(where: \.isNumber), query.count < 80 else { return nil }
        // "15% of 230"
        if let parts = match(query, #"^([\d.,]+)\s*%\s*of\s*([\d.,]+)$"#), let share = number(parts[0]), let whole = number(parts[1]) {
            let value = share / 100 * whole
            return Answer(text: show(value), detail: typed, copy: show(value))
        }
        // "5 km to mi", "45 usd to vnd"
        if let parts = match(query, #"^([\d.,]+)\s*([a-z°/]+)\s+(?:to|in)\s+([a-z°/]+)$"#), let amount = number(parts[0]) {
            if let from = units[parts[1]], let to = units[parts[2]], type(of: from) == type(of: to) {
                let value = to.converter.value(fromBaseUnitValue: from.converter.baseUnitValue(fromValue: amount))
                return Answer(text: show(value) + " " + parts[2], detail: show(amount) + " " + parts[1], copy: show(value))
            }
            let codes = (parts[1].uppercased(), parts[2].uppercased())
            if codes.0.count == 3, codes.1.count == 3 {
                let money = CurrencyRates.shared
                money.refreshIfOld()
                if let from = money.rates[codes.0], let to = money.rates[codes.1] {
                    let value = amount / from * to
                    let when = money.time.formatted(date: .abbreviated, time: .shortened)
                    return Answer(text: show(value) + " " + codes.1, detail: show(amount) + " " + codes.0 + ", rate as of " + when, copy: show(value))
                }
                if money.rates.isEmpty { return Answer(text: "Loading rates…", detail: "Type again in a moment", copy: "") }
            }
            return nil
        }
        // A sum: only digits, operators and brackets, and at least one operator.
        let allowed = Set("0123456789.,+-*/x^()% ")
        guard query.allSatisfy(allowed.contains), query.contains(where: { "+-*/x^".contains($0) }) else { return nil }
        var parser = Sum(Array(query.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: "")))
        guard let value = parser.expression(), parser.atEnd, value.isFinite else { return nil }
        return Answer(text: show(value), detail: typed + " =", copy: show(value))
    }

    private static func match(_ text: String, _ pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern), let found = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<found.numberOfRanges).compactMap { Range(found.range(at: $0), in: text).map { String(text[$0]) } }
    }

    /// A small parser for sums. It reads the characters itself; nothing typed is ever run as code.
    private struct Sum {
        let chars: [Character]
        var at = 0
        init(_ chars: [Character]) { self.chars = chars }
        var atEnd: Bool { at == chars.count }

        private mutating func take(_ options: String) -> Character? {
            guard at < chars.count, options.contains(chars[at]) else { return nil }
            at += 1
            return chars[at - 1]
        }

        mutating func expression() -> Double? {
            guard var value = term() else { return nil }
            while let sign = take("+-") {
                guard let next = term() else { return nil }
                value = sign == "+" ? value + next : value - next
            }
            return value
        }

        private mutating func term() -> Double? {
            guard var value = power() else { return nil }
            while let sign = take("*/x") {
                guard let next = power() else { return nil }
                value = sign == "/" ? value / next : value * next
            }
            return value
        }

        private mutating func power() -> Double? {
            guard let base = unary() else { return nil }
            guard take("^") != nil else { return base }
            guard let exponent = power() else { return nil }
            return pow(base, exponent)
        }

        private mutating func unary() -> Double? {
            if take("-") != nil { return unary().map { -$0 } }
            if take("(") != nil {
                guard let inner = expression(), take(")") != nil else { return nil }
                return inner
            }
            let start = at
            while at < chars.count, chars[at].isNumber || chars[at] == "." { at += 1 }
            guard at > start, var value = Double(String(chars[start..<at])) else { return nil }
            if take("%") != nil { value /= 100 }
            return value
        }
    }
}

/// The answer of a sum or a conversion, at the top of the search results.
struct AnswerRow: View {
    let answer: Calculator.Answer
    @ObservedObject private var search = NotchSearch.shared
    @ObservedObject private var money = CurrencyRates.shared
    @Environment(\.tile) private var t

    var body: some View {
        // Asked again here, so an answer that waited for the rates appears when they arrive.
        let shown = Calculator.answer(for: search.query) ?? answer
        HStack(spacing: 10) {
            Image(systemName: "equal").font(.system(size: 16, weight: .semibold)).foregroundStyle(t.fg)
            Text(shown.text).font(.system(size: 20, weight: .bold)).monospacedDigit()
            Text(shown.detail).font(.system(size: 11)).foregroundStyle(t.dim).lineLimit(1)
            Spacer(minLength: 4)
            Text("↩ Copy").font(.system(size: 10, weight: .semibold)).foregroundStyle(t.dim)
        }
        .padding(.horizontal, 10)
        .frame(height: 36)
        .background(t.fg.opacity(0.06), in: Film.shape(Film.Radius.m))
        .overlay(Film.shape(Film.Radius.m).strokeBorder(t.fg.opacity(0.14), lineWidth: 1))
    }
}
