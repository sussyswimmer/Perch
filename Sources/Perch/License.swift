import AppKit
import CryptoKit
import IOKit
import SwiftUI

// Perch runs only on a Mac that holds a license.
//
// A license key (PERCH-XXXXX-XXXXX-XXXXX-XXXXX) is entered once. The license server gives this Mac
// a seat on the key and answers with a receipt: a few facts (whose key, which Mac, until when)
// signed with a key that only the server holds. Perch checks the signature with the public half
// below, so a receipt cannot be written by hand, copied to another Mac, or edited.
//
// A receipt lasts 30 days. Once a day Perch asks the server for a new one, which is also when
// a key that was turned off stops working. Without a connection Perch keeps running until the
// receipt in hand runs out.
//
// What leaves the Mac: the key, the model of the Mac ("Mac15,7"), and an ID made by hashing the
// hardware UUID, which cannot be turned back into it. Nothing else.

enum LicenseServer {
    static let url = URL(string: "https://www.maxwellolander.site/api/license")!
    /// The public half of the Ed25519 key that signs receipts, 32 bytes.
    static let publicKey = Data(base64Encoded: "d4maInhriMBQTjZ3KbK2NraVA31pdOkvbblpsMZFxNg=") ?? Data()
    /// How long Perch waits between two checks with the server.
    static let checkEvery: TimeInterval = 20 * 3600
}

private extension Data {
    init?(base64URL text: String) {
        var s = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s += "=" }
        self.init(base64Encoded: s)
    }
}

struct LicenseReceipt: Decodable, Equatable {
    let v: Int
    let lic: String
    let name: String
    let dev: String
    /// Seconds since 1970: when the receipt was written, and until when it lets Perch run.
    let iat: Double
    let until: Double
    /// When the key itself ends, if it has an end date.
    let exp: Double?

    /// The receipt in the text, if the server signed it and it was written for this Mac.
    static func read(_ text: String, device: String) -> LicenseReceipt? {
        let parts = text.split(separator: ".")
        guard parts.count == 2,
              let payload = Data(base64URL: String(parts[0])),
              let signature = Data(base64URL: String(parts[1])),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: LicenseServer.publicKey),
              key.isValidSignature(signature, for: payload),
              let receipt = try? JSONDecoder().decode(LicenseReceipt.self, from: payload),
              receipt.v == 1, receipt.dev == device
        else { return nil }
        return receipt
    }

    /// False once the receipt has run out, or while the clock says it has not been written yet.
    func holds(at now: Date = Date()) -> Bool {
        let t = now.timeIntervalSince1970
        return t < until && t > iat - 86_400
    }

    /// The last day of the key. The server stores the end of that day plus twelve hours, so the
    /// day is the same in every time zone.
    var lastDay: String? {
        guard let exp else { return nil }
        let format = DateFormatter()
        format.dateStyle = .medium
        format.timeZone = TimeZone(identifier: "UTC")
        return format.string(from: Date(timeIntervalSince1970: exp - 43_200))
    }
}

@MainActor
final class License: ObservableObject {
    static let shared = License()

    /// The receipt Perch runs on. Nil while Perch is locked.
    @Published private(set) var receipt: LicenseReceipt?
    /// Why Perch was locked, for the license window.
    private(set) var notice: String?
    /// The key last entered, so it need not be typed again after a lapse.
    private(set) var key = ""

    private var checkedAt: Double = 0
    private var timer: Timer?
    private var checking = false
    /// When the receipt was last seen to hold: the date, and a clock that setting the date does not move.
    private var held: (date: Date, at: ContinuousClock.Instant)?
    /// A saved receipt that does not hold on the date this Mac shows.
    private var waiting: LicenseReceipt?
    /// Off for the command-line checks, which report a lock instead of restarting Perch.
    var restartsWhenLocked = true

    var unlocked: Bool { receipt != nil }

    private struct Saved: Codable {
        var key: String
        var receipt: String?
        var checkedAt: Double
        var notice: String?
    }

    private static let file: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support")
        return base.appendingPathComponent("Perch/license.json")
    }()

    /// A stand-in for this Mac: the hardware UUID, hashed, so the UUID itself never leaves.
    static let deviceID: String = {
        let entry = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        defer { IOObjectRelease(entry) }
        let uuid = IORegistryEntryCreateCFProperty(entry, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? String ?? NSUserName() + "@" + (Host.current().name ?? "mac")
        let digest = SHA256.hash(data: Data(("perch-device:" + uuid).utf8))
        return String(digest.map { String(format: "%02x", $0) }.joined().prefix(32))
    }()

    static let model: String = {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var buffer = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.model", &buffer, &size, nil, 0)
        return String(cString: buffer)
    }()

    /// Set when Perch locks, cleared when a key is accepted. It holds the lock even if the file
    /// could not be rewritten, so a receipt left on disk cannot start Perch again.
    private static let lockMark = "license.locked"

    private init() {
        guard let data = try? Data(contentsOf: Self.file),
              let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return }
        key = saved.key
        checkedAt = saved.checkedAt
        notice = saved.notice
        if let why = UserDefaults.standard.string(forKey: Self.lockMark) {
            notice = notice ?? why
            return
        }
        guard let text = saved.receipt, let found = LicenseReceipt.read(text, device: Self.deviceID) else { return }
        if found.holds() {
            receipt = found
        } else {
            waiting = found
            notice = notice ?? Self.waits(found)
        }
    }

    /// What the license window says over a saved receipt that does not hold on today's date.
    private static func waits(_ receipt: LicenseReceipt) -> String {
        guard Date().timeIntervalSince1970 >= receipt.iat else { return "The date on this Mac is wrong. Set it right, and Perch opens again." }
        return lapsed(receipt) + " If the date on this Mac is wrong, set it right, and Perch opens again."
    }

    /// Unlocks Perch when the saved receipt holds after all, because the date is right again.
    func lookAgain() -> Bool {
        guard receipt == nil, let found = waiting, found.holds() else { return false }
        waiting = nil
        notice = nil
        receipt = found
        return true
    }

    private static func lapsed(_ receipt: LicenseReceipt) -> String {
        if let exp = receipt.exp, Date().timeIntervalSince1970 >= exp { return message(for: "expired") }
        return "Perch could not reach the license server for 30 days. Connect to the internet and activate again."
    }

    private func save(receiptText: String?) {
        let saved = Saved(key: key, receipt: receiptText, checkedAt: checkedAt, notice: notice)
        guard let data = try? JSONEncoder().encode(saved) else { return }
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: Self.file, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.file.path)
    }

    // MARK: Talking to the server

    private enum Answer {
        case receipt(String)
        case done
        /// The server said no: unknown, revoked, expired, devices, device, invalid.
        case refused(String)
        case unreachable
        case failed
    }

    private static func ask(_ action: String, key: String) async -> Answer {
        var request = URLRequest(url: LicenseServer.url, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "action": action, "key": key, "device": deviceID, "model": model,
        ])
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, _) = try? await session.data(for: request) else { return .unreachable }
        guard let reply = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return .failed }
        if reply["ok"] as? Bool == true {
            if let text = reply["receipt"] as? String { return .receipt(text) }
            return .done
        }
        let error = reply["error"] as? String ?? "server"
        return error == "server" ? .failed : .refused(error)
    }

    static func message(for error: String) -> String {
        switch error {
        case "revoked": return "This key has been turned off."
        case "expired": return "This key has ended."
        case "devices": return "This key is in use on as many Macs as it covers. Deactivate Perch on one of them, in Settings > General, then try again."
        case "device": return "This Mac was taken off the key. Activate again to put it back."
        default: return "That key is not valid. Check it and try again."
        }
    }

    private static let unreachable = "Perch could not reach the license server. Check the connection and try again."
    private static let failed = "The license server had a problem. Try again in a minute."

    /// Takes a seat for this Mac on the key. Returns what went wrong, or nil when Perch is unlocked.
    func activate(_ entered: String) async -> String? {
        let typed = entered.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return "Enter a license key." }
        switch await Self.ask("activate", key: typed) {
        case .receipt(let text):
            guard let found = LicenseReceipt.read(text, device: Self.deviceID), found.holds() else {
                return "This copy of Perch could not read the server's answer. Check the date on this Mac, or get the newest Perch."
            }
            key = typed
            checkedAt = Date().timeIntervalSince1970
            notice = nil
            waiting = nil
            UserDefaults.standard.removeObject(forKey: Self.lockMark)
            save(receiptText: text)
            receipt = found
            return nil
        case .refused(let error): return Self.message(for: error)
        case .unreachable: return Self.unreachable
        case .done, .failed: return Self.failed
        }
    }

    /// Gives the seat back, forgets the key, and restarts Perch at the license window.
    /// Returns what went wrong when the server could not be told.
    func deactivate() async -> String? {
        switch await Self.ask("deactivate", key: key) {
        case .done, .receipt, .refused:
            break
        case .unreachable:
            return "Perch could not reach the license server, so this Mac still holds its place on the key. Try again when you are online."
        case .failed:
            return Self.failed
        }
        key = ""
        notice = nil
        receipt = nil
        try? FileManager.default.removeItem(at: Self.file)
        if restartsWhenLocked { AppDelegate.shared?.restartLocked() }
        return nil
    }

    /// Starts the daily check. Called once Perch is running in earnest.
    func startChecks() {
        guard timer == nil else { return }
        tick()
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in
            MainActor.assumeIsolated { License.shared.tick() }
        }
    }

    private func tick() {
        guard let receipt else { return }
        guard receipt.holds() else {
            if dateMoved(receipt) { pause(receipt) } else { lock(Self.lapsed(receipt)) }
            return
        }
        held = (Date(), .now)
        if Date().timeIntervalSince1970 - checkedAt >= LicenseServer.checkEvery {
            Task { await check() }
        }
    }

    /// True when the receipt would still hold if the date had only gone on since it last did. Then
    /// someone or something set the date, and the receipt has not run out.
    private func dateMoved(_ receipt: LicenseReceipt) -> Bool {
        guard let held else { return false }
        let passed = held.at.duration(to: .now).components.seconds
        return receipt.holds(at: held.date.addingTimeInterval(Double(passed)))
    }

    /// Takes Perch to the license window until the date is right. The license stays as it is.
    private func pause(_ receipt: LicenseReceipt) {
        waiting = receipt
        notice = Self.waits(receipt)
        self.receipt = nil
        timer?.invalidate()
        timer = nil
        if restartsWhenLocked { AppDelegate.shared?.restartLocked() }
    }

    /// Asks the server for a new receipt. A key that was turned off, ended or taken from this Mac
    /// locks Perch; no connection changes nothing. Returns a line for the command-line check.
    @discardableResult
    func check() async -> String {
        guard unlocked, !checking else { return "no check: Perch is locked or a check is running" }
        checking = true
        defer { checking = false }
        let asked = key
        let answer = await Self.ask("check", key: asked)
        // The key may have been given back while the server was answering.
        guard unlocked, key == asked else { return "no change: the license was given up meanwhile" }
        switch answer {
        case .receipt(let text):
            guard let found = LicenseReceipt.read(text, device: Self.deviceID), found.holds() else {
                return "the server's answer could not be read; the old receipt stays"
            }
            checkedAt = Date().timeIntervalSince1970
            save(receiptText: text)
            receipt = found
            return "renewed"
        case .refused(let error):
            lock(Self.message(for: error))
            return "locked: " + error
        case .unreachable:
            return "server not reached; the old receipt stays"
        case .done, .failed:
            return "server problem; the old receipt stays"
        }
    }

    private func lock(_ why: String) {
        notice = why
        receipt = nil
        UserDefaults.standard.set(why, forKey: Self.lockMark)
        save(receiptText: nil)
        timer?.invalidate()
        timer = nil
        if restartsWhenLocked { AppDelegate.shared?.restartLocked() }
    }
}

// MARK: The license window

/// The one window a locked Perch shows. Closing it quits Perch.
@MainActor
final class LicenseGate: NSObject, NSWindowDelegate {
    static let shared = LicenseGate()

    private(set) var window: NSWindow?
    private var whenUnlocked: (() -> Void)?
    private var dateTimer: Timer?

    func show(key: String? = nil, message: String? = nil, whenUnlocked: @escaping () -> Void) {
        self.whenUnlocked = whenUnlocked
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        EditMenu.install()
        let view = LicenseGateView(
            key: key ?? License.shared.key,
            message: message ?? License.shared.notice
        ) { [weak self] in self?.finish() }
        let hosting = NSHostingController(rootView: view)
        let window = perchWindow(hosting, title: "Perch License", delegate: self)
        window.center()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        // A license that only waits for the right date opens Perch once the date is right.
        dateTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
            MainActor.assumeIsolated {
                if License.shared.lookAgain() { LicenseGate.shared.finish() }
            }
        }
    }

    private func finish() {
        dateTimer?.invalidate()
        dateTimer = nil
        let next = whenUnlocked
        whenUnlocked = nil
        window?.delegate = nil
        window?.close()
        window = nil
        next?()
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        if !License.shared.unlocked { NSApp.terminate(nil) }
    }
}

/// Perch runs as an accessory app with no menu bar of its own. AppKit routes ⌘X, ⌘C, ⌘V, ⌘A
/// and ⌘Z to a text field through the key equivalents of the main menu, so without an Edit
/// menu those keys do nothing in the launcher, the settings window or the license window.
/// The same goes for ⌘W, ⌘M, ⌘H and ⌘Q in every window (WindowKeys).
/// The menu is never drawn; it is only there for its keys. Installed once at launch.
@MainActor
enum EditMenu {
    static func install() {
        guard NSApp.mainMenu == nil else { return }
        let main = NSMenu()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        for menu in [WindowKeys.shared.appMenu(), edit, WindowKeys.shared.windowMenu()] {
            let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
            item.submenu = menu
            main.addItem(item)
        }
        NSApp.mainMenu = main
    }

    /// The same keys handled by a window itself. The launcher is a non-activating panel: it takes
    /// keys while another app stays in front, and then the main menu may never see them.
    static func perform(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard flags == .command || flags == [.command, .shift] else { return false }
        let shifted = flags.contains(.shift)
        let action: Selector
        switch event.charactersIgnoringModifiers?.lowercased() ?? "" {
        case "x" where !shifted: action = #selector(NSText.cut(_:))
        case "c" where !shifted: action = #selector(NSText.copy(_:))
        case "v" where !shifted: action = #selector(NSText.paste(_:))
        case "a" where !shifted: action = #selector(NSText.selectAll(_:))
        case "z": action = shifted ? Selector(("redo:")) : Selector(("undo:"))
        default: return false
        }
        return NSApp.sendAction(action, to: nil, from: nil)
    }
}

/// ⌘W, ⌘M, ⌘H and ⌘Q, for the windows a person opens and closes: Settings, the first steps, What's
/// New, an update, the license. ⌘H and ⌘Q leave the launcher, the notes and the calculator alone:
/// those take keys while another app is in front, and Perch must not go because of a key meant there.
@MainActor
final class WindowKeys: NSObject, NSMenuItemValidation {
    static let shared = WindowKeys()
    /// What ⌘H took away, the front window first, until one of these windows is opened again.
    private var away: [NSWindow] = []

    private override init() {
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(comeBack), name: NSWindow.didBecomeKeyNotification, object: nil)
        center.addObserver(self, selector: #selector(closed), name: NSWindow.willCloseNotification, object: nil)
    }

    func appMenu() -> NSMenu {
        let menu = NSMenu(title: "Perch")
        menu.addItem(withTitle: "Hide Windows", action: #selector(hideWindows), keyEquivalent: "h").target = self
        menu.addItem(withTitle: "Quit Perch", action: #selector(quit), keyEquivalent: "q").target = self
        return menu
    }

    func windowMenu() -> NSMenu {
        let menu = NSMenu(title: "Window")
        menu.addItem(withTitle: "Close", action: #selector(closeWindow), keyEquivalent: "w").target = self
        menu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        return menu
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        // A question on the screen is answered first.
        guard NSApp.modalWindow == nil, let window = NSApp.keyWindow else { return false }
        switch menuItem.action {
        case #selector(closeWindow): return window.styleMask.contains(.closable) && !updating(window)
        case #selector(hideWindows): return hides(window)
        case #selector(quit): return Self.ordinary(window.styleMask)
        default: return true
        }
    }

    /// True for a window of its own, false for the panels that float over other apps.
    static func ordinary(_ style: NSWindow.StyleMask) -> Bool {
        style.contains(.titled) && !style.contains(.nonactivatingPanel)
    }

    /// An update on its way in. A ⌘W pressed out of habit would throw the download away; the red
    /// button and Cancel still do.
    private func updating(_ window: NSWindow) -> Bool {
        guard window === UpdateWindow.shared.window else { return false }
        switch Updater.shared.phase {
        case .downloading, .installing: return true
        default: return false
        }
    }

    /// Does what the red button does.
    @objc private func closeWindow() {
        NSApp.keyWindow?.performClose(nil)
    }

    /// The same way out as Quit Perch in the menu bar, so the system Dock comes back too.
    @objc private func quit() {
        NSApp.terminate(nil)
    }

    // MARK: Hiding

    private func hides(_ window: NSWindow) -> Bool {
        Self.ordinary(window.styleMask) && !window.styleMask.contains(.fullScreen) && window.attachedSheet == nil && !window.isSheet
    }

    /// Hiding the whole app would take the dock and the notch along. Only the windows go, and the
    /// app that was in front before gets the keyboard back.
    @objc private func hideWindows() {
        let shown = NSApp.windows.filter { $0.isVisible && hides($0) }.sorted { $0.orderedIndex < $1.orderedIndex }
        let gone = shown + away.filter { !shown.contains($0) }
        // The keyboard passes on as they go, and a window that gets it then must not bring them back.
        away = []
        shown.forEach { $0.orderOut(nil) }
        away = gone
        handBack()
    }

    /// A question brings Perch forward over the app a person works in. Once nothing of Perch's is left
    /// to type in, that app gets the keyboard back.
    func answered() {
        guard NSWorkspace.shared.frontmostApplication == .current,
              !NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeMain }) else { return }
        handBack()
    }

    private func handBack() {
        guard let next = NSWorkspace.shared.menuBarOwningApplication, next != .current else { return }
        NSApp.yieldActivation(to: next)
        next.activate(options: [])
    }

    /// Puts the windows back behind the one that was opened. A question, the player and the box for
    /// text on the screen bring Perch forward too, over the app a person works in: they call for none.
    @objc private func comeBack(_ notification: Notification) {
        guard let front = notification.object as? NSWindow, !(front is NSPanel), Self.ordinary(front.styleMask) else { return }
        let back = away.filter { !$0.isVisible }
        away = []
        var above = front
        for window in back {
            window.order(.below, relativeTo: above.windowNumber)
            above = window
        }
    }

    /// A window that closed in the meantime stays closed.
    @objc private func closed(_ notification: Notification) {
        away.removeAll { $0 === notification.object as? NSWindow }
    }
}

struct LicenseGateView: View {
    @State var key: String
    @State var message: String?
    let unlocked: () -> Void

    @State private var busy = false
    @FocusState private var typing: Bool

    private var trimmed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            Text("Enter your license key")
                .filmHeading(20)
                .padding(.top, 14)
            HStack(spacing: 8) {
                TextField("PERCH-XXXXX-XXXXX-XXXXX-XXXXX", text: $key)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, design: .monospaced))
                    .autocorrectionDisabled()
                    .focused($typing)
                    .onSubmit(activate)
                    .disabled(busy)
                    .accessibilityLabel("License key")
                    .padding(.horizontal, 9)
                    .frame(height: 32)
                    .background(Film.well, in: Film.shape(Film.Radius.m))
                    .overlay(Film.shape(Film.Radius.m).strokeBorder(typing ? Film.secondary : Film.hairline, lineWidth: 1).allowsHitTesting(false))
                    .animation(Film.ease, value: typing)
                Button("Paste", action: paste)
                    .buttonStyle(FilmButtonStyle(height: 32))
                    .disabled(busy)
            }
            .padding(.top, 18)
            if let message {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Film.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
            HStack(spacing: 10) {
                Button("Quit Perch") { NSApp.terminate(nil) }
                    .buttonStyle(FilmButtonStyle(kind: .quiet, height: 32))
                Spacer()
                if busy {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Activating")
                }
                Button("Activate", action: activate)
                    .buttonStyle(FilmButtonStyle(kind: .primary, height: 32))
                    .keyboardShortcut(.defaultAction)
                    .disabled(busy || trimmed.isEmpty)
            }
            .padding(.top, 20)
            FilmRule()
                .padding(.top, 18)
            Text("Sends the key, Mac model and an anonymous ID to maxwellolander.site. Checked daily.")
                .font(.system(size: 11))
                .foregroundStyle(Film.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
        }
        .padding(.horizontal, 28)
        .padding(.top, 34)
        .padding(.bottom, 24)
        .frame(width: 460)
        .background(Film.ground)
        .tint(.white)
        .environment(\.colorScheme, .dark)
        .onAppear { typing = true }
    }

    private func paste() {
        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        key = Self.key(in: text)
        message = nil
    }

    /// The key in a copied text, wherever it stands: a mail has words around it. Without one, the
    /// first line that is not empty.
    static func key(in text: String) -> String {
        let shape = "(?<![A-Z0-9])PERCH(-[A-Z0-9]{5}){4}(?![A-Z0-9])"
        if let found = text.range(of: shape, options: [.regularExpression, .caseInsensitive]) { return String(text[found]) }
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        return String((lines.first { !$0.isEmpty } ?? "").prefix(64))
    }

    private func activate() {
        guard !busy, !trimmed.isEmpty else { return }
        busy = true
        message = nil
        Task {
            let problem = await License.shared.activate(trimmed)
            busy = false
            if let problem {
                message = problem
                typing = true
            } else {
                unlocked()
            }
        }
    }
}

// MARK: Settings

/// The License block of Settings > General: whose key this is, and the way to give the seat back.
struct LicenseSection: View {
    @ObservedObject private var license = License.shared
    @State private var problem: String?
    @State private var busy = false

    /// Pictures made with --snapshot may be published, so they never carry the name on the key.
    private var demo: Bool { CommandLine.arguments.contains("--snapshot") }

    var body: some View {
        SettingsSection("License") {
            SettingsRow(title, caption: caption) {
                Button("Deactivate on This Mac…", action: confirm)
                    .disabled(busy || demo || !license.unlocked)
            }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .font(.system(size: 11))
                    .foregroundStyle(Film.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var title: String {
        if demo { return "Licensed to Perch Demo" }
        guard let receipt = license.receipt else { return "No license" }
        return "Licensed to " + receipt.name
    }

    private var caption: String {
        let check = "Perch checks the license once a day."
        if demo { return "No end date. " + check }
        guard let receipt = license.receipt else { return check }
        if let day = receipt.lastDay { return "Ends " + day + ". " + check }
        return "No end date. " + check
    }

    private func confirm() {
        let alert = NSAlert()
        alert.messageText = "Deactivate Perch on this Mac?"
        alert.informativeText = "Perch quits, the system Dock comes back, and Perch asks for a key the next time it opens. The key becomes free for another Mac."
        alert.addButton(withTitle: "Deactivate")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        busy = true
        problem = nil
        Task {
            problem = await license.deactivate()
            busy = false
        }
    }
}

// MARK: Checks from the command line

/// --license-status              what this Mac holds, without asking the server
/// --license-activate <key>      takes a seat on the key
/// --license-check               asks the server for a new receipt now
/// --license-deactivate          gives the seat back and forgets the key
/// --license-shot <dir>          pictures of the license window (license-window.png, -notice.png)
@MainActor
enum LicenseCheck {
    static func run() -> Bool {
        let args = CommandLine.arguments
        let license = License.shared
        license.restartsWhenLocked = false

        if args.contains("--license-status") {
            print(status())
            exit(0)
        }
        if let key = CommandLine.value(after: "--license-activate") {
            Task {
                if let problem = await license.activate(key) {
                    print("not activated: " + problem)
                    exit(1)
                }
                print(status())
                exit(0)
            }
            return true
        }
        if args.contains("--license-check") {
            Task {
                print(await license.check())
                exit(0)
            }
            return true
        }
        if args.contains("--license-deactivate") {
            Task {
                if let problem = await license.deactivate() {
                    print("not deactivated: " + problem)
                    exit(1)
                }
                print("deactivated")
                exit(0)
            }
            return true
        }
        if let directory = CommandLine.value(after: "--license-shot") {
            shots(to: directory)
            return true
        }
        license.restartsWhenLocked = true
        return false
    }

    private static func status() -> String {
        guard let receipt = License.shared.receipt else {
            return "locked" + (License.shared.notice.map { ": " + $0 } ?? "")
        }
        let until = Date(timeIntervalSince1970: receipt.until).formatted(date: .abbreviated, time: .omitted)
        return "licensed to \(receipt.name), key \(receipt.lic), receipt good until \(until), "
            + (receipt.lastDay.map { "key ends " + $0 } ?? "no end date")
    }

    private static func shots(to directory: String) {
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let cases: [(String, String, String?)] = [
            ("license-window", "", nil),
            ("license-window-notice", "PERCH-7K2M4-QX9TD-3HWPA-B6VNE", License.message(for: "devices")),
        ]
        var index = 0
        func next() {
            guard index < cases.count else { exit(0) }
            let (name, key, message) = cases[index]
            index += 1
            let host = NSHostingView(rootView: LicenseGateView(key: key, message: message) {})
            let size = host.fittingSize
            let window = NSWindow(
                contentRect: NSRect(origin: NSPoint(x: 200, y: 300), size: size),
                styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false
            )
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                MainActor.assumeIsolated {
                    if let frame = window.contentView?.superview, let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) {
                        frame.cacheDisplay(in: frame.bounds, to: rep)
                        let path = directory + "/" + name + ".png"
                        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                        print("wrote " + path)
                    }
                    window.close()
                    next()
                }
            }
        }
        next()
    }
}
