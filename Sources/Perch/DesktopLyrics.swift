import AppKit
import Combine
import CryptoKit
import SwiftUI
import WebKit

// Lyrics on the desktop: the words of the song that is playing, drawn above the wallpaper and
// under every window, and lit word by word. The drawing is Undertone's overlay, a web page built
// from the Undertone folder of this repository into Resources/Lyrics. Perch shows that page in a
// web view on the desktop and tells it the song, where the player is, the lyrics and the settings.
// Perch plays the part Undertone's own core played, so there is no second app and no second icon
// in the menu bar.

// MARK: Settings

/// The settings of the overlay, with the names and the ranges the page expects
/// (Undertone/contract/contract.ts). Some fields are not read by the page any more; they stay so
/// the page gets the whole set.
struct LyricSettings: Codable, Equatable {
    /// The film's whites as the standard: the sung words full white, the line a softer white,
    /// the other lines grey. Colours a user picked are kept.
    struct Colors: Codable, Equatable {
        var lyric = "#dcdcdc"
        var highlight = "#ffffff"
        var dim = "#8c8c8c"
    }

    struct Face: Codable, Equatable {
        var family = "Fraunces"
        var weight = 700.0
    }

    /// Undertone's own global keys. Perch's keys are in Settings, Shortcuts, so these stay empty.
    struct Keys: Codable, Equatable {
        var enabled = false
        var toggleLyrics = ""
        var nudgeEarlier = ""
        var nudgeLater = ""
    }

    static let styles = ["auto", "slant", "pop", "reel", "cascade", "tape", "spotlight", "wave", "reveal", "collage", "lens", "poster"]
    /// How many of the songs nudged last the learned offset looks at.
    static let nudgedMax = 9
    static let offsetLimit = 2000.0

    static func styleTitle(_ style: String) -> String {
        style == "auto" ? "Picked for Each Song" : style.capitalized
    }

    var version = 1
    var mode = "arc"
    /// Off as the standard: the words do not take the colours of the album art.
    var autoColor = false
    var colors = Colors()
    var font = Face()
    var size = 58.0
    var curve = 38.0
    var yPos = 46.0
    /// No glow as the standard: the film has none.
    var glow = 0.0
    var opacity = 100.0
    var showWhen = "playing"
    var displays = "primary"
    var globalOffsetMs = 0.0
    var trackOffsetsMs: [String: Double] = [:]
    var nudgedTracks: [String] = []
    var enabled = true
    var launchAtLogin = false
    var shortcuts = Keys()
    var effects = 50.0
    var effectsMode = true
    var graphics = true
    var style = "auto"
    var karaokeMode = false

    /// 1 a string, 2 a truth value, 3 a number, 4 a list, 5 a group, 0 anything else.
    private static func kind(_ value: Any) -> Int {
        if let number = value as? NSNumber, !(value is String) {
            return CFGetTypeID(number) == CFBooleanGetTypeID() ? 2 : 3
        }
        if value is String { return 1 }
        if value is [Any] { return 4 }
        if value is [String: Any] { return 5 }
        return 0
    }

    /// Reads stored settings. A value that is missing or of the wrong kind becomes the standard
    /// one, and a number out of range is brought into range.
    static func from(_ stored: [String: Any]) -> LyricSettings {
        guard let base = try? JSONEncoder().encode(LyricSettings()),
              var merged = (try? JSONSerialization.jsonObject(with: base)) as? [String: Any]
        else { return LyricSettings() }
        for (key, value) in stored {
            guard let standard = merged[key] else { continue }
            if key == "trackOffsetsMs" {
                guard let offsets = value as? [String: Any] else { continue }
                merged[key] = offsets.compactMapValues { item -> Double? in
                    guard kind(item) == 3, let number = (item as? NSNumber)?.doubleValue, number.isFinite else { return nil }
                    return number
                }
            } else if key == "nudgedTracks" {
                merged[key] = (value as? [Any] ?? []).compactMap { $0 as? String }
            } else if key == "shortcuts" || key == "enabled" || key == "launchAtLogin" || key == "version" {
                continue
            } else if var group = standard as? [String: Any] {
                guard let given = value as? [String: Any] else { continue }
                for (name, item) in given {
                    if let was = group[name], kind(was) == kind(item) { group[name] = item }
                }
                merged[key] = group
            } else if kind(standard) == kind(value) {
                merged[key] = value
            }
        }
        guard let data = try? JSONSerialization.data(withJSONObject: merged),
              let out = try? JSONDecoder().decode(LyricSettings.self, from: data)
        else { return LyricSettings() }
        return out.sanitized()
    }

    private static func within(_ value: Double, _ low: Double, _ high: Double, else standard: Double) -> Double {
        value.isFinite ? min(max(value, low), high) : standard
    }

    private static func hex(_ value: String, else standard: String) -> String {
        let text = value.lowercased()
        let digits = text.dropFirst()
        guard text.hasPrefix("#"), digits.count == 6, digits.allSatisfy({ $0.isHexDigit }) else { return standard }
        return text
    }

    func sanitized() -> LyricSettings {
        let standard = LyricSettings()
        var out = self
        out.version = 1
        out.enabled = true
        out.launchAtLogin = false
        out.shortcuts = Keys()
        if !["arc", "lens", "drift", "stack"].contains(mode) { out.mode = standard.mode }
        if !Self.styles.contains(style) { out.style = "auto" }
        if showWhen != "always" { out.showWhen = "playing" }
        if displays != "all" { out.displays = "primary" }
        out.size = Self.within(size, 22, 140, else: standard.size)
        out.curve = Self.within(curve, -100, 100, else: standard.curve)
        out.yPos = Self.within(yPos, 0, 100, else: standard.yPos)
        out.glow = Self.within(glow, 0, 100, else: standard.glow)
        out.opacity = Self.within(opacity, 20, 100, else: standard.opacity)
        out.effects = Self.within(effects, 0, 100, else: standard.effects)
        out.globalOffsetMs = Self.within(globalOffsetMs, -Self.offsetLimit, Self.offsetLimit, else: 0).rounded()
        out.trackOffsetsMs = trackOffsetsMs.filter { $0.value.isFinite }.mapValues { min(max($0, -Self.offsetLimit), Self.offsetLimit).rounded() }
        out.nudgedTracks = Array(nudgedTracks.suffix(Self.nudgedMax))
        out.colors.lyric = Self.hex(colors.lyric, else: standard.colors.lyric)
        out.colors.highlight = Self.hex(colors.highlight, else: standard.colors.highlight)
        out.colors.dim = Self.hex(colors.dim, else: standard.colors.dim)
        if !font.weight.isFinite { out.font = standard.font }
        return out
    }

    // Learned sync, the same rule as Undertone/src/core/sync.ts: a song you nudge keeps its own
    // offset, and every other song starts from what the songs nudged last have in common.

    /// The offset a song without its own starts from: the middle of the recent songs' offsets,
    /// from two songs on. With an even number, the middle value nearer 0.
    var learnedOffsetMs: Double {
        let values = nudgedTracks.compactMap { trackOffsetsMs[$0] }.filter { $0.isFinite }.sorted()
        let count = values.count
        guard count >= 2 else { return 0 }
        let high = values[count / 2]
        if count % 2 == 1 { return high }
        let low = values[count / 2 - 1]
        if abs(low) < abs(high) { return low }
        if abs(high) < abs(low) { return high }
        return low == high ? low : 0
    }

    func hasOwnOffset(_ key: String) -> Bool { trackOffsetsMs[key] != nil }

    /// The song's sync on top of the offset for all songs: its own, or the learned one.
    func songOffsetMs(_ key: String) -> Double { trackOffsetsMs[key] ?? learnedOffsetMs }
}

// MARK: Lyrics from LRCLIB

/// What is known about the lyrics of one track, with the status names the page expects.
struct LyricRecord: Codable, Sendable {
    /// "found" (with timing), "plain-only", "instrumental" or "not-found".
    var status: String
    /// LRC text. It may hold a time for every word.
    var synced: String?
    var plain: String?
}

/// LRCLIB is a free service that needs no account. What is sent is the title, the artist, the
/// album and the length of the track.
enum LyricsFetch {
    /// The decoded answer, and whether the service answered at all ("not found" is an answer).
    private static func ask(_ path: String, _ items: [URLQueryItem]) async -> (value: Any?, answered: Bool) {
        guard var components = URLComponents(string: "https://lrclib.net/api/" + path) else { return (nil, false) }
        components.queryItems = items
        // A plus is left as it is by URLComponents and read as a space by the service, which would
        // turn "Florence + The Machine" into another name.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { return (nil, false) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("Perch (macOS dock app)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request), let http = response as? HTTPURLResponse else {
            return (nil, false)
        }
        guard http.statusCode == 200 else { return (nil, http.statusCode == 404) }
        return (try? JSONSerialization.jsonObject(with: data), true)
    }

    private static func text(_ value: Any?) -> String? {
        guard let text = value as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }

    private static func record(_ item: [String: Any]) -> LyricRecord {
        if item["instrumental"] as? Bool == true { return LyricRecord(status: "instrumental") }
        let plain = text(item["plainLyrics"])
        if let synced = text(item["syncedLyrics"]) { return LyricRecord(status: "found", synced: synced, plain: plain) }
        if let plain { return LyricRecord(status: "plain-only", plain: plain) }
        return LyricRecord(status: "not-found")
    }

    /// Nil when the service could not be reached.
    static func find(title: String, artist: String, album: String, duration: Double) async -> LyricRecord? {
        guard !title.isEmpty else { return LyricRecord(status: "not-found") }
        let items = [URLQueryItem(name: "track_name", value: title), URLQueryItem(name: "artist_name", value: artist)]
        var exact = items
        if !album.isEmpty { exact.append(URLQueryItem(name: "album_name", value: album)) }
        let timed = duration > 0 && duration < 86_400
        if timed { exact.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded())))) }
        let direct = await ask("get", exact)
        if let item = direct.value as? [String: Any] {
            let found = record(item)
            if found.status != "not-found" { return found }
        }
        let search = await ask("search", items)
        guard direct.answered || search.answered else { return nil }
        // Another recording of the song has other timing, so only a version of about the same
        // length counts. Timed lyrics come before plain ones.
        let near = (search.value as? [[String: Any]] ?? []).filter { item in
            guard timed else { return true }
            guard let length = (item["duration"] as? NSNumber)?.doubleValue else { return false }
            return abs(length - duration) <= 3
        }.map(record)
        return near.first { $0.status == "found" } ?? near.first { $0.status != "not-found" } ?? LyricRecord(status: "not-found")
    }
}

/// Lyrics that were found, kept in Application Support so a song is asked for once.
enum LyricsCache {
    private static var folder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Perch", isDirectory: true)
            .appendingPathComponent("Lyrics", isDirectory: true)
    }

    private static func file(_ key: String) -> URL? {
        let name = SHA256.hash(data: Data(key.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
        return folder?.appendingPathComponent(name + ".json")
    }

    static func read(_ key: String) -> LyricRecord? {
        guard let file = file(key), let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(LyricRecord.self, from: data)
    }

    static func write(_ key: String, _ record: LyricRecord) {
        guard let folder, let file = file(key), let data = try? JSONEncoder().encode(record) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }

    static func remove(_ key: String) {
        if let file = file(key) { try? FileManager.default.removeItem(at: file) }
    }
}

// MARK: The page

/// Serves the files of the page from Resources/Lyrics under a scheme of its own. A page opened
/// from a file cannot load its scripts as modules; one with an origin can.
private final class LyricsFiles: NSObject, WKURLSchemeHandler {
    static let scheme = "perch-lyrics"
    static let page = URL(string: "perch-lyrics://overlay/index.html")!
    static var root: URL? { Bundle.main.resourceURL?.appendingPathComponent("Lyrics", isDirectory: true) }
    /// The page loads only what came with Perch. The cover of the song arrives as a data: picture.
    private static let policy = "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self'; connect-src 'self'"

    private static func type(_ ending: String) -> String {
        switch ending.lowercased() {
        case "html": return "text/html; charset=utf-8"
        case "js", "mjs": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json": return "application/json"
        case "txt": return "text/plain; charset=utf-8"
        case "woff2": return "font/woff2"
        case "woff": return "font/woff"
        case "webp": return "image/webp"
        case "png": return "image/png"
        case "svg": return "image/svg+xml"
        default: return "application/octet-stream"
        }
    }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url, let root = Self.root?.standardizedFileURL else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        var path = url.path
        if path.isEmpty || path == "/" { path = "/index.html" }
        let file = root.appendingPathComponent(String(path.dropFirst())).standardizedFileURL
        // Nothing outside the folder of the page is ever read.
        guard file.path.hasPrefix(root.path + "/"), let data = try? Data(contentsOf: file) else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        var headers = ["Content-Type": Self.type(file.pathExtension), "Content-Length": String(data.count)]
        if file.pathExtension.lowercased() == "html" { headers["Content-Security-Policy"] = Self.policy }
        guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers) else {
            task.didFailWithError(URLError(.badServerResponse))
            return
        }
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

/// Takes the commands of the page and hands back the answer as JSON text.
private final class LyricsPort: NSObject, WKScriptMessageHandlerWithReply {
    func userContentController(
        _ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
        replyHandler: @escaping (Any?, String?) -> Void
    ) {
        MainActor.assumeIsolated {
            // Only the page Perch loaded is answered.
            guard message.frameInfo.isMainFrame, message.frameInfo.request.url?.scheme == LyricsFiles.scheme,
                  let body = message.body as? [String: Any], let command = body["command"] as? String
            else {
                replyHandler(nil, "not answered")
                return
            }
            let answer = DesktopLyrics.shared.answer(command, body["args"])
            replyHandler(answer.value, answer.problem)
        }
    }
}

/// One display's lyrics: a clear window at the level of the desktop, with the page in it.
@MainActor
private final class LyricStage: NSObject, WKNavigationDelegate {
    /// Nothing the page stores is kept: the settings are Perch's.
    private static let store = WKWebsiteDataStore.nonPersistent()
    /// Tells Perch about an error in the page, so a check can print it.
    private static let reporter = """
    (function () {
      var port = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.perchLyrics;
      if (!port) return;
      function say(text) { try { port.postMessage({ command: "log", args: { text: String(text).slice(0, 600) } }); } catch (e) {} }
      window.addEventListener("error", function (e) { say("error: " + e.message + " at " + (e.filename || "") + ":" + (e.lineno || 0)); });
      window.addEventListener("unhandledrejection", function (e) { var r = e.reason; say("rejection: " + (r && (r.stack || r.message) || r)); });
      document.addEventListener("securitypolicyviolation", function (e) { say("blocked by the content policy: " + e.violatedDirective + " " + e.blockedURI); });
    })();
    """

    let display: CGDirectDisplayID
    let window: NSWindow
    let web: WKWebView
    private var restarts = 0

    static func id(of screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    init(screen: NSScreen) {
        display = Self.id(of: screen)
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = Self.store
        configuration.setURLSchemeHandler(LyricsFiles(), forURLScheme: LyricsFiles.scheme)
        configuration.userContentController.addScriptMessageHandler(LyricsPort(), contentWorld: .page, name: "perchLyrics")
        configuration.userContentController.addUserScript(WKUserScript(source: Self.reporter, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        // The page of a window that is not in front must keep its timers: lyrics that wake up
        // late are lyrics out of step.
        configuration.preferences.inactiveSchedulingPolicy = .none
        web = WKWebView(frame: NSRect(origin: .zero, size: screen.visibleFrame.size), configuration: configuration)
        web.setValue(false, forKey: "drawsBackground")
        web.underPageBackgroundColor = .clear
        web.autoresizingMask = [.width, .height]
        window = NSWindow(contentRect: screen.visibleFrame, styleMask: .borderless, backing: .buffered, defer: false)
        super.init()
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.canHide = false
        window.isExcludedFromWindowsMenu = true
        // Above the wallpaper, under the icons of the desktop and under every window.
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.setAccessibilityElement(false)
        window.contentView = web
        web.navigationDelegate = self
        keepDrawingWhenCovered()
        web.load(URLRequest(url: LyricsFiles.page))
        window.orderFrontRegardless()
    }

    /// WebKit stops the page of a window that other windows cover, and a window on the desktop
    /// is covered most of the time. This turns that off where WebKit has the switch; ordering
    /// the window out still stops the page.
    private func keepDrawingWhenCovered() {
        let selector = NSSelectorFromString("_setWindowOcclusionDetectionEnabled:")
        guard web.responds(to: selector), let method = web.method(for: selector) else { return }
        typealias Setter = @convention(c) (AnyObject, Selector, Bool) -> Void
        unsafeBitCast(method, to: Setter.self)(web, selector, false)
    }

    /// The part of the display without the menu bar.
    func place(on screen: NSScreen) {
        if window.frame != screen.visibleFrame { window.setFrame(screen.visibleFrame, display: true) }
        if !window.isVisible { window.orderFrontRegardless() }
    }

    func run(_ script: String) {
        web.evaluateJavaScript(script, completionHandler: nil)
    }

    func close() {
        web.navigationDelegate = nil
        web.stopLoading()
        web.configuration.userContentController.removeAllScriptMessageHandlers()
        window.orderOut(nil)
        window.contentView = nil
        window.close()
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(navigationAction.request.url?.scheme == LyricsFiles.scheme ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // A page that loaded is a page that works: the count below starts over.
        restarts = 0
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // The page starts again by itself. Three failures in a row without one good load end it.
        guard restarts < 3 else { return }
        restarts += 1
        webView.load(URLRequest(url: LyricsFiles.page))
    }
}

// MARK: The feature

@MainActor
final class DesktopLyrics: NSObject, ObservableObject {
    static let shared = DesktopLyrics()
    /// The app this feature came from. If it is open as well, the lyrics are drawn twice.
    static let undertoneID = "com.undertone.desktop"

    struct Track: Equatable, Sendable {
        /// Lowercase "artist|title|album|seconds", the name a song's own sync is kept under.
        var key: String
        var title: String
        var artist: String
        var album: String
        /// Seconds. Zero when the player does not say.
        var duration: Double
        /// "spotify" or "apple-music".
        var source: String
    }

    @Published private(set) var enabled: Bool
    @Published private(set) var settings: LyricSettings
    @Published private(set) var track: Track?
    /// "idle", "loading", "found", "plain-only", "instrumental", "not-found" or "error".
    @Published private(set) var lyricStatus = "idle"
    @Published private(set) var undertoneRunning = false

    private let defaults = UserDefaults.standard
    private var playing = false
    private var position = 0.0
    private var sampledAt = Date()
    /// The cover of the current track as the page takes it, under a name of its own.
    private var cover: (id: String, url: String)?
    private var covers = 0
    private var records: [String: LyricRecord] = [:]
    private var fetching = Set<String>()
    /// When a song was last answered with "not found". It is asked again after a while.
    private var missingSince: [String: Date] = [:]
    /// How often in a row the service was not reached for a song.
    private var failures: [String: Int] = [:]
    private var stages: [LyricStage] = []
    private var watchers = Set<AnyCancellable>()
    private var closing: DispatchWorkItem?
    /// Settings taken over from Undertone and not written down yet.
    private var imported = false
    private var demo = false
    /// What the page reported as going wrong, newest last.
    private(set) var problems: [String] = []

    private override init() {
        enabled = defaults.bool(forKey: "lyrics.enabled")
        if let data = defaults.data(forKey: "lyrics.settings"),
           let stored = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            settings = LyricSettings.from(stored)
        } else if let old = Self.undertoneSettings() {
            // Whoever used Undertone keeps the look and the sync they chose there.
            settings = LyricSettings.from(old)
            imported = true
        } else {
            settings = LyricSettings()
        }
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(screensChanged), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(screensChanged), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(appsChanged), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        workspace.addObserver(self, selector: #selector(appsChanged), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        appsChanged()
    }

    private static func undertoneSettings() -> [String: Any]? {
        guard let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent(undertoneID, isDirectory: true).appendingPathComponent("settings.json"),
            let data = try? Data(contentsOf: file),
            let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return nil }
        return root["settings"] as? [String: Any]
    }

    // MARK: On and off

    func setEnabled(_ on: Bool) {
        guard on != enabled else { return }
        enabled = on
        defaults.set(on, forKey: "lyrics.enabled")
        apply()
    }

    /// Starts or stops everything, after launch and after the switch moved.
    func apply() {
        guard !demo else { return }
        if imported {
            imported = false
            save()
        }
        // The player is read about once a second while this is held, also without a music tile.
        MediaController.shared.hold("desktopLyrics", enabled)
        if enabled {
            watch()
            mediaChanged()
            if track != nil, let art = MediaController.shared.art { coverChanged(art) }
        } else {
            watchers.removeAll()
            closing?.cancel()
            closing = nil
            closeStages()
            track = nil
            cover = nil
            lyricStatus = "idle"
        }
    }

    private func watch() {
        guard watchers.isEmpty else { return }
        let media = MediaController.shared
        media.sampled.sink { [weak self] in self?.mediaChanged() }.store(in: &watchers)
        // A player that quits is noticed without a reading, so the track itself is watched too.
        media.$now.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.mediaChanged() }.store(in: &watchers)
        // The value arrives before the property holds it, so it is taken from the publisher.
        media.$art.dropFirst().sink { [weak self] image in self?.coverChanged(image) }.store(in: &watchers)
    }

    @objc private func screensChanged() {
        guard enabled || demo else { return }
        syncStages()
    }

    @objc private func appsChanged() {
        let running = !NSRunningApplication.runningApplications(withBundleIdentifier: Self.undertoneID).isEmpty
        if running != undertoneRunning { undertoneRunning = running }
    }

    func quitUndertone() {
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: Self.undertoneID) { app.terminate() }
    }

    // MARK: The song

    static func key(title: String, artist: String, album: String, duration: Double) -> String {
        (artist + "|" + title + "|" + album + "|" + String(Int(duration.rounded()))).lowercased()
    }

    private func mediaChanged() {
        let media = MediaController.shared
        guard let now = media.now else {
            setTrack(nil, playing: false, position: 0, at: Date())
            return
        }
        let new = Track(
            key: Self.key(title: now.title, artist: now.artist, album: now.album, duration: now.duration),
            title: now.title, artist: now.artist, album: now.album, duration: now.duration,
            source: now.player == "com.spotify.client" ? "spotify" : "apple-music"
        )
        if let sample = media.sample {
            setTrack(new, playing: now.playing, position: sample.position, at: sample.at)
        } else {
            let at = Date()
            setTrack(new, playing: now.playing, position: media.playhead.current(playing: now.playing, duration: now.duration, at: at), at: at)
        }
    }

    private func setTrack(_ new: Track?, playing: Bool, position: Double, at: Date) {
        let changed = new?.key != track?.key
        // The key also changes when the player first gives no length and then the real one. That
        // is still the same song with the same cover, and no new cover would arrive for it.
        let sameSong = new != nil && new?.title == track?.title && new?.artist == track?.artist && new?.source == track?.source
        if track != new { track = new }
        self.playing = playing
        self.position = position
        sampledAt = at
        if changed, !sameSong { cover = nil }
        syncStages()
        // The song first, its lyrics after: the page drops lyrics for a song it does not know yet.
        emit("now-playing", wireTrack())
        if changed {
            if let new { loadLyrics(for: new) } else if lyricStatus != "idle" { lyricStatus = "idle" }
        }
    }

    private func coverChanged(_ image: NSImage?) {
        guard track != nil else { return }
        if let image, let url = Self.dataURL(of: image) {
            covers += 1
            let id = "cover-" + String(covers)
            cover = (id, url)
            let script = "window.__perchLyrics&&window.__perchLyrics.art(" + Self.json(id) + "," + Self.json(url) + ")"
            for stage in stages { stage.run(script) }
        } else {
            cover = nil
        }
        emit("now-playing", wireTrack())
    }

    /// The cover small, as a data: address. The page only reads its colors.
    private static func dataURL(of image: NSImage) -> String? {
        let side = 256
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        guard let data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.82]) else { return nil }
        return "data:image/jpeg;base64," + data.base64EncodedString()
    }

    // MARK: Lyrics

    private func loadLyrics(for track: Track) {
        let key = track.key
        // "Not found" holds for ten minutes, then the song is asked for again: it may have got lyrics.
        if records[key]?.status == "not-found", Date().timeIntervalSince(missingSince[key] ?? .distantPast) > 600 {
            records[key] = nil
        }
        if records[key] == nil, let saved = LyricsCache.read(key) { records[key] = saved }
        if let have = records[key] {
            lyricStatus = have.status
            emit("lyrics", lyricsPayload(for: key))
            return
        }
        lyricStatus = "loading"
        guard fetching.insert(key).inserted else {
            emit("lyrics", lyricsPayload(for: key))
            return
        }
        emit("lyrics", lyricsPayload(for: key))
        Task {
            let found = await LyricsFetch.find(title: track.title, artist: track.artist, album: track.album, duration: track.duration)
            self.fetching.remove(key)
            if let found {
                // What is remembered stays small: the songs of one long session, not of a year.
                if self.records.count > 300 { self.records = self.records.filter { $0.key == self.track?.key } }
                self.records[key] = found
                self.failures[key] = nil
                // "Not found" is not written to disk: the song may get lyrics later.
                if found.status == "not-found" { self.missingSince[key] = Date() } else { LyricsCache.write(key, found) }
            }
            guard self.track?.key == key else { return }
            self.lyricStatus = found?.status ?? "error"
            self.emit("lyrics", self.lyricsPayload(for: key))
            guard found == nil else { return }
            // The service was not reached. While the song is still on, it is asked again, three times at most.
            let tries = (self.failures[key] ?? 0) + 1
            self.failures[key] = tries
            guard tries <= 3 else { return }
            try? await Task.sleep(nanoseconds: 15_000_000_000)
            if let current = self.track, current.key == key, self.records[key] == nil, !self.fetching.contains(key) {
                self.loadLyrics(for: current)
            }
        }
    }

    /// Asks LRCLIB again for the song that is playing.
    func refetch() {
        guard let track, !demo else { return }
        records[track.key] = nil
        failures[track.key] = nil
        LyricsCache.remove(track.key)
        loadLyrics(for: track)
    }

    private func lyricsPayload(for key: String) -> [String: Any] {
        var out: [String: Any] = ["trackKey": key, "synced": NSNull(), "plain": NSNull(), "source": "lrclib"]
        if let record = records[key] {
            out["status"] = record.status
            if let synced = record.synced { out["synced"] = synced }
            if let plain = record.plain { out["plain"] = plain }
        } else {
            out["status"] = fetching.contains(key) ? "loading" : "error"
        }
        return out
    }

    // MARK: Settings

    /// Changes the settings, keeps them and tells the page.
    func change(_ body: (inout LyricSettings) -> Void) {
        var next = settings
        body(&next)
        next = next.sanitized()
        guard next != settings else { return }
        let displays = next.displays != settings.displays
        settings = next
        save()
        emit("settings-changed", settingsObject())
        if displays { syncStages() }
    }

    private func save() {
        guard !demo, let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: "lyrics.settings")
    }

    /// Moves the sync of the song that is playing. More shows its lyrics earlier.
    func nudge(by ms: Double) {
        guard let key = track?.key else { return }
        change { settings in
            let limit = LyricSettings.offsetLimit
            settings.trackOffsetsMs[key] = min(max(settings.songOffsetMs(key) + ms, -limit), limit)
            settings.nudgedTracks = Array((settings.nudgedTracks.filter { $0 != key } + [key]).suffix(LyricSettings.nudgedMax))
        }
    }

    /// The song follows the learned offset again.
    func resetSong() {
        guard let key = track?.key else { return }
        change { settings in
            settings.trackOffsetsMs[key] = nil
            settings.nudgedTracks.removeAll { $0 == key }
        }
    }

    /// The standard look. The sync of each song stays.
    func resetLook() {
        change { settings in
            var fresh = LyricSettings()
            fresh.trackOffsetsMs = settings.trackOffsetsMs
            fresh.nudgedTracks = settings.nudgedTracks
            fresh.globalOffsetMs = settings.globalOffsetMs
            settings = fresh
        }
    }

    private func settingsObject() -> Any {
        guard let data = try? JSONEncoder().encode(settings), let object = try? JSONSerialization.jsonObject(with: data) else { return NSNull() }
        return object
    }

    // MARK: Talking to the page

    static func json(_ value: Any) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed]),
              let text = String(data: data, encoding: .utf8)
        else { return "null" }
        return text
    }

    private func wireTrack() -> Any {
        guard let track else { return NSNull() }
        let out: [String: Any] = [
            "source": track.source, "trackKey": track.key, "title": track.title, "artist": track.artist, "album": track.album,
            "durationMs": (track.duration * 1000).rounded(),
            "positionMs": (position * 1000).rounded(),
            "sampledAt": (sampledAt.timeIntervalSince1970 * 1000).rounded(),
            "isPlaying": playing,
            "artworkId": cover.map { $0.id as Any } ?? NSNull(),
        ]
        return out
    }

    private func emit(_ event: String, _ payload: Any) {
        guard !stages.isEmpty else { return }
        let script = "window.__perchLyrics&&window.__perchLyrics.emit(" + Self.json(event) + "," + Self.json(payload) + ")"
        for stage in stages { stage.run(script) }
    }

    /// Answers one command of the page: JSON text, or what went wrong.
    func answer(_ command: String, _ args: Any?) -> (value: String?, problem: String?) {
        let fields = args as? [String: Any]
        switch command {
        case "get_settings":
            return (Self.json(settingsObject()), nil)
        case "update_settings":
            // The page sets one thing by itself: a style chosen in an older Undertone.
            if let style = (fields?["patch"] as? [String: Any])?["style"] as? String { change { $0.style = style } }
            return (Self.json(settingsObject()), nil)
        case "get_now_playing":
            return (Self.json(wireTrack()), nil)
        case "get_lyrics":
            guard let key = fields?["trackKey"] as? String else { return (nil, "trackKey is missing") }
            return (Self.json(lyricsPayload(for: key)), nil)
        case "get_artwork":
            let wanted = fields?["id"] as? String
            return (Self.json(cover.flatMap { $0.id == wanted ? $0.url as Any : nil } ?? NSNull()), nil)
        case "get_media_status":
            let status: [String: Any] = ["source": track.map { $0.source as Any } ?? NSNull(), "problem": NSNull()]
            return (Self.json(status), nil)
        case "log":
            if let text = fields?["text"] as? String {
                problems.append(text)
                if problems.count > 40 { problems.removeFirst(problems.count - 40) }
            }
            return ("null", nil)
        default:
            return (nil, "Perch has no command " + command)
        }
    }

    // MARK: Windows

    private func wantedScreens() -> [NSScreen] {
        let all = NSScreen.screens
        guard settings.displays == "all" else { return Array(all.prefix(1)) }
        // Mirrored displays share a place and get one window.
        var seen: [CGPoint] = []
        return all.filter { screen in
            if seen.contains(screen.frame.origin) { return false }
            seen.append(screen.frame.origin)
            return true
        }
    }

    private func syncStages() {
        guard enabled || demo, track != nil else {
            // No player for a while: the pages are let go, and with them their memory.
            if !stages.isEmpty, closing == nil {
                let work = DispatchWorkItem { [weak self] in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.closing = nil
                        if self.track == nil { self.closeStages() }
                    }
                }
                closing = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: work)
            }
            return
        }
        closing?.cancel()
        closing = nil
        let screens = wantedScreens()
        let wanted = Set(screens.map { LyricStage.id(of: $0) })
        for stage in stages where !wanted.contains(stage.display) { stage.close() }
        stages.removeAll { !wanted.contains($0.display) }
        for screen in screens {
            if let stage = stages.first(where: { $0.display == LyricStage.id(of: screen) }) {
                stage.place(on: screen)
            } else {
                // A new page asks for the song, the lyrics and the settings by itself.
                stages.append(LyricStage(screen: screen))
            }
        }
    }

    private func closeStages() {
        for stage in stages { stage.close() }
        stages = []
    }

    // MARK: What the settings pane says

    var statusLine: String {
        guard enabled else { return "Lyrics on the desktop are switched off." }
        guard let track else { return "Nothing is playing in Spotify or Music." }
        let name = "“" + track.title + "”" + (track.artist.isEmpty ? "" : " by " + track.artist)
        switch lyricStatus {
        case "loading": return "Looking for the lyrics of " + name + "."
        case "found": return name + ": lyrics with timing."
        case "plain-only": return name + ": lyrics without timing, so the lines are paced evenly."
        case "instrumental": return name + " has no words."
        case "not-found": return "LRCLIB has no lyrics for " + name + "."
        case "error": return "LRCLIB could not be reached."
        default: return name
        }
    }

    var statusSymbol: String {
        guard enabled, track != nil else { return "moon.zzz" }
        switch lyricStatus {
        case "found", "plain-only": return "checkmark.circle"
        case "loading": return "magnifyingglass"
        case "instrumental": return "music.note"
        default: return "exclamationmark.circle"
        }
    }

    // MARK: Development aid

    /// Shows a made-up song with made-up words, without a player and without touching the
    /// saved settings.
    fileprivate func showDemo(style: String?, from start: Double, song: String? = nil) {
        demo = true
        var look = settings
        if let style { look.style = style }
        look.showWhen = "always"
        settings = look.sanitized()
        // A real song, "title|artist|album|seconds": its lyrics are asked for as for a playing one.
        if let parts = song?.components(separatedBy: "|"), parts.count == 4, let length = Double(parts[3]) {
            let real = Track(
                key: Self.key(title: parts[0], artist: parts[1], album: parts[2], duration: length),
                title: parts[0], artist: parts[1], album: parts[2], duration: length, source: "spotify"
            )
            setTrack(real, playing: true, position: start, at: Date())
            return
        }
        let lines = ["A slow tide under glass", "counts the hours back to shore", "and nothing here is heavy", "nothing here at all", "let the quiet carry"]
        let lrc = lines.enumerated().map { index, text in
            String(format: "[00:%05.2f]", 0.5 + Double(index) * 3) + text
        }.joined(separator: "\n")
        let track = Track(key: "perch|slow tide|demo|16", title: "Slow Tide", artist: "Perch", album: "Demo", duration: 16, source: "spotify")
        records[track.key] = LyricRecord(status: "found", synced: lrc)
        setTrack(track, playing: true, position: start, at: Date())
    }

    fileprivate var firstStage: (window: NSWindow, web: WKWebView)? {
        stages.first.map { ($0.window, $0.web) }
    }
}

/// Launch arguments that show the lyrics alone, for checking a build beside a running Perch.
///   --lyrics-test <dir> [--style <name>] [--from <seconds>] [--seconds <n>] [--ask <file.js>]
///                 [--song "title|artist|album|seconds"]
/// draws a made-up song on the desktop of the main display, then writes lyrics-clear.png (the
/// window as it is) and lyrics.png (the same over a dark ground), and prints what the window and
/// the page say about themselves.
@MainActor
enum LyricsCheck {
    private static func value(_ flag: String) -> String? {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: flag), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }

    /// True when the check was asked for and now runs.
    static func run() -> Bool {
        guard let directory = value("--lyrics-test") else { return false }
        let wait = value("--seconds").flatMap { Double($0) } ?? 6
        let lyrics = DesktopLyrics.shared
        lyrics.showDemo(style: value("--style"), from: value("--from").flatMap { Double($0) } ?? 0, song: value("--song"))
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
            MainActor.assumeIsolated { report(lyrics, directory: directory) }
        }
        return true
    }

    private static func report(_ lyrics: DesktopLyrics, directory: String) {
        guard let stage = lyrics.firstStage else {
            print("no window was made")
            exit(1)
        }
        let window = stage.window
        print("resources:", Bundle.main.resourceURL?.appendingPathComponent("Lyrics/index.html").path ?? "none")
        print("lyrics:", lyrics.lyricStatus, "|", lyrics.statusLine)
        print("window level", window.level.rawValue, "desktop level", CGWindowLevelForKey(.desktopWindow), "frame", window.frame, "visible", window.isVisible, "seen by AppKit", window.occlusionState.contains(.visible))
        let ask = """
        JSON.stringify({ bridge: !!window.__perchLyrics, visibility: document.visibilityState, power: document.documentElement.dataset.power || "", \
        nodes: document.querySelectorAll("#app *").length, text: (document.getElementById("app") || document.body).innerText.replace(/\\s+/g, " ").slice(0, 240), \
        fonts: document.fonts ? document.fonts.size : -1, size: innerWidth + "x" + innerHeight })
        """
        // --ask <file> runs the script in that file in the page instead, and prints what it gives back.
        let asked = value("--ask").flatMap { try? String(contentsOfFile: $0, encoding: .utf8) }
        stage.web.evaluateJavaScript(asked ?? ask) { answer, error in
            MainActor.assumeIsolated {
                print("page:", answer as? String ?? "no answer", error.map { "(" + $0.localizedDescription + ")" } ?? "")
                for problem in lyrics.problems { print("page problem:", problem) }
                // The window as the window server draws it. A snapshot of the web view leaves out
                // the layers the page animates, which is nearly all of it.
                try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                let clear = directory + "/lyrics-clear.png"
                AppDelegate.captureWindow(stage.window, to: clear)
                if let image = NSImage(contentsOfFile: clear), let data = png(of: image) {
                    let file = URL(fileURLWithPath: directory).appendingPathComponent("lyrics.png")
                    try? data.write(to: file)
                    print("wrote", file.path)
                } else {
                    print("no picture of the window")
                }
                exit(0)
            }
        }
    }

    /// The page is clear where there are no words, so it is put on a dark ground.
    private static func png(of image: NSImage) -> Data? {
        let width = Int(image.size.width), height = Int(image.size.height)
        guard width > 0, height > 0, let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor.black.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        image.draw(in: NSRect(x: 0, y: 0, width: width, height: height), from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}
