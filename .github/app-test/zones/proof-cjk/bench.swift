import AppKit
import CoreText
import SwiftUI
// Temporary: what one step of a growing answer costs with the own code of Perch, by the size of its parts and by what
// is asked of the text. makebench.py puts the code of Perch in place of the line below.
setvbuf(stdout, nil, _IOLBF, 0)
enum Film { static let ink = Color.white }
//PERCH//
enum How: String { case asis, noselection, language, cascade, tail }
extension AIAnswerPart {
    /// As now, only the part that still grows is cut finer.
    static func tail(of answer: String, size: Int) -> [AIAnswerPart] {
        var parts = AIAnswerPart.parts(of: answer)
        guard let last = parts.popLast() else { return parts }
        var lines: [Substring] = []
        func close() {
            let end = (lines.lastIndex { !$0.isEmpty } ?? -1) + 1
            if end > 0 { parts.append(AIAnswerPart(text: lines[..<end].joined(separator: "\n"), code: last.code)) }
            lines.removeFirst(end)
        }
        for line in last.text.split(separator: "\n", omittingEmptySubsequences: false) {
            if lines.count >= size { close() }
            lines.append(line)
        }
        close()
        return parts
    }
}
struct Told: Equatable { let language: String, font: String }
@MainActor final class Feed: ObservableObject { @Published var answer = ""; @Published var done = false }
struct Page: View {
    @ObservedObject var feed: Feed
    let size: Int
    let how: How
    let told: Told
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        if feed.done {
                            // as in Perch: an answer that is over is one text
                            AIAnswerText(parts: AIAnswerPart.parts(of: feed.answer, size: .max)).equatable()
                        } else {
                            ForEach(Array((how == .tail ? AIAnswerPart.tail(of: feed.answer, size: size) : AIAnswerPart.parts(of: feed.answer, size: size)).enumerated()), id: \.offset) { _, part in row(part) }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Color.clear.frame(height: 90).id("end")
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
            }
            .onChange(of: feed.answer) { proxy.scrollTo("end", anchor: .bottom) }
        }
        .frame(width: 870, height: 560)
        .background(Color.black)
    }
    @ViewBuilder private func row(_ part: AIAnswerPart) -> some View {
        switch how {
        case .asis, .tail: AIAnswerText(parts: [part]).equatable()
        case .noselection: AIAnswerTextBare(parts: [part]).equatable()
        case .language: AIAnswerTextLanguage(parts: [part], told: told).equatable()
        case .cascade: AIAnswerTextCascade(parts: [part], told: told).equatable()
        }
    }
}
@MainActor func used() -> Double {
    var u = rusage(); getrusage(RUSAGE_SELF, &u)
    return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6
}
@MainActor func turn(_ seconds: Double) {
    let end = Date().addingTimeInterval(seconds)
    while end.timeIntervalSinceNow > 0 {
        if let e = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { NSApp.sendEvent(e) }
    }
}
/// The text grows from FROM to its end in STEPS steps. Processor time for one step, in milliseconds, and the longest step.
@MainActor func measure(_ name: String, _ text: String, from: Double, steps: Int, size: Int, how: How, told: Told) {
    let feed = Feed(), all = Array(text)
    let window = NSWindow(contentRect: NSRect(x: 300, y: 200, width: 870, height: 560), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(rootView: Page(feed: feed, size: size, how: how, told: told))
    window.orderFrontRegardless(); turn(0.2)
    let first = Int(Double(all.count) * from)
    let a = used(); feed.answer = String(all[..<max(first, 60)]); turn(0.3); let start = used() - a
    let begun = used(); var longest = 0.0
    for step in 1...steps {
        let before = used()
        feed.answer = String(all[..<(first + (all.count - first) * step / steps)]); turn(0.045)
        longest = max(longest, used() - before)
    }
    let cost = (used() - begun) / Double(steps) * 1000
    let shown = Date(), last = used(); feed.done = true; turn(0.02)
    let still = -shown.timeIntervalSinceNow - 0.02; turn(0.3); let end = used() - last
    let many = AIAnswerPart.parts(of: feed.answer, size: size).count, cut = size == .max ? "all" : String(size)
    let numbers = String(format: "%.1f ms a step, longest %.0f ms, to begin %.0f ms, one text at the end stands still %.0f ms and takes %.0f ms", cost, longest * 1000, start * 1000, still * 1000, end * 1000)
    print("BENCH \(name), parts of \(cut), \(how.rawValue): \(numbers), \(many) parts")
    window.orderOut(nil); window.contentView = nil; turn(0.05)
}
@MainActor func all(_ folder: String, _ seconds: Double) {
    let app = NSApplication.shared
    _ = app.setActivationPolicy(.accessory)
    app.finishLaunching()
    func words(_ name: String) -> String { (try? String(contentsOfFile: folder + "/text-\(name).txt", encoding: .utf8)) ?? "" }
    let tolds: [String: Told] = ["zh": Told(language: "zh-Hans", font: "PingFangSC-Regular"), "ja": Told(language: "ja", font: "HiraginoSans-W3"), "ko": Told(language: "ko", font: "AppleSDGothicNeo-Regular"), "vi": Told(language: "vi", font: "HelveticaNeue"), "en": Told(language: "en", font: "HelveticaNeue"), "asian": Told(language: "zh-Hans", font: "PingFangSC-Regular")]
    let base = CTFontCreateUIFontForLanguage(.system, 14, nil)!
    for name in ["zh", "ja", "ko", "vi", "en"] {
        let text = words(name) as CFString, length = CFStringGetLength(text)
        var fonts: Set<String> = []
        for i in stride(from: 0, to: length, by: 7) { fonts.insert(CTFontCopyPostScriptName(CTFontCreateForString(base, text, CFRange(location: i, length: 1))) as String) }
        print("FONTS \(name): \(fonts.sorted().joined(separator: ", "))")
    }
    print("LANGUAGES \(Locale.preferredLanguages)")
    let end = Date().addingTimeInterval(seconds)
    @MainActor func one(_ name: String, _ size: Int, _ how: How = .asis, long: Bool = false) {
        guard end.timeIntervalSinceNow > 8 else { print("NO TIME for \(name) \(size) \(how.rawValue)"); return }
        let text = long ? Array(repeating: words(name), count: 7).joined(separator: "\n") : words(name)
        guard text.count > 1000 else { print("NO TEXT \(name)"); return }
        measure(long ? name + " 910 lines" : name, text, from: long ? 0.9 : 0, steps: long ? 70 : 100, size: size, how: how, told: tolds[name]!)
    }
    // the first one also pays for everything that is made once
    one("en", 24); one("en", 24); one("zh", 24); one("zh", 24); one("ko", 24); one("ja", 24); one("vi", 24); one("asian", 24)
    one("zh", 24, long: true); one("en", 24, long: true)
    one("zh", 6, .tail); one("en", 6, .tail); one("ko", 6, .tail); one("zh", 4, .tail)
    one("zh", 24, .noselection); one("en", 24, .noselection); one("zh", 12); one("zh", 6); one("en", 12); one("en", 6); one("ko", 6)
    one("zh", 24, .language); one("zh", 24, .cascade); one("ko", 24, .noselection); one("ko", 24, .language); one("ko", 24, .cascade); one("ja", 24, .cascade)
    one("zh", 6, long: true); one("en", 6, long: true); one("zh", .max); one("en", .max)
    print("BENCH ends")
}
MainActor.assumeIsolated { all(CommandLine.arguments[1], Double(CommandLine.arguments[2]) ?? 150) }
