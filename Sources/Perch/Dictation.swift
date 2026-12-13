import AVFoundation
import AppKit
import ApplicationServices
import Carbon.HIToolbox
import CryptoKit
import SwiftUI

// Dictation: hold a key, speak, let go, and what was said is typed where the cursor is.
//
// The speech model, Parakeet Ultra, is not part of Perch's download. Settings › Dictation fetches
// it when someone asks for it, from the parakeet-ultra-1 release of
// github.com/sussyswimmer/perch-models, checks its SHA-256 and unpacks it in Application Support.
// Perch Listen, a helper in Contents/Helpers built from Listen/ by Scripts/listen.sh, runs the
// model on this Mac. Perch records while the key is held, hands the helper the take, and types
// the text that comes back. No sound leaves the Mac, and no take is kept.

// MARK: Model files

/// Where the model comes from and where it goes. Plain values, so any thread can read them.
enum SpeechModelFiles {
    static let name = "parakeet-ultra-1"
    static let release = URL(string: "https://github.com/sussyswimmer/perch-models/releases/download/parakeet-ultra-1/parakeet-ultra-1.zip")!
    /// Set by --speech-fetch --zip, to install from a file instead of GitHub.
    nonisolated(unsafe) static var downloadOverride: URL?
    static var download: URL { downloadOverride ?? release }
    static let sha256 = "1e340738ad600a7460ba74279311863674d18479bb70e0ecdc17539eb3dafb6d"
    static let downloadBytes: Int64 = 555_020_915
    /// What the model takes on disk once unpacked.
    static let installedBytes: Int64 = 632_322_114
    /// The parts FluidAudio loads for Parakeet Ultra.
    static let parts = ["Preprocessor.mlmodelc", "Encoder.mlmodelc", "Decoder.mlmodelc", "JointDecisionv3.mlmodelc", "parakeet_vocab.json"]

    /// Set by --speech-fetch, so a check run never touches the real folder.
    nonisolated(unsafe) static var folderOverride: URL?

    /// Perch's folder in Application Support, as LayoutStore.directory names it, read from any thread.
    static var folder: URL {
        if let folderOverride { return folderOverride }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support")
        return base.appendingPathComponent("Perch", isDirectory: true).appendingPathComponent("Speech", isDirectory: true)
    }
    static var models: URL { folder.appendingPathComponent(name, isDirectory: true) }
    /// Written last, so a folder without it is an unpacking that did not finish.
    static var mark: URL { models.appendingPathComponent(".complete") }

    static var installed: Bool {
        let files = FileManager.default
        return files.fileExists(atPath: mark.path) && parts.allSatisfy { files.fileExists(atPath: models.appendingPathComponent($0).path) }
    }

    static var freeSpace: Int64? {
        let probe = FileManager.default.homeDirectoryForCurrentUser
        return (try? probe.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage
    }

    /// Checks the archive and unpacks it in place of any model already there. Nil when it went
    /// well, or what went wrong.
    static func install(zip: URL) -> String? {
        guard let digest = sha256(of: zip) else { return "The download could not be read." }
        guard digest == sha256 else { return "The download is not the model Perch expects, so it was thrown away." }
        let files = FileManager.default
        let staging = folder.appendingPathComponent(".unpack-" + UUID().uuidString, isDirectory: true)
        defer { try? files.removeItem(at: staging) }
        do {
            try files.createDirectory(at: staging, withIntermediateDirectories: true)
        } catch {
            return "Perch could not make a folder for the model. " + error.localizedDescription
        }
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-x", "-k", zip.path, staging.path]
        ditto.standardOutput = FileHandle.nullDevice
        ditto.standardError = FileHandle.nullDevice
        do {
            try ditto.run()
            ditto.waitUntilExit()
        } catch {
            return "The model could not be unpacked. " + error.localizedDescription
        }
        let unpacked = staging.appendingPathComponent(name, isDirectory: true)
        guard ditto.terminationStatus == 0, parts.allSatisfy({ files.fileExists(atPath: unpacked.appendingPathComponent($0).path) }) else {
            return "The model could not be unpacked."
        }
        // The old model stays until the new one is in place, and comes back when it is not.
        let old = folder.appendingPathComponent(".old-" + UUID().uuidString, isDirectory: true)
        do {
            if files.fileExists(atPath: models.path) { try files.moveItem(at: models, to: old) }
        } catch {
            return "The model could not be put in place. " + error.localizedDescription
        }
        do {
            try files.moveItem(at: unpacked, to: models)
            try Data().write(to: mark)
        } catch {
            try? files.removeItem(at: models)
            if files.fileExists(atPath: old.path) { try? files.moveItem(at: old, to: models) }
            return "The model could not be put in place. " + error.localizedDescription
        }
        try? files.removeItem(at: old)
        return nil
    }

    private static func sha256(of file: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk: Data?
            do {
                chunk = try handle.read(upToCount: 8 << 20)
            } catch {
                return nil
            }
            // Nil or empty is the end of the file.
            guard let chunk, !chunk.isEmpty else { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: Model

/// The speech model on disk: missing, on its way, or ready.
@MainActor
final class SpeechModel: ObservableObject {
    static let shared = SpeechModel()

    enum State: Equatable {
        case missing
        case downloading(Double)
        case checking
        case preparing
        case ready
        case failed(String)
    }

    @Published private(set) var state: State
    private var transfer: UpdateDownload?

    private init() {
        state = SpeechModelFiles.installed ? .ready : .missing
    }

    var busy: Bool {
        switch state {
        case .downloading, .checking, .preparing: return true
        default: return false
        }
    }

    /// Downloads, checks and unpacks the model, then loads it once so the first dictation is quick.
    func fetch() {
        guard !busy else { return }
        let needed = SpeechModelFiles.downloadBytes + SpeechModelFiles.installedBytes + 200_000_000
        if let free = SpeechModelFiles.freeSpace, free < needed {
            state = .failed("The model needs " + Self.size(needed) + " free while it unpacks. This Mac has " + Self.size(free) + ".")
            return
        }
        state = .downloading(0)
        let zip = FileManager.default.temporaryDirectory.appendingPathComponent("perch-" + SpeechModelFiles.name + "-" + UUID().uuidString + ".zip")
        let steps = ProgressSteps()
        let transfer = UpdateDownload(url: SpeechModelFiles.download, to: zip, limit: SpeechModelFiles.downloadBytes + 1_000_000) { written, total in
            let share = Double(written) / Double(max(total, SpeechModelFiles.downloadBytes))
            guard steps.advance(to: Int(share * 200)) else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { SpeechModel.shared.progress(min(share, 1)) }
            }
        }
        self.transfer = transfer
        Task {
            let result: Result<URL, UpdateProblem>
            if SpeechModelFiles.download.isFileURL {
                // A check run with --zip: the archive is already on this Mac.
                do {
                    try FileManager.default.copyItem(at: SpeechModelFiles.download, to: zip)
                    result = .success(zip)
                } catch {
                    result = .failure(UpdateProblem(error.localizedDescription))
                }
            } else {
                result = await transfer.run()
            }
            self.transfer = nil
            switch result {
            case .failure(let problem):
                state = problem.cancelled ? .missing : .failed(problem.text)
            case .success(let file):
                state = .checking
                let problem = await Task.detached(priority: .userInitiated) { SpeechModelFiles.install(zip: file) }.value
                try? FileManager.default.removeItem(at: file)
                if let problem {
                    state = .failed(problem)
                    return
                }
                state = .preparing
                // The first load compiles the model for this Mac's Neural Engine, which takes a while once.
                let answer = await ListenProcess.shared.load(SpeechModelFiles.models)
                state = answer.ok || !ListenProcess.shared.available ? .ready : .failed("The model is on this Mac but did not load. " + (answer.error ?? ""))
            }
        }
    }

    func cancel() {
        transfer?.cancel()
    }

    func remove() {
        guard !busy else { return }
        ListenProcess.shared.stop()
        try? FileManager.default.removeItem(at: SpeechModelFiles.models)
        state = .missing
    }

    private func progress(_ share: Double) {
        if case .downloading = state { state = .downloading(share) }
    }

    static func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

/// Lets a progress report through only when it moved a step, so the window is not redrawn for
/// every few kilobytes.
private final class ProgressSteps: @unchecked Sendable {
    private let lock = NSLock()
    private var last = -1

    func advance(to step: Int) -> Bool {
        lock.withLock {
            guard step != last else { return false }
            last = step
            return true
        }
    }
}

// MARK: Helper

/// Perch Listen, run as a child process: one JSON request per line in, one answer per line out.
/// It starts when it is first needed and quits after ten minutes with nothing to do, which gives
/// the model's memory back.
final class ListenProcess: @unchecked Sendable {
    static let shared = ListenProcess()
    static var helper: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/PerchListen") }

    struct Answer: Decodable {
        let id: Int
        let ok: Bool
        var text: String?
        var error: String?
        var ms: Int?

        static func failure(_ text: String) -> Answer { Answer(id: 0, ok: false, error: text) }
    }

    private let lock = NSLock()
    private var process: Process?
    private var input: FileHandle?
    private var pending = Data()
    private struct Waiter {
        let child: ObjectIdentifier
        let continuation: CheckedContinuation<Answer, Never>
    }

    private var waiting: [Int: Waiter] = [:]
    private var counter = 0
    private var loaded: URL?
    /// Counts up at each request, so a rest timer set before it does nothing.
    private var restToken = 0
    private let rest: TimeInterval = 600

    private init() {
        // A write to a helper that has just quit must fail, not end Perch.
        signal(SIGPIPE, SIG_IGN)
    }

    var available: Bool { FileManager.default.isExecutableFile(atPath: Self.helper.path) }

    /// Loads the model in the helper, starting the helper first when it is not running.
    func load(_ models: URL) async -> Answer {
        if lock.withLock({ loaded == models && process?.isRunning == true }) { return Answer(id: 0, ok: true) }
        let answer = await send(["op": "load", "models": models.path], timeout: 240)
        if answer.ok { lock.withLock { loaded = models } }
        return answer
    }

    func text(_ audio: URL, models: URL) async -> Answer {
        let ready = await load(models)
        guard ready.ok else { return ready }
        return await send(["op": "text", "audio": audio.path], timeout: 90)
    }

    /// Ends the helper. A request still waiting on it is answered that it stopped.
    func stop() {
        let (child, left) = lock.withLock { stopLocked() }
        child?.terminate()
        for continuation in left { continuation.resume(returning: .failure("Perch Listen stopped.")) }
    }

    /// Under the lock.
    private func stopLocked() -> (Process?, [CheckedContinuation<Answer, Never>]) {
        let running = process
        try? input?.close()
        process = nil
        input = nil
        loaded = nil
        restToken += 1
        let left = waiting.values.map(\.continuation)
        waiting = [:]
        return (running, left)
    }

    private func send(_ fields: [String: String], timeout: TimeInterval) async -> Answer {
        guard available else { return .failure("Perch Listen is missing from this copy of Perch.") }
        return await withCheckedContinuation { continuation in
            lock.lock()
            if let problem = startIfNeeded() {
                lock.unlock()
                continuation.resume(returning: .failure(problem))
                return
            }
            guard let child = process else {
                lock.unlock()
                continuation.resume(returning: .failure("Perch Listen did not start."))
                return
            }
            counter += 1
            let id = counter
            var body: [String: Any] = ["id": id]
            for (key, value) in fields { body[key] = value }
            waiting[id] = Waiter(child: ObjectIdentifier(child), continuation: continuation)
            // A rest timer set before this request does nothing now.
            restToken += 1
            let handle = input
            lock.unlock()
            var line = (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
            line.append(0x0A)
            do {
                guard let handle else { throw CocoaError(.fileWriteUnknown) }
                try handle.write(contentsOf: line)
            } catch {
                finish(id, .failure("Perch Listen could not be reached."))
                return
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [weak self] in
                // A helper that does not answer is stuck: it goes, and the next request starts a new one.
                guard let self, self.finish(id, .failure("Perch Listen did not answer in time.")) else { return }
                self.stop()
            }
        }
    }

    /// Under the lock. Nil when the helper runs, or why it does not.
    private func startIfNeeded() -> String? {
        if let process, process.isRunning { return nil }
        let child = Process()
        child.executableURL = Self.helper
        let feed = Pipe()
        let answers = Pipe()
        child.standardInput = feed
        child.standardOutput = answers
        child.standardError = FileHandle.nullDevice
        answers.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            self?.received(data)
        }
        child.terminationHandler = { [weak self] ended in self?.ended(ended) }
        do {
            try child.run()
        } catch {
            return "Perch Listen did not start. " + error.localizedDescription
        }
        process = child
        input = feed.fileHandleForWriting
        loaded = nil
        pending = Data()
        return nil
    }

    private func received(_ data: Data) {
        var answers: [Answer] = []
        lock.withLock {
            pending.append(data)
            while let end = pending.firstIndex(of: 0x0A) {
                let line = pending[pending.startIndex..<end]
                pending.removeSubrange(pending.startIndex...end)
                if let answer = try? JSONDecoder().decode(Answer.self, from: Data(line)) { answers.append(answer) }
            }
        }
        for answer in answers { finish(answer.id, answer) }
    }

    /// True when the request was still waiting.
    @discardableResult
    private func finish(_ id: Int, _ answer: Answer) -> Bool {
        let continuation: CheckedContinuation<Answer, Never>? = lock.withLock {
            let found = waiting.removeValue(forKey: id)
            if found != nil, waiting.isEmpty, process != nil { scheduleRest() }
            return found?.continuation
        }
        continuation?.resume(returning: answer)
        return continuation != nil
    }

    /// A helper quit. Only the requests sent to that helper fail; a newer helper keeps its own.
    private func ended(_ child: Process) {
        let owner = ObjectIdentifier(child)
        let mine: [CheckedContinuation<Answer, Never>] = lock.withLock {
            if process === child {
                process = nil
                input = nil
                loaded = nil
            }
            let ids = waiting.filter { $0.value.child == owner }.map(\.key)
            return ids.compactMap { waiting.removeValue(forKey: $0)?.continuation }
        }
        for continuation in mine { continuation.resume(returning: .failure("Perch Listen stopped.")) }
    }

    /// Under the lock.
    private func scheduleRest() {
        restToken += 1
        let token = restToken
        DispatchQueue.global().asyncAfter(deadline: .now() + rest) { [weak self] in self?.restIfIdle(token) }
    }

    /// The helper has had nothing to do for a while: it goes, and its memory with it. A request
    /// sent since the timer was set keeps it.
    private func restIfIdle(_ token: Int) {
        let child: Process? = lock.withLock {
            guard token == restToken, waiting.isEmpty else { return nil }
            return stopLocked().0
        }
        child?.terminate()
    }
}

// MARK: Recorder

/// The microphone while the key is held: 16 kHz mono samples, and how loud the last moment was.
final class DictationRecorder: @unchecked Sendable {
    static let rate: Double = 16_000
    /// Ten minutes; what is said after that is not kept.
    private static let longest = 16_000 * 60 * 10

    private let lock = NSLock()
    private var engine: AVAudioEngine?
    private var observer: NSObjectProtocol?
    private var samples: [Float] = []
    /// On the main thread: the microphone changed under a take (AirPods in or out), and the
    /// engine hears nothing more.
    var changed: (@MainActor () -> Void)?
    private var level: Float = 0

    static var format: AVAudioFormat? {
        AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false)
    }

    func start() throws {
        stop()
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let source = input.outputFormat(forBus: 0)
        guard source.sampleRate > 0, source.channelCount > 0 else { throw DictationProblem("No microphone is connected.") }
        guard let target = Self.format, let converter = AVAudioConverter(from: source, to: target) else {
            throw DictationProblem("The microphone's sound could not be read.")
        }
        lock.withLock {
            samples = []
            samples.reserveCapacity(16_000 * 30)
            level = 0
        }
        input.installTap(onBus: 0, bufferSize: 2048, format: source) { [weak self] buffer, _ in
            self?.take(buffer, converter: converter, target: target)
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw DictationProblem("The microphone did not start. " + error.localizedDescription)
        }
        let observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.changed?() }
        }
        lock.withLock {
            self.engine = engine
            self.observer = observer
        }
    }

    var loudness: Float { lock.withLock { level } }

    /// Stops the microphone and hands over what it heard.
    @discardableResult
    func stop() -> [Float] {
        let (engine, taken, observer): (AVAudioEngine?, [Float], NSObjectProtocol?) = lock.withLock {
            let pair = (self.engine, samples, self.observer)
            self.engine = nil
            self.observer = nil
            samples = []
            level = 0
            return pair
        }
        if let observer { NotificationCenter.default.removeObserver(observer) }
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        return taken
    }

    private func take(_ buffer: AVAudioPCMBuffer, converter: AVAudioConverter, target: AVAudioFormat) {
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * target.sampleRate / buffer.format.sampleRate) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
        var given = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if given {
                status.pointee = .noDataNow
                return nil
            }
            given = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, let channel = out.floatChannelData?[0] else { return }
        let count = Int(out.frameLength)
        var sum: Float = 0
        for index in 0..<count { sum += channel[index] * channel[index] }
        let rms = count > 0 ? (sum / Float(count)).squareRoot() : 0
        lock.withLock {
            if samples.count < Self.longest { samples.append(contentsOf: UnsafeBufferPointer(start: channel, count: count)) }
            level = rms
        }
    }

    /// An audio file as the samples the model hears, for --dictation-check.
    static func samples(of url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        guard let target = format, let converter = AVAudioConverter(from: file.processingFormat, to: target),
              let whole = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else {
            throw DictationProblem("The file could not be read.")
        }
        try file.read(into: whole)
        let capacity = AVAudioFrameCount(Double(whole.frameLength) * rate / file.processingFormat.sampleRate) + 1024
        guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { throw DictationProblem("The file could not be read.") }
        var given = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if given {
                status.pointee = .endOfStream
                return nil
            }
            given = true
            status.pointee = .haveData
            return whole
        }
        if let error { throw error }
        guard let channel = out.floatChannelData?[0] else { return [] }
        return Array(UnsafeBufferPointer(start: channel, count: Int(out.frameLength)))
    }
}

struct DictationProblem: Error, LocalizedError {
    let text: String
    init(_ text: String) { self.text = text }
    var errorDescription: String? { text }
}

// MARK: Keys

/// What the key tap knows, on its own thread: whether the key is down, and whether anything was
/// pressed with it. A key or a click while it is held makes it a shortcut, not dictation.
final class DictationKeys: @unchecked Sendable {
    private let lock = NSLock()
    private var chosen: RingTrigger = .rightCommand
    private var wasDown = false
    private var holding = false
    private var interrupted = false

    var trigger: RingTrigger {
        get { lock.withLock { chosen } }
        set { lock.withLock { chosen = newValue } }
    }

    /// On the tap's thread. Never keeps an event from the app in front.
    func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if Synthetic.isOurs(event) { return false }
        lock.lock()
        defer { lock.unlock() }
        switch type {
        case .flagsChanged:
            let flags = event.flags
            let down = chosen.down(flags)
            defer { wasDown = down }
            if down, !wasDown, !holding {
                holding = true
                interrupted = !chosen.clean(flags)
                if !interrupted { send { $0.pressed() } }
            } else if down, holding, !interrupted, !chosen.clean(flags) {
                interrupted = true
                send { $0.cancel() }
            } else if !down, holding {
                holding = false
                let finished = !interrupted
                interrupted = false
                if finished { send { $0.released() } }
            }
        case .keyDown, .leftMouseDown, .rightMouseDown:
            if holding, !interrupted {
                interrupted = true
                send { $0.cancel() }
            }
        default:
            break
        }
        return false
    }

    /// Keys went by unseen: only a new press starts a take.
    func reset() {
        lock.withLock {
            holding = false
            interrupted = false
            wasDown = chosen.down(CGEventSource.flagsState(.combinedSessionState))
        }
        send { $0.cancel() }
    }

    private func send(_ work: @escaping @MainActor (Dictation) -> Void) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated { work(Dictation.shared) }
        }
    }
}

// MARK: Dictation

@MainActor
final class Dictation: ObservableObject {
    static let shared = Dictation()

    enum Phase: Equatable { case idle, listening, writing }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var level: Double = 0

    private let recorder = DictationRecorder()
    private let keys = DictationKeys()
    private let slot = KeyTapSlot()
    private var pressedAt: Date?
    private var take = 0
    private var meter: Timer?

    private init() {
        recorder.changed = { [weak self] in self?.deviceChanged() }
        // The screen locks or another user takes over: a key let go then is never seen.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Dictation.shared.away() }
        }
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Dictation.shared.away() }
        }
    }

    private func away() {
        guard phase == .listening else { return }
        keys.reset()
        cancel()
    }

    /// The microphone changed under the take, so the rest of it would be silence.
    private func deviceChanged() {
        guard phase == .listening else { return }
        cancel()
        NoticeCenter.shared.post(.info(symbol: "mic.slash", title: "Dictation", detail: "The microphone changed. Hold the key again"), hold: 3)
    }

    var trigger: RingTrigger { RingTrigger(rawValue: SystemPrefs.shared.dictationKey) ?? .rightCommand }

    static var microphone: AVAuthorizationStatus { AVCaptureDevice.authorizationStatus(for: .audio) }
    static var microphoneAllowed: Bool { microphone == .authorized }
    static var microphoneUnasked: Bool { microphone == .notDetermined }

    static func requestMicrophone() {
        AVCaptureDevice.requestAccess(for: .audio) { _ in }
    }

    /// Starts or stops listening for the key, after the switch and the permission.
    func apply() {
        let wanted = SystemPrefs.shared.dictation && AX.trusted
        keys.trigger = trigger
        let keys = self.keys
        slot.apply(wanted: wanted, events: [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown], name: "perch.dictation",
                   handle: { type, event in keys.handle(type, event) }, reset: { keys.reset() })
        if !wanted, phase == .listening { cancel() }
        if !SystemPrefs.shared.dictation { ListenProcess.shared.stop() }
    }

    /// The switch moved.
    func switched(_ on: Bool) {
        if on {
            // The window ring's key would open the ring too: dictation takes a free key.
            let prefs = SystemPrefs.shared
            if prefs.windowRing, prefs.ringTrigger == prefs.dictationKey,
               let free = [RingTrigger.rightCommand, .rightOption, .rightControl, .function].first(where: { $0.rawValue != prefs.ringTrigger }) {
                prefs.dictationKey = free.rawValue
            }
            PermissionAsk.accessibility("Dictation listens for its key while you work in other apps and types what you said into them, and macOS allows that only with Accessibility.")
            if Self.microphone == .notDetermined { AVCaptureDevice.requestAccess(for: .audio) { _ in } }
            if SpeechModel.shared.state == .missing { MenuPanel.shared.openSettings(.dictation) }
        }
        apply()
    }

    fileprivate func pressed() {
        guard SystemPrefs.shared.dictation, phase == .idle else { return }
        pressedAt = Date()
        take += 1
        guard SpeechModel.shared.state == .ready, Self.microphone == .authorized else { return }
        do {
            try recorder.start()
        } catch {
            NoticeCenter.shared.post(.info(symbol: "mic.slash", title: "Dictation", detail: error.localizedDescription), hold: 4)
            return
        }
        phase = .listening
        startMeter()
        // The model loads while you speak.
        let models = SpeechModelFiles.models
        Task.detached(priority: .userInitiated) { _ = await ListenProcess.shared.load(models) }
        // A tap of the key shows nothing.
        let current = take
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, self.take == current, self.phase == .listening else { return }
            DictationHUD.shared.show()
        }
    }

    fileprivate func released() {
        guard let start = pressedAt else { return }
        pressedAt = nil
        let held = Date().timeIntervalSince(start)
        guard phase == .listening else {
            // Nothing was recorded. A tap passes; a hold says why.
            if held >= 0.3, SystemPrefs.shared.dictation, phase == .idle { explain() }
            return
        }
        let samples = recorder.stop()
        stopMeter()
        guard held >= 0.3, samples.count >= 4_800 else {
            phase = .idle
            DictationHUD.shared.hide()
            return
        }
        phase = .writing
        let models = SpeechModelFiles.models
        Task {
            let answer = await Self.transcribe(samples, models: models)
            phase = .idle
            DictationHUD.shared.hide()
            // Switched off, or Accessibility taken away, while the words were written: nothing is typed.
            guard SystemPrefs.shared.dictation, AX.trusted else { return }
            guard answer.ok else {
                NoticeCenter.shared.post(.info(symbol: "exclamationmark.triangle", title: "Dictation", detail: answer.error ?? "The words could not be written."), hold: 4)
                return
            }
            let words = answer.text ?? ""
            guard !words.isEmpty else {
                NoticeCenter.shared.post(.info(symbol: "waveform", title: "Dictation", detail: "No words were heard"), hold: 2.5)
                return
            }
            insert(words)
        }
    }

    fileprivate func cancel() {
        pressedAt = nil
        guard phase == .listening else { return }
        recorder.stop()
        stopMeter()
        phase = .idle
        DictationHUD.shared.hide()
    }

    /// The take as a file for the helper, the helper's answer, and the file gone again.
    nonisolated static func transcribe(_ samples: [Float], models: URL) async -> ListenProcess.Answer {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("perch-dictation-" + UUID().uuidString + ".f32")
        defer { try? FileManager.default.removeItem(at: file) }
        let data = samples.withUnsafeBufferPointer { Data(buffer: $0) }
        do {
            try data.write(to: file, options: .atomic)
        } catch {
            return .failure("The recording could not be saved for a moment. " + error.localizedDescription)
        }
        return await ListenProcess.shared.text(file, models: models)
    }

    private func insert(_ words: String) {
        let text = Self.needsSpace(before: words) ? " " + words : words
        let key = KeyNames.code(for: "v").map { CGKeyCode($0) } ?? CGKeyCode(kVK_ANSI_V)
        DispatchQueue.global(qos: .userInteractive).async {
            SnippetExpander.insert(text, key: key, source: Synthetic.source())
        }
    }

    /// True when the character before the cursor is a letter, a digit or a mark, so the words
    /// need a space in front. Asked through Accessibility; an app that does not say gets none.
    private static func needsSpace(before words: String) -> Bool {
        guard let first = words.unicodeScalars.first, !CharacterSet.punctuationCharacters.contains(first) else { return false }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.25)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return false }
        let field = focused as! AXUIElement
        var rangeValue: CFTypeRef?
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success,
              let rangeValue, CFGetTypeID(rangeValue) == AXValueGetTypeID(),
              AXUIElementCopyAttributeValue(field, kAXValueAttribute as CFString, &value) == .success,
              let string = value as? String else { return false }
        var range = CFRange()
        guard AXValueGetValue(rangeValue as! AXValue, .cfRange, &range), range.location > 0 else { return false }
        let text = string as NSString
        guard range.location <= text.length, let before = Unicode.Scalar(text.character(at: range.location - 1)) else { return false }
        return !CharacterSet.whitespacesAndNewlines.contains(before) && !"([{\"'“‘/-".unicodeScalars.contains(before)
    }

    /// A hold that recorded nothing, and why.
    private func explain() {
        switch SpeechModel.shared.state {
        case .ready:
            break
        case .downloading, .checking, .preparing:
            NoticeCenter.shared.post(.info(symbol: "arrow.down.circle", title: "Dictation", detail: "The speech model is still on its way"), hold: 3)
            return
        case .missing, .failed:
            NoticeCenter.shared.post(.info(symbol: "arrow.down.circle", title: "Dictation needs its speech model", detail: "Download it in Settings, Dictation"), hold: 4)
            MenuPanel.shared.openSettings(.dictation)
            return
        }
        switch Self.microphone {
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
        case .authorized:
            break
        default:
            NoticeCenter.shared.post(.info(symbol: "mic.slash", title: "Perch may not use the microphone", detail: "Allow it in System Settings, Privacy & Security, Microphone"), hold: 5)
            Self.openMicrophoneSettings()
        }
    }

    static func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") { NSWorkspace.shared.open(url) }
    }

    /// For --dictation-shot: the badge as it looks while you speak, or while the words are written.
    func pose(_ phase: Phase, level: Double) {
        self.phase = phase
        self.level = level
    }

    private func startMeter() {
        meter?.invalidate()
        level = 0
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { _ in
            MainActor.assumeIsolated {
                let shared = Dictation.shared
                let heard = min(1, Double(shared.recorder.loudness).squareRoot() * 2.2)
                shared.level = shared.level * 0.6 + heard * 0.4
                // Ten minutes is the longest take: the microphone goes off and the words are written,
                // also when the key was let go unseen.
                if let start = shared.pressedAt, shared.phase == .listening, Date().timeIntervalSince(start) > 600 {
                    shared.keys.reset()
                    shared.released()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        meter = timer
    }

    private func stopMeter() {
        meter?.invalidate()
        meter = nil
        level = 0
    }
}

// MARK: Badge

/// The small panel above the dock while you speak: lines that move with your voice, then a pulse
/// that runs along them while the words are written.
@MainActor
final class DictationHUD {
    static let shared = DictationHUD()
    private var panel: NSPanel?
    private var shown = 0
    private let size = NSSize(width: 168, height: 38)

    func show() {
        let panel = self.panel ?? make()
        self.panel = panel
        shown += 1
        place(panel)
        if !panel.isVisible { panel.alphaValue = 0 }
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            panel.animator().alphaValue = 1
        }
    }

    func hide() {
        guard let panel, panel.isVisible else { return }
        let current = shown
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.16
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.shown == current else { return }
                panel.orderOut(nil)
            }
        })
    }

    private func make() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: DictationBadge())
        panel.setAccessibilityLabel("Dictation")
        return panel
    }

    /// Bottom middle of the display with the pointer, clear of the dock.
    private func place(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let area = screen.visibleFrame
        let dock = screen == NSScreen.screens.first ? DockController.shared.reservedHeight : 0
        let origin = NSPoint(x: (area.midX - size.width / 2).rounded(), y: (area.minY + dock + 18).rounded())
        panel.setFrame(NSRect(origin: origin, size: size), display: false)
    }
}

struct DictationBadge: View {
    @ObservedObject private var dictation = Dictation.shared

    var body: some View {
        HStack(spacing: 12) {
            DictationLines(level: dictation.level, writing: dictation.phase == .writing, paused: dictation.phase == .idle)
                .frame(width: 58, height: 16)
            FilmLabel(dictation.phase == .writing ? "Writing" : "Listening")
                .frame(width: 70, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Film.raised, in: Film.shape(Film.Radius.l))
        .overlay(Film.shape(Film.Radius.l).strokeBorder(Film.hairline, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(dictation.phase == .writing ? "Writing what you said" : "Listening")
    }
}

/// Thin upright lines: they follow the voice while it is heard, and a pulse runs along them while
/// the words are written.
struct DictationLines: View {
    let level: Double
    let writing: Bool
    var paused = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { time in
            let t = time.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                let count = 11
                let step = size.width / CGFloat(count)
                for index in 0..<count {
                    let i = Double(index)
                    let height: Double
                    if writing {
                        let place = (t * 12).truncatingRemainder(dividingBy: Double(count + 6)) - 3
                        let distance = i - place
                        height = 0.18 + 0.7 * exp(-distance * distance / 2.5)
                    } else {
                        let shape = 0.4 + 0.6 * sin((i + 0.5) / Double(count) * .pi)
                        let wobble = 0.72 + 0.28 * sin(t * 9 + i * 1.7)
                        height = max(0.14, level * shape * wobble)
                    }
                    let h = max(2, size.height * CGFloat(min(height, 1)))
                    let x = step * (CGFloat(index) + 0.5)
                    let rect = CGRect(x: x - 0.75, y: (size.height - h) / 2, width: 1.5, height: h)
                    context.fill(Path(roundedRect: rect, cornerRadius: 0.75), with: .color(Film.ink))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Settings

extension FeatureCatalog {
    static let dictation = FeatureGroup(id: "dictation", title: "Dictation", switches: [
        FeatureSwitch(
            id: "dictation", title: "Dictation",
            isOn: { SystemPrefs.shared.dictation },
            set: {
                SystemPrefs.shared.dictation = $0
                Dictation.shared.switched($0)
            }
        ),
    ])
}

struct DictationPane: View {
    @ObservedObject private var prefs = SystemPrefs.shared
    @ObservedObject private var model = SpeechModel.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 2)) { _ in
            SettingsForm {
                SettingsSection {
                    FeatureToggle("dictation")
                }
                SettingsSection("Speech Model") {
                    if !ListenProcess.shared.available {
                        SettingsStatus(text: "Perch Listen is missing from this copy of Perch.", symbol: "exclamationmark.triangle")
                    }
                    modelRows
                }
                if prefs.dictation || SystemPrefs.demo {
                    SettingsSection("Key") {
                        PickerRow("Hold to speak", selection: Binding(
                            get: { prefs.dictationKey },
                            set: {
                                prefs.dictationKey = $0
                                Dictation.shared.apply()
                            }
                        )) {
                            ForEach(RingTrigger.allCases) { Text($0.title).tag($0.rawValue) }
                        }
                        if prefs.windowRing, prefs.ringTrigger == prefs.dictationKey {
                            SettingsStatus(text: "The window ring uses this key too.", symbol: "exclamationmark.triangle")
                        }
                    }
                    SettingsSection("Permissions") {
                        PermissionRow(
                            title: "Microphone",
                            state: Dictation.microphoneAllowed ? .allowed : .missing,
                            status: Dictation.microphoneUnasked ? "Not asked yet" : nil,
                            actionTitle: Dictation.microphoneUnasked ? "Allow…" : "Open Settings…",
                            action: {
                                if Dictation.microphoneUnasked {
                                    Dictation.requestMicrophone()
                                } else {
                                    Dictation.openMicrophoneSettings()
                                }
                            }
                        )
                        PermissionRow(title: "Accessibility", state: AX.trusted ? .allowed : .missing, actionTitle: "Allow…", action: { AX.prompt() })
                    }
                }
                SettingsSection("Credits") {
                    credit("Parakeet TDT 0.6B v3", "NVIDIA · CC BY 4.0", "https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3")
                    credit("Parakeet Ultra", "moondream · CC BY 4.0", "https://huggingface.co/moondream/parakeet-ultra")
                    credit("Core ML conversion", "FluidInference · CC BY 4.0", "https://huggingface.co/FluidInference/parakeet-ultra-coreml")
                    SettingsRow("FluidAudio") {
                        Text("Apache 2.0").foregroundStyle(Film.secondary).lineLimit(1)
                        Button("License") {
                            if let url = Bundle.main.url(forResource: "FluidAudio", withExtension: "txt", subdirectory: "Licenses") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var modelRows: some View {
        switch model.state {
        case .missing:
            SettingsRow("Parakeet Ultra") {
                Text(SpeechModel.size(SpeechModelFiles.downloadBytes)).foregroundStyle(Film.secondary).monospacedDigit()
                Button("Download") { model.fetch() }
            }
        case .downloading(let share):
            SettingsRow("Downloading") {
                ProgressView(value: share)
                    .tint(Film.ink)
                    .frame(width: 150)
                Text(String(Int((share * 100).rounded(.down))) + "%")
                    .foregroundStyle(Film.secondary)
                    .monospacedDigit()
                    .frame(width: 36, alignment: .trailing)
                Button("Cancel") { model.cancel() }
            }
        case .checking:
            SettingsStatus(text: "Checking the download", symbol: "checkmark.shield")
        case .preparing:
            SettingsStatus(text: "Getting the model ready", symbol: "hourglass")
        case .ready:
            SettingsRow("Parakeet Ultra") {
                Text(SpeechModel.size(SpeechModelFiles.installedBytes) + " on this Mac").foregroundStyle(Film.secondary)
                Button("Remove") { model.remove() }
            }
        case .failed(let text):
            SettingsStatus(text: text, symbol: "exclamationmark.triangle")
            SettingsRow("Parakeet Ultra") {
                Button("Try Again") { model.fetch() }
            }
        }
    }

    private func credit(_ title: String, _ detail: String, _ link: String) -> some View {
        SettingsRow(title) {
            Text(detail).foregroundStyle(Film.secondary).lineLimit(1).fixedSize()
            if let url = URL(string: link) {
                Link(destination: url) { Image(systemName: "arrow.up.right") }
                    .accessibilityLabel("Open " + title)
                    .help(link)
            }
        }
    }
}

// MARK: Checks

/// Development aids, run from the command line:
///   --dictation-check <audio file> [--models <folder>]: the helper inside this Perch hears the file
///     the way it hears a take, then prints the text and the times.
///   --speech-fetch <folder> [--zip <file>]: downloads (or takes the file), checks and unpacks the
///     model into the folder, loads it, and prints each step.
/// The What's New picture for dictation, drawn with the badge Perch shows.
private struct DictationHeroShot: View {
    var body: some View {
        VStack(spacing: 40) {
            HStack(spacing: 2) {
                Text("Move the team call to Thursday at three")
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(Film.ink)
                Rectangle()
                    .fill(Film.ink)
                    .frame(width: 2, height: 26)
            }
            .padding(.horizontal, 28)
            .frame(width: 600, height: 76, alignment: .leading)
            .background(Film.shape(Film.Radius.l).fill(Film.raised))
            .overlay(Film.shape(Film.Radius.l).stroke(Film.hairline, lineWidth: 1))
            DictationBadge()
                .frame(width: 168, height: 38)
                .scaleEffect(1.25)
        }
        .frame(width: 760, height: 400)
        .background(Film.ground)
        .onAppear { Dictation.shared.pose(.listening, level: 0.8) }
    }
}

enum DictationCheck {
    @MainActor
    static func run() -> Bool {
        let args = CommandLine.arguments
        func value(after flag: String) -> String? {
            guard let index = args.firstIndex(of: flag), index + 1 < args.count else { return nil }
            return args[index + 1]
        }
        // Any run: the speech model is looked for in this folder, so a snapshot can show it ready.
        if let folder = value(after: "--speech-folder") {
            SpeechModelFiles.folderOverride = URL(fileURLWithPath: folder, isDirectory: true)
        }
        if let folder = value(after: "--dictation-shot") {
            // The What's New picture: a line being written, with the badge under it.
            let hero = ImageRenderer(content: DictationHeroShot())
            hero.scale = 2
            if let image = hero.cgImage {
                let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                try? data?.write(to: URL(fileURLWithPath: folder).appendingPathComponent("hero.png"))
                print("wrote hero.png")
            }
            // The badge in both of its states, at 2x, on Perch's ground.
            for (phase, name) in [(Dictation.Phase.listening, "listening"), (.writing, "writing")] {
                Dictation.shared.pose(phase, level: 0.8)
                let renderer = ImageRenderer(content: DictationBadge().frame(width: 168, height: 38).padding(16).background(Film.ground))
                renderer.scale = 2
                if let image = renderer.cgImage {
                    let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                    try? data?.write(to: URL(fileURLWithPath: folder).appendingPathComponent("dictation-" + name + ".png"))
                    print("wrote dictation-" + name + ".png")
                }
            }
            exit(0)
        }
        if let folder = value(after: "--speech-fetch") {
            SpeechModelFiles.folderOverride = URL(fileURLWithPath: folder, isDirectory: true)
            if let zip = value(after: "--zip") { SpeechModelFiles.downloadOverride = URL(fileURLWithPath: zip) }
            fetch()
            return true
        }
        guard let audio = value(after: "--dictation-check") else { return false }
        let models = value(after: "--models").map { URL(fileURLWithPath: $0, isDirectory: true) } ?? SpeechModelFiles.models
        print("helper:", ListenProcess.helper.path, ListenProcess.shared.available ? "present" : "MISSING")
        print("models:", models.path)
        Task.detached {
            let start = Date()
            let loaded = await ListenProcess.shared.load(models)
            print("load:", loaded.ok ? "ok" : "FAIL " + (loaded.error ?? ""), Int(Date().timeIntervalSince(start) * 1000), "ms")
            let samples: [Float]
            do {
                samples = try DictationRecorder.samples(of: URL(fileURLWithPath: audio))
            } catch {
                print("audio: FAIL", error.localizedDescription)
                exit(1)
            }
            print("audio:", samples.count, "samples,", String(format: "%.2f", Double(samples.count) / DictationRecorder.rate), "s")
            let heard = Date()
            let answer = await Dictation.transcribe(samples, models: models)
            print("text:", answer.ok ? "ok" : "FAIL", Int(Date().timeIntervalSince(heard) * 1000), "ms")
            print(answer.text ?? answer.error ?? "")
            ListenProcess.shared.stop()
            exit(answer.ok ? 0 : 1)
        }
        return true
    }

    @MainActor
    private static func fetch() {
        let model = SpeechModel.shared
        print("folder:", SpeechModelFiles.folder.path)
        var last = ""
        let started = Date()
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { timer in
            MainActor.assumeIsolated {
                let now: String
                switch model.state {
                case .missing: now = "missing"
                case .downloading(let share): now = "downloading " + String(Int(share * 10) * 10) + "%"
                case .checking: now = "checking"
                case .preparing: now = "preparing"
                case .ready: now = "ready"
                case .failed(let text): now = "failed: " + text
                }
                if now != last {
                    print(String(format: "%6.1f s ", Date().timeIntervalSince(started)) + now)
                    last = now
                }
                if case .ready = model.state, last == "ready" {
                    timer.invalidate()
                    print("installed:", SpeechModelFiles.installed)
                    ListenProcess.shared.stop()
                    exit(0)
                }
                if case .failed = model.state {
                    timer.invalidate()
                    exit(1)
                }
            }
        }
        model.fetch()
    }
}
