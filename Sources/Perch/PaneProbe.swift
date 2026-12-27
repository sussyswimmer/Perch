import AppKit
import Combine
import SwiftUI

// Temporary, never merged: writes down on a test Mac when Perch takes a key and how long its main thread works
// after it. On with --pane-keys. Times are the seconds since the Mac started, as in NSEvent.timestamp.

/// Kept outside the main actor: the observer of the run loop has none.
enum PaneClock {
    static var woke = 0.0
    static func now() -> Double { ProcessInfo.processInfo.systemUptime }
    static func log(_ text: String) { fputs("PP " + text + "\n", stderr) }
    static func f(_ value: Double) -> String { String(format: "%.4f", value) }
}

@MainActor
enum PaneProbe {
    /// The list of results made at once, as it was in 0.19.0, to compare the two in one build.
    static let eager = CommandLine.arguments.contains("--pane-eager")
    private static var kept: [AnyCancellable] = []
    private static var monitor: Any?

    static func watch() {
        guard CommandLine.arguments.contains("--pane-keys"), monitor == nil else { return }
        let both = CFRunLoopActivity.afterWaiting.rawValue | CFRunLoopActivity.beforeWaiting.rawValue
        let observer = CFRunLoopObserverCreateWithHandler(kCFAllocatorDefault, both, true, CFIndex.max) { _, activity in
            let time = PaneClock.now()
            if activity == .afterWaiting {
                PaneClock.woke = time
            } else if PaneClock.woke > 0, time - PaneClock.woke > 0.005 {
                PaneClock.log("busy " + PaneClock.f(PaneClock.woke) + " " + PaneClock.f(time))
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            PaneClock.log("key " + String(event.keyCode) + " posted " + PaneClock.f(event.timestamp) + " taken " + PaneClock.f(PaneClock.now()))
            if event.keyCode == 124 { DispatchQueue.main.async { MainActor.assumeIsolated { PaneProbe.fieldPlace() } } }
            return event
        }
        // Says that the main thread is free, so a test does not take a long stretch of work for rest.
        let alive = Timer(timeInterval: 0.25, repeats: true) { _ in PaneClock.log("alive") }
        RunLoop.main.add(alive, forMode: .common)
        let start = PaneClock.now()
        _ = SettingsHit.all(for: "t")
        PaneClock.log("names made in " + PaneClock.f(PaneClock.now() - start))
        for word in ["t", "r", "c", "clock"] {
            let start = PaneClock.now()
            let found = SettingsHit.all(for: word)
            PaneClock.log("find " + word + " " + String(found.count) + " in " + PaneClock.f(PaneClock.now() - start))
        }
        SettingsRouter.shared.$query.dropFirst().sink { word in
            PaneClock.log("query " + PaneClock.f(PaneClock.now()) + " [" + word + "]")
        }.store(in: &kept)
        SettingsRouter.shared.$pane.dropFirst().sink { pane in
            PaneClock.log("pane " + PaneClock.f(PaneClock.now()) + " [" + pane.title + "]")
        }.store(in: &kept)
        PaneClock.log("watching, eager " + String(eager))
    }
    /// Where the text of the search field stands while it is typed, from the left edge of the window.
    private static func fieldPlace() {
        guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView, let field = editor.delegate as? NSSearchField else {
            return PaneClock.log("place none")
        }
        let typed = editor.convert(editor.bounds, to: nil).minX, whole = field.convert(field.bounds, to: nil)
        let rest = (field.cell as? NSSearchFieldCell)?.searchTextRect(forBounds: field.bounds).minX ?? -1
        PaneClock.log("place field " + String(Int(whole.minX)) + " to " + String(Int(whole.maxX)) + " typed " + String(Int(typed)) + " at rest " + String(Int(whole.minX + rest)))
    }
}
