import AppKit
import SwiftUI

// The wheel: it opens at the pointer while a file is dragged. Dropping the file on a part of the
// wheel converts it, runs a tool on it, or does a file action with it. A second wheel, on a key
// combination, runs the person's own shortcuts.
//
// The wheel is a program of its own, written in Rust (github.com/sussyswimmer/grape). Perch
// carries it whole, as a helper app inside Perch.app, and runs it as a child process that shows
// no menu bar icon. Scripts/wheel.sh builds the helper with Perch's name and Perch's look
// (Wheel/skin). This file starts the helper, stops it and opens its settings.

@MainActor
final class Wheel: ObservableObject {
    static let shared = Wheel()

    /// The same wheel installed as an app of its own, Grape.app. Two wheels would open on one
    /// drag, so Perch's waits while that one is open.
    nonisolated static let standaloneID = "io.github.sussyswimmer.grape"
    /// The helper inside Perch.app. Its settings are kept under this name.
    nonisolated static let helperID = "dev.perch.Perch.wheel"
    /// The helper's name in the first build that had it.
    nonisolated static let earlierHelperID = "dev.perch.Perch.grape"

    enum Status: Equatable {
        case off
        case running
        /// This copy of Perch was built without the helper.
        case missing
        /// Grape.app is open as an app of its own.
        case waiting
        case failed(String)
    }

    @AppStorage("wheel.enabled") var enabled = false
    @Published private(set) var status: Status = .off

    private var process: Process?
    private var input: Pipe?
    /// A helper that was asked to quit and has not gone yet. The next one starts when it has.
    private var leaving: Process?
    private var recentStarts: [Date] = []
    private var startedAt = Date.distantPast
    /// How often a start has waited for a helper of an earlier Perch to go.
    private var waits = 0
    private var watching = false

    private init() {}

    static var helper: URL {
        Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/Perch Wheel.app/Contents/MacOS/PerchWheel")
    }

    var installed: Bool { FileManager.default.isExecutableFile(atPath: Self.helper.path) }

    static var standaloneRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: standaloneID).isEmpty
    }

    /// Starts or stops the helper to match the switch.
    func apply() {
        watchStandalone()
        if enabled {
            // The switch is a fresh try, whatever stopped the wheel before.
            recentStarts = []
            if case .failed = status { status = .off }
            start()
        } else {
            stop()
        }
    }

    /// Looks again at what stands in the way. The pane calls it when it comes on screen.
    func refresh() {
        guard enabled else { return }
        // Perch gave up on a helper that kept stopping. Only the switch tries again.
        if case .failed = status { return }
        if Self.standaloneRunning {
            if process != nil { stop() }
            status = .waiting
        } else if process == nil {
            start()
        }
    }

    /// A development aid (--wheel-check): starts the helper, stops it after three seconds, and
    /// prints whether it came up and whether it went. The switch is left as it is.
    func check() {
        print("helper: " + (installed ? "found" : "missing") + ", Grape.app open: " + String(Self.standaloneRunning))
        print("accent: " + Self.accent)
        // Another copy of Perch that is open runs the wheel now. Its helper is not this check's
        // to wait for or to stop.
        let others = strangers.map { String($0.processIdentifier) }
        guard others.isEmpty else {
            print("another Perch runs the wheel now (helper pid " + others.joined(separator: ", ") + "): quit that Perch, then run the check again")
            exit(2)
        }
        let began = Date()
        start()
        print("status after start: " + String(describing: status))
        var polls = 0
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { timer in
            MainActor.assumeIsolated {
                polls += 1
                guard self.status == .running || polls >= 40 else { return }
                timer.invalidate()
                print("running: " + String(self.status == .running) + ", " + String(format: "%.1f", Date().timeIntervalSince(began)) + " s after the start was asked for")
                let pid = self.process?.processIdentifier
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    print("running 3 s later: " + String(self.process?.isRunning ?? false))
                    self.stop()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                        let gone = pid.map { kill($0, 0) != 0 } ?? true
                        print("gone 3 s after stop: " + String(gone))
                        exit(gone && pid != nil ? 0 : 1)
                    }
                }
            }
        }
    }

    /// Helpers that this Perch did not start: one that an earlier Perch left quitting, as after an
    /// update, when the new Perch opens before the old helper has gone.
    private var strangers: [NSRunningApplication] {
        let mine = [process?.processIdentifier, leaving?.processIdentifier].compactMap { $0 }
        return [Self.helperID, Self.earlierHelperID]
            .flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
            .filter { !mine.contains($0.processIdentifier) }
    }

    /// Whether a helper has lost the Perch that started it: its parent is no longer a Perch that
    /// runs. Such a helper is on its way out, or stuck. One whose Perch still runs is in use.
    private static func orphaned(_ helper: NSRunningApplication) -> Bool {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
        guard proc_pidinfo(helper.processIdentifier, PROC_PIDTBSDINFO, 0, &info, size) == size else { return false }
        let parent = NSRunningApplication(processIdentifier: pid_t(info.pbi_ppid))
        return parent?.bundleIdentifier != Bundle.main.bundleIdentifier
    }

    private func start() {
        guard process == nil, leaving == nil else { return }
        guard installed else {
            status = .missing
            return
        }
        guard !Self.standaloneRunning else {
            status = .waiting
            return
        }
        // A helper of an earlier Perch would open a second wheel on the same drag. Wait for it to
        // go. One that has lost its Perch and is still there after eight seconds is made to go;
        // one whose Perch is still open is left alone, and looked at again every few seconds.
        let old = strangers
        if !old.isEmpty {
            waits += 1
            if waits > 16 { old.filter(Self.orphaned).forEach { $0.forceTerminate() } }
            DispatchQueue.main.asyncAfter(deadline: .now() + (waits > 16 ? 3 : 0.5)) { [weak self] in
                guard let self, self.enabled else { return }
                self.start()
            }
            return
        }
        waits = 0
        adoptSettings()
        let child = Process()
        child.executableURL = Self.helper
        child.environment = Self.environment
        // The helper quits when this pipe closes: when the switch goes off, and when Perch ends,
        // however it ends. So a helper never stays behind with nothing to quit it.
        let pipe = Pipe()
        _ = fcntl(pipe.fileHandleForWriting.fileDescriptor, F_SETFD, FD_CLOEXEC)
        child.standardInput = pipe
        child.standardOutput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        child.terminationHandler = { ended in
            let pid = ended.processIdentifier
            Task { @MainActor in Wheel.shared.ended(pid) }
        }
        do {
            try child.run()
        } catch {
            status = .failed("macOS could not start the wheel: " + error.localizedDescription)
            return
        }
        try? pipe.fileHandleForReading.close()
        process = child
        input = pipe
        status = .running
        startedAt = Date()
        recentStarts.append(startedAt)
    }

    /// Asks the helper to quit. It stops its conversions and removes their unfinished files first.
    func stop() {
        guard let child = process else {
            if status != .missing { status = .off }
            return
        }
        process = nil
        try? input?.fileHandleForWriting.close()
        input = nil
        leaving = child
        status = .off
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            if child.isRunning { child.terminate() }
        }
    }

    private func ended(_ pid: Int32) {
        if let gone = leaving, gone.processIdentifier == pid {
            leaving = nil
            if enabled { start() }
            return
        }
        guard let child = process, child.processIdentifier == pid else { return }
        process = nil
        try? input?.fileHandleForWriting.close()
        input = nil
        guard enabled else {
            status = .off
            return
        }
        // It ended by itself. Start it again, but not for ever.
        let now = Date()
        recentStarts = recentStarts.filter { now.timeIntervalSince($0) < 60 }
        if recentStarts.count >= 3 {
            status = .failed("The wheel stopped three times within a minute, so Perch no longer starts it. Switch it off and on to try again.")
            return
        }
        status = .off
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, self.enabled else { return }
            self.start()
        }
    }

    /// Opens the wheel's settings window: the keys, the folders, the sounds and the Shortcuts
    /// wheel. A second launch of the helper is handed to the one that runs, which opens the window.
    func openSettings() {
        guard status == .running, let pid = process?.processIdentifier else { return }
        // A helper that has only just started may not yet be the one a second launch is handed to.
        // Then the second launch would run as a wheel of its own for a moment.
        let early = 2 - Date().timeIntervalSince(startedAt)
        if early > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + early) { [weak self] in self?.openSettings() }
            return
        }
        let second = Process()
        second.executableURL = Self.helper
        second.environment = Self.environment
        second.standardInput = FileHandle.nullDevice
        second.standardOutput = FileHandle.nullDevice
        second.standardError = FileHandle.nullDevice
        do {
            try second.run()
        } catch {
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            NSRunningApplication(processIdentifier: pid)?.activate()
        }
    }

    func quitStandalone() {
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: Self.standaloneID) {
            app.terminate()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.refresh() }
    }

    /// The accent the wheel draws with: the one of the notch, which is the accent of the dock's
    /// palette where that is bright enough to read on black glass, and Perch's orange where not.
    /// The helper reads it when it starts, so a new palette shows the next time the wheel starts.
    static var accent: String {
        let hex = LayoutStore.shared.look.accentHex
        let bright = Color(hex: hex).luminance > 0.32
        return bright ? (hex.hasPrefix("#") ? hex : "#" + hex) : "#FF9F2E"
    }

    private static var environment: [String: String] {
        var environment = ProcessInfo.processInfo.environment
        // The names are the upstream program's: with the first it shows no menu bar icon and quits
        // with Perch, and the second is the accent for Wheel/skin.
        environment["GRAPE_EMBEDDED"] = "1"
        environment["GRAPE_HOST_ACCENT"] = accent
        return environment
    }

    private func watchStandalone() {
        guard !watching else { return }
        watching = true
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier == Wheel.standaloneID else { return }
                MainActor.assumeIsolated { Wheel.shared.refresh() }
            }
        }
    }

    /// The first time, what was set before comes along: the keys, the folders and the shortcuts of
    /// the Shortcuts wheel, from the helper's earlier name or else from Grape.app. The files are
    /// copied whole and never read here.
    private func adoptSettings() {
        let files = FileManager.default
        guard let support = files.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        let mine = support.appendingPathComponent(Self.helperID, isDirectory: true)
        guard !files.fileExists(atPath: mine.path) else { return }
        let sources = [Self.earlierHelperID, Self.standaloneID].map { support.appendingPathComponent($0, isDirectory: true) }
        guard let old = sources.first(where: { files.fileExists(atPath: $0.path) }) else { return }
        guard (try? files.createDirectory(at: mine, withIntermediateDirectories: true)) != nil else { return }
        for name in ["settings.json", "shortcuts.json"] {
            try? files.copyItem(at: old.appendingPathComponent(name), to: mine.appendingPathComponent(name))
        }
    }
}

// MARK: Settings

struct WheelPane: View {
    @ObservedObject private var wheel = Wheel.shared

    var body: some View {
        SettingsForm {
            SettingsSection {
                FeatureToggle("wheel")
                if wheel.enabled || wheel.status == .missing { statusRow }
            }
            SettingsSection("While You Drag a File") {
                wheelRow("⇧", "Convert", "The formats the file can become: a PNG to JPG or PDF, a MOV to MP4 or GIF, a PDF to pictures or text.")
                wheelRow("⌘", "Tools", "Compress, remove metadata, take the sound off a video, split or merge PDFs, open an archive.")
                wheelRow("⌃", "File actions", "AirDrop, a floating shelf, Copy, Move, Copy Path, and Terminal at the folder.")
            }
            SettingsSection("Keys, Folders and Sounds") {
                SettingsRow("Wheel settings") {
                    Button("Open…") { wheel.openSettings() }
                        .disabled(wheel.status != .running)
                }
            }
        }
        .onAppear { wheel.refresh() }
    }

    @ViewBuilder
    private var statusRow: some View {
        switch wheel.status {
        case .running:
            SettingsStatus(text: "On", symbol: "checkmark.circle")
        case .off:
            SettingsStatus(text: "Starting…", symbol: "hourglass")
        case .missing:
            SettingsStatus(text: "Not in this build", symbol: "exclamationmark.triangle")
        case .waiting:
            SettingsRow("Grape.app is open too", caption: "Quit it to use this wheel") {
                Button("Quit Grape.app") { wheel.quitStandalone() }
            }
        case .failed(let why):
            SettingsStatus(text: why, symbol: "exclamationmark.triangle")
        }
    }

    private func wheelRow(_ key: String, _ title: String, _ caption: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(key)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .frame(width: 26, height: 22)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.primary.opacity(0.08)))
                .accessibilityHidden(true)
            SettingsLabel(title: title, caption: caption)
        }
        .accessibilityElement(children: .combine)
    }
}
