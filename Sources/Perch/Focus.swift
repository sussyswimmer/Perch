import AppKit
import IOKit.pwr_mgt
import SwiftUI

// A focus session that keeps chosen apps and sites away, and three tiles: quick toggles, a habit
// grid, and the time spent in each app today. All of it is kept on this Mac.

private func perchFile(_ name: String) -> URL {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support")
    let folder = base.appendingPathComponent("Perch", isDirectory: true)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder.appendingPathComponent(name)
}

private func dayKey(_ date: Date = Date()) -> String {
    let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
}

// MARK: 4. Focus session

@MainActor
final class FocusSession: ObservableObject {
    static let shared = FocusSession()
    @Published private(set) var active = false
    @Published private(set) var remaining = 0.0
    @Published var minutes: Int { didSet { UserDefaults.standard.set(minutes, forKey: "focus.minutes") } }
    /// Bundle identifiers of the apps a session keeps away, and parts of site addresses.
    @Published var blockedApps: [String] { didSet { UserDefaults.standard.set(blockedApps, forKey: "focus.apps") } }
    @Published var blockedSites: [String] { didSet { UserDefaults.standard.set(blockedSites, forKey: "focus.sites") } }
    @Published private(set) var note: String?
    private var length = 0.0
    private var endsAt = Date()
    private var timer: Timer?
    private var watcher: NSObjectProtocol?
    private var ticks = 0

    private init() {
        let saved = UserDefaults.standard.integer(forKey: "focus.minutes")
        minutes = saved > 0 ? saved : 25
        blockedApps = UserDefaults.standard.stringArray(forKey: "focus.apps") ?? []
        blockedSites = UserDefaults.standard.stringArray(forKey: "focus.sites") ?? ["youtube.com", "x.com", "instagram.com", "tiktok.com", "reddit.com"]
    }

    var progress: Double { length > 0 ? 1 - remaining / length : 0 }

    func start() {
        // One timer at a time: the Pomodoro, the countdown and this share the pill.
        guard !active else { return }
        guard !Pomodoro.shared.running, !Countdown.shared.active else {
            note = "Stop the other timer first."
            return
        }
        note = nil
        length = Double(minutes) * 60
        remaining = length
        endsAt = Date().addingTimeInterval(length)
        active = true
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { FocusSession.shared.tick() }
        }
        watcher = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { if let app { FocusSession.shared.came(app) } }
        }
        // What is in front when the session starts is held to the same rule as what comes later.
        ticks = 0
        if let front = NSWorkspace.shared.frontmostApplication { came(front) }
        checkSite()
    }

    /// A session under way for the snapshot development aid. No timer runs and nothing is watched.
    func showDemo(_ on: Bool = true) {
        length = 1500
        remaining = on ? 1062 : 0
        active = on
    }

    /// Called when the time is up. Nothing in the interface ends a session before that.
    private func end() {
        timer?.invalidate()
        timer = nil
        if let watcher { NSWorkspace.shared.notificationCenter.removeObserver(watcher) }
        watcher = nil
        active = false
    }

    private func tick() {
        remaining = max(0, endsAt.timeIntervalSinceNow)
        if remaining <= 0 {
            end()
            Chimes.play(Pomodoro.shared.settings.sound, volume: Pomodoro.shared.settings.volume)
            NoticeCenter.shared.post(.done("Focus session"), hold: 4)
            return
        }
        ticks += 1
        if ticks % 3 == 0 { checkSite() }
    }

    private func came(_ app: NSRunningApplication) {
        guard active, let id = app.bundleIdentifier, blockedApps.contains(id) else { return }
        app.hide()
        NoticeCenter.shared.post(.blocked(app.localizedName ?? "That app"), hold: 5)
    }

    /// Looks at the address of the tab in front, in Safari or Chrome, and hides the browser on a blocked site.
    private func checkSite() {
        guard !blockedSites.isEmpty, let front = NSWorkspace.shared.frontmostApplication, let id = front.bundleIdentifier else { return }
        let script: String
        switch id {
        case "com.apple.Safari": script = "tell application \"Safari\" to return URL of current tab of front window"
        case "com.google.Chrome": script = "tell application \"Google Chrome\" to return URL of active tab of front window"
        default: return
        }
        let sites = blockedSites.map { $0.lowercased() }
        MediaController.scriptQueue.async {
            guard let address = MediaController.runScript(script), let host = URL(string: address)?.host?.lowercased(),
                  let hit = sites.first(where: { !$0.isEmpty && host.contains($0) })
            else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard FocusSession.shared.active else { return }
                    front.hide()
                    NoticeCenter.shared.post(.blocked(hit), hold: 5)
                }
            }
        }
    }
}

/// The banner shown when something blocked was opened during a focus session.
struct BlockedNotice: View {
    let name: String
    @ObservedObject private var focus = FocusSession.shared

    var body: some View {
        Image(systemName: "lock.fill").font(.system(size: 18)).foregroundStyle(Film.ink)
        VStack(alignment: .leading, spacing: 1) {
            Text(name + " is blocked").font(.system(size: 14, weight: .semibold)).foregroundStyle(Film.ink).lineLimit(1)
            Text(Fmt.clock(focus.remaining) + " of focus left").font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(Film.secondary)
        }
        Spacer(minLength: 0)
    }
}

struct FocusCard: View {
    @ObservedObject private var focus = FocusSession.shared
    @Environment(\.tile) private var t

    var body: some View {
        let green = Film.ink
        VStack(alignment: .leading, spacing: 4) {
            FilmLabel("Focus session")
            Text(focus.active ? Fmt.clock(focus.remaining.rounded(.up)) : String(focus.minutes) + ":00")
                .filmHeading(34).monospacedDigit().foregroundStyle(focus.active ? green : Film.secondary)
            Text(focus.note ?? String(focus.blockedApps.count) + " apps and " + String(focus.blockedSites.count) + " sites kept away")
                .font(.system(size: 10.5)).foregroundStyle(Film.secondary).lineLimit(1)
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                if focus.active {
                    Label("Locked until the time is up", systemImage: "lock.fill")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(green).lineLimit(1)
                        .frame(height: 24)
                } else {
                    ForEach([25, 50, 90], id: \.self) { value in
                        chip(String(value), filled: focus.minutes == value, color: green) { focus.minutes = value }
                    }
                    chip("±", filled: false) {
                        let menu = NSMenu()
                        for value in [10, 15, 20, 30, 40, 60, 75, 120] { menu.addItem(ActionItem(String(value) + " minutes", checked: focus.minutes == value) { focus.minutes = value }) }
                        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
                    }
                    chip("Start", filled: true, color: green) { focus.start() }
                }
                chip("Edit", filled: false) {
                    NotchController.shared.collapseAll()
                    AppDelegate.shared?.showSettings(pane: .focus)
                }
            }
        }
        .foregroundStyle(Film.ink)
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .filmPane(radius: t.radius)
    }

    /// Filled is the film's ink block with dark type; the others are quiet rounded boxes.
    private func chip(_ title: String, filled: Bool, color: Color = Film.ink, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 11, weight: .semibold))
                .foregroundStyle(filled ? Film.onInk : Film.ink)
                .padding(.horizontal, 9).frame(height: 24)
                .filmPane(filled ? color : Film.control, edge: filled ? color : Film.hairline, radius: Film.Radius.s)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }
}

/// A focus session as a tile: one switch turns it on, and it stays on until the time is up.
struct FocusTile: View {
    let spec: TileSpec
    @ObservedObject private var focus = FocusSession.shared
    @Environment(\.tile) private var t

    private static let steps = [25, 50, 90]
    private static let lengths = [10, 15, 20, 25, 30, 40, 50, 60, 75, 90, 120]
    /// A running session is drawn in the tile's own ink, not in green.
    private var green: Color { t.fg }

    var body: some View {
        TileShell(spec.size) {
            HStack(spacing: 8 * t.u) {
                VStack(alignment: .leading, spacing: 1 * t.u) {
                    TileLabel(focus.active ? "Locked in" : focus.note != nil ? "Timer running" : "Focus")
                    // A click on the time steps through the usual lengths while nothing runs.
                    Button(action: step) {
                        Text(focus.active ? Fmt.clock(focus.remaining.rounded(.up)) : String(focus.minutes) + ":00")
                            .font(t.mono(19, .bold))
                            .foregroundStyle(focus.active ? green : t.fg)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(focus.active ? "Time left" : "Click to change the length")
                    if spec.size != .wide {
                        // Nothing is blocked while the switch is off: the apps and sites are only on the list.
                        Text(String(focus.blockedApps.count + focus.blockedSites.count) + (focus.active ? " blocked" : " on the list"))
                            .font(t.text(9.5, .medium)).foregroundStyle(t.dim).lineLimit(1)
                    }
                }
                if spec.size == .wide {
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: 2 * t.u) {
                        TileLabel("Keeps away")
                        Text(String(focus.blockedApps.count) + (focus.blockedApps.count == 1 ? " app" : " apps")).font(t.mono(9, .semibold))
                        Text(String(focus.blockedSites.count) + (focus.blockedSites.count == 1 ? " site" : " sites")).font(t.mono(9, .semibold))
                    }
                }
                Spacer(minLength: 0)
                lever
            }
            .padding(.horizontal, 9 * t.u)
        }
        .overlay {
            // The edge of the tile lights up as the session runs.
            if focus.active {
                Film.shape(t.radius).inset(by: 0.5).trim(from: 0, to: focus.progress).stroke(green, style: StrokeStyle(lineWidth: 1))
                    .allowsHitTesting(false)
            }
        }
        .contextMenu {
            if !focus.active {
                Button("Turn On Focus") { focus.start() }
                Picker("Length", selection: $focus.minutes) {
                    ForEach(Self.lengths, id: \.self) { Text(String($0) + " minutes").tag($0) }
                }
            }
            Button("Blocked Apps and Sites…") {
                NotchController.shared.collapseAll()
                AppDelegate.shared?.showSettings(pane: .focus)
            }
            Divider()
            TileMenu(spec: spec)
        }
    }

    /// The switch. It goes on with a click and comes off by itself when the time is up.
    private var lever: some View {
        let height = 18 * t.u
        return Button { focus.start() } label: {
            // The film's switch in the tile's ink: a capsule track, solid when on, with a round knob that carries the lock.
            ZStack(alignment: focus.active ? .trailing : .leading) {
                Capsule()
                    .fill(focus.active ? green : Color.clear)
                    .overlay(Capsule().strokeBorder(focus.active ? green : t.fg.opacity(0.3), lineWidth: 1))
                Circle()
                    .fill(focus.active ? (t.isLight ? Color.white : Color.black) : t.fg.opacity(0.64))
                    .overlay {
                        if focus.active {
                            Image(systemName: "lock.fill").font(.system(size: 7 * t.u, weight: .bold)).foregroundStyle(t.fg)
                        }
                    }
                    .frame(width: height - 6 * t.u, height: height - 6 * t.u)
                    .padding(3 * t.u)
            }
            .frame(width: 31 * t.u, height: height)
            .contentShape(Capsule())
            .animation(Film.ease, value: focus.active)
        }
        .buttonStyle(PressableStyle())
        .help(focus.active ? "On until the time is up" : "Turn on focus for " + String(focus.minutes) + " minutes")
        .accessibilityLabel(focus.active ? "Focus is on" : "Turn on focus")
    }

    private func step() {
        guard !focus.active else { return }
        let index = Self.steps.firstIndex(of: focus.minutes) ?? -1
        focus.minutes = Self.steps[(index + 1) % Self.steps.count]
    }
}

// MARK: 5. Quick toggles

/// Keeps the Mac awake with a power assertion, for a while or until told otherwise.
@MainActor
final class KeepAwake: ObservableObject {
    static let shared = KeepAwake()
    @Published private(set) var on = false
    /// When it ends by itself. Nil while it runs until it is turned off.
    @Published private(set) var until: Date?
    /// How long it was last set to run, in minutes. Nil while off or running until turned off.
    @Published private(set) var length: Int?
    private var assertion = IOPMAssertionID(0)
    private var token = 0

    func set(minutes: Int?) {
        release()
        // With the display left to sleep, only the Mac itself is kept awake.
        let kind = ToolPrefs.shared.awakeDisplay ? kIOPMAssertionTypePreventUserIdleDisplaySleep : kIOPMAssertionTypePreventUserIdleSystemSleep
        guard IOPMAssertionCreateWithName(kind as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Perch keeps the Mac awake" as CFString, &assertion) == kIOReturnSuccess else { return }
        on = true
        length = minutes
        until = minutes.map { Date().addingTimeInterval(Double($0) * 60) }
        guard let minutes else { return }
        let mine = token
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(minutes) * 60) {
            MainActor.assumeIsolated { if KeepAwake.shared.token == mine { KeepAwake.shared.release() } }
        }
    }

    func release() {
        token += 1
        if on { IOPMAssertionRelease(assertion) }
        on = false
        until = nil
        length = nil
    }
}

struct TogglesTile: View {
    let spec: TileSpec
    @ObservedObject private var awake = KeepAwake.shared
    @ObservedObject private var capture = CaptureWatch.shared
    @Environment(\.tile) private var t
    @State private var dark = false
    @State private var icons = true
    @State private var dnd = UserDefaults.standard.bool(forKey: "toggles.dnd")
    @ObservedObject private var system = SystemToggles.shared

    private static let standard = ["dnd", "dark", "awake", "icons", "mic"]
    private static let all = standard + SystemToggles.ids
    private var chosen: [String] {
        let listed = (spec.label ?? "").split(separator: ",").map(String.init).filter(Self.all.contains)
        return listed.isEmpty ? Self.standard : listed
    }

    var body: some View {
        TileShell(spec.size) {
            HStack(spacing: 5 * t.u) {
                ForEach(chosen.prefix(spec.size == .wide ? 5 : 3), id: \.self) { id in button(id) }
            }
            .padding(.horizontal, 6 * t.u)
        }
        .onAppear(perform: read)
        .contextMenu {
            ForEach(Self.all, id: \.self) { id in
                Button((chosen.contains(id) ? "Hide " : "Show ") + title(id)) {
                    var now = chosen
                    if let index = now.firstIndex(of: id) { now.remove(at: index) } else { now.append(id) }
                    LayoutStore.shared.edit(spec.id) { $0.label = now.joined(separator: ",") }
                }
            }
            Divider()
            TileMenu(spec: spec)
        }
    }

    private func title(_ id: String) -> String {
        ["dnd": "Focus", "dark": "Dark Mode", "awake": "Keep Awake", "icons": "Desktop Icons", "mic": "Mic Mute"][id] ?? SystemToggles.title(id)
    }

    private func button(_ id: String) -> some View {
        let on = id == "dnd" ? dnd : id == "dark" ? dark : id == "awake" ? awake.on : id == "icons" ? !icons : id == "mic" ? capture.muted : system.on(id)
        let symbol = ["dnd": "moon.fill", "dark": "circle.lefthalf.filled", "awake": "cup.and.saucer.fill", "icons": "eye.slash.fill", "mic": "mic.slash.fill"][id] ?? SystemToggles.symbol(id)
        return Button { flip(id) } label: {
            // On is a solid rounded block in the tile's ink; off is a hairline box.
            Image(systemName: symbol).font(.system(size: 13 * t.u, weight: .semibold))
                .foregroundStyle(on ? (t.isLight ? Color.white : Color.black) : t.fg)
                .frame(width: 34 * t.u, height: 34 * t.u)
                .background(on ? t.fg : Color.clear, in: Film.shape(Film.Radius.m * t.u))
                .overlay(Film.shape(Film.Radius.m * t.u).strokeBorder(on ? t.fg : t.fg.opacity(0.14), lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .help(title(id) + (on ? ": on" : ": off"))
        .accessibilityLabel(title(id))
        .accessibilityValue(on ? "On" : "Off")
    }

    private func read() {
        dark = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
        icons = UserDefaults(suiteName: "com.apple.finder")?.object(forKey: "CreateDesktop") as? Bool ?? true
        if chosen.contains(where: SystemToggles.ids.contains) { system.read() }
    }

    private func flip(_ id: String) {
        switch id {
        case "dark":
            dark.toggle()
            MediaController.scriptQueue.async {
                _ = MediaController.runScript("tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode")
            }
        case "awake":
            let menu = NSMenu()
            menu.addItem(ActionItem("30 minutes") { KeepAwake.shared.set(minutes: 30) })
            menu.addItem(ActionItem("1 hour") { KeepAwake.shared.set(minutes: 60) })
            menu.addItem(ActionItem("Until I turn it off") { KeepAwake.shared.set(minutes: nil) })
            if awake.on { menu.addItem(ActionItem("Turn Off") { KeepAwake.shared.release() }) }
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        case "icons":
            icons.toggle()
            let show = icons
            DispatchQueue.global(qos: .userInitiated).async {
                runProcess("/usr/bin/defaults", ["write", "com.apple.finder", "CreateDesktop", "-bool", show ? "true" : "false"])
                runProcess("/usr/bin/killall", ["Finder"])
            }
        case "mic":
            capture.setMuted(!capture.muted)
        case let other where SystemToggles.ids.contains(other):
            system.flip(other)
        default:
            // Focus has no switch an app may press. A shortcut named "Perch Focus", made once in
            // Shortcuts with the action Set Focus (Toggle), does it.
            dnd.toggle()
            UserDefaults.standard.set(dnd, forKey: "toggles.dnd")
            ShortcutsRunner.run("Perch Focus")
        }
    }
}

// MARK: 6. Habits

struct Habit: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    var color: String
    var days: [String] = []

    /// Days in a row up to today (or yesterday, if today is not marked yet).
    var streak: Int {
        let done = Set(days)
        var count = 0
        var day = Date()
        if !done.contains(dayKey(day)) { day = Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day }
        while done.contains(dayKey(day)) {
            count += 1
            day = Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day.addingTimeInterval(-86_400)
        }
        return count
    }
}

@MainActor
final class HabitStore: ObservableObject {
    static let shared = HabitStore()
    static let colors = ["#7CF29A", "#5EE6FF", "#FFB13B", "#FF6BB5", "#C58CFF", "#FF5A4F"]
    @Published var habits: [Habit] { didSet { if let data = try? JSONEncoder().encode(habits) { try? data.write(to: perchFile("habits.json"), options: .atomic) } } }

    private init() {
        habits = (try? Data(contentsOf: perchFile("habits.json"))).flatMap { try? JSONDecoder().decode([Habit].self, from: $0) }
            ?? [Habit(name: "Read", color: Self.colors[0]), Habit(name: "Move", color: Self.colors[1])]
    }

    func toggleToday(_ id: String) {
        guard let index = habits.firstIndex(where: { $0.id == id }) else { return }
        let today = dayKey()
        if let at = habits[index].days.firstIndex(of: today) { habits[index].days.remove(at: at) } else { habits[index].days.append(today) }
    }

    static func ask(_ title: String, _ value: String) -> String? {
        let alert = NSAlert()
        alert.messageText = title
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.stringValue = value
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        NotchController.shared.collapseAll()
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let name = field.stringValue.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }
}

struct HabitsTile: View {
    let spec: TileSpec
    @ObservedObject private var store = HabitStore.shared
    @Environment(\.tile) private var t
    @State private var picked = 0

    var body: some View {
        let index = min(picked, max(store.habits.count - 1, 0))
        let habit = store.habits.indices.contains(index) ? store.habits[index] : nil
        let weeks = spec.size == .wide ? 20 : 12
        TileShell(spec.size) {
            HStack(spacing: 6 * t.u) {
                VStack(alignment: .leading, spacing: 1 * t.u) {
                    Text(habit?.name ?? "No habit").font(t.text(9.5, .bold)).lineLimit(1)
                    Text(String(habit?.streak ?? 0) + " in a row").font(t.mono(7, .semibold)).foregroundStyle(t.dim).lineLimit(1)
                    HStack(spacing: 3 * t.u) {
                        ForEach(Array(store.habits.prefix(4).enumerated()), id: \.element.id) { at, other in
                            // One dot per habit, solid for the one shown. Habits are drawn in the
                            // tile's ink; their colour setting is kept but not drawn.
                            Circle().fill(at == index ? t.fg : t.fg.opacity(0.3)).frame(width: 7 * t.u, height: 7 * t.u)
                                .onTapGesture { picked = at }
                                .help(other.name)
                        }
                    }
                }
                .frame(width: 54 * t.u, alignment: .leading)
                if let habit { grid(habit, weeks: weeks) }
            }
            .padding(.horizontal, 7 * t.u)
            .padding(.vertical, 6 * t.u)
        }
        .onTapGesture { if let habit { store.toggleToday(habit.id) } }
        .help("Click to mark today")
        .contextMenu {
            if let habit {
                Button(habit.days.contains(dayKey()) ? "Unmark Today" : "Mark Today Done") { store.toggleToday(habit.id) }
                Button("Rename…") { if let name = HabitStore.ask("Name of the habit", habit.name) { store.habits[index].name = name } }
                Menu("Color") {
                    ForEach(HabitStore.colors, id: \.self) { hex in Button(hex) { store.habits[index].color = hex } }
                }
                Button("Delete " + habit.name) { store.habits.remove(at: index); picked = 0 }
            }
            if store.habits.count < 4 {
                Button("New Habit…") {
                    if let name = HabitStore.ask("Name of the new habit", "") { store.habits.append(Habit(name: name, color: HabitStore.colors[store.habits.count % HabitStore.colors.count])) }
                }
            }
            Divider()
            TileMenu(spec: spec)
        }
    }

    private func grid(_ habit: Habit, weeks: Int) -> some View {
        let done = Set(habit.days)
        let color = t.fg
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // The last column is this week; rows run from the first weekday down.
        let weekday = (calendar.component(.weekday, from: today) - calendar.firstWeekday + 7) % 7
        return Canvas { canvas, size in
            let pitch = min(size.width / CGFloat(weeks), size.height / 7)
            let originX = size.width - pitch * CGFloat(weeks)
            for column in 0..<weeks {
                for row in 0..<7 {
                    let back = (weeks - 1 - column) * 7 + (weekday - row)
                    guard back >= 0, let date = calendar.date(byAdding: .day, value: -back, to: today) else { continue }
                    let rect = CGRect(x: originX + CGFloat(column) * pitch + 0.8, y: CGFloat(row) * pitch + 0.8, width: pitch - 1.6, height: pitch - 1.6)
                    let path = Path(roundedRect: rect, cornerRadius: pitch * 0.22)
                    canvas.fill(path, with: .color(done.contains(dayKey(date)) ? color : t.faint))
                    if back == 0 { canvas.stroke(path, with: .color(t.fg.opacity(0.7)), lineWidth: 1) }
                }
            }
        }
        .accessibilityLabel(habit.name + ", " + String(habit.streak) + " day streak")
    }
}

// MARK: 7. Screen time

/// Adds up how long each app is in front. Stops while nobody touches the Mac or it is locked.
@MainActor
final class ScreenTime: ObservableObject {
    static let shared = ScreenTime()
    @Published private(set) var days: [String: [String: Double]] = [:]
    private var front: String?
    private var since = Date()
    private var timer: Timer?
    private var observer: NSObjectProtocol?

    private init() {
        days = (try? Data(contentsOf: perchFile("usage.json"))).flatMap { try? JSONDecoder().decode([String: [String: Double]].self, from: $0) } ?? [:]
    }

    /// Counts while the switch in Settings is on. Off stops the count and keeps what was counted.
    func apply() {
        if Prefs.shared.screenTime { start() } else { stop() }
    }

    private func stop() {
        guard timer != nil else { return }
        save()
        timer?.invalidate()
        timer = nil
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observer = nil
        front = nil
    }

    func start() {
        guard timer == nil else { return }
        front = NSWorkspace.shared.frontmostApplication?.bundleURL?.path
        since = Date()
        observer = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
            let path = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleURL?.path
            MainActor.assumeIsolated { ScreenTime.shared.account(next: path) }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in
            MainActor.assumeIsolated { ScreenTime.shared.account(next: ScreenTime.shared.front) }
        }
        timer?.tolerance = 5
    }

    private func account(next: String?) {
        let now = Date()
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        let spent = now.timeIntervalSince(since)
        // Time counts only while someone is there: not when locked, asleep, or idle for two minutes.
        if let front, Power.shared.awake, idle < 120, spent > 0, spent < 120 {
            days[dayKey(now), default: [:]][front, default: 0] += spent
        }
        front = next
        since = now
    }

    func save() {
        account(next: front)
        let keep = Set((0..<8).compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: Date()) }.map { dayKey($0) })
        days = days.filter { keep.contains($0.key) }
        if let data = try? JSONEncoder().encode(days) { try? data.write(to: perchFile("usage.json"), options: .atomic) }
    }

    func total(_ day: String) -> Double { (days[day] ?? [:]).values.reduce(0, +) }
    func top(_ count: Int) -> [(path: String, seconds: Double)] {
        (days[dayKey()] ?? [:]).sorted { $0.value > $1.value }.prefix(count).map { ($0.key, $0.value) }
    }

    static func span(_ seconds: Double) -> String {
        let minutes = Int(seconds / 60)
        return minutes >= 60 ? String(minutes / 60) + "h " + String(minutes % 60) + "m" : String(minutes) + "m"
    }
}

struct ScreenTimeTile: View {
    let spec: TileSpec
    @ObservedObject private var usage = ScreenTime.shared
    @Environment(\.tile) private var t

    var body: some View {
        let top = usage.top(3)
        let most = max(top.first?.seconds ?? 1, 1)
        TileShell(spec.size) {
            HStack(spacing: 7 * t.u) {
                VStack(alignment: .leading, spacing: 1 * t.u) {
                    TileLabel("Today")
                    Text(ScreenTime.span(usage.total(dayKey()))).font(t.mono(13, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(width: 38 * t.u, alignment: .leading)
                VStack(alignment: .leading, spacing: 2 * t.u) {
                    if top.isEmpty { Text(Prefs.shared.screenTime ? "Nothing counted yet" : "The count is off").font(t.text(8.5)).foregroundStyle(t.dim) }
                    ForEach(top, id: \.path) { entry in
                        HStack(spacing: 3 * t.u) {
                            Image(nsImage: DockModel.shared.icon(for: entry.path)).resizable().frame(width: 11 * t.u, height: 11 * t.u)
                            GeometryReader { geometry in
                                Capsule().fill(t.fg.opacity(0.72)).frame(width: max(3, geometry.size.width * CGFloat(entry.seconds / most)))
                                    .frame(maxHeight: .infinity, alignment: .center)
                            }
                            .frame(height: 5 * t.u)
                            Text(ScreenTime.span(entry.seconds)).font(t.mono(7, .semibold)).foregroundStyle(t.dim).fixedSize()
                        }
                        .help(DockModel.shared.name(for: entry.path))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if spec.size == .wide { week.frame(width: 70 * t.u) }
            }
            .padding(.horizontal, 8 * t.u)
        }
        .onAppear { usage.save() }
        .accessibilityLabel("Screen time today " + ScreenTime.span(usage.total(dayKey())))
    }

    /// Seven bars: the total of each of the last seven days, today last.
    private var week: some View {
        let keys = (0..<7).reversed().compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: Date()) }.map { dayKey($0) }
        let totals = keys.map { usage.total($0) }
        let most = max(totals.max() ?? 1, 1)
        return VStack(spacing: 2 * t.u) {
            HStack(alignment: .bottom, spacing: 2 * t.u) {
                ForEach(Array(totals.enumerated()), id: \.offset) { index, value in
                    Film.shape(1.5).fill(index == 6 ? t.fg : t.fg.opacity(0.35))
                        .frame(height: max(2, 30 * t.u * CGFloat(value / most)))
                }
            }
            .frame(height: 30 * t.u, alignment: .bottom)
            TileLabel("7 days")
        }
    }
}
