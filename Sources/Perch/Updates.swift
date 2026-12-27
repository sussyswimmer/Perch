import AppKit
import Security
import SwiftUI

// Updates from GitHub.
//
// Once a day Perch asks GitHub for the newest release of sussyswimmer/Perch. When that release is
// newer than this copy, a window offers it: Install and Relaunch, Later, or Skip This Version.
//
// Installing downloads the release's Perch.zip, unpacks it beside this copy and checks it before
// it goes anywhere: the same bundle identifier, a newer version, and a valid signature made with
// the same certificate as this copy (this copy's designated requirement). Only then does it take
// this copy's place, and Perch quits and opens the new copy. A copy signed ad-hoc has no
// certificate to compare, so it offers the download page instead. So does a copy that macOS runs
// from a read-only place, or one in a folder Perch cannot write to.
//
// What leaves the Mac: one request a day to api.github.com, with "Perch/<version>" as the user
// agent, and the download. Nothing else.

enum UpdateSource {
    static let latest = URL(string: "https://api.github.com/repos/sussyswimmer/Perch/releases/latest")!
    static let page = URL(string: "https://github.com/sussyswimmer/Perch/releases/latest")!
    /// The file of a release that holds the app. Scripts/package.sh makes it.
    static let asset = "Perch.zip"
    static let checkEvery: TimeInterval = 24 * 3600
    /// A download larger than this is not a copy of Perch.
    static let largest: Int64 = 1_000_000_000
}

struct PerchRelease: Equatable {
    let version: String
    let notes: String
    let page: URL
    /// Perch.zip of the release, or nil when the release has none.
    let download: URL?
    let size: Int64
}

struct UpdateProblem: Error {
    let text: String
    var cancelled = false

    init(_ text: String, cancelled: Bool = false) {
        self.text = text
        self.cancelled = cancelled
    }
}

enum PerchVersion {
    /// "v0.5.1" is [0, 5, 1]. What follows the digits of a part ("1-beta") is left out.
    static func parts(_ text: String) -> [Int] {
        var s = Substring(text.trimmingCharacters(in: .whitespaces))
        if s.first == "v" || s.first == "V" { s = s.dropFirst() }
        return s.split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
    }

    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let a = parts(candidate), b = parts(current)
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    static func plain(_ tag: String) -> String {
        tag.first == "v" || tag.first == "V" ? String(tag.dropFirst()) : tag
    }
}

@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    enum Phase: Equatable {
        case idle
        case checking
        case upToDate
        case available(PerchRelease)
        case downloading(PerchRelease, received: Int64, total: Int64)
        case installing(PerchRelease)
        case failed(String, PerchRelease?)
    }

    @AppStorage("updates.automatic") var automatic = true
    @AppStorage("updates.checkedAt") private var checkedAt: Double = 0
    @AppStorage("updates.skipped") private var skipped = ""
    @Published private(set) var phase: Phase = .idle
    /// True when an update to this version opened this copy (the What's New page opens then).
    private(set) var justUpdated = false
    private var timer: Timer?
    private var download: UpdateDownload?

    private init() {}

    nonisolated static var current: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    var lastChecked: Date? { checkedAt > 0 ? Date(timeIntervalSince1970: checkedAt) : nil }

    var busy: Bool {
        switch phase {
        case .checking, .downloading, .installing: return true
        default: return false
        }
    }

    /// The release on offer, also after an install of it failed.
    var offered: PerchRelease? {
        switch phase {
        case .available(let release): return release
        case .failed(_, let release): return release
        default: return nil
        }
    }

    // MARK: Checking

    /// Starts the daily check. Called once Perch is running in earnest.
    func start() {
        guard timer == nil else { return }
        // Read now, while the bundle on disk is still the one that is running.
        _ = Self.launchRequirement
        let defaults = UserDefaults.standard
        if let installed = defaults.string(forKey: "updates.installed") {
            defaults.removeObject(forKey: "updates.installed")
            if installed == Self.current {
                justUpdated = true
                NoticeCenter.shared.post(.info(symbol: "arrow.down.circle", title: "Perch " + installed, detail: "Updated"), hold: 4)
                // The new copy opened, so the previous one, kept until now, can go.
                if let leftover = defaults.string(forKey: "updates.leftover"), leftover.contains("/TemporaryItems/") {
                    try? FileManager.default.removeItem(atPath: leftover)
                }
            }
            defaults.removeObject(forKey: "updates.leftover")
        }
        // Not at the very start: Perch has enough to do then, and the network may not be up yet.
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) {
            MainActor.assumeIsolated { Updater.shared.tick() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in
            MainActor.assumeIsolated { Updater.shared.tick() }
        }
    }

    /// Runs a check that is due, after the switch was turned on.
    func apply() {
        guard timer != nil else { return }
        tick()
    }

    private func tick() {
        guard automatic, Date().timeIntervalSince1970 - checkedAt >= UpdateSource.checkEvery else { return }
        Task { await check(asked: false, window: false) }
    }

    /// Asks GitHub for the newest release. asked: a person asked, so a skipped version is offered
    /// too. window: the update window shows at once, with the answer in it.
    func check(asked: Bool, window: Bool) async {
        if window { UpdateWindow.shared.show(activate: true) }
        guard !busy else { return }
        phase = .checking
        let answer = await Self.fetchLatest()
        switch answer {
        case .success(let release):
            // Only an answer counts: after a failure the hourly tick tries again.
            checkedAt = Date().timeIntervalSince1970
            guard let release, PerchVersion.isNewer(release.version, than: Self.current) else {
                phase = .upToDate
                return
            }
            phase = .available(release)
            // A check nobody asked for does not take the keyboard from the app in front, so a
            // Return typed there cannot start the install.
            if asked || release.version != skipped { UpdateWindow.shared.show(activate: asked) }
        case .failure(let problem):
            phase = .failed(problem.text, nil)
        }
    }

    /// A fixed phase for --update-shot.
    func showDemo(_ phase: Phase) {
        self.phase = phase
    }

    func skip(_ release: PerchRelease) {
        skipped = release.version
    }

    nonisolated static func fetchLatest() async -> Result<PerchRelease?, UpdateProblem> {
        var request = URLRequest(url: UpdateSource.latest, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Perch/" + current, forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request), let http = response as? HTTPURLResponse else {
            return .failure(UpdateProblem("GitHub could not be reached."))
        }
        // No release yet.
        if http.statusCode == 404 { return .success(nil) }
        guard http.statusCode == 200 else {
            return .failure(UpdateProblem("GitHub answered with error " + String(http.statusCode) + "."))
        }
        guard let release = parse(data, allowFile: false) else {
            return .failure(UpdateProblem("GitHub's answer could not be read."))
        }
        return .success(release)
    }

    /// A release from GitHub's JSON. allowFile lets --update-test point at a zip on this Mac.
    nonisolated static func parse(_ data: Data, allowFile: Bool) -> PerchRelease? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              json["draft"] as? Bool != true, json["prerelease"] as? Bool != true
        else { return nil }
        var download: URL?
        var size: Int64 = 0
        for asset in json["assets"] as? [[String: Any]] ?? [] where asset["name"] as? String == UpdateSource.asset {
            guard let link = (asset["browser_download_url"] as? String).flatMap(URL.init(string:)) else { continue }
            guard link.scheme == "https" || (allowFile && link.isFileURL) else { continue }
            download = link
            size = (asset["size"] as? NSNumber)?.int64Value ?? 0
        }
        let page = (json["html_url"] as? String).flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
        return PerchRelease(
            version: PerchVersion.plain(tag),
            notes: json["body"] as? String ?? "",
            page: page ?? UpdateSource.page,
            download: download,
            size: size
        )
    }

    // MARK: Installing

    /// Downloads, checks and installs the release on offer, then quits and opens the new copy.
    func install() {
        guard !busy, let release = offered else { return }
        guard let link = release.download else {
            NSWorkspace.shared.open(release.page)
            return
        }
        if let reason = Self.cannotInstallHere() {
            phase = .failed(reason, release)
            return
        }
        // Busy from this moment, so a second click starts nothing.
        phase = .downloading(release, received: 0, total: release.size)
        Task { await install(release, from: link, into: Bundle.main.bundleURL, reopen: true) }
    }

    func cancel() {
        download?.cancel()
    }

    /// The steps of an install. Returns why it stopped, or nil once the new copy is in place.
    /// --update-test runs them on a copy of Perch, from a zip on this Mac, and does not reopen.
    @discardableResult
    func install(_ release: PerchRelease, from link: URL, into target: URL, reopen: Bool) async -> String? {
        let files = FileManager.default
        let work: URL
        do {
            // On the same volume as the app, so the new copy moves into place in one step.
            work = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: target, create: true)
        } catch {
            return fail("Perch could not make a folder for the download. " + error.localizedDescription, release)
        }
        phase = .downloading(release, received: 0, total: release.size)
        // GitHub says the size of the file; a download that grows past it is not that file.
        let limit = release.size > 0 ? release.size + 1_000_000 : UpdateSource.largest
        let download = UpdateDownload(url: link, to: work.appendingPathComponent(UpdateSource.asset), limit: limit) { received, total in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let updater = Updater.shared
                    guard case .downloading(let shown, _, _) = updater.phase, shown == release else { return }
                    updater.phase = .downloading(release, received: received, total: total > 0 ? total : release.size)
                }
            }
        }
        self.download = download
        let fetched = await download.run()
        self.download = nil
        let zip: URL
        switch fetched {
        case .success(let file):
            zip = file
        case .failure(let problem):
            try? files.removeItem(at: work)
            if problem.cancelled {
                phase = .available(release)
                return "cancelled"
            }
            return fail(problem.text, release)
        }

        phase = .installing(release)
        let current = Self.current
        let unpacked = await Task.detached { Self.unpack(zip, in: work, newerThan: current) }.value
        let app: URL
        switch unpacked {
        case .success(let found):
            app = found
        case .failure(let problem):
            try? files.removeItem(at: work)
            return fail(problem.text, release)
        }
        do {
            // One step: the new copy and this one trade places, so the folder never lacks a Perch.
            // Nothing moves when it fails.
            try Self.exchange(app, target)
        } catch {
            try? files.removeItem(at: work)
            return fail("Perch could not replace itself. " + error.localizedDescription, release)
        }
        // Checked again where it now is, so nothing can have changed it between the check and the move.
        let placed = await Task.detached { Self.verify(app: target, newerThan: current) }.value
        if let problem = placed {
            if (try? Self.exchange(app, target)) != nil {
                try? files.removeItem(at: work)
                return fail(problem, release)
            }
            // The trade back failed: the previous copy stays where it is, and the message says where.
            return fail(problem + " The previous Perch is at " + app.path + ".", release)
        }
        guard reopen else {
            try? files.removeItem(at: work)
            return nil
        }
        // The previous copy stays until the new one has opened (start() removes it then).
        UserDefaults.standard.set(release.version, forKey: "updates.installed")
        UserDefaults.standard.set(work.path, forKey: "updates.leftover")
        restart(at: target, version: release.version)
        return nil
    }

    private func fail(_ text: String, _ release: PerchRelease?) -> String {
        phase = .failed(text, release)
        return text
    }

    /// Why this copy cannot replace itself, or nil when it can.
    nonisolated static func cannotInstallHere() -> String? {
        let app = Bundle.main.bundleURL
        if app.path.contains("/AppTranslocation/") {
            return "macOS runs this copy of Perch from a read-only place. Move Perch to Applications, open it from there, and try again."
        }
        guard app.pathExtension == "app" else { return "This copy of Perch is not an app bundle." }
        let folder = app.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: folder.path) else {
            return "Perch cannot write to " + folder.lastPathComponent + ", the folder it is in."
        }
        guard ownRequirement() != nil else {
            return "This copy of Perch is signed ad-hoc, so it cannot tell who signed a download."
        }
        return nil
    }

    /// Unpacks Perch.zip into the work folder and checks the app in it.
    nonisolated static func unpack(_ zip: URL, in work: URL, newerThan current: String) -> Result<URL, UpdateProblem> {
        // Every entry must sit inside Perch.app, with no way out of the folder it unpacks into.
        let listing = runProcess("/usr/bin/zipinfo", ["-1", zip.path])
        let entries = listing.output.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
        let stray = entries.contains { entry in
            !entry.hasPrefix("Perch.app/") || entry.split(separator: "/").contains("..")
        }
        guard listing.status == 0, !entries.isEmpty else {
            return .failure(UpdateProblem("The download is damaged or not complete."))
        }
        guard !stray else {
            return .failure(UpdateProblem("The download holds more than Perch.app."))
        }
        let folder = work.appendingPathComponent("unpacked", isDirectory: true)
        guard runProcess("/usr/bin/ditto", ["-x", "-k", zip.path, folder.path]).status == 0 else {
            return .failure(UpdateProblem("The download could not be unpacked."))
        }
        let app = folder.appendingPathComponent("Perch.app", isDirectory: true)
        let kind = try? app.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard kind?.isDirectory == true, kind?.isSymbolicLink != true else {
            return .failure(UpdateProblem("The download holds no Perch.app."))
        }
        if let problem = verify(app: app, newerThan: current) { return .failure(UpdateProblem(problem)) }
        return .success(app)
    }

    /// This copy's designated requirement, when it names a certificate. The requirement of an
    /// ad-hoc signature is the hash of that one build, which no other build meets.
    nonisolated static func ownRequirement() -> SecRequirement? { launchRequirement }

    /// Read once, before an update can replace the bundle on disk.
    private nonisolated static let launchRequirement: SecRequirement? = readOwnRequirement()

    private nonisolated static func readOwnRequirement() -> SecRequirement? {
        var code: SecCode?
        guard SecCodeCopySelf(SecCSFlags(), &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, SecCSFlags(), &staticCode) == errSecSuccess, let staticCode else { return nil }
        var requirement: SecRequirement?
        guard SecCodeCopyDesignatedRequirement(staticCode, SecCSFlags(), &requirement) == errSecSuccess, let requirement else { return nil }
        var text: CFString?
        guard SecRequirementCopyString(requirement, SecCSFlags(), &text) == errSecSuccess, let text else { return nil }
        let words = text as String
        guard words.contains("certificate"), !words.contains("cdhash") else { return nil }
        return requirement
    }

    /// Why a copy of Perch.app must not be installed, or nil when it may: its signature is valid,
    /// made by the signer of this copy, it is Perch, and it is newer than newerThan when that is given.
    nonisolated static func verify(app: URL, newerThan current: String?) -> String? {
        guard let requirement = ownRequirement() else {
            return "This copy of Perch is signed ad-hoc, so it cannot tell who signed a download."
        }
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, SecCSFlags(), &code) == errSecSuccess, let code else {
            return "The download is not an app macOS can read."
        }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        let status = SecStaticCodeCheckValidity(code, flags, requirement)
        guard status == errSecSuccess else {
            return "The download is not signed by the maker of this copy of Perch (" + String(status) + "), so it was not installed."
        }
        let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")) as? [String: Any] ?? [:]
        guard info["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier else {
            return "The download is not Perch."
        }
        if let current {
            let version = info["CFBundleShortVersionString"] as? String ?? "0"
            guard PerchVersion.isNewer(version, than: current) else {
                return "The download (" + version + ") is not newer than this copy (" + current + ")."
            }
        }
        return nil
    }

    /// Trades the places of two folders in one step (rename with RENAME_SWAP). Both must be on one
    /// volume; the work folder is made on the app's volume for that.
    nonisolated static func exchange(_ a: URL, _ b: URL) throws {
        guard renamex_np(a.path, b.path, UInt32(RENAME_SWAP)) == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
    }

    /// Opens the new copy, then quits. macOS starts the new copy as an app of its own, so nothing
    /// this copy does on its way out can stop it. It waits until this copy is gone (AfterUpdate)
    /// and takes over at once, and the system Dock stays hidden in between.
    private func restart(at app: URL, version: String) {
        AfterUpdate.open(app, extra: []) { [weak self] opened in
            if opened {
                AppDelegate.shared?.quitForUpdate()
            } else {
                self?.reopenAfterQuit(app, version: version)
            }
        }
    }

    /// When macOS would not open the new copy: quit the normal way, so the system Dock comes
    /// back, and open the new copy once this one is gone.
    private func reopenAfterQuit(_ app: URL, version: String) {
        let reopen = Process()
        reopen.executableURL = URL(fileURLWithPath: "/bin/sh")
        // open starts the new copy only once this one is gone; before that it would bring this one forward.
        reopen.arguments = [
            "-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; /usr/bin/open \"$0\"",
            app.path, String(ProcessInfo.processInfo.processIdentifier),
        ]
        do {
            try reopen.run()
        } catch {
            phase = .failed("Perch " + version + " is installed. Quit Perch and open it again to use it.", nil)
            return
        }
        NSApp.terminate(nil)
        // Still here: something held the quit back. The new copy opens once Perch does quit.
        phase = .failed("Perch " + version + " is installed and opens when Perch quits.", nil)
    }

    // MARK: Words for Settings and the menu

    var menuTitle: String {
        if let release = offered, release.download != nil { return "Install Perch " + release.version + "…" }
        return "Check for Updates…"
    }

    func menuAction() {
        if offered != nil {
            offerAgain()
        } else {
            Task { await check(asked: true, window: true) }
        }
    }

    /// Shows the release on offer, ready to install. After an install that failed, the window
    /// would show that failure again and leave no way to try once more.
    func offerAgain() {
        if case .failed(_, let release?) = phase { phase = .available(release) }
        UpdateWindow.shared.show()
    }

    var status: (text: String, symbol: String) {
        switch phase {
        case .idle:
            guard let lastChecked else { return ("Not checked yet", "clock") }
            return ("Last checked " + lastChecked.formatted(.relative(presentation: .named)), "clock")
        case .checking:
            return ("Checking…", "arrow.triangle.2.circlepath")
        case .upToDate:
            return ("Perch is up to date", "checkmark.circle")
        case .available(let release):
            return ("Perch " + release.version + " is available", "arrow.down.circle")
        case .downloading(let release, _, _):
            return ("Downloading Perch " + release.version + "…", "arrow.down.circle")
        case .installing(let release):
            return ("Installing Perch " + release.version + "…", "arrow.down.circle")
        case .failed(let text, _):
            return (text, "exclamationmark.triangle")
        }
    }
}

// MARK: Hand-over

/// How an update hands over from the copy it replaced to the new one.
///
/// The old copy asks macOS to open a second copy of the app, with "--after-update <its pid>".
/// The new copy finishes launching, waits until the old one has quit, and only then starts the
/// dock, the notch and the rest, so the two never write the same files at once. An old copy that
/// has not quit after six seconds is asked again, and stopped after ten.
@MainActor
enum AfterUpdate {
    static let flag = "--after-update"
    private static var previousPid: pid_t = 0
    private static var watch: DispatchSourceProcess?
    private static var then: (@MainActor () -> Void)?

    /// The copy this one takes over from, when an update opened it.
    static var previous: pid_t? {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: flag), args.indices.contains(index + 1),
              let pid = pid_t(args[index + 1]), pid > 1, pid != getpid()
        else { return nil }
        return pid
    }

    /// Opens app as a new copy that takes over from this one. done(true) once macOS has started it.
    static func open(_ app: URL, extra: [String], done: @escaping @MainActor (Bool) -> Void) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        // This copy is in front (its Install button was just clicked), so the new one may come
        // forward with the What's New page.
        configuration.activates = true
        configuration.addsToRecentItems = false
        configuration.arguments = [flag, String(getpid())] + extra
        var answered = false
        let answer: @MainActor (Bool) -> Void = { opened in
            guard !answered else { return }
            answered = true
            done(opened)
        }
        NSWorkspace.shared.openApplication(at: app, configuration: configuration) { running, error in
            let opened = running != nil && error == nil
            DispatchQueue.main.async { MainActor.assumeIsolated { answer(opened) } }
        }
        // macOS answers in well under a second. Without an answer, a new copy that is running
        // all the same counts; otherwise the caller falls back.
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { MainActor.assumeIsolated { answer(otherCopy(than: 0)) } }
    }

    /// Runs go once the copy with this pid has quit.
    static func wait(for pid: pid_t, then go: @escaping @MainActor () -> Void) {
        then = go
        previousPid = pid
        guard isPerch(pid) else { return proceed() }
        let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        source.setEventHandler { MainActor.assumeIsolated { proceed() } }
        watch = source
        source.resume()
        // It may have quit between the first look and the watch.
        guard isPerch(pid) else { return proceed() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
            MainActor.assumeIsolated { if then != nil, isPerch(pid) { kill(pid, SIGTERM) } }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
            MainActor.assumeIsolated { if then != nil, isPerch(pid) { kill(pid, SIGKILL) } }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 16) { MainActor.assumeIsolated { proceed() } }
    }

    private static func proceed() {
        watch?.cancel()
        watch = nil
        guard let go = then else { return }
        then = nil
        // Another copy got there first (the fallback of an update that waited too long for
        // macOS): it runs Perch, so this one leaves.
        if otherCopy(than: previousPid) { exit(0) }
        go()
    }

    /// True while a copy of Perch other than this one (and other than skip) is running.
    static func otherCopy(than skip: pid_t) -> Bool {
        let id = Bundle.main.bundleIdentifier ?? ""
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).contains {
            $0.processIdentifier != getpid() && $0.processIdentifier != skip && !$0.isTerminated
        }
    }

    /// True while pid is a process of this app's name that has not quit.
    private static func isPerch(_ pid: pid_t) -> Bool {
        guard kill(pid, 0) == 0 else { return false }
        var name = [CChar](repeating: 0, count: 256)
        guard proc_name(pid, &name, UInt32(name.count)) > 0 else { return false }
        return String(cString: name) == ProcessInfo.processInfo.processName
    }

    /// --relaunch-probe <file>: the copy that --relaunch-test opened notes that it took over, and quits.
    static func probe() -> Bool {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--relaunch-probe"), args.indices.contains(index + 1) else { return false }
        note("took over", to: args[index + 1])
        exit(0)
    }

    /// One line in a --relaunch-test file: the time, this process, what happened.
    static func note(_ text: String, to path: String) {
        let line = String(format: "%.3f pid %d %@\n", Date().timeIntervalSince1970, getpid(), text)
        if let handle = FileHandle(forWritingAtPath: path) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? line.write(toFile: path, atomically: true, encoding: .utf8)
        }
    }
}

// MARK: Download

/// One download with its progress. The async calls of URLSession report no progress, so this
/// goes through a delegate.
final class UpdateDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let url: URL
    private let destination: URL
    private let limit: Int64
    private let progress: @Sendable (Int64, Int64) -> Void
    private let lock = NSLock()
    private var session: URLSession?
    private var continuation: CheckedContinuation<Result<URL, UpdateProblem>, Never>?
    private var outcome: Result<URL, UpdateProblem>?
    private var cancelled = false

    init(url: URL, to destination: URL, limit: Int64, progress: @escaping @Sendable (Int64, Int64) -> Void) {
        self.url = url
        self.destination = destination
        self.limit = limit
        self.progress = progress
    }

    func run() async -> Result<URL, UpdateProblem> {
        await withCheckedContinuation { continuation in
            lock.lock()
            if cancelled {
                lock.unlock()
                continuation.resume(returning: .failure(UpdateProblem("Cancelled", cancelled: true)))
                return
            }
            self.continuation = continuation
            let session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
            self.session = session
            lock.unlock()
            var request = URLRequest(url: url, timeoutInterval: 60)
            request.setValue("Perch/" + Updater.current, forHTTPHeaderField: "User-Agent")
            session.downloadTask(with: request).resume()
        }
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let session = self.session
        lock.unlock()
        session?.invalidateAndCancel()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if totalBytesWritten > limit || totalBytesExpectedToWrite > limit {
            lock.lock()
            outcome = .failure(UpdateProblem("The download is far larger than Perch, so it was stopped."))
            lock.unlock()
            downloadTask.cancel()
            return
        }
        progress(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // The file at location is gone once this returns, so it moves now.
        let result: Result<URL, UpdateProblem>
        if let http = downloadTask.response as? HTTPURLResponse, http.statusCode != 200 {
            result = .failure(UpdateProblem("The download failed with error " + String(http.statusCode) + "."))
        } else {
            do {
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.moveItem(at: location, to: destination)
                result = .success(destination)
            } catch {
                result = .failure(UpdateProblem("The download could not be saved. " + error.localizedDescription))
            }
        }
        lock.lock()
        if outcome == nil { outcome = result }
        lock.unlock()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let result: Result<URL, UpdateProblem>
        if cancelled {
            result = .failure(UpdateProblem("Cancelled", cancelled: true))
        } else if let outcome {
            result = outcome
        } else if let error {
            result = .failure(UpdateProblem("The download stopped. " + error.localizedDescription))
        } else {
            result = .failure(UpdateProblem("The download ended without a file."))
        }
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()
        session.finishTasksAndInvalidate()
        continuation?.resume(returning: result)
    }
}

// MARK: Window

/// The window that offers an update, and shows the download and install.
@MainActor
final class UpdateWindow: NSObject, NSWindowDelegate {
    static let shared = UpdateWindow()

    private(set) var window: NSWindow?

    /// activate: false puts the window in front without taking the keyboard from the app in front.
    func show(activate: Bool = true) {
        if let window {
            present(window, activate: activate)
            return
        }
        let hosting = NSHostingController(rootView: UpdateView())
        let window = perchWindow(hosting, title: "Perch Update", delegate: self)
        window.center()
        self.window = window
        present(window, activate: activate)
    }

    private func present(_ window: NSWindow, activate: Bool) {
        if activate {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        } else {
            window.orderFrontRegardless()
        }
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        // Closing the window stops a download. An install that is checking or moving goes on.
        Updater.shared.cancel()
    }
}

struct UpdateView: View {
    @ObservedObject private var updater = Updater.shared

    var body: some View {
        VStack(spacing: 0) {
            // The film's lines across the top. While Perch checks, downloads or installs, light
            // drifts along them.
            LineField(shape: .rise, size: 0.5, x: 0.66, y: 0.62, light: updater.busy ? .drift : .pointer)
                .frame(height: 72)
                .overlay(alignment: .bottom) { FilmRule() }
            HStack(alignment: .top, spacing: 16) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 10) {
                    content
                }
                .frame(width: 400, alignment: .leading)
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
        .background(Film.ground)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .tint(Film.ink)
    }

    private func title(_ text: String) -> some View {
        Text(text).filmHeading(18).foregroundStyle(Film.ink)
    }

    @ViewBuilder
    private var content: some View {
        switch updater.phase {
        case .idle, .checking:
            title("Checking for updates…")
            buttons {
                Button("Cancel") { UpdateWindow.shared.close() }
                    .buttonStyle(FilmButtonStyle(kind: .secondary))
                    .keyboardShortcut(.cancelAction)
            }
        case .upToDate:
            title("Perch is up to date")
            Text("Version " + Updater.current + " is the newest.").foregroundStyle(Film.secondary)
            buttons {
                Button("OK") { UpdateWindow.shared.close() }
                    .buttonStyle(FilmButtonStyle(kind: .primary))
                    .keyboardShortcut(.defaultAction)
            }
        case .available(let release):
            title("Perch " + release.version + " is available")
            Text("You have " + Updater.current + ".").foregroundStyle(Film.secondary)
            notes(release)
            HStack(spacing: 8) {
                Button("Skip This Version") {
                    updater.skip(release)
                    UpdateWindow.shared.close()
                }
                .buttonStyle(FilmButtonStyle(kind: .quiet))
                Spacer()
                Button("Later") { UpdateWindow.shared.close() }
                    .buttonStyle(FilmButtonStyle(kind: .secondary))
                    .keyboardShortcut(.cancelAction)
                Button(release.download == nil ? "Open Download Page" : "Install and Relaunch") { updater.install() }
                    .buttonStyle(FilmButtonStyle(kind: .primary))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        case .downloading(let release, let received, let total):
            title("Downloading Perch " + release.version + "…")
            UpdateBar(value: total > 0 ? min(Double(received) / Double(total), 1) : nil)
            Text(Self.bytes(received) + (total > 0 ? " of " + Self.bytes(total) : ""))
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(Film.secondary)
            buttons {
                Button("Cancel") { updater.cancel() }
                    .buttonStyle(FilmButtonStyle(kind: .secondary))
                    .keyboardShortcut(.cancelAction)
            }
        case .installing(let release):
            title("Installing Perch " + release.version + "…")
            Text("Perch quits and opens again.").foregroundStyle(Film.secondary)
        case .failed(let text, let release):
            title(release.map { "Perch " + $0.version + " was not installed" } ?? "Perch could not check for updates")
            Label(text, systemImage: "exclamationmark.triangle")
                .foregroundStyle(Film.secondary)
                .fixedSize(horizontal: false, vertical: true)
            buttons {
                Button("Close") { UpdateWindow.shared.close() }
                    .buttonStyle(FilmButtonStyle(kind: .secondary))
                    .keyboardShortcut(.cancelAction)
                if release?.download != nil {
                    Button("Try Again") { updater.install() }
                        .buttonStyle(FilmButtonStyle(kind: .secondary))
                }
                Button("Open Download Page") {
                    NSWorkspace.shared.open(release?.page ?? UpdateSource.page)
                    UpdateWindow.shared.close()
                }
                .buttonStyle(FilmButtonStyle(kind: .primary))
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func buttons<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 8) {
            Spacer()
            content()
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private func notes(_ release: PerchRelease) -> some View {
        let text = Self.notesText(release.notes)
        if !text.characters.isEmpty {
            ScrollView {
                Text(text)
                    .foregroundStyle(Film.secondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .frame(height: 170)
            .filmPane()
        }
    }

    /// Release notes are Markdown. Headings become bold lines and list marks become bullets;
    /// bold, links and code inside a line stay.
    static func notesText(_ notes: String) -> AttributedString {
        let lines = notes.replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> String in
                let trimmed = line.drop(while: { $0 == " " })
                if trimmed.hasPrefix("#") {
                    let heading = trimmed.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
                    return heading.isEmpty ? "" : "**" + heading + "**"
                }
                if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") { return "• " + trimmed.dropFirst(2) }
                return String(line)
            }
        let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }

    static func bytes(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }
}

/// How much of the download has come: a white line along a hairline. Without a size, the hairline
/// alone; the lines above carry the motion.
private struct UpdateBar: View {
    let value: Double?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Film.hairline)
                Capsule().fill(Film.ink).frame(width: geo.size.width * CGFloat(min(max(value ?? 0, 0), 1)))
            }
        }
        .frame(height: 2)
        .animation(Film.ease, value: value)
        .accessibilityElement()
        .accessibilityLabel("Downloaded")
        .accessibilityValue(value.map { String(Int(($0 * 100).rounded())) + "%" } ?? "")
    }
}

// MARK: Settings

/// The Updates block of Settings > General.
struct UpdatesSection: View {
    @ObservedObject private var updater = Updater.shared

    var body: some View {
        SettingsSection("Updates") {
            FeatureToggle("updates")
            SettingsRow("Perch " + Updater.current) {
                if let release = updater.offered, release.download != nil {
                    Button("Install " + release.version + "…") { updater.offerAgain() }
                        .buttonStyle(FilmButtonStyle(kind: .secondary))
                        .disabled(updater.busy)
                }
                Button("Check Now") { Task { await updater.check(asked: true, window: false) } }
                    .buttonStyle(FilmButtonStyle(kind: .secondary))
                    .disabled(updater.busy)
                if WhatsNew.shared.hasPages {
                    Button("What's New") { WhatsNew.shared.show() }
                        .buttonStyle(FilmButtonStyle(kind: .secondary))
                }
            }
            let status = updater.status
            SettingsStatus(text: status.text, symbol: status.symbol)
        }
    }
}

// MARK: Checks from the command line

/// --update-check                asks GitHub for the newest release and prints what this copy would do
/// --update-verify <app>         checks a Perch.app the way a download is checked (version left out)
/// --update-test <release.json>  installs over this copy from a release in GitHub's JSON whose
///                               Perch.zip is a file:// link, and does not reopen
/// --update-shot <dir>           pictures of the update window (update-available.png, -downloading, -failed, -current)
@MainActor
enum UpdateCheck {
    static func run() -> Bool {
        let args = CommandLine.arguments
        if args.contains("--update-check") {
            Task {
                print("this copy: " + Updater.current + " at " + Bundle.main.bundlePath)
                switch await Updater.fetchLatest() {
                case .success(nil):
                    print("no release on GitHub")
                case .success(let release?):
                    let newer = PerchVersion.isNewer(release.version, than: Updater.current)
                    let from = release.download?.absoluteString ?? "no \(UpdateSource.asset)"
                    let verdict = newer ? "newer: it would be offered" : "not newer: up to date"
                    print("newest release: \(release.version), \(from), \(release.size) bytes, \(verdict)")
                case .failure(let problem):
                    print("check failed: " + problem.text)
                }
                print(Updater.cannotInstallHere().map { "cannot install here: " + $0 } ?? "can install in place")
                exit(0)
            }
            return true
        }
        if let path = CommandLine.value(after: "--update-verify") {
            print(Updater.verify(app: URL(fileURLWithPath: path), newerThan: nil) ?? "passes: valid signature, same signer, same bundle identifier")
            exit(0)
        }
        if let path = CommandLine.value(after: "--update-test") {
            guard let data = FileManager.default.contents(atPath: path),
                  let release = Updater.parse(data, allowFile: true), let link = release.download
            else {
                print("no release with a " + UpdateSource.asset + " link in " + path)
                exit(1)
            }
            if let reason = Updater.cannotInstallHere() {
                print("cannot install here: " + reason)
                exit(1)
            }
            Task {
                let problem = await Updater.shared.install(release, from: link, into: Bundle.main.bundleURL, reopen: false)
                print(problem.map { "not installed: " + $0 } ?? "installed " + release.version + " at " + Bundle.main.bundlePath)
                exit(problem == nil ? 0 : 1)
            }
            return true
        }
        if let path = CommandLine.value(after: "--relaunch-test") {
            // Opens a second copy of this Perch the way an update does, and quits. The second copy
            // notes when it takes over (AfterUpdate.probe) and quits too. Times go to <file>.
            AfterUpdate.note("asked", to: path)
            AfterUpdate.open(Bundle.main.bundleURL, extra: ["--relaunch-probe", path]) { opened in
                AfterUpdate.note(opened ? "opened" : "not opened", to: path)
                exit(opened ? 0 : 1)
            }
            return true
        }
        if let directory = CommandLine.value(after: "--update-shot") {
            shots(to: directory)
            return true
        }
        return false
    }

    private static func shots(to directory: String) {
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let release = PerchRelease(
            version: "0.5.0",
            notes: "## New\n- The dock remembers each display\n- **Faster** notch panel\n\n## Fixed\n- Clipboard history kept duplicates",
            page: UpdateSource.page, download: UpdateSource.page, size: 84_000_000
        )
        let phases: [(String, Updater.Phase)] = [
            ("update-available", .available(release)),
            ("update-downloading", .downloading(release, received: 31_000_000, total: 84_000_000)),
            ("update-failed", .failed("Perch cannot write to Applications, the folder it is in.", release)),
            ("update-current", .upToDate),
        ]
        var index = 0
        func next() {
            guard index < phases.count else { exit(0) }
            let (name, phase) = phases[index]
            index += 1
            Updater.shared.showDemo(phase)
            UpdateWindow.shared.show()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                MainActor.assumeIsolated {
                    if let window = UpdateWindow.shared.window {
                        AppDelegate.captureWindow(window, to: directory + "/" + name + ".png")
                    }
                    next()
                }
            }
        }
        next()
    }
}
