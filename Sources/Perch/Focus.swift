import AppKit
import Combine
import CoreWLAN
import IOKit.pwr_mgt
import SwiftUI

// A focus session that keeps chosen apps and sites away, and two tiles: quick toggles and the time
// spent in each app today. All of it is kept on this Mac.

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
    private var others: AnyCancellable?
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
            // The words go when that timer stops. A phase of the Pomodoro that follows another is no stop.
            others = Publishers.Merge(Pomodoro.shared.$running, Countdown.shared.$active).receive(on: DispatchQueue.main).sink { _ in
                if !Pomodoro.shared.running, !Countdown.shared.active { FocusSession.shared.forget() }
            }
            return
        }
        forget()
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

    private func forget() {
        note = nil
        others = nil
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

    /// Whether an entry of the list is this page. The site is matched by whole parts, so "x.com" is
    /// x.com and mobile.x.com but not netflix.com, and "youtube" is youtube.com and youtube.co.uk. An
    /// entry can be an address copied from a browser. One that goes on after the site, such as
    /// "youtube.com/shorts", is only the pages below that.
    nonisolated static func blocks(_ entry: String, page: String) -> Bool {
        let wanted = place(entry)
        let found = place(page)
        guard !wanted.site.isEmpty, ("." + found.site + ".").contains("." + wanted.site + ".") else { return false }
        return wanted.path.isEmpty || (found.path + "/").hasPrefix(wanted.path + "/")
    }

    /// The site of an address without www and its port, and the path after it.
    nonisolated private static func place(_ address: String) -> (site: String, path: String) {
        var text = String(address.trimmingCharacters(in: .whitespacesAndNewlines).prefix { $0 != "?" && $0 != "#" })
        if let scheme = text.range(of: "://") { text = String(text[scheme.upperBound...]) }
        // Browsers hand over a letter such as ü in its coded form.
        if !text.allSatisfy(\.isASCII), let url = URL(string: "https://" + text), let host = url.host { text = host + url.path(percentEncoded: true) }
        text = text.lowercased()
        let whole = text.prefix { $0 != "/" }
        let path = text.dropFirst(whole.count).trimmingCharacters(in: CharacterSet(charactersIn: "/*"))
        // A name and a password can stand before the site.
        let host = (whole.split(separator: "@").last ?? "").prefix { $0 != ":" }
        var site = host.trimmingCharacters(in: CharacterSet(charactersIn: ".*"))
        if site.hasPrefix("www.") { site.removeFirst(4) }
        return (site, path)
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
        let sites = blockedSites
        MediaController.scriptQueue.async {
            guard let address = MediaController.runScript(script), let hit = sites.first(where: { Self.blocks($0, page: address) }) else { return }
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
            Text(name + " is blocked").font(.system(size: 14, weight: .semibold)).foregroundStyle(Film.ink).lineLimit(1).truncationMode(.middle)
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
        VStack(alignment: .leading, spacing: 3) {
            FilmLabel("Focus session")
            Text(focus.active ? Fmt.clock(focus.remaining.rounded(.up)) : String(focus.minutes) + ":00")
                .filmHeading(26).monospacedDigit().foregroundStyle(focus.active ? green : Film.secondary)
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
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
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
        // By the clock on the wall: the other kind of deadline stands still while the Mac sleeps.
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + Double(minutes) * 60) {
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
    /// The shortcut for Focus runs.
    @State private var switching = false
    @State private var wifi = false
    @ObservedObject private var system = SystemToggles.shared

    private static let standard = ["dnd", "dark", "awake", "icons", "mic"]
    /// The system's controls: brightness, volume, mute, lock screen and Wi-Fi.
    private static let controls = ["brighter", "dimmer", "louder", "quieter", "mute", "lock", "wifi"]
    /// Buttons that do one thing each press, with no on or off to show.
    private static let momentary: Set<String> = ["brighter", "dimmer", "louder", "quieter", "mute", "lock"]
    private static let all = standard + controls + SystemToggles.ids
    /// Wi-Fi can be switched elsewhere, so its button looks again every few seconds.
    private static let tick = Timer.publish(every: 5, on: .main, in: .common).autoconnect()
    /// Sent when the Mac turns dark or light, whoever did it.
    private static let turned = DistributedNotificationCenter.default().publisher(for: Notification.Name("AppleInterfaceThemeChangedNotification"))
    private static var isDark: Bool { UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark" }
    private var chosen: [String] {
        let listed = (spec.label ?? "").split(separator: ",").map(String.init).filter(Self.all.contains)
        return listed.isEmpty ? Self.standard : listed
    }
    /// Buttons the tile has room for.
    private var room: Int { spec.size == .wide ? 5 : 3 }
    /// The chosen buttons the tile draws. The rest wait in line until there is room.
    private var shown: [String] { Array(chosen.prefix(room)) }

    var body: some View {
        TileShell(spec.size) {
            HStack(spacing: 5 * t.u) {
                ForEach(shown, id: \.self) { id in button(id) }
            }
            .padding(.horizontal, 6 * t.u)
        }
        .onAppear(perform: read)
        // A button shown from the menu starts with the real state.
        .onChange(of: spec.label) { read() }
        .onReceive(Self.tick) { _ in
            guard chosen.contains("wifi") else { return }
            let on = CWWiFiClient.shared().interface()?.powerOn() ?? false
            if on != wifi { wifi = on }
        }
        .onReceive(Self.turned) { _ in dark = Self.isDark }
        .contextMenu {
            ForEach(Self.all, id: \.self) { id in
                Button((shown.contains(id) ? "Hide " : "Show ") + title(id)) {
                    var now = chosen
                    now.removeAll { $0 == id }
                    // A button just shown takes the last place on a full tile, so it is seen at once.
                    if !shown.contains(id) { now.insert(id, at: min(now.count, room - 1)) }
                    LayoutStore.shared.edit(spec.id) { $0.label = now.joined(separator: ",") }
                }
            }
            Divider()
            TileMenu(spec: spec)
        }
    }

    private func title(_ id: String) -> String {
        [
            "dnd": "Focus", "dark": "Dark Mode", "awake": "Keep Awake", "icons": "Desktop Icons", "mic": "Mic Mute",
            "brighter": "Brightness Up", "dimmer": "Brightness Down", "louder": "Volume Up", "quieter": "Volume Down",
            "mute": "Mute", "lock": "Lock Screen", "wifi": "Wi-Fi",
        ][id] ?? SystemToggles.title(id)
    }

    private func button(_ id: String) -> some View {
        let momentary = Self.momentary.contains(id)
        let on = momentary ? false : id == "dnd" ? dnd : id == "dark" ? dark : id == "awake" ? awake.on : id == "icons" ? !icons : id == "mic" ? capture.muted : id == "wifi" ? wifi : system.on(id)
        let symbol = [
            "dnd": "moon.fill", "dark": "circle.lefthalf.filled", "awake": "cup.and.saucer.fill", "icons": "eye.slash.fill", "mic": "mic.slash.fill",
            "brighter": "sun.max.fill", "dimmer": "sun.min.fill", "louder": "speaker.wave.3.fill", "quieter": "speaker.wave.1.fill",
            "mute": "speaker.slash.fill", "lock": "lock.fill", "wifi": "wifi",
        ][id] ?? SystemToggles.symbol(id)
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
        .help(momentary ? title(id) : title(id) + (on ? ": on" : ": off"))
        .accessibilityLabel(title(id))
        .accessibilityValue(momentary ? "" : on ? "On" : "Off")
    }

    private func read() {
        dark = Self.isDark
        // Many guides set this in Terminal as the word false. Finder takes that for off, and so does this.
        let shown = UserDefaults(suiteName: "com.apple.finder")?.object(forKey: "CreateDesktop")
        icons = shown as? Bool ?? (shown as? NSString)?.boolValue ?? true
        if chosen.contains("wifi") { wifi = CWWiFiClient.shared().interface()?.powerOn() ?? false }
        if chosen.contains(where: SystemToggles.ids.contains) { system.read() }
    }

    private func flip(_ id: String) {
        switch id {
        case "dark":
            dark.toggle()
            // What the button now says is asked for, not "the other one", so the two cannot part.
            let source = "tell application \"System Events\" to tell appearance preferences to set dark mode to " + (dark ? "true" : "false")
            Task {
                let done = await withCheckedContinuation { (answer: CheckedContinuation<Bool, Never>) in
                    MediaController.scriptQueue.async { answer.resume(returning: MediaController.runScript(source) != nil) }
                }
                // macOS did not let Perch: the button goes back.
                if !done { dark = Self.isDark }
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
        case "brighter", "dimmer":
            DisplayControl.stepBrightness(id == "brighter" ? 1 : -1)
        case "louder", "quieter", "mute":
            _ = QuickCommands.run(["louder": "volumeup", "quieter": "volumedown"][id] ?? "mute")
        case "lock":
            _ = QuickCommands.run("lock")
        case "wifi":
            _ = QuickCommands.run("wifi")
            // Wi-Fi takes a moment to switch. The button shows the new state once it has.
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                read()
            }
        case let other where SystemToggles.ids.contains(other):
            system.flip(other)
        default:
            // Focus has no switch an app may press. A shortcut named "Perch Focus", made once in
            // Shortcuts with the action Set Focus (Toggle), does it. A second click while it runs is
            // left out: two at once end in any order, and the button would then show the wrong one.
            guard !switching else { return }
            switching = true
            dnd.toggle()
            let wanted = dnd
            Task {
                let ran = await Task.detached(priority: .userInitiated) { runProcess("/usr/bin/shortcuts", ["run", "Perch Focus"]).status == 0 }.value
                switching = false
                if ran {
                    UserDefaults.standard.set(wanted, forKey: "toggles.dnd")
                } else {
                    // There is no such shortcut, or it failed: nothing was switched.
                    dnd = UserDefaults.standard.bool(forKey: "toggles.dnd")
                    NoticeCenter.shared.post(.info(symbol: "moon.fill", title: "Perch Focus did not run", detail: "Make it in Shortcuts, with Set Focus"), hold: 5)
                }
            }
        }
    }
}

// MARK: 6. Screen time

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
