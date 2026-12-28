import AppKit
import Security
import SwiftUI

// AI answers in the launcher. The question goes to the provider chosen in Settings, Claude
// (the Anthropic API) or DeepSeek, with the user's own API key, and the answer streams into
// the launcher as it is written. The keys live in the Keychain and nowhere else: not in the
// preferences, not in a file, not in a log. When the user allows it, the model can also act:
// AIControl holds the short list of what it may do, and each thing done shows above the answer.

enum AIProvider: String, CaseIterable, Identifiable {
    case claude, deepseek
    var id: String { rawValue }

    /// The same service, as Swoop knows it. The two share its key.
    var service: AIService { self == .claude ? .claude : .deepseek }
    var title: String { service.title }
    var company: String { service.company }
    var keyPage: String { service.keyPage }
    var defaultModel: String { self == .claude ? "claude-opus-5-5" : "deepseek-flash" }

    /// DeepSeek names that its API no longer lists. A setting that still holds one gets the default.
    private static let retired: Set<String> = ["deepseek-chat", "deepseek-reasoner"]

    @MainActor
    static var chosen: AIProvider { AIProvider(rawValue: SystemPrefs.shared.aiProvider) ?? .claude }

    @MainActor
    var model: String {
        let typed = (self == .claude ? SystemPrefs.shared.claudeModel : SystemPrefs.shared.deepseekModel).trimmingCharacters(in: .whitespaces)
        return typed.isEmpty || (self == .deepseek && Self.retired.contains(typed.lowercased())) ? defaultModel : typed
    }
}

/// The API keys, in the login Keychain.
enum KeyVault {
    private static let service = "dev.perch.Perch.ai"

    private static func query(_ owner: AIService) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: owner.rawValue]
    }

    /// The keys being read right now. macOS may ask the person first, and that can take long.
    @MainActor private static var reading: [AIService: Task<String?, Never>] = [:]

    /// True when a key is stored. Asks only for the item's existence, never for the key.
    static func has(_ owner: AIService) -> Bool {
        // While macOS asks about this key, a look at it may have to wait as well.
        if Thread.isMainThread, MainActor.assumeIsolated({ reading[owner] != nil }) { return true }
        var ask = query(owner)
        ask[kSecReturnAttributes as String] = true
        ask[kSecMatchLimit as String] = kSecMatchLimitOne
        return SecItemCopyMatching(ask as CFDictionary, nil) == errSecSuccess
    }

    /// The key, read away from the main thread: after an update macOS asks for the keychain
    /// password, and Perch goes on meanwhile. Who asks for it again waits for the same answer.
    /// - Parameter late: called when it is not there at once, so that a person can be told why.
    @MainActor
    static func key(_ owner: AIService, late: @escaping @MainActor () -> Void) async -> String? {
        let task = reading[owner] ?? Task {
            let key = await withCheckedContinuation { (done: CheckedContinuation<String?, Never>) in
                DispatchQueue.global(qos: .userInitiated).async { done.resume(returning: read(owner)) }
            }
            reading[owner] = nil
            return key
        }
        reading[owner] = task
        let clock = Task {
            try? await Task.sleep(for: .seconds(0.5))
            if !Task.isCancelled { late() }
        }
        defer { clock.cancel() }
        return await task.value
    }

    private static func read(_ owner: AIService) -> String? {
        var ask = query(owner)
        ask[kSecReturnData as String] = true
        ask[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(ask as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func save(_ key: String, for owner: AIService) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let data = Data(trimmed.utf8)
        // A key that is there is changed in place, so a failure never leaves no key at all.
        let status = SecItemUpdate(query(owner) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecSuccess { return true }
        guard status == errSecItemNotFound else { return false }
        var item = query(owner)
        item[kSecValueData as String] = data
        item[kSecAttrLabel as String] = "Perch AI key (" + owner.title + ")"
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    /// Away from the main thread as well: while macOS asks about the key, this waits for the answer.
    /// True when no key is stored any more.
    static func remove(_ owner: AIService) async -> Bool {
        await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let status = SecItemDelete(query(owner) as CFDictionary)
                done.resume(returning: status == errSecSuccess || status == errSecItemNotFound)
            }
        }
    }
}

private struct AIFailure: Error {
    let text: String
}

/// One conversation with a provider. A question opens it; "Continue in chat" keeps it going.
@MainActor
final class AIChat: ObservableObject {
    enum State: Equatable {
        case waiting, streaming, done
        case failed(String)
    }

    struct Turn: Identifiable {
        let id = UUID()
        let question: String
        var answer = ""
        let provider: AIProvider
        /// The model that wrote the answer, as the provider names it.
        var model: String
        var state = State.waiting
        /// What the model did on this Mac for this question, in order.
        var steps: [String] = []
    }

    /// What changes here shows at once. Only the words of an answer that is being written wait a moment
    /// for the next ones, see `receive`: they are all here, and what reads an answer gets the whole of it.
    private(set) var turns: [Turn] = [] {
        willSet { if !growing { objectWillChange.send() } }
    }
    /// True while such words are added.
    private var growing = false
    /// Until this is over nothing new of an answer shows. Then everything that came meanwhile does.
    private var pause: Task<Void, Never>?
    /// True once the user chose to go on: the next question joins this conversation.
    @Published var continuing = false

    /// The conversation as the provider wants it sent back, each reply exactly as it arrived.
    private var history: [[String: Any]] = []
    private var threadProvider: AIProvider?
    private var task: Task<Void, Never>?
    private var demo = false
    /// True from the first thing the model does for a question until its answer is whole. The
    /// launcher may go away meanwhile, when an app opens in front of it; the rest is still done.
    private(set) var acting = false
    /// The question whose key is being read. The launcher stays while macOS asks about it.
    private(set) var opening: UUID?
    /// macOS takes its time with the key, so it asks the person something.
    @Published private(set) var keyAsked = false
    /// A conversation that holds text from another app. Its model never gets the tools.
    private var foreign = false
    /// The next words belong to a new reply, after the model acted.
    private var breakNext = false

    /// How often the model may act and be told the result, for one question.
    private static let maxRounds = 12

    /// One thing the model asks to have done.
    private struct Call {
        let id: String
        let name: String
        /// nil when what the model sent could not be read.
        let input: [String: Any]?
    }

    /// What a provider sent: the message to keep, and what it asks to have done.
    private struct Reply {
        let message: [String: Any]
        var calls: [Call] = []
    }

    /// The same for every question of a conversation, so the provider can reuse what it read.
    private static let system = "You answer inside a small launcher window on a Mac. Give the answer first, then only what is needed to trust or use it: a few short sentences or a short list. Use plain text with at most light Markdown (bold, inline code, short lists). No headings and no tables."

    /// Claude models that take a fallback model when a request is declined.
    private static let fallbackModels: Set<String> = ["claude-fable-5-2", "claude-fable-5-1", "claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-5"]

    var busy: Bool { turns.last.map { $0.state == .waiting || $0.state == .streaming } ?? false }
    var lastAnswer: String { turns.last?.answer ?? "" }

    func reset() {
        guard !demo else { return }
        task?.cancel()
        task = nil
        turns = []
        history = []
        threadProvider = nil
        continuing = false
        acting = false
        foreign = false
        breakNext = false
        opening = nil
        keyAsked = false
    }

    /// Stops the answer being written and what the model still had to do. What has arrived stays,
    /// and so does what was done.
    func cancel() {
        task?.cancel()
        task = nil
        acting = false
        opening = nil
        keyAsked = false
        if let last = turns.indices.last, turns[last].state == .waiting || turns[last].state == .streaming {
            turns[last].state = turns[last].answer.isEmpty ? .failed("Stopped.") : .done
            // The question that got no whole answer is not part of the conversation.
            if history.last?["role"] as? String == "user" { history.removeLast() }
        }
    }

    /// - Parameter holdsForeign: the question holds text taken from another app. The model then
    ///   gets no tools, for this question and for the rest of the conversation, so nothing
    ///   written in that text can make it act.
    func ask(_ text: String, foreign holdsForeign: Bool = false) {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !busy, !demo else { return }
        let provider = AIProvider.chosen
        if threadProvider != provider {
            history = []
            threadProvider = provider
        }
        if holdsForeign { foreign = true }
        let model = provider.model
        let turn = Turn(question: question, provider: provider, model: model)
        turns.append(turn)
        history.append(["role": "user", "content": question])
        let id = turn.id
        let start = history
        let control = AIControl.enabled && !foreign
        acting = false
        breakNext = false
        opening = id
        keyAsked = false
        task = Task { [weak self] in
            do {
                let key = await KeyVault.key(provider.service) { if self?.opening == id { self?.keyAsked = true } }
                self?.opened(id)
                try Task.checkCancellation()
                guard let key else { throw AIFailure(text: "No API key for " + provider.title + " yet. Add one in Settings, Launcher.") }
                var messages = start
                var rounds = 0
                while true {
                    let reply: Reply
                    switch provider {
                    case .claude: reply = try await AIChat.claude(model: model, key: key, messages: messages, control: control) { self?.receive($0, for: id) }
                    case .deepseek: reply = try await AIChat.deepseek(model: model, key: key, messages: messages, control: control) { self?.receive($0, for: id) }
                    }
                    guard let self, !Task.isCancelled else { return }
                    messages.append(reply.message)
                    if reply.calls.isEmpty { break }
                    rounds += 1
                    guard control, rounds <= AIChat.maxRounds else {
                        throw AIFailure(text: "Stopped: " + provider.title + " asked for too many actions in a row.")
                    }
                    self.acting = true
                    var done: [(call: Call, outcome: AIControl.Outcome)] = []
                    for call in reply.calls {
                        // Most of what a call does never leaves the main thread. This pause lets a
                        // click on Stop come in, and Stop ends what is left of the list too.
                        try? await Task.sleep(for: .milliseconds(50))
                        guard !Task.isCancelled else { return }
                        let outcome: AIControl.Outcome
                        if let input = call.input {
                            outcome = await AIControl.run(call.name, input)
                        } else {
                            outcome = AIControl.Outcome(text: "What was sent for this call was not valid JSON. Nothing was done. Send the call again.", failed: true)
                        }
                        if let step = outcome.step {
                            self.receive(.step(step), for: id)
                            // With the launcher gone, a notice says what was done.
                            if !Launcher.shared.shown { NoticeCenter.shared.post(.info(symbol: "sparkles", title: step, detail: provider.title), hold: 3) }
                        }
                        done.append((call, outcome))
                    }
                    guard !Task.isCancelled else { return }
                    messages += AIChat.results(done, for: provider)
                    self.breakNext = true
                }
                guard let self, !Task.isCancelled else { return }
                self.history = messages
                self.acting = false
                self.update(id) { turn in
                    if turn.answer.isEmpty, !turn.steps.isEmpty { turn.answer = "Done." }
                    turn.state = .done
                }
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.acting = false
                if self.history.last?["role"] as? String == "user" { self.history.removeLast() }
                let text = (error as? AIFailure)?.text ?? "No answer: " + error.localizedDescription
                self.update(id) { $0.state = .failed(text) }
            }
        }
    }

    /// The key is there, or there is none. macOS had the keyboard if it asked about it.
    private func opened(_ id: UUID) {
        guard opening == id else { return }
        opening = nil
        Launcher.shared.resume(asked: keyAsked)
        keyAsked = false
    }

    /// The results of what was done, as each provider wants them sent back.
    private static func results(_ done: [(call: Call, outcome: AIControl.Outcome)], for provider: AIProvider) -> [[String: Any]] {
        switch provider {
        case .claude:
            // All of them in one message, each under the id of its call.
            let blocks: [[String: Any]] = done.map { item in
                var block: [String: Any] = ["type": "tool_result", "tool_use_id": item.call.id, "content": item.outcome.text]
                if item.outcome.failed { block["is_error"] = true }
                return block
            }
            return [["role": "user", "content": blocks]]
        case .deepseek:
            return done.map { ["role": "tool", "tool_call_id": $0.call.id, "content": $0.outcome.text] }
        }
    }

    private enum Piece {
        case text(String)
        case model(String)
        case step(String)
    }

    private func receive(_ piece: Piece, for id: UUID) {
        // Words come in tiny pieces, often more than a hundred in a second. To show each by itself kept
        // Perch from doing anything else, so they show together, a few times a second.
        if case .text = piece, let last = turns.last, last.id == id, last.state == .streaming {
            growing = true
            showSoon()
        }
        defer { growing = false }
        update(id) { turn in
            switch piece {
            case .text(let more):
                // Words that were on their way when Stop was pressed do not start the answer again.
                guard !Task.isCancelled else { return }
                if breakNext {
                    breakNext = false
                    if !turn.answer.isEmpty { turn.answer += "\n\n" }
                }
                turn.answer += more
                turn.state = .streaming
            case .model(let name):
                turn.model = name
            case .step(let what):
                turn.steps.append(what)
            }
        }
    }

    private func showSoon() {
        guard pause == nil else { return }
        pause = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.12))
            self?.pause = nil
            self?.objectWillChange.send()
        }
    }

    private func update(_ id: UUID, _ change: (inout Turn) -> Void) {
        guard let index = turns.firstIndex(where: { $0.id == id }) else { return }
        change(&turns[index])
    }

    // MARK: Claude

    /// Where the arguments of a tool call are gathered while they stream. Never sent back.
    private static let partial = "perch_partial_json"

    /// Sends the conversation to the Anthropic Messages API and reads the answer as it streams.
    /// Returns the assistant message to keep in the history, its blocks unchanged, and the
    /// tool calls in it.
    private static func claude(model: String, key: String, messages: [[String: Any]], control: Bool, deliver: (Piece) -> Void) async throws -> Reply {
        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else { throw AIFailure(text: "No answer.") }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        var body: [String: Any] = ["model": model, "max_tokens": 64000, "stream": true, "system": control ? system + " " + AIControl.system : system, "messages": messages]
        if control { body["tools"] = AIControl.claudeTools() }
        // A launcher answer should come quickly: the model thinks as little as the question allows.
        let old = model.contains("haiku-4") || model.contains("sonnet-4-5") || model.contains("claude-3")
        if !old { body["output_config"] = ["effort": "low"] }
        // When the model declines a request for policy reasons, the API may hand it to another model.
        if fallbackModels.contains(model) {
            body["fallbacks"] = "default"
            request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        try await check(response, bytes, provider: .claude)

        var blocks: [Int: [String: Any]] = [:]
        var stop: String?
        for try await line in bytes.lines {
            guard line.hasPrefix("data:"), let data = line.dropFirst(5).trimmingCharacters(in: .whitespaces).data(using: .utf8),
                  let event = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let type = event["type"] as? String
            else { continue }
            let index = event["index"] as? Int ?? 0
            switch type {
            case "message_start":
                if let name = (event["message"] as? [String: Any])?["model"] as? String { deliver(.model(name)) }
            case "content_block_start":
                guard let block = event["content_block"] as? [String: Any] else { continue }
                blocks[index] = block
                // A fallback block marks the place where another model took the request over.
                if block["type"] as? String == "fallback", let name = (block["to"] as? [String: Any])?["model"] as? String { deliver(.model(name)) }
            case "content_block_delta":
                guard let delta = event["delta"] as? [String: Any], var block = blocks[index] else { continue }
                switch delta["type"] as? String {
                case "text_delta":
                    let more = delta["text"] as? String ?? ""
                    block["text"] = (block["text"] as? String ?? "") + more
                    deliver(.text(more))
                case "thinking_delta":
                    block["thinking"] = (block["thinking"] as? String ?? "") + (delta["thinking"] as? String ?? "")
                case "signature_delta":
                    block["signature"] = delta["signature"] as? String ?? ""
                case "input_json_delta":
                    block[partial] = (block[partial] as? String ?? "") + (delta["partial_json"] as? String ?? "")
                default:
                    break
                }
                blocks[index] = block
            case "message_delta":
                if let reason = (event["delta"] as? [String: Any])?["stop_reason"] as? String { stop = reason }
            case "error":
                let message = (event["error"] as? [String: Any])?["message"] as? String
                throw AIFailure(text: "Claude stopped: " + (message ?? "the service reported an error."))
            default:
                break
            }
        }
        if stop == "refusal" { throw AIFailure(text: "Claude declined to answer this.") }
        var content: [[String: Any]] = []
        var calls: [Call] = []
        for index in blocks.keys.sorted() {
            guard var block = blocks[index] else { continue }
            if block["type"] as? String == "tool_use" {
                // The arguments came in pieces. They are read strictly: half a call is no call.
                let raw = (block[partial] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                block[partial] = nil
                let input: [String: Any]? = raw.isEmpty ? [:] : ((try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any])
                block["input"] = input ?? [:]
                calls.append(Call(id: block["id"] as? String ?? "", name: block["name"] as? String ?? "", input: input))
            }
            content.append(block)
        }
        if !calls.isEmpty {
            // An answer cut off inside a call is not run: its arguments may be half there.
            if stop == "max_tokens" { throw AIFailure(text: "The answer was cut off before Claude could act.") }
            return Reply(message: ["role": "assistant", "content": content], calls: calls)
        }
        guard content.contains(where: { $0["type"] as? String == "text" && !(($0["text"] as? String) ?? "").isEmpty }) else {
            throw AIFailure(text: stop == "max_tokens" ? "The answer was cut off before it began." : "Claude sent no answer.")
        }
        if stop == "max_tokens" { deliver(.text(" …")) }
        return Reply(message: ["role": "assistant", "content": content])
    }

    // MARK: DeepSeek

    private static func deepseek(model: String, key: String, messages: [[String: Any]], control: Bool, deliver: (Piece) -> Void) async throws -> Reply {
        guard let url = URL(string: "https://api.deepseek.com/chat/completions") else { throw AIFailure(text: "No answer.") }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        // DeepSeek wants the thinking of earlier replies sent back when the request has tools,
        // and has no use for it otherwise.
        let sent: [[String: Any]] = control ? messages : messages.map { message in
            var plain = message
            plain["reasoning_content"] = nil
            return plain
        }
        let first: [String: Any] = ["role": "system", "content": control ? system + " " + AIControl.system : system]
        var body: [String: Any] = ["model": model, "stream": true, "messages": [first] + sent]
        if control { body["tools"] = AIControl.deepseekTools() }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        try await check(response, bytes, provider: .deepseek)

        var answer = ""
        var thinking = ""
        var named = false
        // A call arrives in pieces: its id and name first, then its arguments bit by bit.
        var pending: [Int: (id: String, name: String, arguments: String)] = [:]
        for try await line in bytes.lines {
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let data = payload.data(using: .utf8), let event = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            if let name = event["model"] as? String, !named {
                named = true
                deliver(.model(name))
            }
            guard let choice = (event["choices"] as? [[String: Any]])?.first, let delta = choice["delta"] as? [String: Any] else { continue }
            if let more = delta["reasoning_content"] as? String { thinking += more }
            for piece in delta["tool_calls"] as? [[String: Any]] ?? [] {
                let index = piece["index"] as? Int ?? 0
                var call = pending[index] ?? (id: "", name: "", arguments: "")
                if let id = piece["id"] as? String, !id.isEmpty { call.id = id }
                if let function = piece["function"] as? [String: Any] {
                    if let name = function["name"] as? String, !name.isEmpty { call.name = name }
                    call.arguments += function["arguments"] as? String ?? ""
                }
                pending[index] = call
            }
            if let more = delta["content"] as? String, !more.isEmpty {
                answer += more
                deliver(.text(more))
            }
        }
        var message: [String: Any] = ["role": "assistant", "content": answer]
        if !thinking.isEmpty { message["reasoning_content"] = thinking }
        guard !pending.isEmpty else {
            guard !answer.isEmpty else { throw AIFailure(text: "DeepSeek sent no answer.") }
            return Reply(message: message)
        }
        var calls: [Call] = []
        var wire: [[String: Any]] = []
        for index in pending.keys.sorted() {
            guard let call = pending[index] else { continue }
            let raw = call.arguments.trimmingCharacters(in: .whitespacesAndNewlines)
            let input: [String: Any]? = raw.isEmpty ? [:] : ((try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any])
            calls.append(Call(id: call.id, name: call.name, input: input))
            // What goes back must be JSON, also when what came was not.
            let function: [String: Any] = ["name": call.name, "arguments": input == nil || raw.isEmpty ? "{}" : raw]
            wire.append(["id": call.id, "type": "function", "function": function])
        }
        message["tool_calls"] = wire
        return Reply(message: message, calls: calls)
    }

    /// Turns an answer that is not a stream into words the user can act on.
    private static func check(_ response: URLResponse, _ bytes: URLSession.AsyncBytes, provider: AIProvider) async throws {
        guard let http = response as? HTTPURLResponse else { throw AIFailure(text: "No answer from " + provider.title + ".") }
        guard http.statusCode != 200 else { return }
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count > 20_000 { break }
        }
        let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let detail = (root?["error"] as? [String: Any])?["message"] as? String
        switch http.statusCode {
        case 401: throw AIFailure(text: provider.title + " did not accept the API key. Check it in Settings, Launcher.")
        case 402: throw AIFailure(text: "The " + provider.title + " account has no credit left.")
        case 403: throw AIFailure(text: provider.title + " refused the request: " + (detail ?? "the key may not have access to this model."))
        case 404: throw AIFailure(text: provider.title + " does not know that model name. Check it in Settings, Launcher.")
        case 429: throw AIFailure(text: provider.title + " is limiting requests for this key. Try again in a moment.")
        case 500...599: throw AIFailure(text: provider.title + " is busy right now. Try again in a moment.")
        default: throw AIFailure(text: provider.title + " answered with an error (" + String(http.statusCode) + ")" + (detail.map { ": " + $0 } ?? "."))
        }
    }

    // MARK: Demo

    /// A fixed conversation for the snapshot development aid.
    func showDemo() {
        demo = true
        turns = [Turn(
            question: "how do I undo the last git commit but keep the changes",
            answer: "Run **git reset --soft HEAD~1**.\n\nThe commit goes away and its changes stay staged, ready to commit again. Use --mixed instead of --soft to keep them unstaged. If the commit was already pushed, prefer **git revert HEAD**, which adds a new commit that undoes it.",
            provider: .claude, model: "claude-opus-5-5", state: .done
        ), Turn(
            question: "open safari and turn the volume down to 30",
            answer: "Safari is open and the volume is at 30%.",
            provider: .deepseek, model: "deepseek-flash", state: .done,
            steps: ["Opened Safari", "Volume set to 30%"]
        )]
    }
}

/// A part of an answer: some lines of words, or some of code.
struct AIAnswerPart: Equatable {
    let text: String
    let code: Bool

    /// A few rows more than the launcher shows at once.
    private static let size = 24

    /// The answer in parts. What comes later only changes the last one or stands after it, so the
    /// ones before never have to be read and laid out again.
    static func parts(of answer: String, size: Int = AIAnswerPart.size) -> [AIAnswerPart] {
        var parts: [AIAnswerPart] = [], lines: [Substring] = [], rows = 0
        // How many ticks began the code this is in, and the code that is shown inside of it.
        var code: [Int] = []
        func close() {
            // Empty lines at the end go to the next part: below the last words of a text they may not show.
            let end = (lines.lastIndex { !$0.isEmpty } ?? -1) + 1
            if end > 0 { parts.append(AIAnswerPart(text: lines[..<end].joined(separator: "\n"), code: !code.isEmpty)) }
            lines.removeFirst(end)
            rows = lines.count
        }
        for line in answer.split(separator: "\n", omittingEmptySubsequences: false) {
            let bare = line.drop { $0 == " " }, name = bare.drop { $0 == "`" }
            let ticks = bare.prefix { $0 == "`" }.count
            var next = code
            // A line that begins or ends code. "```ls``` lists files" is a line of words, and fewer ticks than
            // the code began with are a line of that code.
            if ticks >= code.last ?? 3, !name.contains("`") {
                if code.isEmpty || name.contains(where: { $0 != " " }) { next.append(ticks) } else { next.removeLast() }
            }
            // An answer that shows how code is written keeps the ticks inside of it.
            let fence = code.isEmpty != next.isEmpty
            if fence || rows >= size { close() }
            code = next
            lines.append(fence ? name : line)
            // A paragraph takes more than one row. 50 Chinese, Japanese or Korean characters, 150 bytes, fill one.
            rows += 1 + line.utf8.count / 150
        }
        close()
        return parts
    }

    /// Whether an answer is too long to be one text when it is over: Perch stands still while that text is laid
    /// out. macOS takes Chinese, Korean, Hindi or emoji from other fonts than the letters, digits and spaces
    /// around them, and the time grows with the lines times the changes between the two. 130 lines of a Chinese
    /// list took about a second, of Korean three to five, and 900 of Chinese 50. Chinese paragraphs took none.
    static func long(_ answer: String) -> Bool {
        var lines = 0, changes = 0, other = false
        for sign in answer.unicodeScalars {
            if sign == "\n" { lines += 1 }
            // Latin, Greek and Cyrillic with their marks, then punctuation and arrows, are in the font of the system.
            let borrowed = (0x530..<0x1E00).contains(sign.value) || sign.value >= 0x2600
            if borrowed != other { changes += 1 }
            other = borrowed
        }
        return lines > 1000 || lines * changes > 20_000
    }
}

/// The words of an answer. While they are the same they are not read and laid out again.
private struct AIAnswerText: View, Equatable {
    let parts: [AIAnswerPart]

    var body: some View {
        Text(styled)
            .font(.system(size: 14))
            .lineSpacing(3)
            .foregroundStyle(Film.ink.opacity(0.94))
            .tint(Film.ink)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var styled: AttributedString {
        var whole = AttributedString()
        for (number, part) in parts.enumerated() {
            if number > 0 { whole += AttributedString("\n") }
            whole += Self.styled(part)
        }
        return whole
    }

    private static func styled(_ part: AIAnswerPart) -> AttributedString {
        if part.code {
            // Not left to Markdown, which puts all lines of a piece of code into one.
            var plain = AttributedString(part.text)
            plain.inlinePresentationIntent = .code
            return plain
        }
        var styled = (try? AttributedString(markdown: part.text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(part.text)
        // Only web links stay links. An answer cannot hide a file or an app behind a word.
        let unsafe = styled.runs.compactMap { run -> Range<AttributedString.Index>? in
            guard let link = run.link else { return nil }
            return ["http", "https"].contains(link.scheme?.lowercased() ?? "") ? nil : run.range
        }
        for range in unsafe { styled[range].link = nil }
        return styled
    }
}

/// The conversation as it shows under the launcher's field.
struct AIChatView: View {
    @ObservedObject var chat: AIChat
    /// Room left at the bottom for the launcher's floating buttons.
    let bottomRoom: CGFloat
    let openSettings: () -> Void

    var body: some View {
        if chat.turns.isEmpty {
            Text("Ask Anything")
                .filmHeading(26)
                .foregroundStyle(Film.ink)
                .padding(.bottom, bottomRoom)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(chat.turns) { turn in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(turn.question)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Film.label)
                                    .lineLimit(2)
                                answer(turn)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(turn.id)
                        }
                        // Room under the last answer, so it can scroll clear of the buttons.
                        Color.clear.frame(height: bottomRoom).id("end")
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 14)
                }
                .onChange(of: chat.lastAnswer) { proxy.scrollTo("end", anchor: .bottom) }
                .onChange(of: chat.turns.count) { proxy.scrollTo("end", anchor: .bottom) }
                // Why an answer stopped halfway stands below its words, and would be under the buttons.
                .onChange(of: chat.turns.last?.state) { _, state in
                    if case .failed? = state { proxy.scrollTo("end", anchor: .bottom) }
                }
            }
        }
    }

    @ViewBuilder
    private func answer(_ turn: AIChat.Turn) -> some View {
        if !turn.steps.isEmpty { steps(turn.steps) }
        switch turn.state {
        case .waiting:
            // The film's lines with light drifting along them while the answer is on its way; the
            // status sits below them on clear ground.
            VStack(alignment: .leading, spacing: 8) {
                LineField(shape: .rise, size: 0.55, x: 0.3, y: 0.6, lines: 4, gap: 14, light: .drift)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .padding(.horizontal, -20)
                Text(chat.keyAsked ? "macOS asks if Perch may use the key" : turn.steps.isEmpty ? "Asking " + turn.provider.title + "…" : "Finishing…").font(.system(size: 13)).foregroundStyle(Film.secondary)
            }
        case .failed(let why):
            VStack(alignment: .leading, spacing: 8) {
                if !turn.answer.isEmpty { text(turn.answer) }
                Label(why, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Film.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if why.contains("Settings") {
                    Button("Open Launcher Settings", action: openSettings).buttonStyle(FilmButtonStyle(kind: .secondary))
                }
            }
        case .streaming, .done:
            text(turn.answer, growing: turn.state == .streaming)
        }
    }

    /// What the model did on this Mac, one line for each thing.
    private func steps(_ steps: [String]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                HStack(spacing: 7) {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Film.ink)
                    Text(step).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Film.ink.opacity(0.84)).lineLimit(1)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Done: " + step)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .filmPane(Film.raised, radius: Film.Radius.m)
    }

    /// While an answer grows it stands in parts. When it is over it is one text, and what is selected in
    /// it can go from any line to any other. A long one stays in parts: laying it all out at once would
    /// stop Perch for seconds.
    @ViewBuilder
    private func text(_ answer: String, growing: Bool = false) -> some View {
        if growing || AIAnswerPart.long(answer) {
            // The same room between two parts as between two lines of one.
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(AIAnswerPart.parts(of: answer).enumerated()), id: \.offset) { _, part in
                    AIAnswerText(parts: [part]).equatable()
                }
            }
        } else {
            AIAnswerText(parts: AIAnswerPart.parts(of: answer, size: .max)).equatable()
        }
    }
}
