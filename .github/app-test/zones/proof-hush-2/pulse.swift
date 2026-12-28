import AppKit
import ApplicationServices
// Temporary: pulse SECONDS : started just before Perch. When Perch is there, when its first window is on the screen, and how long its main thread lets a question wait.
setvbuf(stdout, nil, _IOLBF, 0)
let sec = Double(CommandLine.arguments.dropFirst().first ?? "10") ?? 10
func now() -> Double { ProcessInfo.processInfo.systemUptime }
let t0 = now()
func perch() -> pid_t? { NSRunningApplication.runningApplications(withBundleIdentifier: "dev.perch.Perch").first(where: { !$0.isTerminated })?.processIdentifier }
var pid: pid_t = 0
while now() - t0 < sec { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)); if let p = perch() { pid = p; break } }
guard pid != 0 else { print("VOID Perch never came"); exit(1) }
let born = now()
let app = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(app, 10)
var dock: Double?, waits: [(Double, Double)] = [], failed = 0
while now() - born < sec {
    if dock == nil {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        if list.contains(where: { w in guard let o = w["kCGWindowOwnerPID"] as? Int, o == Int(pid), let b = w["kCGWindowBounds"] as? [String: Double] else { return false }; return (b["Width"] ?? 0) > 500 && (b["Height"] ?? 0) < 400 }) { dock = now() - born }
    }
    let a = now(); var v: CFTypeRef?
    let r = AXUIElementCopyAttributeValue(app, "AXRole" as CFString, &v)
    let w = now() - a
    if r == .success { waits.append((a - born, w)) } else { failed += 1 }
    usleep(10_000)
}
func ms(_ v: [Double]) -> String { String(Int((v.max() ?? 0) * 1000)) }
let long = waits.filter { $0.1 > 0.05 }, late = waits.filter { $0.0 > 3 }
let sum = Int(long.map { $0.1 }.reduce(0.0, +) * 1000), lateSum = Int(late.map { $0.1 }.filter { $0 > 0.05 }.reduce(0.0, +) * 1000)
let shown: String = dock == nil ? "never" : String(format: "%.2f", dock!)
let each: [String] = long.prefix(24).map { String(format: "%.1f:%.0f", $0.0, $0.1 * 1000) }
print("PULSE first wide window after \(shown) s; \(waits.count) questions, \(failed) without an answer; longest wait \(ms(waits.map { $0.1 })) ms; \(long.count) waits over 50 ms, together \(sum) ms; after the first 3 s: longest \(ms(late.map { $0.1 })) ms, together \(lateSum) ms | \(each.joined(separator: " "))")
