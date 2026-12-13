import FluidAudio
import Foundation

// Perch Listen: the part of Perch that turns speech into text. Perch starts it, writes one request
// per line on its standard input and reads one answer per line from its standard output, both
// JSON. One request is answered before the next is read.
//
//   {"id":1,"op":"load","models":"/…/Speech/parakeet-ultra-1"}  ->  {"id":1,"ok":true,"ms":840}
//   {"id":2,"op":"text","audio":"/…/take.f32"}                   ->  {"id":2,"ok":true,"text":"…","ms":120}
//   {"id":3,"op":"quit"}
//
// A .f32 file holds 16 kHz mono samples as 32-bit floats, little-endian, and nothing else. Any
// other file is read as an audio file and converted. The model is Parakeet Ultra (NVIDIA's
// Parakeet TDT 0.6B v3, post-trained by moondream, CC BY 4.0) in the Core ML form FluidAudio
// reads, loaded from the folder Perch downloaded it to. This helper never downloads anything.
// It ends when its standard input closes, so it does not outlive Perch.
//
// A check by hand: PerchListen --text <models folder> <audio file>

struct Request: Decodable {
    let id: Int
    let op: String
    let models: String?
    let audio: String?
}

struct Answer: Encodable {
    let id: Int
    let ok: Bool
    var text: String?
    var error: String?
    var ms: Int?
}

enum ListenError: LocalizedError {
    case notLoaded, unknown(String)

    var errorDescription: String? {
        switch self {
        case .notLoaded: return "The speech model is not loaded."
        case .unknown(let op): return "Perch Listen does not know \"\(op)\"."
        }
    }
}

actor Listener {
    private var manager: AsrManager?
    private var folder: String?

    func load(_ path: String) async throws {
        if folder == path, manager != nil { return }
        let models = try AsrModels.loadLocal(from: URL(fileURLWithPath: path, isDirectory: true), version: .ultra)
        let made = AsrManager(config: .default)
        try await made.loadModels(models)
        manager = made
        folder = path
    }

    func text(_ path: String) async throws -> String {
        guard let manager else { throw ListenError.notLoaded }
        let url = URL(fileURLWithPath: path)
        var state = TdtDecoderState.make(decoderLayers: AsrModelVersion.ultra.decoderLayers)
        let result: ASRResult
        if url.pathExtension == "f32" {
            var samples = try Self.samples(url)
            // The model hears a second at least; a shorter take is padded with silence.
            if samples.count < 16_000 { samples += [Float](repeating: 0, count: 16_000 - samples.count) }
            result = try await manager.transcribe(samples, decoderState: &state)
        } else {
            result = try await manager.transcribe(url, decoderState: &state)
        }
        return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func samples(_ url: URL) throws -> [Float] {
        let data = try Data(contentsOf: url)
        return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }
}

// The answers go out on a copy of standard output. Standard output itself is pointed at standard
// error, so nothing the library prints can land in the middle of an answer.
let channel = FileHandle(fileDescriptor: dup(STDOUT_FILENO), closeOnDealloc: true)
dup2(STDERR_FILENO, STDOUT_FILENO)

func send(_ answer: Answer) {
    guard var data = try? JSONEncoder().encode(answer) else { return }
    data.append(0x0A)
    channel.write(data)
}

func milliseconds(since start: Date) -> Int {
    Int(Date().timeIntervalSince(start) * 1000)
}

let listener = Listener()
let arguments = CommandLine.arguments

if arguments.count == 4, arguments[1] == "--text" {
    let start = Date()
    do {
        try await listener.load(arguments[2])
        let loaded = milliseconds(since: start)
        let heard = Date()
        let text = try await listener.text(arguments[3])
        send(Answer(id: 0, ok: true, text: text, ms: milliseconds(since: heard)))
        FileHandle.standardError.write(Data("loaded in \(loaded) ms\n".utf8))
        exit(0)
    } catch {
        send(Answer(id: 0, ok: false, error: error.localizedDescription))
        exit(1)
    }
}

while let line = readLine() {
    guard let data = line.data(using: .utf8), let request = try? JSONDecoder().decode(Request.self, from: data) else { continue }
    let start = Date()
    do {
        switch request.op {
        case "load":
            try await listener.load(request.models ?? "")
            send(Answer(id: request.id, ok: true, ms: milliseconds(since: start)))
        case "text":
            let text = try await listener.text(request.audio ?? "")
            send(Answer(id: request.id, ok: true, text: text, ms: milliseconds(since: start)))
        case "quit":
            exit(0)
        default:
            throw ListenError.unknown(request.op)
        }
    } catch {
        send(Answer(id: request.id, ok: false, error: error.localizedDescription, ms: milliseconds(since: start)))
    }
}
