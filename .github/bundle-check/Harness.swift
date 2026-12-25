import AppKit
import SwiftUI

// Only for the temporary check on GitHub's Mac. It takes the place of App.swift's entry point:
// the built-in checks, and the pictures of --snapshot.
@main
@MainActor
struct Harness {
    static func main() {
        if CommandLine.arguments.contains("--mcp") { AssistantDesk.run() }
        let app = NSApplication.shared
        let delegate: NSObject & NSApplicationDelegate = CommandLine.arguments.contains("--clicks") ? ClickDelegate() : HarnessDelegate()
        setvbuf(stdout, nil, _IONBF, 0)
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class HarnessDelegate: NSObject, NSApplicationDelegate {
    let perch = AppDelegate()

    func applicationDidFinishLaunching(_ notification: Notification) {
        setvbuf(stdout, nil, _IOLBF, 0)
        AppDelegate.shared = perch
        if WhatsNewCheck.run() || TallyCheck.run() || LayoutCheck.run() || IconFilmCheck.run() { return }
        if CommandLine.arguments.contains("--daylight-check") { DaylightCheck.run() }
        guard let out = CommandLine.value(after: "--snapshot") else { exit(2) }
        perch.prepareSnapshot()
        _ = Power.shared
        SystemStats.shared.start()
        DockController.shared.show()
        perch.runSnapshot(directory: out)
    }
}

/// Draws at two pixels a point on a display that has one.
final class SharpWindow: NSWindow {
    override var backingScaleFactor: CGFloat { 2 }
}
