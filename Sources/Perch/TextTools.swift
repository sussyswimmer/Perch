import AppKit
import Carbon.HIToolbox
import ScreenCaptureKit
import SwiftUI
import Vision

// Text out of pictures, and answers in the search field: sums, units and currencies.

// MARK: 8. Text in pictures

enum TextReader {
    /// The lines of text in a picture, in English, Vietnamese and Chinese where this macOS reads them.
    nonisolated static func lines(in image: CGImage) -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let wanted = ["en-US", "vi-VT", "zh-Hans", "zh-Hant"]
        let known = (try? request.supportedRecognitionLanguages()) ?? ["en-US"]
        let usable = wanted.filter(known.contains)
        request.recognitionLanguages = usable.isEmpty ? ["en-US"] : usable
        guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil else { return [] }
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }

    @MainActor
    static func copyText(from urls: [URL]) {
        Task.detached(priority: .userInitiated) {
            var all: [String] = []
            for url in urls {
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { continue }
                all += lines(in: image)
            }
            let found = all
            await MainActor.run { finish(found) }
        }
    }

    @MainActor
    static func copyText(in image: CGImage) {
        Task.detached(priority: .userInitiated) {
            let found = lines(in: image)
            await MainActor.run { finish(found) }
        }
    }

    @MainActor
    private static func finish(_ lines: [String]) {
        // A notice does not show while the panel is open, so the panel closes to make room for it.
        NotchController.shared.collapseAll()
        guard !lines.isEmpty else {
            NoticeCenter.shared.post(.info(symbol: "text.viewfinder", title: "No text found", detail: "Nothing was copied"))
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
        NoticeCenter.shared.post(.info(symbol: "text.viewfinder", title: "Copied " + String(lines.count) + (lines.count == 1 ? " line" : " lines"), detail: lines[0]))
    }
}

private final class GrabWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { MainActor.assumeIsolated { TextGrab.shared.cancel() } } else { super.keyDown(with: event) }
    }
}

/// Drag a box anywhere on the screen and the text in it is copied. Control-Option-Command-T starts it.
@MainActor
final class TextGrab {
    static let shared = TextGrab()
    private var window: GrabWindow?
    private var key: EventHotKeyRef?
    private var handles = false
    /// What happens to the picture of the box. Nil copies its text.
    private var after: ((CGImage) -> Void)?
    fileprivate var hint = "Drag over text · Esc to cancel"

    private init() {}

    /// Takes the shortcut while its switch in Settings is on, and gives it back when it is off.
    func apply() {
        if NotchPrefs.shared.grabKey {
            registerKey()
        } else if let old = key {
            UnregisterEventHotKey(old)
            key = nil
        }
    }

    /// Registers the shortcut. A handler of its own takes key 3 and lets every other key pass on.
    func registerKey() {
        guard key == nil else { return }
        defer { RegisterEventHotKey(UInt32(kVK_ANSI_T), UInt32(controlKey | optionKey | cmdKey), EventHotKeyID(signature: 0x5052_4348, id: 3), GetApplicationEventTarget(), 0, &key) }
        // The handler is installed once; the key can come and go.
        guard !handles else { return }
        handles = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard id.id == 3 else { return OSStatus(eventNotHandledErr) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { TextGrab.shared.begin() }
            }
            return noErr
        }, 1, &spec, nil, nil)
    }

    func begin() {
        begin(hint: "Drag over text · Esc to cancel", then: nil)
    }

    /// The same box, for another use of what is in it: translating it, reading codes.
    func begin(hint: String, then: ((CGImage) -> Void)?) {
        guard window == nil else { return }
        self.hint = hint
        after = then
        // The panel closes first: a notice does not show while it is open, and the box is drawn on the whole screen.
        NotchController.shared.collapseAll()
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            NoticeCenter.shared.post(.info(symbol: "text.viewfinder", title: "Screen Recording needed", detail: "Allow Perch in the window that opened, then quit and reopen Perch"), hold: 7)
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(url) }
            return
        }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let made = GrabWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        made.level = .screenSaver
        made.backgroundColor = .clear
        made.isOpaque = false
        made.isReleasedWhenClosed = false
        made.contentView = NSHostingView(rootView: GrabView { rect in TextGrab.shared.finish(rect, on: screen) })
        window = made
        NSApp.activate(ignoringOtherApps: true)
        made.makeKeyAndOrderFront(nil)
        NSCursor.crosshair.push()
    }

    func cancel() {
        guard let old = window else { return }
        window = nil
        old.orderOut(nil)
        NSCursor.pop()
    }

    /// The box, in points from the top left of the screen it was drawn on.
    fileprivate func finish(_ rect: CGRect, on screen: NSScreen) {
        let then = after
        after = nil
        cancel()
        guard rect.width > 6, rect.height > 6,
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        else { return }
        let scale = screen.backingScaleFactor
        Task {
            // A moment for the box to leave the screen before the picture is taken.
            try? await Task.sleep(for: .milliseconds(120))
            guard let content = try? await SCShareableContent.current, let display = content.displays.first(where: { $0.displayID == number }) else {
                NoticeCenter.shared.post(.info(symbol: "text.viewfinder", title: "Could not read the screen", detail: "Check Screen Recording for Perch, then reopen Perch"), hold: 6)
                return
            }
            let setup = SCStreamConfiguration()
            setup.sourceRect = rect
            setup.width = Int(rect.width * scale)
            setup.height = Int(rect.height * scale)
            setup.showsCursor = false
            guard let image = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: display, excludingWindows: []), configuration: setup) else {
                NoticeCenter.shared.post(.info(symbol: "text.viewfinder", title: "Could not read the screen", detail: "Nothing was copied"))
                return
            }
            if let then { then(image) } else { TextReader.copyText(in: image) }
        }
    }
}

private struct GrabView: View {
    let done: (CGRect) -> Void
    @State private var from: CGPoint?
    @State private var to = CGPoint.zero

    var body: some View {
        let box = from.map { CGRect(x: min($0.x, to.x), y: min($0.y, to.y), width: abs($0.x - to.x), height: abs($0.y - to.y)) }
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.25)
            if let box {
                Rectangle().fill(Color.white.opacity(0.12)).overlay(Rectangle().strokeBorder(Color.white, lineWidth: 1.5))
                    .frame(width: box.width, height: box.height).offset(x: box.minX, y: box.minY)
            } else {
                Text(TextGrab.shared.hint).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 14).frame(height: 32).background(Film.ground, in: Film.shape(Film.Radius.m)).overlay(Film.shape(Film.Radius.m).strokeBorder(Film.hairline, lineWidth: 1))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 2)
            .onChanged { value in
                if from == nil { from = value.startLocation }
                to = value.location
            }
            .onEnded { _ in if let box { done(box) } })
        .ignoresSafeArea()
    }
}

// MARK: 9. Answers in search

/// Exchange rates against the US dollar, from a free service, kept for twelve hours.
@MainActor
final class CurrencyRates: ObservableObject {
    static let shared = CurrencyRates()
    @Published private(set) var rates: [String: Double]
    @Published private(set) var time: Date
    private(set) var loading = false
    /// When Perch last got rates, and when it last asked. `time` is the service's own stamp, which
    /// can be a day old, so it cannot say whether it is time to ask again.
    private var fetched: Date
    private var asked = Date.distantPast

    private init() {
        rates = UserDefaults.standard.dictionary(forKey: "rates.values") as? [String: Double] ?? [:]
        time = Date(timeIntervalSince1970: UserDefaults.standard.double(forKey: "rates.time"))
        fetched = Date(timeIntervalSince1970: UserDefaults.standard.double(forKey: "rates.fetched"))
    }

    /// Whether to ask now: never twice within a minute, and with rates in hand only once they were
    /// fetched more than twelve hours ago.
    nonisolated static func due(now: Date, asked: Date, fetched: Date, empty: Bool) -> Bool {
        guard abs(now.timeIntervalSince(asked)) > 60 else { return false }
        return empty || abs(now.timeIntervalSince(fetched)) > 43_200
    }

    /// Fetches when there are no rates or they were fetched more than twelve hours ago. Sends nothing but the request.
    func refreshIfOld() {
        let now = Date()
        guard !loading, Self.due(now: now, asked: asked, fetched: fetched, empty: rates.isEmpty), let url = URL(string: "https://open.er-api.com/v6/latest/USD") else { return }
        loading = true
        asked = now
        Task {
            defer { loading = false }
            var request = URLRequest(url: url)
            request.timeoutInterval = 10
            guard let (data, _) = try? await URLSession.shared.data(for: request),
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let found = root["rates"] as? [String: Any]
            else { return }
            let numbers = found.compactMapValues { ($0 as? NSNumber)?.doubleValue }.filter { $0.value.isFinite && $0.value > 0 }
            guard !numbers.isEmpty else { return }
            rates = numbers
            time = Date(timeIntervalSince1970: (root["time_last_update_unix"] as? NSNumber)?.doubleValue ?? Date().timeIntervalSince1970)
            fetched = Date()
            UserDefaults.standard.set(numbers, forKey: "rates.values")
            UserDefaults.standard.set(time.timeIntervalSince1970, forKey: "rates.time")
            UserDefaults.standard.set(fetched.timeIntervalSince1970, forKey: "rates.fetched")
        }
    }
}

enum Calculator {
    struct Answer: Equatable {
        let text: String
        let detail: String
        /// What Return puts on the pasteboard.
        let copy: String
    }

    static func show(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = abs(value) >= 100 ? 2 : 6
        formatter.usesGroupingSeparator = true
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// Sums, percentages, units and currencies, worked out by Tally's engine (TallyEngine.swift).
    /// Nil unless something was worked out, so an app name with a number in it gets no answer.
    @MainActor
    static func answer(for typed: String) -> Answer? {
        let money = CurrencyRates.shared
        var engine = TallyEngine.shared
        // Whole numbers here, as always: "₫1,143,000", not "₫1.14M".
        engine.notation = false
        guard let result = engine.answer(for: typed) else { return nil }
        if result.usesRates || result.waitsForRates { money.refreshIfOld() }
        guard let text = result.answer else {
            guard result.waitsForRates && money.rates.isEmpty else { return nil }
            // After a request that failed Perch waits a minute before it asks again.
            return money.loading ? Answer(text: "Loading rates…", detail: "Type again in a moment", copy: "")
                : Answer(text: "No exchange rate yet", detail: "Type again in a minute", copy: "")
        }
        let detail = result.usesRates ? typed + ", rate as of " + money.time.formatted(date: .abbreviated, time: .shortened) : typed + " ="
        return Answer(text: text, detail: detail, copy: result.copy ?? text)
    }

    /// A sum with a date or a time in it ("June 20 + 3 weeks", "9:30am + 2h 45m"), worked out by
    /// Tally's engine. The Launcher asks for it once its own dates have nothing to say.
    @MainActor
    static func dateAnswer(for typed: String) -> Answer? {
        guard let result = TallyEngine.shared.dateAnswer(for: typed), let text = result.answer else { return nil }
        return Answer(text: text, detail: typed + " =", copy: result.copy ?? text)
    }
}

/// The answer of a sum or a conversion, at the top of the search results.
struct AnswerRow: View {
    let answer: Calculator.Answer
    @ObservedObject private var search = NotchSearch.shared
    @ObservedObject private var money = CurrencyRates.shared
    @Environment(\.tile) private var t

    var body: some View {
        // Asked again here, so an answer that waited for the rates appears when they arrive.
        let shown = Calculator.answer(for: search.query) ?? answer
        HStack(spacing: 10) {
            Image(systemName: "equal").font(.system(size: 16, weight: .semibold)).foregroundStyle(t.fg)
            Text(shown.text).font(.system(size: 20, weight: .bold)).monospacedDigit()
            Text(shown.detail).font(.system(size: 11)).foregroundStyle(t.dim).lineLimit(1)
            Spacer(minLength: 4)
            Text("↩ Copy").font(.system(size: 10, weight: .semibold)).foregroundStyle(t.dim)
        }
        .padding(.horizontal, 10)
        .frame(height: 36)
        .background(t.fg.opacity(0.06), in: Film.shape(Film.Radius.m))
        .overlay(Film.shape(Film.Radius.m).strokeBorder(t.fg.opacity(0.14), lineWidth: 1))
    }
}
