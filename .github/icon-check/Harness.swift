import AppKit
import SwiftUI

/// Stands in for Reduce Motion, which is on for the runner.
nonisolated(unsafe) var reducedForCheck = false

private let began = Date()
func note(_ text: String) { print(String(format: "note %8.3f ", Date().timeIntervalSince(began)) + text) }

// Only for the temporary check on GitHub's Mac. It takes the place of App.swift's entry point.
@main
@MainActor
struct Harness {
    static func main() {
        if CommandLine.arguments.contains("--mcp") { AssistantDesk.run() }
        let app = NSApplication.shared
        let delegate = HarnessDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class Hover: ObservableObject { @Published var on = false }

struct Stage: View {
    let path: String
    @ObservedObject var hover: Hover
    @ObservedObject private var model = DockModel.shared
    var body: some View {
        MovingIcon(path: path, image: model.icon(for: path), hovering: hover.on)
            .frame(width: 128, height: 128).padding(20).background(Color(white: 0.16))
    }
}

@MainActor
final class HarnessDelegate: NSObject, NSApplicationDelegate {
    let perch = AppDelegate()
    let out = CommandLine.value(after: "--ui") ?? "/tmp"
    let finder = "/System/Library/CoreServices/Finder.app"
    let hover = Hover()
    var stage: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setvbuf(stdout, nil, _IOLBF, 0)
        if IconFilmCheck.run() { return }
        Task { await self.ui() }
    }

    func shell(_ script: String) async -> Int32 {
        await withCheckedContinuation { done in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = ["-c", script]
            process.terminationHandler = { done.resume(returning: $0.terminationStatus) }
            do { try process.run() } catch { done.resume(returning: -1) }
        }
    }

    func say(_ ok: Bool, _ what: String) { print((ok ? "PASS  " : "FAIL  ") + what) }

    func shot(_ window: NSWindow, _ name: String) -> CGImage? {
        let path = out + "/" + name + ".png"
        AppDelegate.captureWindow(window, to: path)
        return IconStudio.image(at: URL(fileURLWithPath: path))
    }

    func rest(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    func ui() async {
        let args = CommandLine.arguments
        let tests = CommandLine.value(after: "--tests") ?? ""
        _ = args
        LayoutStore.shared.persists = false
        LayoutStore.shared.update { $0.tiles = LayoutStore.soloTiles([self.finder, "/System/Applications/Calendar.app", "/System/Applications/Notes.app", "/System/Applications/Music.app"]) }
        print("reduce motion:", NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        let binary = AssistantLinks.program
        print("program:", binary)

        // Shut: the assistant is told what to do.
        say(await shell("python3 '\(tests)/client.py' '\(binary)' shut '\(out)'") == 0, "client while the door is shut")
        AssistantDoor.shared.isOpen = true
        DockController.shared.show()
        await rest(1)
        say(await shell("python3 '\(tests)/client.py' '\(binary)' open '\(out)'") == 0, "client while the door is open")

        say(DockModel.shared.film(for: finder) != nil, "Finder has a film now")
        say(IconStudio.shared.sourceTitle(finder) == "Animated", "and reads as Animated")

        // Playing once under the pointer.
        let window = NSWindow(contentRect: CGRect(x: 100, y: 400, width: 168, height: 168), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Stage(path: finder, hover: hover))
        window.orderFrontRegardless()
        stage = window
        await rest(1)
        let before = processCPUSeconds()
        await rest(3)
        print(String(format: "cpu at rest %.2f%%", (processCPUSeconds() - before) / 3 * 100))
        guard let still = shot(window, "stage-0-rest") else { return finish(1) }
        hover.on = true
        let start = Date()
        await rest(0.6)
        let playing = processCPUSeconds()
        let a = shot(window, "stage-1-0.6s")
        await rest(0.7)
        let b = shot(window, "stage-2-1.3s")
        await rest(0.7)
        let c = shot(window, "stage-3-2.0s")
        print(String(format: "cpu while playing %.2f%% (with captures)", (processCPUSeconds() - playing) / 1.4 * 100))
        await rest(max(0, 3.8 - Date().timeIntervalSince(start)))
        let d = shot(window, "stage-4-after")
        for (name, image, moved) in [("0.6 s", a, true), ("1.3 s", b, true), ("2.0 s", c, true), ("after it has played, pointer still there", d, false)] {
            let far = image.map { IconFilm.difference(still, $0) } ?? -1
            say(moved ? far > 0.005 : far >= 0 && far < 0.002, name + String(format: ": difference %.4f", far))
        }
        await rest(1.5)
        if let e = shot(window, "stage-5-later") { say(IconFilm.difference(still, e) < 0.002, "it does not start again by itself") }
        hover.on = false
        await rest(0.3)
        hover.on = true
        await rest(0.8)
        hover.on = false
        await rest(0.3)
        if let f = shot(window, "stage-6-pointer-left") { say(IconFilm.difference(still, f) > 0.005, "it plays to the end when the pointer has left") }
        await rest(3)
        // The runner's timers can be late, so what counts is how long the pointer really was there.
        for brush in [0.02, 0.05, 0.05, 0.3] {
            let came = Date()
            hover.on = true
            await rest(brush)
            hover.on = false
            let stayed = Date().timeIntervalSince(came)
            await rest(0.6)
            if let h = shot(window, "stage-7-brush-\(brush)"), stayed < 0.09 || stayed > 0.2 {
                say((IconFilm.difference(still, h) > 0.002) == (stayed > 0.2), String(format: "a pointer that stays %.3f s starts ", stayed) + (stayed > 0.2 ? "it" : "nothing"))
            }
            await rest(3.2)
        }
        reducedForCheck = true
        hover.on = true
        await rest(0.8)
        if let i = shot(window, "stage-7-reduced") { say(IconFilm.difference(still, i) < 0.002, "it stays still with Reduce Motion") }
        hover.on = false
        await rest(0.2)
        reducedForCheck = false
        IconStudio.shared.motion = false
        hover.on = true
        await rest(0.8)
        if let g = shot(window, "stage-7-switched-off") { say(IconFilm.difference(still, g) < 0.002, "it stays still when switched off") }
        IconStudio.shared.motion = true
        hover.on = false
        await rest(0.2)

        // The dock itself, with a real pointer.
        if let dock = NSApp.windows.filter({ $0.isVisible && $0 !== window }).max(by: { $0.frame.width < $1.frame.width }) {
            print("dock window", type(of: dock), dock.frame)
            _ = shot(dock, "dock-0-rest")
            let height = NSScreen.screens[0].frame.height
            // Along the row, so one of the stops is on Finder.
            for step in 0..<4 {
                let point = CGPoint(x: dock.frame.minX + dock.frame.width * (0.14 + 0.24 * CGFloat(step)), y: height - dock.frame.midY)
                CGWarpMouseCursorPosition(point)
                CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
                await rest(0.9)
                _ = shot(dock, "dock-\(step + 1)-pointer")
            }
        } else { say(false, "a dock window") }

        // Settings and the picker.
        perch.showSettings(pane: .icons)
        await rest(2.5)
        if let settings = NSApp.windows.first(where: { $0.title == "Perch Settings" }) {
            settings.setContentSize(CGSize(width: 980, height: 1000))
            await rest(1.5)
            _ = shot(settings, "settings-icons")
            // Connecting the assistants of this Mac.
            let asked = Date()
            for client in AssistantLinks.Client.allCases { AssistantLinks.shared.set(client, connected: true) }
            for _ in 0..<80 where !AssistantLinks.shared.busy.isEmpty { await rest(0.5) }
            print(String(format: "      connected in %.1f s, with a login file that leaves something running", Date().timeIntervalSince(asked)))
            say(Date().timeIntervalSince(asked) < 29, "connecting does not wait for it")
            await rest(1)
            for client in AssistantLinks.Client.allCases { print("     ", client.title, "|", AssistantLinks.shared.notes[client] ?? "-", "|", AssistantLinks.shared.connected.contains(client)) }
            say(AssistantLinks.shared.connected.count == 2, "both assistants are connected")
            _ = shot(settings, "settings-icons-connected")
            say(await shell("bash '\(tests)/clients.sh' '\(binary)' '\(out)'") == 0, "the assistants see Perch")
            for client in AssistantLinks.Client.allCases { AssistantLinks.shared.set(client, connected: false) }
            for _ in 0..<80 where !AssistantLinks.shared.busy.isEmpty { await rest(0.5) }
            await rest(1)
            say(AssistantLinks.shared.connected.isEmpty, "both assistants are disconnected")
        }
        // Without the command, the person gets it to run by hand.
        if let settings = NSApp.windows.first(where: { $0.title == "Perch Settings" }) {
            _ = await shell("mv ~/.zprofile ~/.zprofile-away; printf 'whence() { return 1 }\\n' > ~/.zprofile")
            AssistantLinks.shared.set(.claude, connected: true)
            for _ in 0..<80 where !AssistantLinks.shared.busy.isEmpty { await rest(0.5) }
            await rest(1)
            print("      note:", AssistantLinks.shared.notes[.claude] ?? "-", "|", AssistantLinks.Client.claude.command)
            say(AssistantLinks.shared.stuck == [.claude], "a missing claude is said")
            _ = shot(settings, "settings-icons-stuck")
            _ = await shell("mv ~/.zprofile-away ~/.zprofile")
        }
        IconPicker.shared.open(finder)
        await rest(1.5)
        if let picker = IconPicker.shared.window { _ = shot(picker, "picker") }
        // A file chosen in the picker, and a second one right after it.
        let target = IconTarget(path: "/System/Applications/Notes.app")
        IconStudio.shared.apply(url: URL(fileURLWithPath: out + "/check/sources/long.gif"), to: target, source: "file")
        print("      note:", IconStudio.shared.notes[target.path]?.text ?? "-")
        IconStudio.shared.apply(url: URL(fileURLWithPath: out + "/check/sources/disc.mp4"), to: target, source: "file")
        await rest(4)
        print("      note:", IconStudio.shared.notes[target.path]?.text ?? "-")
        say(DockModel.shared.film(for: target.path).flatMap { IconFilm.load($0) }.map { $0.frames.count == 30 } == true, "the later file wins")
        IconStudio.shared.apply(url: URL(fileURLWithPath: out + "/check/sources/text.gif"), to: target, source: "file")
        await rest(1)
        print("      note:", IconStudio.shared.notes[target.path]?.text ?? "-")
        say(DockModel.shared.film(for: target.path) != nil, "a broken file leaves the icon alone")
        IconStudio.shared.reset(target)
        IconStudio.shared.reset(IconTarget(path: finder))
        let left = (try? FileManager.default.contentsOfDirectory(atPath: IconFilm.folder.path)) ?? []
        say(left.isEmpty, "no file is left behind: \(left)")

        // One app under two paths, as Safari is.
        let link = "/Applications/Safari.app"
        let place = URL(fileURLWithPath: link).resolvingSymlinksInPath().path
        print("      Safari:", place)
        let own = DockModel.shared.icon(for: place)
        IconStudio.shared.apply(url: URL(fileURLWithPath: out + "/check/sources/disc.gif"), to: IconTarget(path: link), source: "file")
        await rest(3)
        say(place != link && DockModel.shared.film(for: place) != nil && IconStudio.shared.isCustom(place) && DockModel.shared.icon(for: place) !== own, "an icon shows under both paths of an app")
        say(IconStudio.shared.sourceTitle(place) == "Animated", "and is known there")
        IconStudio.shared.reset(IconTarget(path: place))
        say(DockModel.shared.film(for: link) == nil && DockModel.shared.customIcons.isEmpty && !IconStudio.shared.isCustom(link), "and goes under both")
        // A picture whose name does not say what it is, and a text.
        say(IconFilm.reads(URL(fileURLWithPath: out + "/check/sources/still")) && !IconFilm.reads(URL(fileURLWithPath: tests + "/clients.sh")), "files are judged by what is in them")

        IconStudio.shared.enabled = false
        say(await shell("python3 '\(tests)/client.py' '\(binary)' shut '\(out)'") == 0, "client while custom icons are off")
        finish(0)
    }

    func finish(_ code: Int32) { print("done"); exit(code) }
}
