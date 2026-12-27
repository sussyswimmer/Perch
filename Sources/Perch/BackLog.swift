import AppKit
import ApplicationServices

/// Temporary, for the test Mac only and never merged: writes down once a second, and at every
/// notice, what macOS answers about the Accessibility permission and what TapGuard makes of it.
/// The file /tmp/perch-arm says how: "w" lets the guard wait after a notice while the permission
/// is gone, "t" also takes the looks that Perch itself does not take, from the first second on.
enum BackLog {
    private static let queue = DispatchQueue(label: "perch.backlog", qos: .userInitiated)
    private static let lock = NSLock()
    nonisolated(unsafe) private static var timer: DispatchSourceTimer?
    nonisolated(unsafe) private static var arm = ""
    nonisolated(unsafe) private static var names = Set<String>()
    nonisolated(unsafe) private static var noticed = 0.0
    nonisolated(unsafe) private static var onMain = "-"
    nonisolated(unsafe) private static var mainAt = 0.0

    static var time: Double { Date().timeIntervalSince1970 }
    static var waits: Bool { lock.withLock { arm.contains("w") } }

    /// On the main thread only.
    static var active: Bool { MainActor.assumeIsolated { NSApp?.isActive == true } }

    static func say(_ words: String) {
        let line = String(format: "BL %.4f ", time) + words + "\n"
        line.withCString { text in _ = write(2, text, strlen(text)) }
    }

    static func want(_ name: String, _ on: Bool) {
        lock.withLock { if on { names.insert(name) } else { names.remove(name) } }
    }

    static func notice(_ which: String) {
        lock.withLock { noticed = time }
        say("notice " + which)
    }

    static func begin() {
        readArm()
        say("begin pid \(getpid()) arm [\(lock.withLock { arm })]")
        let made = DispatchSource.makeTimerSource(queue: queue)
        made.schedule(deadline: .now() + 1.37, repeating: 1, leeway: .milliseconds(20))
        made.setEventHandler { tick() }
        timer = made
        made.resume()
        DispatchQueue.main.async {
            // The same notice as TapGuard hears, but never held back while another app is in front.
            CFNotificationCenterAddObserver(
                CFNotificationCenterGetDistributedCenter(), nil,
                { _, _, _, _, _ in BackLog.say("heard at once, active \(BackLog.active)") },
                "com.apple.accessibility.api" as CFString, nil, .deliverImmediately
            )
        }
    }

    private static func readArm() {
        let now = ((try? String(contentsOfFile: "/tmp/perch-arm", encoding: .utf8)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let changed: Bool = lock.withLock { defer { arm = now }; return arm != now }
        if changed { say("arm [\(now)]") }
    }

    private static func tick() {
        readArm()
        let (flags, last, wanted, main, age): (String, Double, Int, String, Double) = lock.withLock { (arm, noticed, names.count, onMain, time - mainAt) }
        let quiet = TapGuard.shared.waiting
        var parts = ["tccd=" + ["Accessibility", "PostEvent", "ListenEvent"].map { stored("kTCCService" + $0) }.joined(separator: "/")]
        if !quiet, flags.contains("t") || time - last > 8 {
            let post = CGPreflightPostEventAccess(), listen = CGPreflightListenEventAccess(), tap = TapGuard.given()
            parts.append("post=\(post ? 1 : 0) listen=\(listen ? 1 : 0) tap=\(tap ? 1 : 0) finder=\(finder())")
        }
        parts.append("axmain=\(main) mainage=" + String(format: "%.1f", age) + " wanted=\(wanted) " + TapGuard.shared.state)
        if quiet { parts.append("WAITS") }
        say("tick " + parts.joined(separator: " "))
        DispatchQueue.main.async {
            // While the guard waits nobody asks.
            let answer = TapGuard.shared.waiting ? "-" : AXIsProcessTrusted() ? "1" : "0"
            lock.withLock { onMain = answer; mainAt = time }
        }
    }

    /// What the permission service itself says at this moment, not from memory.
    private typealias Check = @convention(c) (CFString, audit_token_t, CFDictionary?) -> Bool
    private static let check: Check? = {
        guard let kit = dlopen("/System/Library/PrivateFrameworks/TCC.framework/TCC", RTLD_LAZY),
              let symbol = dlsym(kit, "TCCAccessCheckAuditToken") else { return nil }
        return unsafeBitCast(symbol, to: Check.self)
    }()
    private static let token: audit_token_t = {
        var token = audit_token_t()
        var count = mach_msg_type_number_t(MemoryLayout<audit_token_t>.size / MemoryLayout<natural_t>.size)
        _ = withUnsafeMutablePointer(to: &token) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_AUDIT_TOKEN), $0, &count)
            }
        }
        return token
    }()
    static func stored(_ service: String) -> String {
        guard let check else { return "?" }
        return check(service as CFString, token, nil) ? "1" : "0"
    }

    /// One real question to another app: its role, and what has the keys in it. 0 is an answer.
    private static func finder() -> String {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first else { return "-" }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.5)
        return [kAXRoleAttribute, kAXFocusedUIElementAttribute].map { name in
            var ref: CFTypeRef?
            return String(AXUIElementCopyAttributeValue(element, name as CFString, &ref).rawValue)
        }.joined(separator: "/")
    }
}
