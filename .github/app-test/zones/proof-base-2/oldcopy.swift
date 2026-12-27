import AppKit
// The part of Perch 0.19.0 that hides the system Dock (its NativeDock.swift, taken from the history), in a
// small program of its own. SIGTERM: a normal quit. SIGUSR1: an update, as 0.19.0 does it: the new copy is
// opened first, then this one goes and leaves the Dock hidden. kill -9: a crash.
enum LayoutStore { static var directory: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Perch") } }
@discardableResult
func runProcess(_ path: String, _ args: [String]) -> (status: Int32, output: String) {
    let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args
    let pipe = Pipe(); p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return (-1, "") }
    let data = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
    return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
signal(SIGTERM, SIG_IGN); signal(SIGUSR1, SIG_IGN)
let end = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
end.setEventHandler { MainActor.assumeIsolated { NativeDock.restore() }; exit(0) }
end.resume()
let update = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
update.setEventHandler {
    let c = NSWorkspace.OpenConfiguration(); c.createsNewApplicationInstance = true; c.arguments = ["--after-update", String(getpid())]
    NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/Applications/Perch.app"), configuration: c) { running, _ in DispatchQueue.main.async { exit(running != nil ? 0 : 1) } }
}
update.resume()
DispatchQueue.main.async { MainActor.assumeIsolated { NativeDock.hide() } }
app.run()
