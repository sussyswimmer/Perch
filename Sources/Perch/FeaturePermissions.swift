import AppKit
import AVFoundation
import EventKit
import SwiftUI

// Some switches do nothing until macOS lets Perch do what they are for. Each of them says in the
// catalogue which permission that is. While one is on and its permission is missing, a line over
// the pane says so, with the way to allow it, and it goes by itself when the permission is there.

/// A permission of macOS that a switch waits for.
enum FeaturePermission: String, CaseIterable, Identifiable {
    case accessibility, screenRecording, microphone, camera, calendar
    /// What macOS calls Automation: commands to Finder, to whichever player is on, and to the one
    /// chosen for the media keys.
    case finder, players, chosenPlayer

    var id: String { rawValue }

    @MainActor
    var need: String {
        switch self {
        case .accessibility: return "Needs Accessibility"
        case .screenRecording: return "Needs Screen Recording"
        case .microphone: return "Needs the microphone"
        case .camera: return "Needs the camera"
        case .calendar: return "Needs your calendars"
        case .finder: return "Needs control of Finder"
        case .players: return "Needs control of Spotify or Music"
        case .chosenPlayer: return "Needs control of " + (ToolPrefs.shared.mediaApp == "spotify" ? "Spotify" : "Music")
        }
    }

    var button: String {
        switch self {
        case .accessibility: return "Allow Accessibility…"
        case .screenRecording: return "Allow Screen Recording…"
        default: return "Open Settings…"
        }
    }

    @MainActor
    func allow() {
        switch self {
        case .accessibility: AX.prompt()
        case .screenRecording: PreviewController.shared.requestScreenAccess()
        case .microphone: open("Privacy_Microphone")
        case .camera: open("Privacy_Camera")
        case .calendar: open("Privacy_Calendars")
        case .finder, .players, .chosenPlayer: open("Privacy_Automation")
        }
    }

    @MainActor
    private func open(_ page: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?" + page) { NSWorkspace.shared.open(url) }
    }

    /// Whether it is missing. macOS asks by itself the first time Perch turns to the microphone,
    /// the camera or the calendars, so there only a no counts. Never true for the commands to
    /// other apps: PermissionWatch asks about those, because it takes longer.
    @MainActor
    var missing: Bool {
        switch self {
        case .accessibility: return !AX.trusted
        case .screenRecording: return !CGPreflightScreenCaptureAccess()
        case .microphone: return [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .audio))
        case .camera: return [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .video))
        case .calendar: return ![.fullAccess, .notDetermined].contains(EKEventStore.authorizationStatus(for: .event))
        case .finder, .players, .chosenPlayer: return false
        }
    }

    /// The apps it is about. Empty for a permission that has nothing to do with another app.
    @MainActor
    var apps: [String] {
        switch self {
        case .finder: return [FinderKeys.finder]
        case .players: return MediaController.players
        case .chosenPlayer: return [ToolPrefs.shared.mediaApp == "spotify" ? "com.spotify.client" : "com.apple.Music"]
        default: return []
        }
    }
}

/// Switches that are on and wait for the same permission.
struct FeatureWait: Identifiable {
    let permission: FeaturePermission
    let titles: [String]
    var id: String { permission.rawValue }

    /// Which switches they are, as long as that stays short.
    var names: String {
        let shown = titles.count > 3 ? titles.prefix(2) + [String(titles.count - 2) + " more"] : titles[...]
        return shown.joined(separator: " · ")
    }
}

extension FeatureCatalog {
    /// Switches with a line of their own beside them in their pane. The ring, the ⌘ Tab switcher,
    /// the screenshot tool and ⌘X have one too, and `SettingsPane.home` leaves those to Features.
    private static let explained: Set<String> = ["snippets", "dictation", "swoop"]
    /// Switches that stand in a pane under a name of that pane, where `home` does not look for them.
    private static let rows: [String: SettingsPane] = ["dock.previews": .dock, "notch.music": .notch, "music.songTheme": .music]

    /// What the switches of a pane wait for. Features shows every switch, so it speaks for all.
    static func waits(in pane: SettingsPane) -> [FeatureWait] {
        waits(of: groups.flatMap { group in
            group.switches.filter { feature in
                if pane == .features { return true }
                return (rows[feature.id] ?? SettingsPane.home(of: feature.id, in: group.id)) == pane && !explained.contains(feature.id)
            }
        })
    }

    static func waits(of switches: [FeatureSwitch]) -> [FeatureWait] {
        let on = switches.filter { $0.isOn() && reachable($0) }
        return FeaturePermission.allCases.compactMap { permission in
            let titles = on.filter { $0.permissions().contains(permission) }.map(\.title)
            return titles.isEmpty ? nil : FeatureWait(permission: permission, titles: titles)
        }
    }
}

/// Which permissions are missing. They are given outside Perch, so it looks every two seconds, and
/// only while the settings window is open on a pane with a switch that needs one.
@MainActor
final class PermissionWatch: ObservableObject {
    static let shared = PermissionWatch()
    @Published private(set) var missing: Set<FeaturePermission> = []
    private var wanted: Set<FeaturePermission> = []
    private var timer: Timer?
    private var asking = false

    private init() {}

    func look(for permissions: Set<FeaturePermission>) {
        wanted = permissions
        look()
    }

    func look() {
        // A closed settings window keeps its views, so the timer ends itself here.
        guard !wanted.isEmpty, AppDelegate.shared?.settingsVisible == true else {
            timer?.invalidate()
            timer = nil
            return
        }
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
                MainActor.assumeIsolated { PermissionWatch.shared.look() }
            }
        }
        for permission in wanted where permission.apps.isEmpty { note(permission, permission.missing) }
        askApps()
    }

    private func note(_ permission: FeaturePermission, _ gone: Bool) {
        // Only a change is told, so the pane is not drawn again every two seconds.
        guard missing.contains(permission) != gone else { return }
        if gone { missing.insert(permission) } else { missing.remove(permission) }
    }

    /// macOS asks by itself the first time Perch turns to an app, so only a no counts. Of the players
    /// one that listens is enough, unless the switch is about one of them.
    private func askApps() {
        let asked = wanted.filter { !$0.apps.isEmpty }.map { (permission: $0, apps: $0.apps) }
        guard !asking, !asked.isEmpty else { return }
        asking = true
        Task {
            let refused = await Task.detached {
                asked.filter { entry in
                    let answers = entry.apps.map { MediaController.automation(for: $0) }
                    return answers.contains(.denied) && !answers.contains(.allowed)
                }.map { $0.permission }
            }.value
            for entry in asked { note(entry.permission, refused.contains(entry.permission)) }
            asking = false
        }
    }
}

/// The lines over a pane: what the switches that are on in it wait for.
struct PermissionLines: View {
    let pane: SettingsPane
    @ObservedObject private var watch = PermissionWatch.shared
    @ObservedObject private var previews = PreviewController.shared
    // The settings the switches with a permission are in, so a line comes and goes with its switch.
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var notch = NotchPrefs.shared
    @ObservedObject private var system = SystemPrefs.shared
    @ObservedObject private var tools = ToolPrefs.shared
    @ObservedObject private var launcherStore = LauncherStore.shared
    @ObservedObject private var swoop = Swoop.shared
    @ObservedObject private var lockMusic = LockScreenMusic.shared
    @AppStorage("music.songTheme") private var songTheme = false

    var body: some View {
        let waits = FeatureCatalog.waits(in: pane)
        let lines = waits.filter { watch.missing.contains($0.permission) }
        VStack(spacing: 0) {
            if !lines.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(lines) { line($0) }
                }
                .padding(.horizontal, SettingsMetrics.inset)
                .padding(.vertical, 12)
                .filmPane(SettingsTheme.card, edge: SettingsTheme.cardEdge, radius: SettingsMetrics.card)
                .padding(.horizontal, SettingsMetrics.margin)
                .padding(.bottom, 18)
            }
        }
        .buttonStyle(FilmButtonStyle())
        .onChange(of: Set(waits.map(\.permission)), initial: true) { _, permissions in watch.look(for: permissions) }
        // The window came up, or the person came back to it from System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in watch.look() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { _ in watch.look() }
    }

    private func line(_ wait: FeatureWait) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                SettingsStatus(text: wait.permission.need, symbol: "hand.raised.fill")
                Text(wait.names).settingsCaption()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                // macOS shows a new grant of this one only to a fresh copy of Perch.
                if wait.permission == .screenRecording, previews.askedForAccess {
                    Button("Restart Perch") { AppDelegate.shared?.relaunch() }
                }
                Button(wait.permission.button) { wait.permission.allow() }
            }
            .fixedSize()
        }
    }
}
