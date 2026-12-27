import AppKit
import Darwin
import SwiftUI

// What is running on this Mac and what listens on its ports, with a way to stop each. Only
// processes of the user who is logged in can be stopped; macOS refuses the rest.

struct RunningProcess: Identifiable, Equatable {
    let id: pid_t
    let parent: pid_t
    let name: String
    let path: String
    let user: String
    /// Share of one core, 0 to 1 and above.
    let cpu: Double
    let memory: Double
}

struct ListeningPort: Identifiable, Equatable {
    var id: String { String(port) + "/" + String(pid) + "/" + address }
    let port: Int
    let address: String
    let pid: pid_t
    let command: String
    /// False when only this Mac reaches it: it listens at an address of the Mac to itself. The last
    /// one is what lsof makes of fe80::1 on that interface.
    var open: Bool {
        !(address.hasPrefix("127.") || address.hasPrefix("[::ffff:127.") || ["localhost", "[::1]", "[fe80:1::1]"].contains(address))
    }
}

@MainActor
final class ProcessTools: ObservableObject {
    static let shared = ProcessTools()
    @Published private(set) var processes: [RunningProcess] = []
    @Published private(set) var ports: [ListeningPort] = []
    @Published private(set) var loading = false
    @Published var query = ""
    @Published private(set) var note: String?
    /// Ending these would end the login session or stop the Mac from drawing.
    private static let guarded: Set<String> = ["loginwindow", "WindowServer", "launchd", "kernel_task", "Perch"]

    private init() {}

    var shown: [RunningProcess] {
        let typed = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !typed.isEmpty else { return Array(processes.prefix(60)) }
        return processes.filter { $0.name.lowercased().contains(typed) || String($0.id) == typed || $0.path.lowercased().contains(typed) }
    }

    func refresh() {
        guard !loading else { return }
        loading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let list = Self.readProcesses()
            let open = Self.readPorts()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let tools = ProcessTools.shared
                    tools.processes = list
                    tools.ports = open
                    tools.loading = false
                }
            }
        }
    }

    private nonisolated static func readProcesses() -> [RunningProcess] {
        let text = runProcess("/bin/ps", ["-axo", "pid=,ppid=,pcpu=,rss=,user=,comm="]).output
        var out: [RunningProcess] = []
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 5, omittingEmptySubsequences: true)
            guard parts.count == 6, let pid = pid_t(parts[0]), let parent = pid_t(parts[1]), let cpu = Double(parts[2]), let rss = Double(parts[3]) else { continue }
            let path = String(parts[5])
            out.append(RunningProcess(id: pid, parent: parent, name: (path as NSString).lastPathComponent, path: path, user: String(parts[4]), cpu: cpu / 100, memory: rss * 1024))
        }
        return out.sorted { $0.cpu != $1.cpu ? $0.cpu > $1.cpu : $0.memory > $1.memory }
    }

    private nonisolated static func readPorts() -> [ListeningPort] {
        let text = runProcess("/usr/sbin/lsof", ["-nP", "-iTCP", "-sTCP:LISTEN", "-F", "pcn"]).output
        // One field on a line: p is the process, c its name, n an address it listens on.
        var out: [ListeningPort] = []
        var pid: pid_t = 0
        var command = ""
        for line in text.split(separator: "\n") {
            guard let kind = line.first else { continue }
            let value = String(line.dropFirst())
            switch kind {
            case "p": pid = pid_t(value) ?? 0
            case "c": command = value
            case "n":
                guard let colon = value.lastIndex(of: ":"), let port = Int(value[value.index(after: colon)...]) else { continue }
                let entry = ListeningPort(port: port, address: String(value[..<colon]), pid: pid, command: command)
                // At several addresses, the one that other devices reach is the one to tell of.
                if let known = out.firstIndex(where: { $0.port == port && $0.pid == pid }) {
                    if entry.open, !out[known].open { out[known] = entry }
                } else {
                    out.append(entry)
                }
            default: break
            }
        }
        return out.sorted { $0.port < $1.port }
    }

    private func allowed(_ process: RunningProcess) -> Bool {
        if process.id <= 1 || process.id == ProcessInfo.processInfo.processIdentifier || Self.guarded.contains(process.name) {
            note = process.name + " is left alone: stopping it would end your session or Perch itself."
            return false
        }
        return true
    }

    private func send(_ signal: Int32, to process: RunningProcess) {
        guard allowed(process) else { return }
        if kill(process.id, signal) == 0 {
            note = (signal == SIGKILL ? "Force quit " : "Asked ") + process.name + (signal == SIGKILL ? "." : " to quit.")
        } else {
            note = process.name + " belongs to " + process.user + ", and macOS did not let Perch stop it."
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { MainActor.assumeIsolated { ProcessTools.shared.refresh() } }
    }

    /// Asks the process to quit, the way Quit does. An app gets the Quit of its own menu, so it can
    /// ask about unsaved work. SIGTERM would end it on the spot; it is for what is no app, and for the
    /// helpers an app starts for itself, which have no Quit and would not answer. Finder gets it as well:
    /// macOS opens Finder again after a signal, but not after a Quit, and the desktop would stay empty.
    func quit(_ process: RunningProcess) {
        guard let app = NSRunningApplication(processIdentifier: process.id), app.bundleIdentifier != "com.apple.finder",
              app.activationPolicy == .regular || (app.activationPolicy == .accessory && process.parent == 1 && app.bundleURL?.pathExtension == "app") else {
            send(SIGTERM, to: process)
            return
        }
        guard allowed(process) else { return }
        note = app.terminate() ? "Asked " + process.name + " to quit." : process.name + " could not be asked to quit. Force Quit ends it, without saving."
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { MainActor.assumeIsolated { ProcessTools.shared.refresh() } }
    }

    /// Stops the process at once. Unsaved work in it is lost.
    func forceQuit(_ process: RunningProcess) { send(SIGKILL, to: process) }

    /// Stops the process and every process it started, the children first.
    func forceQuitTree(_ process: RunningProcess) {
        guard allowed(process) else { return }
        var order: [RunningProcess] = []
        func collect(_ parent: pid_t) {
            for child in processes where child.parent == parent {
                collect(child.id)
                order.append(child)
            }
        }
        collect(process.id)
        order.append(process)
        var stopped = 0
        for item in order where item.id > 1 && !Self.guarded.contains(item.name) {
            if kill(item.id, SIGKILL) == 0 { stopped += 1 }
        }
        note = "Force quit " + process.name + " and what it started: " + String(stopped) + " of " + String(order.count) + "."
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { MainActor.assumeIsolated { ProcessTools.shared.refresh() } }
    }

    /// Quits an app and opens it again.
    func restart(_ process: RunningProcess) {
        guard allowed(process), let app = NSRunningApplication(processIdentifier: process.id), let url = app.bundleURL else {
            if note == nil { note = process.name + " is not an app, so there is nothing to open again." }
            return
        }
        app.terminate()
        let pid = process.id
        DispatchQueue.global(qos: .userInitiated).async {
            // Up to eight seconds for the app to finish quitting.
            for _ in 0..<80 where kill(pid, 0) == 0 { usleep(100_000) }
            DispatchQueue.main.async {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
                MainActor.assumeIsolated { ProcessTools.shared.refresh() }
            }
        }
        note = "Restarting " + process.name + "."
    }

    func process(_ pid: pid_t) -> RunningProcess? { processes.first { $0.id == pid } }

    /// Stops what listens on a port.
    func free(_ port: ListeningPort) {
        guard let owner = process(port.pid) else {
            note = "The process on port " + String(port.port) + " is gone."
            refresh()
            return
        }
        quit(owner)
    }

    func showDemo() {
        processes = [
            RunningProcess(id: 612, parent: 1, name: "Safari", path: "/Applications/Safari.app/Contents/MacOS/Safari", user: "you", cpu: 0.42, memory: 1.3e9),
            RunningProcess(id: 701, parent: 1, name: "node", path: "/opt/homebrew/bin/node", user: "you", cpu: 0.18, memory: 4.1e8),
            RunningProcess(id: 544, parent: 1, name: "Music", path: "/System/Applications/Music.app/Contents/MacOS/Music", user: "you", cpu: 0.06, memory: 3.2e8),
            RunningProcess(id: 388, parent: 1, name: "Finder", path: "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder", user: "you", cpu: 0.01, memory: 2.4e8),
        ]
        ports = [
            ListeningPort(port: 3000, address: "*", pid: 701, command: "node"),
            ListeningPort(port: 5432, address: "127.0.0.1", pid: 820, command: "postgres"),
            ListeningPort(port: 8080, address: "127.0.0.1", pid: 904, command: "python3"),
        ]
    }
}
