import AppKit
import CoreServices
import EventKit
import SwiftUI

// Where some of the launcher's rows come from: the calendar, the menus of the app in front,
// the AI commands, a few more kinds of answer, and two small things it does by itself.

// MARK: Calendar

struct ScheduleEvent: Identifiable {
    let id: String
    /// The name the calendar store has for the event, for opening it in Calendar.
    var eventID = ""
    let title: String
    let start: Date
    let end: Date
    let allDay: Bool
    let calendar: String
    let color: Color
    let place: String
    let notes: String
    /// The address of the call, when the event has one.
    let link: URL?
}

@MainActor
final class LauncherSchedule: ObservableObject {
    static let shared = LauncherSchedule()

    enum Access { case notAsked, granted, denied }

    @Published private(set) var events: [ScheduleEvent] = []
    @Published private(set) var access = Access.notAsked
    private let store = EKEventStore()
    private var loaded = Date.distantPast
    private var reading = false
    private var demo = false

    private init() {}

    func checkAccess() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: access = .granted
        case .notDetermined: access = .notAsked
        default: access = .denied
        }
    }

    /// Asks macOS for the calendars. Only ever called from a key press in the launcher.
    func ask(then done: @escaping @MainActor () -> Void) {
        store.requestFullAccessToEvents { _, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.checkAccess()
                    self.load(force: true)
                    done()
                }
            }
        }
    }

    /// Reads the next two weeks. Does nothing without access, and never asks for it.
    func load(force: Bool = false) {
        checkAccess()
        guard access == .granted else {
            events = []
            return
        }
        guard !reading, !demo, force || Date().timeIntervalSince(loaded) > 60 else { return }
        loaded = Date()
        reading = true
        let store = self.store
        // A large calendar takes a while to read, so it is read away from the main thread.
        Task.detached(priority: .userInitiated) {
            let found = Self.read(from: store)
            await MainActor.run {
                let schedule = LauncherSchedule.shared
                schedule.reading = false
                guard !schedule.demo else { return }
                schedule.events = found
                Launcher.shared.scheduleChanged()
            }
        }
    }

    nonisolated private static func read(from store: EKEventStore) -> [ScheduleEvent] {
        let from = Date().addingTimeInterval(-3600)
        guard let to = Calendar.current.date(byAdding: .day, value: 14, to: from) else { return [] }
        let found = store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: nil))
        return found.filter { $0.endDate > Date() }.sorted { $0.startDate < $1.startDate }.prefix(200).map { event in
            let place = event.location ?? ""
            let notes = event.notes ?? ""
            return ScheduleEvent(
                id: (event.eventIdentifier ?? UUID().uuidString) + String(event.startDate.timeIntervalSince1970), eventID: event.eventIdentifier ?? "",
                title: event.title ?? "Untitled", start: event.startDate, end: event.endDate, allDay: event.isAllDay,
                calendar: event.calendar?.title ?? "", color: event.calendar.map { Color(nsColor: $0.color) } ?? .gray,
                place: place, notes: String(notes.prefix(2000)),
                link: Self.callLink(in: [event.url?.absoluteString ?? "", place, notes])
            )
        }
    }

    /// The event with a call that starts within a quarter of an hour, or is running now.
    var upNext: ScheduleEvent? {
        let now = Date()
        return events.first { !$0.allDay && $0.link != nil && $0.start.timeIntervalSince(now) < 900 && $0.end > now }
    }

    /// The first address of a video call in the texts of an event. Only https addresses of the
    /// known services count; anything else in the notes of an invitation is left alone.
    nonisolated static func callLink(in texts: [String]) -> URL? {
        let services = ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com", "whereby.com", "facetime.apple.com", "meet.jit.si"]
        guard let regex = try? NSRegularExpression(pattern: #"https://[^\s<>"')]+"#) else { return nil }
        for text in texts where !text.isEmpty {
            for found in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).prefix(40) {
                guard let range = Range(found.range, in: text), let url = URL(string: String(text[range])),
                      url.scheme == "https", url.user == nil, let host = url.host?.lowercased()
                else { continue }
                // The host is a service itself or a name under one. A name that only ends in
                // the same letters, such as notzoom.us, is neither.
                if services.contains(where: { host == $0 || host.hasSuffix("." + $0) }) { return url }
            }
        }
        return nil
    }

    static func when(_ event: ScheduleEvent) -> String {
        if event.allDay { return "All day" }
        let time = Date.FormatStyle(date: .omitted, time: .shortened)
        return event.start.formatted(time) + " to " + event.end.formatted(time)
    }

    static func day(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInTomorrow(date) { return "Tomorrow" }
        return date.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    func showDemo() {
        demo = true
        let start = Calendar.current.startOfDay(for: Date()).addingTimeInterval(10 * 3600)
        func make(_ index: Int, _ title: String, _ hours: Double, _ length: Double, _ color: String, _ place: String, call: Bool = false) -> ScheduleEvent {
            ScheduleEvent(
                id: "demo" + String(index), title: title, start: start.addingTimeInterval(hours * 3600), end: start.addingTimeInterval((hours + length) * 3600),
                allDay: false, calendar: "School", color: Color(hex: color), place: place, notes: "Bring the drive base notes.",
                link: call ? URL(string: "https://meet.google.com/abc-defg-hij") : nil
            )
        }
        access = .granted
        events = [
            make(1, "Robotics build review", 0, 1, "#3E63DD", "Workshop", call: true),
            make(2, "Mandarin oral practice", 3, 0.75, "#E5484D", "Room 204"),
            make(3, "Swim training", 6.5, 1.5, "#30A46C", "Pool"),
            make(4, "Debate prep", 24, 1, "#F5A524", "Library", call: true),
            make(5, "Site review with the team", 27, 0.5, "#8E4EC6", ""),
        ]
    }
}

// MARK: Menus of the app in front

struct MenuEntry: Identifiable, @unchecked Sendable {
    let id: String
    let title: String
    /// The menus above it: "File › Export".
    let path: String
    let keys: String
    let element: AXUIElement?
}

enum MenuScanner {
    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &ref) == .success else { return nil }
        return ref
    }

    private static func children(_ element: AXUIElement) -> [AXUIElement] {
        value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    /// Every command in the menu bar of an app that can be chosen now. It waits on the other
    /// app, so it is called off the main thread, and it gives up after two seconds.
    static func scan(pid: pid_t) -> [MenuEntry] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        guard let barRef = value(app, kAXMenuBarAttribute), CFGetTypeID(barRef) == AXUIElementGetTypeID() else { return [] }
        let bar = barRef as! AXUIElement
        let deadline = Date().addingTimeInterval(2)
        var out: [MenuEntry] = []

        func walk(_ menu: AXUIElement, path: [String], depth: Int) {
            guard depth < 5, out.count < 1500, Date() < deadline else { return }
            for item in children(menu) {
                guard out.count < 1500, Date() < deadline else { return }
                let title = (value(item, kAXTitleAttribute) as? String ?? "").trimmingCharacters(in: .whitespaces)
                guard !title.isEmpty else { continue }
                let inner = children(item)
                if let submenu = inner.first {
                    walk(submenu, path: path + [title], depth: depth + 1)
                    continue
                }
                guard value(item, kAXEnabledAttribute) as? Bool ?? true else { continue }
                var keys = ""
                if let char = value(item, kAXMenuItemCmdCharAttribute) as? String, !char.isEmpty {
                    let mods = value(item, kAXMenuItemCmdModifiersAttribute) as? Int ?? 0
                    if mods & 4 != 0 { keys += "⌃" }
                    if mods & 2 != 0 { keys += "⌥" }
                    if mods & 1 != 0 { keys += "⇧" }
                    if mods & 8 == 0 { keys += "⌘" }
                    keys += char.uppercased()
                }
                out.append(MenuEntry(id: String(out.count) + "." + title, title: title, path: path.joined(separator: " › "), keys: keys, element: item))
            }
        }

        // The first menu is the Apple menu, the same in every app.
        for top in children(bar).dropFirst() {
            guard Date() < deadline else { break }
            let title = value(top, kAXTitleAttribute) as? String ?? ""
            guard let menu = children(top).first else { continue }
            walk(menu, path: [title], depth: 0)
        }
        return out
    }

    static func press(_ entry: MenuEntry) {
        guard let element = entry.element else { return }
        let box = MenuEntry(id: entry.id, title: entry.title, path: entry.path, keys: entry.keys, element: element)
        DispatchQueue.global(qos: .userInitiated).async {
            guard let element = box.element else { return }
            // The app may have built its menus again since they were read. The item is pressed
            // only while it still has the name the user chose.
            let now = (value(element, kAXTitleAttribute) as? String ?? "").trimmingCharacters(in: .whitespaces)
            guard now == box.title else { return }
            AXUIElementPerformAction(element, kAXPressAction as CFString)
        }
    }
}

// MARK: AI commands

/// Something to have the model do with the text that is selected in the app in front.
struct AICommand: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let instruction: String

    static let all: [AICommand] = [
        AICommand(id: "fix", title: "Fix Spelling and Grammar", symbol: "textformat.abc.dottedunderline", instruction: "Fix the spelling and grammar of the text below. Keep its meaning, tone and line breaks. Reply with the corrected text only."),
        AICommand(id: "improve", title: "Improve Writing", symbol: "pencil.and.outline", instruction: "Improve the writing of the text below: clearer, tighter, same meaning and voice. Reply with the improved text only."),
        AICommand(id: "shorter", title: "Make Shorter", symbol: "arrow.down.right.and.arrow.up.left", instruction: "Make the text below shorter without losing what matters. Reply with the shorter text only."),
        AICommand(id: "longer", title: "Make Longer", symbol: "arrow.up.left.and.arrow.down.right", instruction: "Expand the text below with useful detail, in the same voice. Reply with the longer text only."),
        AICommand(id: "professional", title: "Change Tone to Professional", symbol: "briefcase.fill", instruction: "Rewrite the text below in a professional tone. Reply with the rewritten text only."),
        AICommand(id: "friendly", title: "Change Tone to Friendly", symbol: "hand.wave.fill", instruction: "Rewrite the text below in a warm, friendly tone. Reply with the rewritten text only."),
        AICommand(id: "simple", title: "Explain This in Simple Terms", symbol: "lightbulb.fill", instruction: "Explain the text below in simple terms, in a few short sentences."),
        AICommand(id: "summarize", title: "Summarize", symbol: "list.bullet.rectangle", instruction: "Summarize the text below in a few short points."),
        AICommand(id: "english", title: "Translate to English", symbol: "character.bubble.fill", instruction: "Translate the text below to English. Reply with the translation only."),
        AICommand(id: "bugs", title: "Find Bugs in Code", symbol: "ladybug.fill", instruction: "Find the bugs in the code below. Name each one with the line it is on and the fix, shortest first."),
    ]
}

enum SelectedText {
    /// The text selected in an app, asked of the app through Accessibility. Nil when there is
    /// none, or Perch may not ask.
    static func read(pid: pid_t) -> String? {
        guard AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.4)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let element = focused, CFGetTypeID(element) == AXUIElementGetTypeID()
        else { return nil }
        // Never out of a password field.
        var subrole: CFTypeRef?
        if AXUIElementCopyAttributeValue(element as! AXUIElement, kAXSubroleAttribute as CFString, &subrole) == .success,
           (subrole as? String) == "AXSecureTextField" { return nil }
        var text: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element as! AXUIElement, kAXSelectedTextAttribute as CFString, &text) == .success,
              let string = text as? String, !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        return string
    }
}

// MARK: More answers

/// Answers beside sums and conversions: the time somewhere else, a date, a word's meaning.
@MainActor
enum LauncherMath {
    static func answer(for typed: String) -> Calculator.Answer? {
        if let sum = Calculator.answer(for: typed) { return sum }
        let query = typed.lowercased().trimmingCharacters(in: .whitespaces)
        guard query.count >= 4, query.count < 80 else { return nil }
        return time(query) ?? date(query) ?? define(query) ?? Calculator.dateAnswer(for: typed)
    }

    private static func match(_ text: String, _ pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern), let found = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<found.numberOfRanges).map { Range(found.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }

    // MARK: Time

    private static let zones: [String: String] = {
        var map: [String: String] = [:]
        for id in TimeZone.knownTimeZoneIdentifiers {
            guard let city = id.split(separator: "/").last else { continue }
            map[city.lowercased().replacingOccurrences(of: "_", with: " ")] = id
        }
        let more = [
            "sf": "America/Los_Angeles", "san francisco": "America/Los_Angeles", "la": "America/Los_Angeles", "seattle": "America/Los_Angeles", "pst": "America/Los_Angeles", "pdt": "America/Los_Angeles",
            "nyc": "America/New_York", "ny": "America/New_York", "boston": "America/New_York", "washington": "America/New_York", "est": "America/New_York", "edt": "America/New_York",
            "cst": "America/Chicago", "mst": "America/Denver", "ldn": "Europe/London", "uk": "Europe/London", "cet": "Europe/Paris", "utc": "UTC", "gmt": "UTC",
            "hcmc": "Asia/Ho_Chi_Minh", "saigon": "Asia/Ho_Chi_Minh", "ho chi minh city": "Asia/Ho_Chi_Minh", "hanoi": "Asia/Ho_Chi_Minh", "vietnam": "Asia/Ho_Chi_Minh",
            "beijing": "Asia/Shanghai", "china": "Asia/Shanghai", "delhi": "Asia/Kolkata", "mumbai": "Asia/Kolkata", "india": "Asia/Kolkata", "ist": "Asia/Kolkata",
            "japan": "Asia/Tokyo", "jst": "Asia/Tokyo", "korea": "Asia/Seoul", "sgt": "Asia/Singapore", "germany": "Europe/Berlin", "france": "Europe/Paris",
        ]
        for (name, id) in more { map[name] = id }
        return map
    }()

    private static func zone(_ name: String) -> TimeZone? {
        let clean = name.trimmingCharacters(in: .whitespaces)
        if clean == "here" || clean == "local" { return .current }
        return zones[clean].flatMap { TimeZone(identifier: $0) }
    }

    private static func place(_ zone: TimeZone) -> String {
        (zone.identifier.split(separator: "/").last.map(String.init) ?? zone.identifier).replacingOccurrences(of: "_", with: " ")
    }

    private static func clock(_ date: Date, in zone: TimeZone) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = zone
        return date.formatted(style)
    }

    private static func dayLine(_ date: Date, in zone: TimeZone) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated)
        style.timeZone = zone
        let hours = Double(zone.secondsFromGMT(for: date) - TimeZone.current.secondsFromGMT(for: date)) / 3600
        let gap = hours == 0 ? "same time as here" : (hours > 0 ? "+" : "−") + Calculator.show(abs(hours)) + " h from here"
        return place(zone) + ", " + date.formatted(style) + ", " + gap
    }

    /// Also asked by Tally's sheets (TallyDates.swift), so the clock of a place reads the same in both.
    static func time(_ query: String) -> Calculator.Answer? {
        // "time in tokyo", "tokyo time"
        if let parts = match(query, #"^(?:what(?:'s| is) the )?time (?:in |at )?(.+)$"#) ?? match(query, #"^(.+) time$"#), let zone = zone(parts[0]) {
            let now = Date()
            return Calculator.Answer(text: clock(now, in: zone), detail: dayLine(now, in: zone), copy: clock(now, in: zone))
        }
        // "5pm london in sf", "17:30 tokyo to nyc"
        guard let parts = match(query, #"^(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\s+(?:in\s+)?(.+?)\s+(?:in|to)\s+(.+)$"#),
              var hour = Int(parts[0]), let from = zone(parts[3]), let to = zone(parts[4])
        else { return nil }
        let minute = Int(parts[1]) ?? 0
        if parts[2] == "pm", hour < 12 { hour += 12 }
        if parts[2] == "am", hour == 12 { hour = 0 }
        guard hour < 24, minute < 60 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = from
        var pieces = calendar.dateComponents([.year, .month, .day], from: Date())
        pieces.hour = hour
        pieces.minute = minute
        guard let moment = calendar.date(from: pieces) else { return nil }
        return Calculator.Answer(text: clock(moment, in: to), detail: clock(moment, in: from) + " in " + place(from) + " is this in " + dayLine(moment, in: to), copy: clock(moment, in: to))
    }

    // MARK: Dates

    private static func parse(_ text: String) -> Date? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return nil }
        let whole = NSRange(text.startIndex..., in: text)
        guard let found = detector.firstMatch(in: text, range: whole), found.range.length >= whole.length - 1 else { return nil }
        return found.date
    }

    private static func long(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide).year())
    }

    private static func daysAway(_ date: Date) -> String {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: calendar.startOfDay(for: date)).day ?? 0
        if days == 0 { return "Today" }
        let count = String(abs(days)) + (abs(days) == 1 ? " day" : " days")
        return days > 0 ? "In " + count : count + " ago"
    }

    private static func date(_ query: String) -> Calculator.Answer? {
        let calendar = Calendar.current
        let units: [String: Calendar.Component] = ["day": .day, "week": .weekOfYear, "month": .month, "year": .year]
        // "days until dec 25"
        if let parts = match(query, #"^(?:days? |time )?(?:until|till) (.+)$"#), let target = parse(parts[0]) {
            let away = daysAway(target)
            return Calculator.Answer(text: away.replacingOccurrences(of: "In ", with: ""), detail: "Until " + long(target), copy: away.replacingOccurrences(of: "In ", with: ""))
        }
        // "monday in 3 weeks", "in 10 days"
        if let parts = match(query, #"^(?:(.+?) )?in (\d{1,4}) (day|week|month|year)s?$"#), let count = Int(parts[1]), let unit = units[parts[2]] {
            let base = parts[0].isEmpty ? Date() : parse(parts[0])
            if let base, let target = calendar.date(byAdding: unit, value: count, to: base) {
                return Calculator.Answer(text: long(target), detail: daysAway(target), copy: long(target))
            }
        }
        // "3 weeks from now", "10 days ago"
        if let parts = match(query, #"^(\d{1,4}) (day|week|month|year)s? (from now|from today|ago)$"#), let count = Int(parts[0]), let unit = units[parts[1]],
           let target = calendar.date(byAdding: unit, value: parts[2] == "ago" ? -count : count, to: Date()) {
            return Calculator.Answer(text: long(target), detail: daysAway(target), copy: long(target))
        }
        // A date by itself: "next friday", "dec 25". A bare word such as "march" is left to the apps.
        let opens = ["next ", "last ", "tomorrow", "yesterday", "today", "this "]
        guard query.contains(where: \.isNumber) || opens.contains(where: { query.hasPrefix($0) }), query.contains(where: \.isLetter), let target = parse(query) else { return nil }
        return Calculator.Answer(text: long(target), detail: daysAway(target), copy: long(target))
    }

    // MARK: Dictionary

    private static func define(_ query: String) -> Calculator.Answer? {
        guard let parts = match(query, #"^(?:define|meaning of|definition of) (.+)$"#) else { return nil }
        let word = parts[0].trimmingCharacters(in: .whitespaces)
        guard !word.isEmpty, let found = DCSCopyTextDefinition(nil, word as CFString, CFRange(location: 0, length: (word as NSString).length))?.takeRetainedValue() as String? else { return nil }
        let text = found.replacingOccurrences(of: "\n", with: " ")
        return Calculator.Answer(text: String(text.prefix(64)) + (text.count > 64 ? "…" : ""), detail: "Dictionary, " + word, copy: text)
    }
}

// MARK: Confetti

@MainActor
enum Confetti {
    private static var window: NSWindow?

    static func fire() {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            NoticeCenter.shared.post(.info(symbol: "party.popper.fill", title: "Hooray", detail: ""), hold: 2)
            return
        }
        guard window == nil else { return }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let made = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        made.isOpaque = false
        made.backgroundColor = .clear
        made.hasShadow = false
        made.ignoresMouseEvents = true
        made.level = .statusBar
        made.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        made.isReleasedWhenClosed = false
        let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        made.contentView = view
        let piece = Self.piece()
        let colors = ["#FF6363", "#FFB13B", "#FFE14D", "#5BD778", "#56C2FF", "#B180FF", "#FF7AC6"].map { NSColor(Color(hex: $0)).cgColor }
        var emitters: [CAEmitterLayer] = []
        for left in [true, false] {
            let emitter = CAEmitterLayer()
            emitter.emitterPosition = CGPoint(x: left ? 0 : screen.frame.width, y: 0)
            emitter.beginTime = CACurrentMediaTime()
            emitter.emitterCells = colors.map { color in
                let cell = CAEmitterCell()
                cell.contents = piece
                cell.color = color
                cell.birthRate = 46
                cell.lifetime = 4.2
                cell.velocity = screen.frame.height * 1.25
                cell.velocityRange = screen.frame.height * 0.45
                cell.emissionLongitude = left ? .pi * 0.3 : .pi * 0.7
                cell.emissionRange = .pi * 0.16
                cell.yAcceleration = -screen.frame.height * 1.1
                cell.spin = 4
                cell.spinRange = 8
                cell.scale = 0.9
                cell.scaleRange = 0.5
                cell.alphaSpeed = -0.22
                return cell
            }
            view.layer?.addSublayer(emitter)
            emitters.append(emitter)
        }
        made.orderFrontRegardless()
        window = made
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
            for emitter in emitters { emitter.birthRate = 0 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.4) {
            MainActor.assumeIsolated {
                window?.close()
                window = nil
            }
        }
    }

    private static func piece() -> CGImage? {
        let size = CGSize(width: 14, height: 9)
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.addPath(CGPath(roundedRect: CGRect(origin: .zero, size: size), cornerWidth: 2, cornerHeight: 2, transform: nil))
        context.fillPath()
        return context.makeImage()
    }
}

// MARK: Color picker

@MainActor
enum LauncherColor {
    private static var sampler: NSColorSampler?

    /// The loupe of macOS. The color under the click goes to the clipboard as a hex value.
    static func pick() {
        let made = NSColorSampler()
        sampler = made
        made.show { color in
            MainActor.assumeIsolated {
                sampler = nil
                guard let color = color?.usingColorSpace(.sRGB) else { return }
                let hex = String(format: "#%02X%02X%02X", Int((color.redComponent * 255).rounded()), Int((color.greenComponent * 255).rounded()), Int((color.blueComponent * 255).rounded()))
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(hex, forType: .string)
                NoticeCenter.shared.post(.info(symbol: "eyedropper.halffull", title: hex, detail: "Copied"), hold: 3)
            }
        }
    }
}
