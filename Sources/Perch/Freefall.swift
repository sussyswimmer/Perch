import AppKit
import SwiftUI

// Freefall, asked from the launcher. Freefall is an app of its own that does what it is told on
// this Mac: it looks at the screen, and clicks and types. Perch opens it when it is closed, hands
// it one line of text, follows the task and says how it went. Everything else is Freefall's: its
// model, its keys, its permissions, and the question it asks before it sends, deletes or pays.
//
// Only a person asks. Neither row is among the commands the launcher's AI model may run
// (Launcher.controlEntries), so an answer never turns into clicks.
//
// FreefallLink.swift holds the socket the two talk over. It is Freefall's own, and not one it
// promises to keep. When an update changes it, asking fails with a notice and nothing else does.

@MainActor
final class Freefall: ObservableObject {
    static let shared = Freefall()

    nonisolated static let appID = "ai.freefall.app"
    nonisolated static let page = URL(string: "https://github.com/walidboulanouar/freefall/releases/latest")!
    /// How long a request waits for a Freefall that has only just been opened, in seconds.
    private static let openingTime = 40.0

    enum Status: Equatable {
        case unknown
        /// Not on this Mac.
        case missing
        case closed
        /// Open, and its engine is still starting or it has not been set up.
        case offline
        case ready
    }

    enum Phase: Equatable {
        /// Perch opened Freefall, or waits until it can take the request.
        case opening
        case working
        case done
        /// It ended on a question. The answer is a new request.
        case asking
        case stopped
        case failed
    }

    /// The last thing asked from Perch.
    struct Run: Equatable {
        let text: String
        var phase = Phase.opening
        /// The result, the question, or why it ended.
        var note = ""
        fileprivate(set) var id: Int64?
        fileprivate var port: Int?
        fileprivate var stopping = false

        var going: Bool { phase == .opening || phase == .working }

        var title: String {
            switch phase {
            case .opening: return "Opening Freefall"
            case .working: return "Freefall is working"
            case .done: return "Freefall is done"
            case .asking: return "Freefall asks"
            case .stopped: return "Freefall stopped"
            case .failed: return id == nil ? "Freefall did not start" : "Freefall did not finish"
            }
        }
    }

    /// Something Freefall found missing the last time it looked.
    struct Need: Identifiable, Equatable {
        let id: String
        let title: String
        let caption: String
        /// The part of Privacy & Security that settles it.
        var privacy: String?
    }

    @AppStorage("freefall.enabled") var enabled = false
    @Published private(set) var status = Status.unknown
    @Published private(set) var run: Run?
    @Published private(set) var needs: [Need] = []
    /// When Freefall wrote down what it needs.
    @Published private(set) var needsFrom: Date?

    private var looking = false
    private var misses = 0

    private init() {}

    static var app: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: appID) }
    static var isOpen: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: appID).isEmpty }

    var working: Bool { run?.going == true }

    /// The switch moved. Off ends what Perch started, because the way to stop it goes too.
    func apply() {
        if !enabled, working { stop() }
        Launcher.shared.apply()
        refresh()
    }

    // MARK: Asking

    func ask(_ text: String) {
        guard enabled else { return }
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        guard !working else {
            post(.working, "Freefall is still working", "Stop it first", hold: 4)
            return
        }
        guard words.count <= FreefallLink.longest else {
            post(.failed, "Freefall did not start", "That is more text than it takes", hold: 4)
            return
        }
        guard let app = Self.app else {
            status = .missing
            post(.failed, "Freefall is not on this Mac", "Click to get it", hold: 6)
            return
        }
        run = Run(text: words)
        misses = 0
        send(app, until: Date().addingTimeInterval(Self.openingTime), first: true)
    }

    /// Hands the request over. Only a request that surely did not arrive is sent again.
    private func send(_ app: URL, until end: Date, first: Bool) {
        guard let now = run, now.going else { return }
        guard !now.stopping else {
            finish(.stopped, "It had not begun")
            return
        }
        Self.link("run_task", ["text": now.text], patience: 20) { result in
            switch result {
            case .success(let answer):
                guard let job = FreefallLink.Job(answer.value) else {
                    self.finish(.failed, "Perch does not understand this version of it")
                    return
                }
                self.run?.id = job.id
                self.run?.port = answer.port
                self.run?.phase = .working
                self.status = .ready
                if self.run?.stopping == true { self.sendStop() } else { self.post(.working, "Freefall is working", now.text, hold: 5) }
                self.follow()
            case .failure(.closed), .failure(.offline):
                guard Date() < end else {
                    self.finish(.failed, "Look at its icon in the menu bar, then ask again")
                    return
                }
                if first {
                    self.post(.opening, "Opening Freefall", now.text, hold: 5)
                    // Opening it while it is open would bring up its own box to type in.
                    if !Self.isOpen { self.open(app) }
                }
                after(1) { self.send(app, until: end, first: false) }
            case .failure(.silent):
                self.finish(.failed, "It took the request and did not answer")
            case .failure(.refused(let why)):
                self.finish(.failed, Self.plain(why))
            }
        }
    }

    /// Opens Freefall behind the app in front, which is the one it is about to work in.
    private func open(_ app: URL) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.addsToRecentItems = false
        NSWorkspace.shared.openApplication(at: app, configuration: configuration) { _, error in
            guard let error else { return }
            let why = error.localizedDescription
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let freefall = Freefall.shared
                    if freefall.run?.phase == .opening { freefall.finish(.failed, why) }
                }
            }
        }
    }

    /// Looks once a second until the task is over.
    private func follow() {
        after(1) {
            guard let now = self.run, now.going, let id = now.id else { return }
            Self.link("task_status", ["id": id], port: now.port) { result in
                switch result {
                case .success(let answer):
                    self.misses = 0
                    guard let job = FreefallLink.Job(answer.value), let outcome = job.outcome else {
                        self.follow()
                        return
                    }
                    switch outcome {
                    case .completed: self.finish(.done, job.note)
                    case .question: self.finish(.asking, job.note)
                    case .stopped:
                        // Freefall calls a task that failed stopped too, and gives the reason.
                        let called = self.run?.stopping == true || job.note.isEmpty
                        self.finish(called ? .stopped : .failed, job.note)
                    }
                case .failure(.refused):
                    // Its engine started again and has forgotten the task.
                    self.finish(.failed, "It started again before it was done")
                case .failure:
                    self.misses += 1
                    if self.misses < 5 { self.follow() } else { self.finish(.failed, "It closed before it was done") }
                }
            }
        }
    }

    private func finish(_ phase: Phase, _ note: String) {
        guard var now = run, now.going else { return }
        now.phase = phase
        now.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        run = now
        post(phase, now.title, now.note.isEmpty ? now.text : now.note, hold: phase == .asking ? 12 : 6)
        refresh()
    }

    // MARK: Stopping

    /// Stops what Freefall is doing, whoever asked for it.
    func stop() {
        guard working else {
            Self.link("stop", patience: 10) { result in
                if case .success = result {
                    self.post(.stopped, "Freefall stopped", "", hold: 3)
                } else {
                    self.post(.stopped, "Freefall is not working", "", hold: 3)
                }
            }
            return
        }
        run?.stopping = true
        // A request still on its way is stopped as soon as Freefall has taken it.
        if run?.phase == .working { sendStop() }
    }

    private func sendStop() {
        Self.link("stop", port: run?.port, patience: 10) { result in
            // The task's own ending gives the notice. This one is for a stop that did not work.
            guard case .failure = result, self.working else { return }
            self.run?.stopping = false
            self.post(.working, "Freefall did not stop", "Press Esc twice to stop it", hold: 8)
        }
    }

    // MARK: What the pane shows

    func refresh() {
        guard enabled, !looking else { return }
        guard Self.app != nil else {
            status = .missing
            needs = []
            return
        }
        looking = true
        DispatchQueue.global(qos: .utility).async {
            let found = Self.readNeeds()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if self.needs != found.needs { self.needs = found.needs }
                    if self.needsFrom != found.date { self.needsFrom = found.date }
                }
            }
        }
        // The list of its tasks: a question that changes nothing.
        Self.link("tasks") { result in
            self.looking = false
            let found: Status
            switch result {
            case .success, .failure(.refused): found = .ready
            case .failure(.closed): found = Self.isOpen ? .offline : .closed
            case .failure(.offline), .failure(.silent): found = .offline
            }
            if self.status != found { self.status = found }
        }
    }

    func openApp() {
        guard let app = Self.app, !Self.isOpen else { return }
        open(app)
        after(2) { self.refresh() }
    }

    /// What Freefall wrote about itself when it opened or was last asked: what is missing, by name.
    nonisolated private static func readNeeds() -> (needs: [Need], date: Date?) {
        let file = NSHomeDirectory() + "/Library/Application Support/Freefall/readiness.json"
        guard let data = FileManager.default.contents(atPath: file),
              let fields = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let problems = fields["problems"] as? [String] else { return ([], nil) }
        let needs = problems.compactMap { problem -> Need? in
            switch problem {
            case "screen-recording":
                return Need(id: problem, title: "Screen Recording", caption: "Turn on Freefall in the list, then quit it and open it again", privacy: "Privacy_ScreenCapture")
            case "accessibility":
                return Need(id: problem, title: "Accessibility", caption: "Turn on Freefall in the list", privacy: "Privacy_Accessibility")
            case "model-key":
                return Need(id: problem, title: "A key for its model", caption: "Paste it in Freefall, in Settings, Models")
            case "talk-shortcut":
                return Need(id: problem, title: "A free talk shortcut", caption: fields["talk_shortcut_problem"] as? String ?? "Only for speaking to it")
            default:
                // The microphone is for speaking to it, which Perch does not do.
                return nil
            }
        }
        return (needs, (fields["checked_at"] as? String).flatMap { ISO8601DateFormatter().date(from: $0) })
    }

    // MARK: Pieces

    private func post(_ phase: Phase, _ title: String, _ detail: String, hold: Double) {
        // A notice has one line of it.
        let line = detail.split(whereSeparator: \.isNewline).joined(separator: " ")
        NoticeCenter.shared.post(.freefall(phase, title: title, detail: line), hold: hold)
    }

    /// Freefall's own words for a no, fit to be read.
    private static func plain(_ why: String) -> String {
        if why.hasPrefix("busy") { return "It is busy with another task" }
        return why.prefix(1).uppercased() + why.dropFirst()
    }

    /// Asks away from the main thread and answers on it.
    private static func link(_ op: String, _ fields: [String: Any] = [:], port: Int? = nil, patience: Double = 5, then: @escaping @MainActor (Result<FreefallLink.Answer, FreefallLink.Failure>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let result: Result<FreefallLink.Answer, FreefallLink.Failure>
            do {
                result = .success(try FreefallLink.ask(op, fields, port: port, patience: patience))
            } catch {
                result = .failure(error as? FreefallLink.Failure ?? .silent)
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { then(result) }
            }
        }
    }

    /// A development aid (--freefall-check): prints what Perch finds of Freefall, then quits. It
    /// asks Freefall for the list of its tasks and gives it nothing to do.
    func check() {
        print("app: " + (Self.app?.path ?? "not on this Mac") + ", open: " + String(Self.isOpen))
        let found = Self.readNeeds()
        print("last looked at itself: " + (found.date.map { $0.formatted() } ?? "never") + ", still needs: " + (found.needs.isEmpty ? "nothing" : found.needs.map(\.id).joined(separator: ", ")))
        Self.link("tasks") { result in
            switch result {
            case .success(let answer):
                print("socket: answers on " + String(answer.port) + ", tasks: " + String((answer.value as? [Any])?.count ?? 0))
                exit(0)
            case .failure(let failure):
                print("socket: " + String(describing: failure))
                exit(1)
            }
        }
    }
}

// MARK: The notice

/// What the notch shows of a task: it began, it needs an answer, it is over.
struct FreefallNotice: View {
    let phase: Freefall.Phase
    let title: String
    let detail: String

    private var going: Bool { phase == .opening || phase == .working }

    private var symbol: String {
        switch phase {
        case .opening, .working: return "cursorarrow.motionlines"
        case .done: return "checkmark.circle.fill"
        case .asking: return "questionmark.circle.fill"
        case .stopped: return "stop.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    var body: some View {
        Image(systemName: symbol).font(.system(size: 20)).foregroundStyle(Film.ink)
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Film.ink).lineLimit(1)
            if !detail.isEmpty {
                Text(detail).font(.system(size: 12, weight: .medium)).foregroundStyle(Film.secondary).lineLimit(1)
            }
        }
        Spacer(minLength: 0)
        if going {
            Button("Stop") {
                NoticeCenter.shared.dismiss()
                Freefall.shared.stop()
            }
            .buttonStyle(FilmButtonStyle(kind: .secondary, height: 24))
        }
    }

    /// A click on the notice, beside its button.
    @MainActor
    static func act(_ phase: Freefall.Phase, question: String) {
        NoticeCenter.shared.dismiss()
        switch phase {
        case .opening, .working:
            // A window now would come between Freefall and the app it works in.
            break
        case .asking:
            Launcher.shared.askFreefall(answering: question)
        case .done, .stopped, .failed:
            AppDelegate.shared?.showSettings(pane: .freefall)
        }
    }
}

// MARK: Settings

struct FreefallPane: View {
    @ObservedObject private var freefall = Freefall.shared
    @ObservedObject private var system = SystemPrefs.shared

    var body: some View {
        SettingsForm {
            SettingsSection {
                FeatureToggle("freefall")
                if freefall.enabled { statusRow }
            }
            if freefall.enabled {
                SettingsSection("Asking") {
                    SettingsRow("Ask Freefall", caption: "A command in the launcher. ⌘K on it gives it a hot key of its own.") {
                        Button("Ask…") { Launcher.shared.askFreefall() }
                            .disabled(!system.launcher || freefall.status == .missing || freefall.working)
                    }
                    if let run = freefall.run { runRow(run) }
                }
            }
            if freefall.enabled, freefall.status != .missing, !freefall.needs.isEmpty {
                SettingsSection("Freefall Still Needs", note: freefall.needsFrom.map { "As Freefall found it, " + $0.formatted(date: .abbreviated, time: .shortened) + "." }) {
                    ForEach(freefall.needs) { need in
                        SettingsRow(need.title, caption: need.caption) {
                            if let privacy = need.privacy {
                                Button("Open…") {
                                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?" + privacy) { NSWorkspace.shared.open(url) }
                                }
                            }
                        }
                    }
                }
            }
            SettingsSection("What Leaves This Mac") {
                SettingsLabel(title: "Your screen goes to the model you chose in Freefall", caption: "Pictures of the whole display and the text of the app it works in. In its Private mode, that app only. With a model on this Mac, none of it leaves.")
                SettingsLabel(title: "Perch gives it your words and nothing else", caption: "Only you can ask. The launcher's AI has no command for it.")
            }
        }
        .task {
            // Freefall opens, closes and is set up outside Perch.
            while !Task.isCancelled {
                // A closed settings window keeps its views.
                if AppDelegate.shared?.settingsVisible == true { freefall.refresh() }
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    @ViewBuilder
    private var statusRow: some View {
        switch freefall.status {
        case .unknown:
            SettingsStatus(text: "Looking for Freefall…", symbol: "hourglass")
        case .missing:
            SettingsRow("Freefall is not on this Mac", caption: "A free app of its own, about 150 MB") {
                Button("Get Freefall…") { NSWorkspace.shared.open(Freefall.page) }
            }
        case .closed:
            SettingsRow("Freefall is closed", caption: "It opens when you ask it something") {
                Button("Open") { freefall.openApp() }
            }
        case .offline:
            SettingsStatus(text: "Freefall is open and not ready yet", symbol: "hourglass")
        case .ready:
            SettingsStatus(text: "Freefall is ready", symbol: "checkmark.circle")
        }
    }

    private func runRow(_ run: Freefall.Run) -> some View {
        SettingsRow(run.title, caption: run.note.isEmpty ? run.text : run.text + "\n" + run.note) {
            if run.going { Button("Stop") { freefall.stop() } }
        }
    }
}
