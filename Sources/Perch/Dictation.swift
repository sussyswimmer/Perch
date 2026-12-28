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
        guard available else { return .failure("Perch Listen is missing from Perch.") }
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
            throw DictationProblem("The microphone could not be read.")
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
            NSLog("Perch: the microphone did not start: %@", error.localizedDescription)
            throw DictationProblem("The microphone did not start.")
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

    /// The first sentence of a problem, without its stop: a notice has no room for more.
    static func brief(_ text: String) -> String {
        let first = text.range(of: ". ").map { String(text[..<$0.lowerBound]) } ?? text
        return first.hasSuffix(".") ? String(first.dropLast()) : first
    }
}

// MARK: Keys

extension RingTrigger {
    /// The keys it is made of. Of each group one is down while it is held. macOS lists right Option,
    /// right Command and right Control as the left ones, so for these only the modifiers tell.
    private var codes: [[Int]] {
        let control = [kVK_Control, kVK_RightControl], option = [kVK_Option, kVK_RightOption]
        switch self {
        case .rightOption: return [[kVK_RightOption]]
        case .rightCommand: return [[kVK_RightCommand]]
        case .rightControl: return [[kVK_RightControl]]
        case .function: return [[kVK_Function]]
        case .controlOption: return [control, option]
        case .hyper: return [control, option, [kVK_Shift, kVK_RightShift], [kVK_Command, kVK_RightCommand]]
        }
    }

    /// What macOS says of it now, in both of its records: the one of the keyboards and the one of
    /// everything that types.
    var records: [KeyRecord] {
        [CGEventSourceStateID.hidSystemState, .combinedSessionState].map { record in
            // The change is read first: one that comes in between counts with the next look.
            let changed = ProcessInfo.processInfo.systemUptime - CGEventSource.secondsSinceLastEventType(record, eventType: .flagsChanged)
            let keys = codes.allSatisfy { group in group.contains { CGEventSource.keyState(record, key: CGKeyCode($0)) } }
            return KeyRecord(down: keys || down(CGEventSource.flagsState(record)), changed: changed)
        }
    }
}

/// Whether macOS has the key down in one of its records, and when a modifier last changed there.
struct KeyRecord {
    var down: Bool
    var changed: TimeInterval
}

/// Follows a key that is held, for a let-go that goes by unseen. That macOS has the key up is not
/// enough: an app that moves the pointer or types can clear the modifiers while the key is down.
/// Only a modifier that changed since, without the tap being shown it, is a let-go. And a record
/// counts only once it had the key down in this same hold: not every keyboard shows there.
struct HeldKey {
    /// The last change in each record while it still had the key down.
    private var before: [Int: TimeInterval] = [:]
    private var ups = 0

    /// macOS can say whether the key is down.
    var known: Bool { !before.isEmpty }

    /// One look. When the key came up, once three looks in a row say so.
    /// - Parameter shown: when the tap was last shown a change.
    mutating func look(_ records: [KeyRecord], shown: TimeInterval) -> TimeInterval? {
        for (place, record) in records.enumerated() where record.down { before[place] = record.changed }
        let up = known && !records.contains { $0.down } && before.allSatisfy { records[$0.key].changed > max($0.value, shown) + 0.02 }
        ups = up ? ups + 1 : 0
        return ups < 3 ? nil : before.keys.map { records[$0].changed }.min()
    }
}

/// What the key tap knows, on its own thread: whether the key is down, and whether anything was
/// pressed with it. A key or a click while it is held makes it a shortcut, not dictation.
final class DictationKeys: @unchecked Sendable {
    private let lock = NSLock()
    private var chosen: RingTrigger = .rightCommand
    private var wasDown = false
    private var holding = false
    private var interrupted = false
    private var recording = false
    /// Counts the holds, and what macOS says of the key in this one.
    private var hold = 0
    private var held = HeldKey()
    private var lookedAt: TimeInterval = 0
    /// When the tap was last shown a modifier that changed.
    private var shownAt: TimeInterval = 0
    /// When the key went down. How long it is held is told here: the main thread hears of the press
    /// and the let-go late when Perch is busy or the microphone is slow to start, and a hold would
    /// look like a tap, or a tap like a hold.
    private var downAt: TimeInterval = 0
    /// Enter and Esc taken for dictation, so their let-go is kept from the app too.
    private var swallowed: Set<Int64> = []

    /// Set from the main thread: a take is being recorded, so Enter and Esc belong to dictation.
    var active: Bool {
        get { lock.withLock { recording } }
        set { lock.withLock { recording = newValue } }
    }

    var trigger: RingTrigger {
        get { lock.withLock { chosen } }
        set { lock.withLock { chosen = newValue } }
    }

    /// On the tap's thread. True keeps the event from the app in front: only Enter and Esc
    /// during a take.
    func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if type == .flagsChanged { shownAt = ProcessInfo.processInfo.systemUptime }
        if Synthetic.isOurs(event) { return false }
        switch type {
        case .flagsChanged:
            let flags = event.flags
            let down = chosen.down(flags)
            defer { wasDown = down }
            if down, !wasDown, !holding {
                holding = true
                downAt = shownAt
                hold += 1
                held = HeldKey()
                lookedAt = 0
                interrupted = !chosen.clean(flags)
                if !interrupted { send("pressed") { $0.pressed() } }
            } else if down, holding, !interrupted, !chosen.clean(flags) {
                interrupted = true
                send("interrupted") { $0.interrupted() }
            } else if !down, holding {
                holding = false
                let finished = !interrupted
                interrupted = false
                let long = shownAt - downAt
                if finished { send("released") { $0.released(held: long) } }
            }
        case .keyDown:
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            // Enter held down repeats; the repeats go nowhere either.
            if swallowed.contains(code), event.getIntegerValueField(.keyboardEventAutorepeat) != 0 { return true }
            swallowed.remove(code)
            if recording, code == 36 || code == 76 {
                swallowed.insert(code)
                send("enter") { $0.enter() }
                return true
            }
            if recording, code == 53 {
                swallowed.insert(code)
                send("cancel") { $0.cancel() }
                return true
            }
            if holding, !interrupted {
                interrupted = true
                send("interrupted") { $0.interrupted() }
            }
        case .keyUp:
            if swallowed.remove(event.getIntegerValueField(.keyboardEventKeycode)) != nil { return true }
        case .leftMouseDown, .rightMouseDown:
            if holding, !interrupted {
                interrupted = true
                send("interrupted") { $0.interrupted() }
            }
        default:
            break
        }
        return false
    }

    /// Another feature kept a key press, as Hold ⌘Q to quit does. It joins the key as any other does.
    func keyKept() {
        let joined: Bool = lock.withLock {
            guard holding, !interrupted else { return false }
            interrupted = true
            return true
        }
        if joined { send("interrupted") { $0.interrupted() } }
    }

    /// Keys went by unseen: only a new press starts a take.
    func reset() {
        lock.withLock {
            holding = false
            interrupted = false
            wasDown = chosen.down(CGEventSource.flagsState(.combinedSessionState))
            swallowed = []
        }
        send("interrupted") { $0.interrupted() }
    }

    /// macOS left the tap out for a moment. A take that is held goes on all the same: letGoUnseen
    /// ends it when the key came up meanwhile. Not so when the Accessibility permission is gone:
    /// the words could go nowhere, so the microphone goes off at once, hands-free too.
    func missed() {
        let gone = TapGuard.shared.revoked
        guard gone || !lock.withLock({ holding && !interrupted && recording && held.known }) else { return }
        reset()
        if gone { send("cancel") { $0.cancel() } }
    }

    /// Asked all the time while the microphone is on. When the key that is held came up and the tap
    /// was not shown it, the hold is over: how many seconds it was down.
    func letGoUnseen() -> TimeInterval? {
        let now = ProcessInfo.processInfo.systemUptime
        let asked: (key: RingTrigger, hold: Int)? = lock.withLock {
            guard holding, !interrupted, now - lookedAt >= 0.1 else { return nil }
            lookedAt = now
            return (chosen, hold)
        }
        guard let asked else { return nil }
        let records = asked.key.records
        let long: TimeInterval? = lock.withLock {
            // The tap may have seen the let-go in the meantime.
            guard holding, !interrupted, hold == asked.hold, chosen == asked.key,
                  let up = held.look(records, shown: shownAt) else { return nil }
            holding = false
            wasDown = false
            return up - downAt
        }
        if long != nil { NSLog("Perch: the key to speak was let go unseen") }
        return long
    }

    /// Each call to Dictation is named here instead of made: for check runs, and for Swoop, which
    /// listens for a key of its own.
    var sink: ((String) -> Void)?

    private func send(_ name: String, _ work: @escaping @MainActor (Dictation) -> Void) {
        if let sink {
            sink(name)
            return
        }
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

    @Published private(set) var phase: Phase = .idle {
        didSet { keys.active = phase == .listening }
    }
    @Published private(set) var level: Double = 0
    /// Tapped, not held: the take goes on until Enter, another tap of the key, or Esc.
    @Published private(set) var handsFree = false
    /// The app the words go into: the one in front, followed while the take goes on.
    @Published private(set) var target: DictationTarget?
    /// The words have just gone in.
    @Published private(set) var written = false
    /// Nothing in front took text, so the words went on the clipboard instead.
    @Published private(set) var copied = false

    private let recorder = DictationRecorder()
    private let keys = DictationKeys()
    private let slot = KeyTapSlot()
    private var pressedAt: Date?
    private var startedAt: Date?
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
        // Another app comes to the front during a take: the words go there, and the pill says so.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                guard let app, Dictation.shared.phase != .idle else { return }
                Dictation.shared.target = DictationTarget(app)
            }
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
        NoticeCenter.shared.post(.info(symbol: "mic.slash", title: "The microphone changed", detail: "Hold the key again"), hold: 3)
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
        slot.apply(wanted: wanted, events: [.flagsChanged, .keyDown, .keyUp, .leftMouseDown, .rightMouseDown], name: "perch.dictation",
                   handle: { type, event in keys.handle(type, event) }, reset: { keys.missed() }, unseen: { _ in keys.keyKept() })
        if !wanted, phase == .listening { cancel() }
        if !SystemPrefs.shared.dictation, !Swoop.shared.speaks { ListenProcess.shared.stop() }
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
        guard SystemPrefs.shared.dictation else { return }
        // Hands-free: a clean press and let go of the key ends the take, as Enter does.
        if phase == .listening, handsFree {
            pressedAt = Date()
            return
        }
        guard phase == .idle else { return }
        pressedAt = Date()
        take += 1
        // The first look, while the key is surely down.
        _ = keys.letGoUnseen()
        guard SpeechModel.shared.state == .ready, Self.microphone == .authorized else { return }
        do {
            try recorder.start()
        } catch {
            NoticeCenter.shared.post(.info(symbol: "mic.slash", title: "Dictation", detail: DictationProblem.brief(error.localizedDescription)), hold: 4)
            return
        }
        handsFree = false
        written = false
        copied = false
        target = DictationTarget.front()
        DictationFocus.wake()
        startedAt = Date()
        phase = .listening
        startMeter()
        // The model loads while you speak.
        let models = SpeechModelFiles.models
        Task.detached(priority: .userInitiated) { _ = await ListenProcess.shared.load(models) }
        // A shortcut with the key shows nothing: the pill comes once the key has been down a moment.
        let current = take
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, self.take == current, self.phase == .listening else { return }
            DictationHUD.shared.show()
        }
    }

    /// The key came up: just now, or a moment ago when that went by unseen.
    /// - Parameter held: how many seconds it was down.
    fileprivate func released(held: TimeInterval) {
        guard pressedAt != nil else { return }
        pressedAt = nil
        guard phase == .listening else {
            // Nothing was recorded. A tap passes; a hold says why.
            if held >= 0.3, SystemPrefs.shared.dictation, phase == .idle { explain() }
            return
        }
        if !handsFree, held < 0.3 {
            // A tap: the take goes on without the key, until Enter, another tap or Esc.
            handsFree = true
            DictationHUD.shared.show()
            return
        }
        finish()
    }

    /// Enter: the take ends and the words go in, held or hands-free.
    fileprivate func enter() {
        guard phase == .listening else { return }
        finish()
    }

    /// A key or a click while the trigger was held: it was a shortcut. A hands-free take goes on.
    fileprivate func interrupted() {
        pressedAt = nil
        guard !handsFree else { return }
        cancel()
    }

    /// The take ends, and what was said is written into the app in front.
    private func finish() {
        pressedAt = nil
        guard phase == .listening else { return }
        let samples = recorder.stop()
        stopMeter()
        startedAt = nil
        // Less than a third of a second holds no words.
        guard samples.count >= 4_800 else {
            handsFree = false
            phase = .idle
            DictationHUD.shared.hide()
            return
        }
        phase = .writing
        let models = SpeechModelFiles.models
        Task {
            let answer = await Self.transcribe(samples, models: models)
            handsFree = false
            phase = .idle
            // Switched off, or Accessibility taken away, while the words were written: nothing is typed.
            guard SystemPrefs.shared.dictation, AX.trusted else {
                DictationHUD.shared.hide()
                return
            }
            guard answer.ok else {
                DictationHUD.shared.hide()
                NoticeCenter.shared.post(.info(symbol: "exclamationmark.triangle", title: "Dictation", detail: DictationProblem.brief(answer.error ?? "The words could not be written.")), hold: 4)
                return
            }
            let words = answer.text ?? ""
            guard !words.isEmpty else {
                DictationHUD.shared.hide()
                NoticeCenter.shared.post(.info(symbol: "waveform", title: "Dictation", detail: "No words were heard"), hold: 2.5)
                return
            }
            if insert(words) {
                // The words are in no app, so the pill names none.
                target = nil
                copied = true
                NoticeCenter.shared.post(.info(symbol: "doc.on.clipboard", title: "Copied your words", detail: "No text field here. Press ⌘V in one"), hold: 5)
            }
            // The pill says it is done, then goes. Without the panel that shows notices it is the
            // only one to say that the words were copied, so that stays a little longer.
            written = true
            DictationHUD.shared.hide(after: copied ? 2 : 0.8)
        }
    }

    /// Esc, a lost key, a locked screen: the take is thrown away.
    fileprivate func cancel() {
        pressedAt = nil
        guard phase == .listening else { return }
        recorder.stop()
        stopMeter()
        startedAt = nil
        handsFree = false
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
            NSLog("Perch: a recording could not be saved: %@", error.localizedDescription)
            return .failure("The recording could not be saved.")
        }
        return await ListenProcess.shared.text(file, models: models)
    }

    /// Writes the words into the app in front. True when it is certain that nothing there takes
    /// text: written into it they would be gone, so they went on the clipboard.
    private func insert(_ words: String) -> Bool {
        let field = Self.focused()
        // A panel of Perch, such as the launcher or a note, has the keyboard while another app stays
        // in front. The words are for the panel then, whatever is said of that app.
        let ours = NSApp.windows.contains { $0.isKeyWindow }
        if !ours, DictationFocus(of: field).takesNoText, Self.copy(words) { return true }
        let text = field.map { Self.needsSpace(before: words, in: $0) } == true ? " " + words : words
        let key = KeyNames.code(for: "v").map { CGKeyCode($0) } ?? CGKeyCode(kVK_ANSI_V)
        DispatchQueue.global(qos: .userInteractive).async {
            SnippetExpander.insert(text, key: key, source: Synthetic.source())
        }
        return false
    }

    /// Puts the words on the clipboard, for this Mac only. They carry no mark that they are passing
    /// through, so the clipboard history keeps them too, and the next copy does not lose them.
    private static func copy(_ words: String) -> Bool {
        let board = NSPasteboard.general
        board.prepareForNewContents(with: .currentHostOnly)
        return board.setString(words, forType: .string)
    }

    /// What has the keyboard, asked through Accessibility. Nil when the app in front does not say.
    private static func focused() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.25)
        return AppWindows.element(system, kAXFocusedUIElementAttribute)
    }

    /// True when the character before the cursor is a letter, a digit or a mark, so the words
    /// need a space in front. An app that does not say gets none.
    private static func needsSpace(before words: String, in field: AXUIElement) -> Bool {
        guard let first = words.unicodeScalars.first, !CharacterSet.punctuationCharacters.contains(first) else { return false }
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
            NoticeCenter.shared.post(.info(symbol: "arrow.down.circle", title: "Speech model missing", detail: "Download it in Settings, Dictation"), hold: 4)
            MenuPanel.shared.openSettings(.dictation)
            return
        }
        switch Self.microphone {
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
        case .authorized:
            break
        default:
            NoticeCenter.shared.post(.info(symbol: "mic.slash", title: "Microphone not allowed", detail: "Allow Perch in Privacy & Security"), hold: 5)
            Self.openMicrophoneSettings()
        }
    }

    static func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") { NSWorkspace.shared.open(url) }
    }

    /// For --dictation-shot: the badge as it looks while you speak, or while the words are written.
    func pose(_ phase: Phase, level: Double, handsFree: Bool = false, written: Bool = false, target: DictationTarget? = nil) {
        self.phase = phase
        self.level = level
        self.handsFree = handsFree
        self.written = written
        self.target = target
    }

    private func startMeter() {
        meter?.invalidate()
        level = 0
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { _ in
            MainActor.assumeIsolated {
                let shared = Dictation.shared
                let heard = min(1, Double(shared.recorder.loudness).squareRoot() * 2.2)
                shared.level = shared.level * 0.6 + heard * 0.4
                // The key is up and the tap was not shown it: the take ends all the same.
                if let held = shared.keys.letGoUnseen() { shared.released(held: held) }
                // Ten minutes is the longest take: the microphone goes off and the words are written,
                // also when the key was let go unseen and macOS cannot say so.
                if let start = shared.startedAt, shared.phase == .listening, Date().timeIntervalSince(start) > 600 {
                    shared.keys.reset()
                    shared.finish()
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

/// What has the keyboard when the words are ready, and whether it is certain that no text goes in.
struct DictationFocus: Equatable {
    /// The app in front, when what has the keyboard is its own and not a panel over it.
    var app: String?
    var role: String?
    var subrole: String?
    /// Whether it has a selection of text that can be set, as every text field has. Nil when the
    /// app did not say.
    var editable: Bool?
    /// The app said that nothing in it has the keyboard.
    var nothing = false

    /// Apps of macOS whose lists use a key only to jump to an item. Everything else is written into
    /// as before: an app that does not say what has the keyboard, and one where a list says little,
    /// as chat apps pass keys on to their text field and the cells of a spreadsheet are text.
    private static let apps: Set<String> = ["com.apple.finder", "com.apple.mail", "com.apple.Preview"]
    private static let lists: Set<String> = [kAXOutlineRole, kAXTableRole, kAXListRole, kAXBrowserRole]
    /// Finder's icons and the desktop, Preview's pages and pictures, and a window where nothing is
    /// chosen, such as Get Info. In Mail these can be a message that is being written.
    private static let icons: Set<String> = [kAXScrollAreaRole, kAXGroupRole, kAXImageRole, kAXWindowRole]

    /// A file that is being renamed, a search field or a message that is being written has a role of
    /// its own, so none of them counts here.
    var takesNoText: Bool {
        if onlyLooks { return true }
        guard let app, Self.apps.contains(app), let role, editable == false, subrole != kAXSearchFieldSubrole else { return false }
        return Self.lists.contains(role) || (app != "com.apple.mail" && Self.icons.contains(role))
    }

    /// Apps of macOS to look and listen in. Text goes into their text fields and nowhere else.
    private static let players: Set<String> = [
        "com.apple.Photos", "com.apple.Music", "com.apple.TV", "com.apple.podcasts", "com.apple.AppStore", "com.apple.systempreferences",
    ]
    /// A page in it in which no field was clicked takes letters for its own shortcuts, or not at all.
    private static let safari = "com.apple.Safari"
    private static let page = "AXWebArea"
    private static let fields: Set<String> = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole]

    static func knows(_ app: String) -> Bool { apps.contains(app) || players.contains(app) || app == safari }

    /// Whether nothing at all has the keyboard, in Finder or in an app to look and listen in, or what
    /// has it there or in Safari is no text field.
    private var onlyLooks: Bool {
        guard let app else { return false }
        if nothing { return app == FinderKeys.finder || Self.players.contains(app) }
        guard let role, editable == false, subrole != kAXSearchFieldSubrole, !Self.fields.contains(role) else { return false }
        return Self.players.contains(app) || app == Self.safari && role == Self.page
    }
}

extension DictationFocus {
    /// - Parameter field: what macOS names, or nil when it names nothing.
    @MainActor
    init(of field: AXUIElement?) {
        // Any other app is not asked further, so the words are no slower there.
        guard let front = NSWorkspace.shared.frontmostApplication, let name = front.bundleIdentifier, Self.knows(name) else { return }
        guard let field else {
            // Asked itself, an app that is only slow to answer is not taken for one without a field.
            let element = AXUIElementCreateApplication(front.processIdentifier)
            AXUIElementSetMessagingTimeout(element, 0.25)
            var ref: CFTypeRef?
            app = name
            nothing = AXUIElementCopyAttributeValue(element, kAXFocusedUIElementAttribute as CFString, &ref) == .noValue
            return
        }
        var owner: pid_t = 0
        guard AXUIElementGetPid(field, &owner) == .success, owner == front.processIdentifier else { return }
        app = name
        role = AppWindows.text(field, kAXRoleAttribute)
        subrole = AppWindows.text(field, kAXSubroleAttribute)
        var settable: DarwinBoolean = false
        switch AXUIElementIsAttributeSettable(field, kAXSelectedTextRangeAttribute as CFString, &settable) {
        case .success: editable = settable.boolValue
        case .attributeUnsupported, .noValue: editable = false
        default: editable = nil
        }
        // A page that is written in as a whole, as in an old mail or blog editor, says so only here.
        if role == Self.page, editable == false, AXUIElementIsAttributeSettable(field, kAXValueAttribute as CFString, &settable) == .success, settable.boolValue { editable = true }
    }

    /// Safari does not say what has the keyboard until it has been asked once, and a moment has
    /// passed. So it is asked while you speak, and knows when the words are ready.
    @MainActor
    static func wake() {
        guard let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier == safari else { return }
        let pid = front.processIdentifier
        Task.detached(priority: .userInitiated) {
            for element in [AXUIElementCreateSystemWide(), AXUIElementCreateApplication(pid)] {
                AXUIElementSetMessagingTimeout(element, 0.25)
                var ref: CFTypeRef?
                _ = AXUIElementCopyAttributeValue(element, kAXFocusedUIElementAttribute as CFString, &ref)
            }
        }
    }
}

// MARK: Badge

/// The pill at the bottom of every display while you dictate: the app the words go into, lines
/// that move with your voice, and what is happening. It never takes a click.
@MainActor
final class DictationHUD: ObservableObject {
    static let shared = DictationHUD()

    /// Drives the pill's way in and out.
    @Published private(set) var visible = false
    private var panels: [NSPanel] = []
    private var generation = 0
    private static let size = NSSize(width: 520, height: 80)

    func show() {
        generation += 1
        let current = generation
        layout()
        for panel in panels { panel.orderFrontRegardless() }
        guard !visible else { return }
        // A turn of the run loop first, so the pill grows in from where it was hidden.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.generation == current else { return }
            self.visible = true
        }
    }

    func hide(after delay: TimeInterval = 0) {
        generation += 1
        let current = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.generation == current else { return }
            self.visible = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard let self, self.generation == current else { return }
                for panel in self.panels { panel.orderOut(nil) }
            }
        }
    }

    /// One panel per display, at the bottom middle, clear of the dock there. A dock that hides by
    /// itself counts too: it comes up while you speak as soon as the pointer is at the bottom.
    private func layout() {
        let screens = NSScreen.screens
        while panels.count < screens.count { panels.append(make()) }
        while panels.count > screens.count { panels.removeLast().orderOut(nil) }
        for (panel, screen) in zip(panels, screens) {
            let area = screen.visibleFrame
            let dock = screen == screens.first ? DockController.shared.barHeight : SecondaryDocks.shared.barHeight(on: screen)
            let foot = Self.foot(of: screen.frame, visible: area, dock: dock)
            let origin = NSPoint(x: (area.midX - Self.size.width / 2).rounded(), y: (foot + 4).rounded())
            panel.setFrame(NSRect(origin: origin, size: Self.size), display: false)
        }
    }

    /// Where the free part of a display begins: over the dock of macOS or over Perch's, whichever
    /// is higher. Perch's stands on the very bottom of the display.
    nonisolated static func foot(of screen: CGRect, visible: CGRect, dock: CGFloat) -> CGFloat {
        max(visible.minY, screen.minY + dock)
    }

    private func make() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: DictationPillStage())
        panel.setAccessibilityLabel("Dictation")
        return panel
    }
}

/// The app the words go into.
struct DictationTarget: Equatable {
    let name: String
    let icon: NSImage?
    let pid: pid_t

    init(name: String, icon: NSImage?, pid: pid_t) {
        self.name = name
        self.icon = icon
        self.pid = pid
    }

    init(_ app: NSRunningApplication) {
        self.init(name: app.localizedName ?? "This app", icon: app.icon, pid: app.processIdentifier)
    }

    @MainActor
    static func front() -> DictationTarget? {
        NSWorkspace.shared.frontmostApplication.map { DictationTarget($0) }
    }

    static func == (a: DictationTarget, b: DictationTarget) -> Bool {
        a.pid == b.pid && a.name == b.name
    }
}

/// The pill as it comes and goes: it rises and grows in with a little spring, and sinks away.
struct DictationPillStage: View {
    @ObservedObject private var hud = DictationHUD.shared

    var body: some View {
        DictationPill()
            .scaleEffect(hud.visible ? 1 : 0.78, anchor: .bottom)
            .offset(y: hud.visible ? 0 : 18)
            .opacity(hud.visible ? 1 : 0)
            .blur(radius: hud.visible ? 0 : 3)
            .animation(hud.visible ? .spring(response: 0.4, dampingFraction: 0.7) : Motion.release, value: hud.visible)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}

/// The pill for the take going on now.
struct DictationPill: View {
    @ObservedObject private var dictation = Dictation.shared

    var body: some View {
        DictationPillContent(phase: dictation.phase, level: dictation.level, handsFree: dictation.handsFree,
                             written: dictation.written, target: dictation.target, copied: dictation.copied)
    }
}

/// The app the words go into, lines that follow the voice, and what is happening; with the
/// Return key while a hands-free take waits for it. Drawn from what it is given, so the What's
/// New pictures can show every state at once.
struct DictationPillContent: View {
    let phase: Dictation.Phase
    let level: Double
    let handsFree: Bool
    let written: Bool
    let target: DictationTarget?
    var copied = false

    private var state: String {
        if written { return copied ? "Copied" : "Done" }
        return phase == .writing ? "Writing" : "Listening"
    }

    private var waitsForEnter: Bool { handsFree && phase == .listening }

    var body: some View {
        HStack(spacing: 10) {
            if let target = target {
                if let icon = target.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .allowedDynamicRange(.standard)
                        .frame(width: 20, height: 20)
                }
                Text(target.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Film.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 170, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                Rectangle()
                    .fill(Film.hairline)
                    .frame(width: 1, height: 16)
            }
            ZStack {
                if written {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Film.ink)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                } else {
                    DictationLines(level: level, writing: phase == .writing, paused: phase == .idle)
                        .transition(.opacity)
                }
            }
            .frame(width: 46, height: 16)
            FilmLabel(state)
            if waitsForEnter {
                Image(systemName: "return")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Film.ink)
                    .frame(width: 24, height: 18)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.white.opacity(0.08)))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Film.hairline, lineWidth: 1))
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            }
        }
        .padding(.leading, target == nil ? 16 : 10)
        .padding(.trailing, waitsForEnter ? 8 : 16)
        .frame(height: 38)
        .background(Capsule(style: .continuous).fill(Film.raised))
        .overlay(Capsule(style: .continuous).strokeBorder(Film.hairline, lineWidth: 1))
        .fixedSize()
        .animation(Motion.snappy, value: written)
        .animation(Motion.snappy, value: handsFree)
        .animation(Motion.snappy, value: phase)
        .animation(Motion.smooth, value: target)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state + (target.map { ", into " + $0.name } ?? "") + (waitsForEnter ? ", press Return to paste" : ""))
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
            id: "dictation", title: "Dictation", permissions: { [.accessibility, .microphone] },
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
/// The What's New pictures for dictation, drawn with the pill Perch shows.
private struct DictationHeroShot: View {
    static let notes = DictationTarget(name: "Notes", icon: NSWorkspace.shared.icon(forFile: "/System/Applications/Notes.app"), pid: 0)

    var body: some View {
        HStack(alignment: .bottom, spacing: 26) {
            display(width: 420, height: 262, scale: 1, typed: true)
            display(width: 270, height: 170, scale: 0.78, typed: false)
        }
        .frame(width: 760, height: 400)
        .background(Film.ground)
    }

    /// A display with a line being written on it, and the pill at its bottom.
    private func display(width: CGFloat, height: CGFloat, scale: CGFloat, typed: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            Film.shape(Film.Radius.l).fill(Color(white: 0.135))
            Film.shape(Film.Radius.l).strokeBorder(Film.hairline, lineWidth: 1)
            if typed {
                HStack(spacing: 1) {
                    Text("Move the team call to Thursday at three")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(Film.ink)
                    Rectangle().fill(Film.ink).frame(width: 1.5, height: 18)
                }
                .padding(.top, 34)
                .padding(.leading, 30)
            }
            DictationPillContent(phase: .listening, level: 0.75, handsFree: true, written: false, target: Self.notes)
                .scaleEffect(scale, anchor: .bottom)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 16)
        }
        .frame(width: width, height: height)
    }
}

/// The pill's states, one under the other: held, hands-free, writing and done.
private struct DictationStatesShot: View {
    var body: some View {
        let notes = DictationHeroShot.notes
        VStack(spacing: 18) {
            DictationPillContent(phase: .listening, level: 0.7, handsFree: false, written: false, target: notes)
            DictationPillContent(phase: .listening, level: 0.45, handsFree: true, written: false, target: notes)
            DictationPillContent(phase: .writing, level: 0, handsFree: false, written: false, target: notes)
            DictationPillContent(phase: .idle, level: 0, handsFree: false, written: true, target: notes)
        }
        .padding(.vertical, 34)
        .frame(width: 648)
        .background(Film.ground)
    }
}

enum DictationCheck {
    /// Feeds made-up key events to the key logic and compares what it decides with what it should.
    static func keysCheck() -> Bool {
        let keys = DictationKeys()
        keys.trigger = .rightCommand
        var calls: [String] = []
        keys.sink = { calls.append($0) }
        func flags(down: Bool) -> CGEvent {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: 0x36, keyDown: down)!
            event.type = .flagsChanged
            event.flags = down ? CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x10) : []
            return event
        }
        func key(_ code: CGKeyCode, down: Bool = true, repeating: Bool = false) -> CGEvent {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!
            if repeating { event.setIntegerValueField(.keyboardEventAutorepeat, value: 1) }
            return event
        }
        var failures = 0
        func step(_ title: String, _ events: [(CGEventType, CGEvent)], active: Bool, calls want: [String], swallowed wantSwallowed: [Bool]) {
            calls = []
            keys.active = active
            let kept = events.map { keys.handle($0.0, $0.1) }
            let ok = calls == want && kept == wantSwallowed
            if !ok { failures += 1 }
            print((ok ? "ok   " : "FAIL ") + title + ": calls " + calls.joined(separator: ",") + ", kept from app " + kept.map { $0 ? "y" : "n" }.joined())
        }
        step("hold and let go", [(.flagsChanged, flags(down: true)), (.flagsChanged, flags(down: false))], active: false,
             calls: ["pressed", "released"], swallowed: [false, false])
        step("shortcut with the key", [(.flagsChanged, flags(down: true)), (.keyDown, key(8)), (.flagsChanged, flags(down: false))], active: true,
             calls: ["pressed", "interrupted"], swallowed: [false, false, false])
        step("Enter while holding", [(.flagsChanged, flags(down: true)), (.keyDown, key(36)), (.keyUp, key(36, down: false)), (.flagsChanged, flags(down: false))], active: true,
             calls: ["pressed", "enter", "released"], swallowed: [false, true, true, false])
        step("hands-free Enter", [(.keyDown, key(36)), (.keyDown, key(36, repeating: true)), (.keyUp, key(36, down: false))], active: true,
             calls: ["enter"], swallowed: [true, true, true])
        step("keypad Enter", [(.keyDown, key(76)), (.keyUp, key(76, down: false))], active: true,
             calls: ["enter"], swallowed: [true, true])
        step("hands-free Esc", [(.keyDown, key(53)), (.keyUp, key(53, down: false))], active: true,
             calls: ["cancel"], swallowed: [true, true])
        step("typing during hands-free", [(.keyDown, key(0)), (.keyUp, key(0, down: false)), (.leftMouseDown, key(0))], active: true,
             calls: [], swallowed: [false, false, false])
        step("Enter with no take", [(.keyDown, key(36)), (.keyUp, key(36, down: false))], active: false,
             calls: [], swallowed: [false, false])
        step("second tap ends hands-free", [(.flagsChanged, flags(down: true)), (.flagsChanged, flags(down: false))], active: true,
             calls: ["pressed", "released"], swallowed: [false, false])
        // What macOS says of a held key, look by look: d down, u up since a change, c only cleared.
        func looks(_ title: String, _ said: String, shown: TimeInterval = 0, up want: Int?) {
            var held = HeldKey()
            var changed: TimeInterval = 0
            var last: Character = "d"
            let found = Array(said).enumerated().first { place, says in
                if says == "u", last != "u" { changed = Double(place) }
                last = says
                return held.look([KeyRecord(down: says == "d", changed: changed), KeyRecord(down: false, changed: 0)], shown: shown) != nil
            }?.offset
            if found != want { failures += 1 }
            print((found == want ? "ok   " : "FAIL ") + title + ": " + said + ", up at " + (found.map(String.init) ?? "no look"))
        }
        looks("held", "dddddddd", up: nil)
        looks("let go unseen", "dddduuu", up: 6)
        looks("up for a look or two", "dduddudduud", up: nil)
        looks("another app cleared the modifiers", "ddcccccc", up: nil)
        looks("and then it was let go", "ddcccuuu", up: 7)
        looks("the tap was shown the change", "dduuuuuu", shown: 2, up: nil)
        looks("macOS never had it down", "uuuuuuuu", up: nil)
        print(failures == 0 ? "all key checks pass" : String(failures) + " key checks fail")
        return failures == 0
    }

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
        if args.contains("--dictation-keys-check") {
            exit(keysCheck() ? 0 : 1)
        }
        if let folder = value(after: "--dictation-shot") {
            // The What's New pictures: the pill on two displays, and the pill's states.
            func render<V: View>(_ view: V, _ name: String) {
                let renderer = ImageRenderer(content: view.environment(\.colorScheme, .dark))
                renderer.scale = 2
                renderer.isOpaque = true
                // Drawn again into plain 8-bit sRGB, as the other What's New pictures are.
                guard let image = renderer.cgImage, let srgb = CGColorSpace(name: CGColorSpace.sRGB),
                      let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return }
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                guard let flat = context.makeImage() else { return }
                let data = NSBitmapImageRep(cgImage: flat).representation(using: .png, properties: [:])
                try? data?.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name))
                print("wrote " + name)
            }
            render(DictationHeroShot(), "hero.png")
            render(DictationStatesShot(), "pill-states.png")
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
