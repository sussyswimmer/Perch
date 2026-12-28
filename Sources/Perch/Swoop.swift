import AppKit
import Carbon.HIToolbox
import SwiftUI

// Swoop: say or type what you want done, and it is done on the screen in front of you. This file
// holds what a person sees of it: the ways to ask, the box at the bottom of the display with what
// it is at, the questions it puts, and its pane in Settings. The talk with the model is in
// SwoopBrain.swift, the clicks and keys are in SwoopHands.swift, and what it asks about first is
// in SwoopRules.swift and SwoopWords.swift.
//
// None of its rows is among the commands the launcher's AI model may run
// (Launcher.controlEntries).

@MainActor
final class Swoop: ObservableObject {
    static let shared = Swoop()

    static let defaultCombo = KeyCombo(kVK_ANSI_S, KeyCombo.control | KeyCombo.option)

    enum End: Equatable { case done, stopped, failed }

    /// What the box shows.
    enum Face: Equatable {
        case hidden
        /// The line to write a request in.
        case typing
        case listening
        /// What was said is being written down.
        case hearing
        case working(String)
        case asking(String, SwoopAct.Question)
        case over(End, String)
    }

    /// The last request and how it ended.
    struct Last: Equatable {
        let words: String
        let end: End
        let note: String
    }

    private enum Voice { case off, listening, writing }

    @AppStorage("swoop.enabled") var enabled = false
    @AppStorage("swoop.model") var modelName = SwoopModel.opus.rawValue
    @AppStorage("swoop.asks") var asks = true
    @AppStorage("swoop.talk") var talks = true
    /// A RingTrigger: the key held while speaking.
    @AppStorage("swoop.talkKey") var talkKey = RingTrigger.controlOption.rawValue

    @Published private(set) var combo: KeyCombo?
    @Published private(set) var last: Last?
    /// How loud the voice is, for the lines in the box.
    @Published private(set) var level = 0.0
    @Published private(set) var working = false

    private var voice = Voice.off
    private var typing = false
    private var step = ""
    private var question: (words: String, kind: SwoopAct.Question)?
    private var over: (end: End, note: String)?

    private var run: SwoopRun?
    private var hands: SwoopHands?
    private var task: Task<Void, Never>?
    /// Why it was stopped, when a person did it.
    private var reason = ""
    private var waiting: CheckedContinuation<SwoopAnswer, Never>?
    private var questionNumber = 0
    /// The question that was up when the key to speak went down, if there was one.
    private var spokenTo: Int?
    private var overNumber = 0
    /// What was asked for while the key is still being read: the request, and what was said since.
    private var early: [String] = []
    private var earlyNumber = 0
    /// macOS takes its time with the key, so it asks the person something.
    private var keyAsked = false
    /// The conversation so far. A request that follows soon goes on with it: "now send it to Anna".
    private var talk: (talk: SwoopTalk, asks: Bool)?

    private lazy var watch = SwoopWatch { esc in Swoop.shared.noticed(esc) }
    private let keys = DictationKeys()
    private let slot = KeyTapSlot()
    private let recorder = DictationRecorder()
    private var pressedAt: Date?
    private var take = 0
    private var meter: Timer?

    private init() {
        combo = KeyCombo.saved(key: "swoop.key", offKey: "swoop.keyOff", fallback: Self.defaultCombo)
        keys.sink = { name in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { Swoop.shared.key(name) }
            }
        }
        recorder.changed = { Swoop.shared.dropVoice() }
        // The screen locks or another user takes over: a key let go then is never seen.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Swoop.shared.dropVoice() }
        }
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                Swoop.shared.dropVoice()
                Swoop.shared.stop("The screen was locked")
            }
        }
    }

    var model: SwoopModel { SwoopModel(rawValue: modelName) ?? .opus }
    var trigger: RingTrigger { RingTrigger(rawValue: talkKey) ?? .controlOption }

    var face: Face {
        switch voice {
        case .listening: return .listening
        case .writing: return .hearing
        case .off: break
        }
        if let question { return .asking(question.words, question.kind) }
        if typing { return .typing }
        if working { return .working(step) }
        if keyAsked { return .working("macOS asks if Perch may use the key") }
        if let over { return .over(over.end, over.note) }
        return .hidden
    }

    /// Something of the face changed.
    private func refresh() {
        // While the person writes, speaks or reads a question, their keys and clicks end nothing.
        watch.paused = question != nil || typing || voice == .listening
        watch.key = combo
        SwoopStage.shared.show(face, on: working || over != nil ? hands?.display : nil)
    }

    /// It listens now and then, so the speech helper stays with it.
    var speaks: Bool { enabled && talks }

    // MARK: On and off

    /// The switch moved.
    func switched(_ on: Bool) {
        if on {
            PermissionAsk.screenRecording("Swoop looks at the screen to find its way, and macOS allows that only with Screen Recording.")
            PermissionAsk.accessibility("Swoop clicks and types for you in other apps, and macOS allows that only with Accessibility.")
            if talks, Dictation.microphoneUnasked { Dictation.requestMicrophone() }
        } else {
            shutdown()
        }
        apply()
        // The speech helper rests when nothing needs it any more.
        Dictation.shared.apply()
    }

    /// Takes its keys or gives them back, after the switches and the permission.
    func apply() {
        let wanted = enabled ? combo : nil
        if wanted != HotkeyCenter.shared.combo("swoop") {
            HotkeyCenter.shared.set("swoop", wanted, title: "Ask Swoop") { Swoop.shared.open() }
        }
        keys.trigger = trigger
        let keys = keys
        slot.apply(wanted: enabled && talks && AX.trusted, events: [.flagsChanged, .keyDown, .keyUp, .leftMouseDown, .rightMouseDown], name: "perch.swoop.talk",
                   handle: { type, event in keys.handle(type, event) }, reset: { keys.missed() }, unseen: { _ in keys.keyKept() })
    }

    func setCombo(_ combo: KeyCombo?) {
        let defaults = UserDefaults.standard
        defaults.set(combo == nil, forKey: "swoop.keyOff")
        if let combo, let data = try? JSONEncoder().encode(combo) { defaults.set(data, forKey: "swoop.key") }
        self.combo = combo
        apply()
    }

    /// Perch quits, or the switch went off. Nothing stays pressed and nothing goes on.
    func shutdown() {
        dropVoice()
        stop("")
        hands?.finish()
        watch.stop()
        talk = nil
        typing = false
        over = nil
        refresh()
    }

    // MARK: Asking

    /// Opens the line to write in. A second time closes it.
    func open() {
        guard enabled, voice == .off, question == nil else { return }
        // While it works, the same key brings a word in: "the blue one".
        typing.toggle()
        over = nil
        refresh()
    }

    func closeLine() {
        guard typing else { return }
        typing = false
        refresh()
    }

    /// Return in the line, or in a question that wants an answer.
    func submit(_ text: String) {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        if question != nil {
            answer(.words(words))
            return
        }
        closeLine()
        ask(words)
    }

    func ask(_ text: String) {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard enabled, !words.isEmpty else { return }
        if question != nil {
            // Said instead of clicked.
            answer(SwoopRules.isYes(words) ? .yes : .words(words))
            return
        }
        if working, let run {
            run.hear(words)
            hands?.heard()
            step = "Heard: " + words
            refresh()
            return
        }
        if early.isEmpty { fetch(words) } else { early.append(words) }
    }

    /// Reads the key and begins. After an update macOS asks about the key first, and nothing is done until
    /// the person has answered it.
    private func fetch(_ words: String) {
        early = [words]
        over = nil
        earlyNumber += 1
        let mine = earlyNumber, service = model.service
        Task {
            let key = await KeyVault.key(service) {
                guard self.earlyNumber == mine else { return }
                self.keyAsked = true
                self.refresh()
            }
            guard earlyNumber == mine else { return }
            let all = early
            forget()
            // Another service was chosen in the meantime. It has a key of its own.
            guard service == model.service else { return all.forEach(ask) }
            start(words, key: key)
            // What was said since goes on with it, as it does while it works.
            if working { all.dropFirst().forEach(ask) }
        }
    }

    /// Nothing waits for a key any more.
    private func forget() {
        early = []
        earlyNumber += 1
        keyAsked = false
    }

    private func start(_ words: String, key: String?) {
        guard let key else {
            end(words, .failed, "Swoop needs a key for " + model.service.title + ". Add it in Settings, Swoop.")
            return
        }
        guard AX.trusted, CGPreflightScreenCaptureAccess() else {
            end(words, .failed, "Swoop may not see the screen or click yet. Settings, Swoop shows what is missing.")
            return
        }
        begin(words, key: key)
    }

    private func begin(_ words: String, key: String) {
        guard watch.start() else {
            end(words, .failed, "Perch cannot see the Esc key that stops Swoop, so it does not start. Switch Accessibility for Perch off and on in System Settings.")
            return
        }
        // What Perch itself has open would be in the pictures, and in the way of the clicks.
        let folder = FolderOverlay.shared.isOpen
        FolderOverlay.shared.close()
        HoverCards.shared.close()
        PreviewController.shared.close()
        let hands = SwoopHands(asks: asks, sight: model.service.sight)
        hands.question = { words, kind in try await Swoop.shared.put(words, kind) }
        hands.step = { step in Swoop.shared.show(step) }
        // Also while the words are being written down: they may well say to leave the next step be.
        hands.waits = { Swoop.shared.typing || Swoop.shared.voice != .off }
        hands.unread = { Swoop.shared.run?.unread == true }
        var before = SwoopTalk(model: model, asks: asks)
        if let talk, talk.asks == asks, talk.talk.model == model, talk.talk.goesOn, talk.talk.pictures < 40, Date().timeIntervalSince(talk.talk.touched) < 180 { before = talk.talk }
        let run = SwoopRun(talk: before, key: key, world: hands) { request in
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            return (data, http)
        }
        self.hands = hands
        self.run = run
        reason = ""
        over = nil
        step = words
        working = true
        refresh()
        task = Task {
            // A moment for the app that was in use to be the one in front again, and for what was
            // open to be gone.
            try? await Task.sleep(for: .seconds(folder ? 0.4 : 0.3))
            let ending = await run.go(words)
            finished(words, run, ending)
        }
    }

    private func show(_ text: String) {
        step = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        refresh()
    }

    private func finished(_ words: String, _ run: SwoopRun, _ ending: SwoopRun.Ending) {
        guard self.run === run else { return }
        watch.stop()
        hands?.finish()
        talk = enabled ? (run.talk, asks) : nil
        self.run = nil
        task = nil
        working = false
        typing = false
        switch ending {
        case .done(let text): end(words, .done, text.isEmpty ? "Done." : text)
        case .failed(let text): end(words, .failed, text)
        case .stopped: end(words, .stopped, reason.isEmpty ? "Stopped" : reason)
        }
    }

    private func end(_ words: String, _ end: End, _ note: String) {
        last = Last(words: words, end: end, note: note)
        over = (end, note)
        refresh()
        overNumber += 1
        let mine = overNumber
        // Long enough to read it.
        after(end == .stopped ? 2.5 : min(4 + Double(note.count) / 14, 30)) {
            guard self.overNumber == mine else { return }
            self.dismiss()
        }
    }

    /// The last word was read.
    func dismiss() {
        guard over != nil else { return }
        over = nil
        refresh()
    }

    // MARK: Stopping

    func stop(_ why: String = "") {
        if let words = early.first {
            forget()
            dropVoice()
            end(words, .stopped, why.isEmpty ? "Stopped" : why)
            return
        }
        guard working, let task, !task.isCancelled else { return }
        // What was being said was meant for what now stops. It must not begin something new.
        dropVoice()
        reason = why
        step = "Stopping"
        task.cancel()
        if question != nil { answer(.no) }
        refresh()
    }

    /// The person took a hand in while it works.
    private func noticed(_ esc: Bool) {
        if esc, voice == .listening {
            dropVoice()
        } else if esc, question != nil {
            answer(.no)
        } else if esc, typing {
            closeLine()
        } else if esc {
            stop()
        } else {
            stop("You took over")
        }
    }

    // MARK: Questions

    /// Puts a question into the box and waits for the answer.
    private func put(_ words: String, _ kind: SwoopAct.Question) async throws -> SwoopAnswer {
        try Task.checkCancellation()
        typing = false
        question = (words, kind)
        questionNumber += 1
        let mine = questionNumber
        refresh()
        NSSound(named: "Tink")?.play()
        // Nobody is there. It does not wait all day with a mouse in its hand.
        after(600) {
            if self.questionNumber == mine { self.answer(.no) }
        }
        let answer: SwoopAnswer = await withCheckedContinuation { waiting = $0 }
        // The app in front takes the keyboard back.
        try? await Task.sleep(for: .seconds(0.15))
        try Task.checkCancellation()
        return answer
    }

    func answer(_ answer: SwoopAnswer) {
        guard let waiting else { return }
        self.waiting = nil
        question = nil
        questionNumber += 1
        refresh()
        waiting.resume(returning: answer)
    }

    // MARK: Speaking

    private func key(_ name: String) {
        switch name {
        case "pressed": pressed()
        case "released", "enter": released()
        // Another shortcut with the same keys. Words that were said before it are still written down.
        default: if voice == .writing { pressedAt = nil } else { dropVoice() }
        }
    }

    private func pressed() {
        guard enabled, talks, voice == .off, Dictation.shared.phase == .idle else { return }
        pressedAt = Date()
        spokenTo = question == nil ? nil : questionNumber
        take += 1
        let mine = take
        // The first look, while the key is surely down.
        _ = keys.letGoUnseen()
        // Held for a shortcut, the key is let go or joined by another at once. The microphone
        // stays off until it is clear that somebody means to speak.
        after(0.15) {
            guard self.take == mine, self.pressedAt != nil, SpeechModel.shared.state == .ready, Dictation.microphoneAllowed else { return }
            do {
                try self.recorder.start()
            } catch {
                self.pressedAt = nil
                NoticeCenter.shared.post(.info(symbol: "mic.slash", title: "Swoop", detail: DictationProblem.brief(error.localizedDescription)), hold: 4)
                return
            }
            self.voice = .listening
            self.keys.active = true
            self.startMeter()
            self.refresh()
            let models = SpeechModelFiles.models
            Task.detached(priority: .userInitiated) { _ = await ListenProcess.shared.load(models) }
        }
    }

    /// The key came up: just now, or a moment ago when that went by unseen.
    private func released() {
        guard let start = pressedAt else { return }
        pressedAt = nil
        take += 1
        guard voice == .listening else {
            if Date().timeIntervalSince(start) >= 0.4 { explain() }
            return
        }
        let samples = recorder.stop()
        stopMeter()
        guard samples.count >= 4_800 else {
            voice = .off
            refresh()
            return
        }
        voice = .writing
        let mine = take
        refresh()
        let models = SpeechModelFiles.models
        Task {
            let answer = await Dictation.transcribe(samples, models: models)
            guard voice == .writing, take == mine else { return }
            voice = .off
            guard enabled else { return refresh() }
            let words = (answer.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard answer.ok, !words.isEmpty else {
                refresh()
                NoticeCenter.shared.post(.info(symbol: "waveform", title: "Swoop", detail: answer.ok ? "No words were heard" : DictationProblem.brief(answer.error ?? "The words could not be written.")), hold: 3)
                return
            }
            if typing { closeLine() }
            if question != nil, spokenTo != questionNumber {
                // The question came up while they spoke, so this is no answer to it: "go ahead" was said
                // of something else. The model hears the words, and the question stays.
                run?.hear(words)
                hands?.heard()
            } else {
                ask(words)
            }
            refresh()
        }
    }

    /// The key was part of a shortcut, Esc was pressed, or the microphone went away.
    private func dropVoice() {
        pressedAt = nil
        take += 1
        guard voice != .off else { return }
        recorder.stop()
        stopMeter()
        voice = .off
        refresh()
    }

    /// A hold that heard nothing, and why.
    private func explain() {
        let why: (title: String, detail: String)
        if SpeechModel.shared.state != .ready {
            why = ("Speech model missing", "Download it in Settings, Dictation")
        } else if Dictation.microphoneUnasked {
            Dictation.requestMicrophone()
            return
        } else {
            why = ("Microphone not allowed", "Allow Perch in Privacy & Security")
        }
        NoticeCenter.shared.post(.info(symbol: "mic.slash", title: why.title, detail: why.detail), hold: 4)
    }

    private func startMeter() {
        meter?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { _ in
            MainActor.assumeIsolated {
                let swoop = Swoop.shared
                swoop.level = swoop.level * 0.6 + min(1, Double(swoop.recorder.loudness).squareRoot() * 2.2) * 0.4
                // The key is up and the tap was not shown it: the request ends all the same. Where
                // macOS cannot say so, it ends after ten minutes, and nothing is asked: that was no
                // request.
                if swoop.keys.letGoUnseen() != nil {
                    swoop.released()
                } else if let start = swoop.pressedAt, Date().timeIntervalSince(start) > 600 {
                    swoop.keys.reset()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        meter = timer
    }

    private func stopMeter() {
        keys.active = false
        meter?.invalidate()
        meter = nil
        level = 0
    }

    // MARK: Check

    /// A development aid (--swoop-check): prints what is there and what is missing, takes one
    /// picture without keeping or sending it, then quits. It clicks and types nothing.
    func check() {
        print("accessibility: " + (AX.trusted ? "yes" : "no") + ", screen recording: " + (CGPreflightScreenCaptureAccess() ? "yes" : "no") + ", microphone: " + (Dictation.microphoneAllowed ? "yes" : "no"))
        let keys = AIService.allCases.map { service in service.title + (KeyVault.has(service) ? " yes" : " no") }
        print("keys: " + keys.joined(separator: ", "))
        print("model: " + model.rawValue + ", speech model: " + (SpeechModel.shared.state == .ready ? "yes" : "no"))
        Task {
            let hands = SwoopHands(asks: true, sight: self.model.service.sight)
            do {
                let started = Date()
                let picture = try await hands.look(at: nil)
                let size = String(picture.width) + " by " + String(picture.height)
                let took = String(Int(Date().timeIntervalSince(started) * 1000)) + " ms"
                print("picture: " + size + ", " + String(picture.jpeg.count / 1024) + " KB in " + took)
                hands.finish()
                exit(0)
            } catch {
                print("picture: " + ((error as? SwoopNo)?.text ?? error.localizedDescription))
                exit(1)
            }
        }
    }
}

// MARK: The box

/// Takes the keyboard only while there is a line to write in.
private final class SwoopPanel: NSPanel {
    var writes = false
    override var canBecomeKey: Bool { writes }
    override var canBecomeMain: Bool { false }

    // ⌘V and the other editing keys, even while Perch is not the active app (EditMenu).
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        EditMenu.perform(event) || super.performKeyEquivalent(with: event)
    }

    // Esc.
    override func cancelOperation(_ sender: Any?) {
        let swoop = Swoop.shared
        if case .asking = swoop.face { swoop.answer(.no) } else { swoop.closeLine() }
    }
}

/// Perch is not the app in front while Swoop works, so the first click has to count.
private final class SwoopHostingView: NSHostingView<SwoopBox> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The box at the bottom of the display and the ring at the place of the next click. Neither is
/// in the pictures the model gets.
@MainActor
final class SwoopStage {
    static let shared = SwoopStage()

    private var panel: SwoopPanel?
    private var host: SwoopHostingView?
    private var ring: NSPanel?
    private var ringNumber = 0
    private var asides = 0

    var windows: Set<CGWindowID> {
        Set([panel, ring].compactMap { $0 }.filter { $0.windowNumber > 0 }.map { CGWindowID($0.windowNumber) })
    }

    /// Where the box is, counted from the top left. Nothing while it is not there to be clicked.
    var box: CGRect {
        guard let panel, panel.isVisible, asides == 0 else { return .null }
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        return CGRect(x: panel.frame.minX, y: top - panel.frame.maxY, width: panel.frame.width, height: panel.frame.height)
    }

    func show(_ face: Swoop.Face, on display: CGDirectDisplayID?) {
        guard face != .hidden else {
            panel?.orderOut(nil)
            // The lines stop, and the field goes, so it is empty the next time.
            host?.rootView = SwoopBox(face: .hidden)
            host?.layoutSubtreeIfNeeded()
            Swoop.shared.boxMoved()
            return
        }
        let panel = panel ?? make()
        guard let host else { return }
        host.rootView = SwoopBox(face: face)
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        let mouse = NSEvent.mouseLocation
        let screens = NSScreen.screens
        guard let screen = screens.first(where: { display != nil && $0.displayID == display }) ?? screens.first(where: { $0.frame.contains(mouse) }) ?? screens.first else { return }
        let area = screen.visibleFrame
        // Over the dock of that display, also while it hides by itself.
        let dock = screen == screens.first ? DockController.shared.barHeight : SecondaryDocks.shared.barHeight(on: screen)
        let foot = DictationHUD.foot(of: screen.frame, visible: area, dock: dock)
        panel.setFrame(NSRect(x: (area.midX - size.width / 2).rounded(), y: (foot + 18).rounded(), width: size.width.rounded(.up), height: size.height.rounded(.up)), display: true)
        var writes = face == .typing
        if case .asking(_, .answer) = face { writes = true }
        // A panel that was key and may not be any more gives the keyboard back when it goes.
        if panel.isKeyWindow, !writes { panel.orderOut(nil) }
        panel.writes = writes
        if writes { panel.makeKeyAndOrderFront(nil) } else { panel.orderFrontRegardless() }
        Swoop.shared.boxMoved()
    }

    private func make() -> SwoopPanel {
        let made = SwoopPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 40), styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        Self.dress(made)
        made.setAccessibilityLabel("Swoop")
        let view = SwoopHostingView(rootView: SwoopBox(face: .hidden))
        made.contentView = view
        host = view
        panel = made
        return made
    }

    private static func dress(_ panel: NSPanel) {
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    /// Lets clicks through the box while Swoop clicks, so it can work under it.
    func aside<Value>(_ work: @MainActor () async -> Value) async -> Value {
        asides += 1
        panel?.ignoresMouseEvents = true
        Swoop.shared.boxMoved()
        try? await Task.sleep(for: .seconds(0.02))
        let result = await work()
        try? await Task.sleep(for: .seconds(0.05))
        asides -= 1
        if asides == 0 { panel?.ignoresMouseEvents = false }
        Swoop.shared.boxMoved()
        return result
    }

    /// Shows a ring where the next click lands, counted from the top left.
    func point(at place: CGPoint) {
        let size = NSSize(width: 54, height: 54)
        let panel = ring ?? {
            let made = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
            Self.dress(made)
            made.ignoresMouseEvents = true
            made.contentView = NSHostingView(rootView: SwoopRing())
            made.setAccessibilityElement(false)
            ring = made
            return made
        }()
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        panel.setFrameOrigin(NSPoint(x: place.x - size.width / 2, y: top - place.y - size.height / 2))
        panel.orderFrontRegardless()
        ringNumber += 1
        let mine = ringNumber
        after(0.9) {
            if self.ringNumber == mine { self.ring?.orderOut(nil) }
        }
    }
}

extension Swoop {
    /// The watch has to know which clicks are for the box.
    func boxMoved() { watch.box = SwoopStage.shared.box }
}

private struct SwoopRing: View {
    var body: some View {
        Circle()
            .strokeBorder(Film.ink, lineWidth: 2)
            .background(Circle().fill(Color.black.opacity(0.12)))
            .overlay(Circle().strokeBorder(Color.black.opacity(0.45), lineWidth: 1).padding(2))
            .padding(4)
            .accessibilityHidden(true)
    }
}

struct SwoopBox: View {
    let face: Swoop.Face
    @ObservedObject private var swoop = Swoop.shared
    @State private var text = ""
    @FocusState private var focused: Bool

    init(face: Swoop.Face) { self.face = face }

    var body: some View {
        switch face {
        case .hidden:
            Color.clear.frame(width: 1, height: 1)
        case .typing:
            pill {
                Image(systemName: "cursorarrow.motionlines").foregroundStyle(Film.secondary)
                line(swoop.working ? "Tell Swoop more" : "What should Swoop do?").frame(width: 330)
            }
        case .listening:
            pill {
                DictationLines(level: swoop.level, writing: false).frame(width: 46, height: 16)
                FilmLabel("Listening")
            }
        case .hearing:
            pill {
                DictationLines(level: 0, writing: true).frame(width: 46, height: 16)
                FilmLabel("Writing")
            }
        case .working(let step):
            pill {
                DictationLines(level: 0, writing: true).frame(width: 46, height: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(step)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Film.ink)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    // macOS keeps the keys from Perch while a password field has them, Esc as well.
                    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                        if swoop.working, FocusCheck.secureInput {
                            Text("Esc cannot stop it now. A click does.")
                                .font(.system(size: 10.5))
                                .foregroundStyle(Film.secondary)
                        }
                    }
                }
                .frame(width: 300, alignment: .leading)
                Button("Stop") { swoop.stop() }
                    .buttonStyle(FilmButtonStyle(kind: .secondary, height: 24))
            }
        case .asking(let words, let kind):
            card {
                Text(words)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Film.ink)
                    .lineLimit(10)
                    .fixedSize(horizontal: false, vertical: true)
                if kind == .answer {
                    HStack(spacing: 10) {
                        line("Your answer")
                            .padding(.horizontal, 10)
                            .frame(height: 28)
                            .background(Film.well, in: Film.shape(Film.Radius.m))
                            .overlay(Film.shape(Film.Radius.m).strokeBorder(Film.hairline, lineWidth: 1).allowsHitTesting(false))
                        Button("Answer") { send() }
                            .buttonStyle(FilmButtonStyle(kind: .primary, height: 28))
                    }
                } else {
                    HStack(spacing: 10) {
                        Spacer(minLength: 0)
                        Button("Don’t") { swoop.answer(.no) }
                            .buttonStyle(FilmButtonStyle(kind: .secondary, height: 28))
                        Button("Allow") { swoop.answer(.yes) }
                            .buttonStyle(FilmButtonStyle(kind: .primary, height: 28))
                    }
                }
            }
        case .over(let end, let note):
            card {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: Self.symbol(end))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Film.ink)
                    Text(note)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Film.ink)
                        .lineLimit(14)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { swoop.dismiss() }
        }
    }

    static func symbol(_ end: Swoop.End) -> String {
        switch end {
        case .done: return "checkmark"
        case .stopped: return "stop.fill"
        case .failed: return "exclamationmark.triangle"
        }
    }

    private func line(_ prompt: String) -> some View {
        TextField(prompt, text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 14))
            .foregroundStyle(Film.ink)
            .focused($focused)
            .onSubmit { send() }
            .task {
                // The panel is key a moment after the line is there.
                text = ""
                focused = true
                try? await Task.sleep(for: .seconds(0.08))
                focused = true
            }
    }

    private func send() {
        let words = text
        text = ""
        swoop.submit(words)
    }

    private func pill(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 12) { content() }
            .padding(.leading, 16)
            .padding(.trailing, 10)
            .frame(height: 42)
            .background(Capsule(style: .continuous).fill(Film.raised))
            .overlay(Capsule(style: .continuous).strokeBorder(Film.hairline, lineWidth: 1))
            .fixedSize()
            .environment(\.colorScheme, .dark)
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) { content() }
            .padding(14)
            .frame(width: 450, alignment: .leading)
            .filmPane()
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.colorScheme, .dark)
    }
}

// MARK: Settings

extension FeatureCatalog {
    static let swoop = FeatureGroup(id: "swoop", title: "Swoop", switches: [
        FeatureSwitch(
            id: "swoop", title: "Swoop", permissions: { [.accessibility, .screenRecording] },
            isOn: { Swoop.shared.enabled },
            set: {
                Swoop.shared.enabled = $0
                Swoop.shared.switched($0)
            }
        ),
    ])
}

struct SwoopPane: View {
    @ObservedObject private var swoop = Swoop.shared
    @ObservedObject private var prefs = SystemPrefs.shared
    @ObservedObject private var hotkeys = HotkeyCenter.shared
    @ObservedObject private var speech = SpeechModel.shared
    @State private var hasKey = KeyVault.has(Swoop.shared.model.service)
    @State private var draft = ""
    @State private var keyNote = ""

    private var service: AIService { swoop.model.service }

    private var leaving: String {
        let all = "One for each step while it works, with your request, the time and the name of the app and window in front, under your own key. The windows of password managers are left out. Everything else on that display is in them."
        return service == .deepseek ? all + " DeepSeek keeps what it is sent in China." : all
    }

    var body: some View {
        // Permissions are given outside Perch.
        TimelineView(.periodic(from: .now, by: 2)) { _ in
            SettingsForm {
                SettingsSection {
                    FeatureToggle("swoop")
                }
                if swoop.enabled || SystemPrefs.demo {
                    asking
                    model
                    SettingsSection("Safety") {
                        ToggleRow(title: "Ask before it sends, deletes or quits", caption: "It goes by the name of the button it is about to press and by the form around it, so a button without a name can get by. One yes to quitting an app holds for the rest of the request. Before it pays, it always asks.", isOn: $swoop.asks)
                        SettingsLabel(title: "Esc stops it", caption: "So does any click or key of your own. While a password field has the keyboard, macOS keeps keys from Perch, and only a click or Stop ends it. While it asks you something, Esc means no and nothing else stops it.")
                        SettingsLabel(title: "What it stays out of", caption: "Password fields, password managers, and the questions macOS asks about permissions.")
                    }
                    permissions
                }
                SettingsSection("What Leaves This Mac") {
                    SettingsLabel(title: "Pictures of your screen go to " + service.company, caption: leaving)
                    SettingsLabel(title: "Your voice stays here", caption: "Speech is written down on this Mac.")
                }
                if let last = swoop.last {
                    SettingsSection("Last Request") {
                        SettingsLabel(title: last.words, caption: last.note)
                    }
                }
            }
        }
        .onAppear { hasKey = KeyVault.has(service) }
    }

    private var asking: some View {
        SettingsSection("Asking") {
            SettingsRow("Write a request") {
                ShortcutRecorder(combo: swoop.combo) { swoop.setCombo($0) }
            }
            if hotkeys.blocked.contains("swoop") {
                SettingsStatus(text: "macOS uses this key for a shortcut of its own.", symbol: "exclamationmark.triangle")
            }
            ToggleRow(title: "Hold a key and speak", isOn: Binding(
                get: { swoop.talks },
                set: {
                    swoop.talks = $0
                    if $0, Dictation.microphoneUnasked { Dictation.requestMicrophone() }
                    swoop.apply()
                }
            ))
            if swoop.talks {
                PickerRow("Key", selection: Binding(
                    get: { swoop.talkKey },
                    set: {
                        swoop.talkKey = $0
                        swoop.apply()
                    }
                )) {
                    ForEach(RingTrigger.allCases) { Text($0.title).tag($0.rawValue) }
                }
                if prefs.dictation, prefs.dictationKey == swoop.talkKey {
                    SettingsStatus(text: "Dictation uses this key too.", symbol: "exclamationmark.triangle")
                }
                if prefs.windowRing, prefs.ringTrigger == swoop.talkKey {
                    SettingsStatus(text: "The window ring uses this key too.", symbol: "exclamationmark.triangle")
                }
                if speech.state != .ready {
                    SettingsRow("Speaking needs the speech model") {
                        Button("Open Dictation…") { AppDelegate.shared?.showSettings(pane: .dictation) }
                    }
                }
            }
        }
    }

    private var model: some View {
        SettingsSection("Model") {
            PickerRow("Ask", selection: Binding(
                get: { service },
                set: { chosen in
                    guard chosen != service, let first = SwoopModel.of(chosen).first else { return }
                    swoop.modelName = first.rawValue
                    // A key typed for the one is not saved for the other.
                    draft = ""
                    keyNote = ""
                    hasKey = KeyVault.has(chosen)
                }
            )) {
                ForEach(AIService.allCases) { Text($0.title).tag($0) }
            }
            PickerRow("Model", selection: Binding(get: { swoop.model.rawValue }, set: { swoop.modelName = $0 })) {
                ForEach(SwoopModel.of(service)) { Text($0.title).tag($0.rawValue) }
            }
            if hasKey {
                HStack(spacing: 8) {
                    SettingsStatus(text: "A key for " + service.title + " is in the Keychain", symbol: "key.fill")
                    Spacer(minLength: 8)
                    Button("Remove") {
                        let owner = service
                        // Another service may be chosen by the time it is gone.
                        Task { if await KeyVault.remove(owner), owner == service { hasKey = false } }
                    }
                }
            } else {
                HStack(spacing: 8) {
                    SecureField(service.title + " API key", text: $draft)
                        .textFieldStyle(PaneFieldStyle())
                        .multilineTextAlignment(.leading)
                        .onSubmit(saveKey)
                    Button("Save", action: saveKey)
                        .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Button("Get a key from " + service.company + "…") {
                    if let url = URL(string: service.keyPage) { NSWorkspace.shared.open(url) }
                }
                .buttonStyle(FilmButtonStyle(kind: .quiet, height: 22))
                if service == .openai {
                    SettingsLabel(title: "A ChatGPT plan does not include this", caption: "The key needs credit of its own at OpenAI.")
                }
            }
            if !keyNote.isEmpty { SettingsStatus(text: keyNote, symbol: "exclamationmark.triangle") }
        }
    }

    private var permissions: some View {
        SettingsSection("Permissions") {
            PermissionRow(title: "Screen Recording", state: CGPreflightScreenCaptureAccess() ? .allowed : .missing, actionTitle: "Allow…", action: { PreviewController.shared.requestScreenAccess() },
                          secondTitle: "Restart Perch", secondAction: { AppDelegate.shared?.relaunch() })
            PermissionRow(title: "Accessibility", state: AX.trusted ? .allowed : .missing, actionTitle: "Allow…", action: { AX.prompt() })
            if swoop.talks {
                PermissionRow(title: "Microphone", state: Dictation.microphoneAllowed ? .allowed : .missing, status: Dictation.microphoneUnasked ? "Not asked yet" : nil,
                              actionTitle: Dictation.microphoneUnasked ? "Allow…" : "Open Settings…",
                              action: { Dictation.microphoneUnasked ? Dictation.requestMicrophone() : Dictation.openMicrophoneSettings() })
            }
        }
    }

    private func saveKey() {
        let typed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        let saved = KeyVault.save(typed, for: service)
        // A key that was pasted in does not stay on the clipboard.
        if saved, NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) == typed {
            NSPasteboard.general.clearContents()
            ClipboardService.shared.noteOwnCopy()
        }
        // The field is emptied either way: the key does not stay in the window.
        draft = ""
        keyNote = saved ? "" : "The Keychain did not take the key."
        hasKey = KeyVault.has(service)
    }
}
