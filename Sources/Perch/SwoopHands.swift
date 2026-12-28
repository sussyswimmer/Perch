import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ImageIO
import UniformTypeIdentifiers

// Swoop's eyes and hands on this Mac: the picture of the display, the clicks and keys, what lies
// under them, and the watch that ends it all when the person takes a hand in. What needs a
// question first is decided in SwoopRules.swift.

/// The answer to a question put to the person.
enum SwoopAnswer: Equatable {
    case yes, no
    case words(String)
}

// MARK: Eyes

/// What apps say through Accessibility about what is on the screen. All of it is asked away from
/// the main thread: an app that hangs answers late or not at all.
enum SwoopEyes {
    struct Spot {
        var thing: SwoopThing?
        /// What stands around it, when it is a button of a page and that matters.
        var form: SwoopForm?
        /// The spot belongs to an app Swoop stays out of.
        var closed = false
    }

    struct Hand {
        var focus: SwoopThing?
        /// What stands around it in a page.
        var form: SwoopForm?
        /// The button Return presses in the window in front.
        var standard: SwoopThing?
        /// The app is too busy to say what has the keyboard.
        var silent = false
    }

    private static let patience: Float = 0.6

    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &ref) == .success else { return nil }
        return ref
    }

    private static func other(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        guard let ref = value(element, name), CFGetTypeID(ref) == AXUIElementGetTypeID() else { return nil }
        let found = ref as! AXUIElement
        AXUIElementSetMessagingTimeout(found, patience)
        return found
    }

    private static func application(_ pid: pid_t) -> AXUIElement {
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, patience)
        return element
    }

    private static func name(of pid: pid_t) -> (app: String, name: String) {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return ("", "") }
        return (app.bundleIdentifier ?? "", app.localizedName ?? "")
    }

    private static func describe(_ element: AXUIElement, app: String, name: String) -> SwoopThing {
        var thing = SwoopThing(app: app, appName: name)
        thing.role = axString(element, "AXRole") ?? ""
        switch axString(element, "AXSubrole") ?? "" {
        case "AXSecureTextField": thing.secure = true
        case "AXSearchField": thing.role = "AXSearchField"
        case "AXSwitch": thing.role = "AXSwitch"
        default: break
        }
        var words: [String] = []
        for attribute in ["AXTitle", "AXDescription"] {
            let text = (axString(element, attribute) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty, !words.contains(text) { words.append(text) }
        }
        if words.isEmpty, let title = other(element, "AXTitleUIElement"), let text = axString(title, "AXValue") ?? axString(title, "AXTitle"), !text.isEmpty { words.append(text) }
        // The value of a field is what the person wrote in it. It is nobody's name.
        if words.isEmpty, thing.role == "AXStaticText", let text = axString(element, "AXValue") { words.append(text) }
        if words.isEmpty, !thing.isText, let inside = value(element, "AXChildren") as? [AXUIElement] {
            for child in inside.prefix(3) {
                AXUIElementSetMessagingTimeout(child, patience)
                if let text = ["AXValue", "AXTitle", "AXDescription"].lazy.compactMap({ axString(child, $0) }).first(where: { !$0.isEmpty }) { words.append(text) }
            }
        }
        // A sign such as an arrow says less than the line that explains it.
        if !words.contains(where: { $0.contains { $0.isLetter || $0.isNumber } }), let help = axString(element, "AXHelp") { words.append(help) }
        thing.label = String(words.joined(separator: " ").prefix(300))
        if thing.role == "AXLink" { thing.acts = SwoopRules.acts(address(of: element)) }
        if thing.isText {
            thing.hint = names(of: element, ["AXPlaceholderValue", "AXIdentifier", "AXDOMIdentifier", "AXRoleDescription"])
        } else if thing.role == "AXMenuItem" {
            thing.hint = SwoopRules.keys(axString(element, "AXMenuItemCmdChar") ?? "", (value(element, "AXMenuItemCmdModifiers") as? NSNumber)?.intValue ?? 0)
        } else if thing.role == "AXDockItem" {
            thing.hint = axString(element, "AXSubrole") ?? ""
        } else if thing.isButton, !thing.label.contains(where: \.isLetter) {
            // A picture. What the page or the app calls it is all there is to go by.
            thing.hint = names(of: element, ["AXIdentifier", "AXDOMIdentifier"]) + " " + ((value(element, "AXDOMClassList") as? [String]) ?? []).joined(separator: " ")
        }
        return thing
    }

    private static func names(of element: AXUIElement, _ attributes: [String]) -> String {
        attributes.compactMap { axString(element, $0) }.joined(separator: " ")
    }

    private static func address(of link: AXUIElement) -> String? {
        let ref = value(link, "AXURL")
        return (ref as? URL)?.absoluteString ?? ref as? String
    }

    /// What stands around a field or a button, when it is in a page and that says what it does.
    private static func form(around element: AXUIElement, _ thing: SwoopThing) -> SwoopForm? {
        guard SwoopRules.matters(thing) else { return nil }
        let end = Date().addingTimeInterval(0.6)
        // Up to the page as a whole. A page can be in another, as the fields for a card often are.
        var chain = [element], page = 0, seeks = false
        while chain.count < 48, Date() < end, let up = other(chain[chain.count - 1], "AXParent") {
            chain.append(up)
            let role = axString(up, "AXRole")
            if role == "AXWebArea" { page = chain.count }
            if role == "AXWindow" { break }
            if axString(up, "AXSubrole") == "AXLandmarkSearch" { seeks = true }
        }
        guard page > 0 else { return nil }
        var form = SwoopRules.gather(Array(chain.prefix(page)), onward: SwoopRules.fills(thing), same: { CFEqual($0, $1) }, look: { look($0, app: thing.app, name: thing.appName) }, late: { Date() > end }) { SwoopRules.suffices($0, for: thing, seen: $1) }
        form.seeks = seeks
        return form
    }

    /// A button, a field or a text of a page, or what is in something else.
    private static func look(_ element: AXUIElement, app: String, name: String) -> (thing: SwoopThing?, inside: [AXUIElement]) {
        AXUIElementSetMessagingTimeout(element, patience)
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, ["AXRole", "AXChildren", "AXValue"] as CFArray, [], &values) == .success, let list = values as? [Any], list.count == 3 else { return (nil, []) }
        let role = list[0] as? String ?? "", inside = list[1] as? [AXUIElement] ?? []
        if role == "AXStaticText", let text = list[2] as? String, !text.isEmpty { return (SwoopThing(role: role, label: String(text.prefix(300))), []) }
        // A link to a page is no part of a form.
        if role == "AXLink", !SwoopRules.acts(address(of: element)) { return (nil, []) }
        let bare = SwoopThing(role: role)
        guard bare.isText || bare.isButton || role == "AXLink" else { return (nil, inside) }
        return (describe(element, app: app, name: name), [])
    }

    /// What a click at this place would hit.
    /// - Parameters:
    ///   - window: the one the click lands in, or 0 when macOS does not say.
    ///   - around: whether to look at what stands around it as well.
    static func spot(at point: CGPoint, window: CGWindowID, around: Bool = false) -> Spot {
        let panes = panes()
        let below = panes.first { $0.id == window } ?? SwoopRules.pane(at: point, in: panes, displays: displays(), own: getpid())
        // One that is above that one and lets the click through may still be a question from macOS.
        for pane in panes where pane.pid != getpid() && pane.alpha > 0.01 && pane.frame.contains(point) {
            if SwoopRules.isClosed(app: name(of: pane.pid).app, name: pane.owner) { return Spot(closed: true) }
            if pane.id == below?.id { break }
        }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, patience)
        var hit: AXUIElement?
        var pid = pid_t(0)
        if AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success, let hit { AXUIElementGetPid(hit, &pid) }
        // A clear pane of Perch may lie over the place and let the click through to this app.
        if hit == nil || pid == getpid() {
            hit = nil
            guard let below else { return Spot() }
            pid = below.pid
            AXUIElementCopyElementAtPosition(application(pid), Float(point.x), Float(point.y), &hit)
        }
        guard let first = hit else { return Spot() }
        AXUIElementSetMessagingTimeout(first, patience)
        let (app, title) = name(of: pid)
        if SwoopRules.isClosed(app: app, name: title) { return Spot(closed: true) }
        func found(_ thing: SwoopThing, _ element: AXUIElement) -> Spot { Spot(thing: thing, form: around ? form(around: element, thing) : nil) }
        let own = describe(first, app: app, name: title)
        let pressed: Set<String> = ["AXButton", "AXMenuItem", "AXMenuButton", "AXPopUpButton", "AXLink", "AXCheckBox", "AXSwitch", "AXRadioButton", "AXSlider", "AXDockItem"]
        if own.isText || own.secure || pressed.contains(own.role) { return found(own, first) }
        // The words or the picture on a button are found before the button is.
        var element = first
        for _ in 0..<4 {
            guard let up = other(element, "AXParent") else { break }
            if pressed.contains(axString(up, "AXRole") ?? "") {
                var button = describe(up, app: app, name: title)
                if button.label.isEmpty { button.label = own.label }
                return found(button, up)
            }
            element = up
        }
        return Spot(thing: own)
    }

    /// What the keys go to. With what stands around it in a page, when one of these keys can do something there.
    static func hand(pid: pid_t, pressing keys: [SwoopStroke] = []) -> Hand {
        let (app, title) = name(of: pid)
        let element = application(pid)
        var hand = Hand()
        var ref: CFTypeRef?
        let answer = AXUIElementCopyAttributeValue(element, "AXFocusedUIElement" as CFString, &ref)
        if answer == .success, let ref, CFGetTypeID(ref) == AXUIElementGetTypeID() {
            let focus = ref as! AXUIElement
            AXUIElementSetMessagingTimeout(focus, patience)
            let thing = describe(focus, app: app, name: title)
            hand.focus = thing
            // In a field Space only writes, so there is nothing to find out.
            if keys.contains(where: { $0.isReturn || ($0.presses && !thing.isText) }) { hand.form = form(around: focus, thing) }
        }
        hand.silent = answer == .cannotComplete
        if hand.silent { return hand }
        if let window = other(element, "AXFocusedWindow"), let button = other(window, "AXDefaultButton") { hand.standard = describe(button, app: app, name: title) }
        return hand
    }

    static func windowTitle(pid: pid_t) -> String {
        other(application(pid), "AXFocusedWindow").flatMap { axString($0, "AXTitle") } ?? ""
    }

    // MARK: Windows

    private static func windows() -> [[String: Any]] {
        CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    }

    private static func frame(_ window: [String: Any]) -> CGRect? {
        (window[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0 as CFDictionary) }
    }

    /// All windows on the screen, the first in front.
    static func panes() -> [SwoopSurface] {
        windows().compactMap { window in
            guard let id = (window[kCGWindowNumber as String] as? NSNumber)?.uint32Value, let pid = (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value, let frame = frame(window) else { return nil }
            return SwoopSurface(id: id, pid: pid, owner: window[kCGWindowOwnerName as String] as? String ?? "", layer: (window[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0,
                             alpha: (window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1, frame: frame)
        }
    }

    static func displays() -> [CGRect] {
        var list = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        guard CGGetActiveDisplayList(16, &list, &count) == .success else { return [] }
        return list.prefix(Int(count)).map(CGDisplayBounds)
    }

    /// Windows no picture may show.
    static func closedWindows() -> Set<CGWindowID> {
        var known: [pid_t: Bool] = [:]
        var found = Set<CGWindowID>()
        for window in windows() {
            guard let pid = (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  let id = (window[kCGWindowNumber as String] as? NSNumber)?.uint32Value else { continue }
            let closed = known[pid] ?? SwoopRules.isClosed(app: name(of: pid).app, name: window[kCGWindowOwnerName as String] as? String ?? "")
            known[pid] = closed
            if closed { found.insert(id) }
        }
        return found
    }

    /// The middle of the largest window of an app, to find the display it is on.
    static func middle(of pid: pid_t) -> CGPoint? {
        let frames = windows().compactMap { window -> CGRect? in
            guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid, (window[kCGWindowLayer as String] as? NSNumber)?.intValue == 0 else { return nil }
            return frame(window)
        }
        guard let largest = frames.max(by: { $0.width * $0.height < $1.width * $1.height }), largest.width > 60, largest.height > 60 else { return nil }
        return CGPoint(x: largest.midX, y: largest.midY)
    }

    // MARK: Names in browsers

    /// Browsers made from Chromium and apps made with Electron name what is in their windows only
    /// when an app asks for it. True when this turned it on, so it can be turned off again.
    static func wake(_ pid: pid_t) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return false }
        let chromium: Set<String> = [
            "com.google.chrome", "com.google.chrome.beta", "com.google.chrome.dev", "com.google.chrome.canary", "org.chromium.chromium", "com.microsoft.edgemac", "com.microsoft.edgemac.beta", "com.microsoft.edgemac.dev",
            "com.brave.browser", "com.brave.browser.beta", "com.brave.browser.nightly", "company.thebrowser.browser", "company.thebrowser.dia", "com.vivaldi.vivaldi", "com.operasoftware.opera",
            "com.openai.atlas", "ai.perplexity.comet", "com.naver.whale", "ru.yandex.desktop.yandex-browser",
        ]
        let electron = app.bundleURL.map { FileManager.default.fileExists(atPath: $0.appendingPathComponent("Contents/Frameworks/Electron Framework.framework").path) } ?? false
        guard electron || chromium.contains(app.bundleIdentifier?.lowercased() ?? "") else { return false }
        let element = application(pid)
        // A browser does so once it is asked what it is, and goes on until it quits. The switch below is
        // one that only Electron knows.
        if !electron { _ = value(element, "AXRole") }
        if (value(element, "AXManualAccessibility") as? NSNumber)?.boolValue == true { return false }
        return AXUIElementSetAttributeValue(element, "AXManualAccessibility" as CFString, kCFBooleanTrue) == .success
    }

    /// Safari names what is in a page only after somebody has asked about it, and a moment later.
    static func stir(_ pid: pid_t, at point: CGPoint) {
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(application(pid), Float(point.x), Float(point.y), &hit) == .success, let hit else { return }
        AXUIElementSetMessagingTimeout(hit, patience)
        _ = value(hit, "AXRole")
    }

    static func rest(_ pid: pid_t) {
        AXUIElementSetAttributeValue(application(pid), "AXManualAccessibility" as CFString, kCFBooleanFalse)
    }

    // MARK: Pictures

    /// The picture in the size it is sent in.
    static func jpeg(_ image: CGImage, width: Int, height: Int) -> Data? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return packed(context)
    }

    /// A red square on white, to learn a model's aim by (SwoopAim). Its place counts from the top.
    static func square(_ place: CGRect, width: Int, height: Int) -> Data? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(red: 0.85, green: 0.1, blue: 0.1, alpha: 1)
        context.fill(CGRect(x: place.minX, y: CGFloat(height) - place.maxY, width: place.width, height: place.height))
        return packed(context)
    }

    private static func packed(_ context: CGContext) -> Data? {
        let data = NSMutableData()
        guard let small = context.makeImage(), let target = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(target, small, [kCGImageDestinationLossyCompressionQuality: 0.72] as CFDictionary)
        return CGImageDestinationFinalize(target) ? data as Data : nil
    }
}

// MARK: Hands

@MainActor
final class SwoopHands: SwoopWorld {
    /// Puts a question to the person and waits.
    var question: (String, SwoopAct.Question) async throws -> SwoopAnswer = { _, _ in .no }
    /// Tells the person what it is at.
    var step: (String) -> Void = { _ in }
    /// True while the person writes or says something more. The keyboard is theirs then.
    var waits: () -> Bool = { false }
    /// True when the person said something the model has not read yet.
    var unread: () -> Bool = { false }

    private let asks: Bool
    private let sight: SwoopSight
    private var frame: SwoopFrame?
    private(set) var display = CGMainDisplayID()
    private let source = Synthetic.source()
    private var held = false
    /// What was typed since the last Return, to show before a line runs in a terminal.
    private var typed = ""
    /// When a click or a key last could have given the keyboard to another field.
    private var moved = Date.distantPast
    /// Sorts of steps that one yes covers for the whole request.
    private var granted = Set<SwoopStake>()
    /// A yes to the model's own question. It covers one step of that sort, soon after.
    private var pass: (question: String, left: Int)?
    private var woken = Set<pid_t>()
    private var met = Set<pid_t>()

    init(asks: Bool, sight: SwoopSight = SwoopSight()) {
        self.asks = asks
        self.sight = sight
    }

    /// Lets go of everything. Called when a request is over, however it ended.
    func finish() {
        if held { mouse(.leftMouseUp, at: Self.pointer) }
        held = false
        let pids = woken
        woken = []
        met = []
        DispatchQueue.global(qos: .utility).async { pids.forEach(SwoopEyes.rest) }
    }

    static var pointer: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    static var locked: Bool {
        guard let info = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (info["CGSSessionScreenIsLocked"] as? NSNumber)?.boolValue ?? false
    }

    private func ready() throws {
        guard AX.trusted else { throw SwoopNo("Perch is not allowed to click and type. Turn it on in System Settings, Privacy & Security, Accessibility.") }
        guard CGPreflightScreenCaptureAccess() else { throw SwoopNo("Perch is not allowed to see the screen. Turn it on in System Settings, Privacy & Security, Screen Recording.") }
        guard !Self.locked else { throw SwoopNo("The screen is locked.") }
    }

    func show(_ step: String) { self.step(step) }

    func agrees(_ words: String) async throws -> Bool { try await question(words, .confirm) == .yes }

    // MARK: Looking

    /// A folder of the dock covers the whole display and takes every click. The person can open one
    /// while a question waits.
    private func makeRoom() async {
        guard FolderOverlay.shared.isOpen else { return }
        FolderOverlay.shared.close()
        await Self.pause(0.4)
    }

    private var front: NSRunningApplication? { NSWorkspace.shared.frontmostApplication }

    func scene() async -> String {
        var line = "The time is " + Date().formatted(date: .complete, time: .shortened) + "."
        if let app = front, let name = app.localizedName {
            let pid = app.processIdentifier
            line += " In front is " + name
            if !SwoopRules.isClosed(app: app.bundleIdentifier ?? "", name: name) {
                let title = await Task.detached { SwoopEyes.windowTitle(pid: pid) }.value
                if !title.isEmpty { line += ", with the window “" + String(title.prefix(120)) + "”" }
            }
            line += "."
        }
        return "(" + line + " The picture shows the display in use.)"
    }

    func look(at box: [Double]?) async throws -> SwoopPicture {
        try ready()
        var part: CGRect?
        if let box {
            guard let frame, let found = frame.part(box) else { throw SwoopNo("That region is not in the picture.") }
            part = found
        } else {
            await makeRoom()
            await find()
        }
        let hidden = SwoopStage.shared.windows.union(await Task.detached { SwoopEyes.closedWindows() }.value)
        let scale = NSScreen.screens.first { $0.displayID == display }?.backingScaleFactor ?? 2
        guard let image = await Screenshotter.grab(display: display, rect: part, scale: scale, hiding: hidden, pointer: true) else {
            try Task.checkCancellation()
            throw SwoopNo("No picture of the screen could be taken.")
        }
        let size: (width: Int, height: Int)
        if part == nil {
            let now = SwoopFrame(display: CGDisplayBounds(display), sight: sight)
            frame = now
            size = (now.width, now.height)
        } else {
            size = SwoopFrame.fit(CGSize(width: image.width, height: image.height), SwoopSight(longest: 1568, tiles: sight.tiles))
        }
        guard let jpeg = await Task.detached(operation: { SwoopEyes.jpeg(image, width: size.width, height: size.height) }).value else { throw SwoopNo("No picture of the screen could be made.") }
        return SwoopPicture(jpeg: jpeg, width: size.width, height: size.height)
    }

    func target() throws -> SwoopPicture {
        let (width, height) = SwoopAim.picture
        guard let jpeg = SwoopEyes.square(SwoopAim.square, width: width, height: height) else { throw SwoopNo("No test picture could be made.") }
        return SwoopPicture(jpeg: jpeg, width: width, height: height)
    }

    /// The display to look at: where the app in front has its window, or else the pointer.
    private func find() async {
        var place = Self.pointer
        if let pid = front?.processIdentifier, pid != getpid() {
            // Asked for once for each app, before anything in it is clicked.
            if met.insert(pid).inserted, await Task.detached(operation: { SwoopEyes.wake(pid) }).value { woken.insert(pid) }
            if let middle = await Task.detached(operation: { SwoopEyes.middle(of: pid) }).value {
                place = middle
                // A page may be new each time.
                await Task.detached { SwoopEyes.stir(pid, at: middle) }.value
            }
        }
        var found = CGDirectDisplayID(0)
        var count: UInt32 = 0
        if CGGetDisplaysWithPoint(place, 1, &found, &count) == .success, count > 0 { display = found }
    }

    // MARK: Acting

    /// The person said something more. A yes from before it may have been to another step.
    func heard() { pass = nil }

    func act(_ act: SwoopAct) async throws -> String {
        while waits() { try await Task.sleep(for: .seconds(0.1)) }
        // "No, not that one" has to come before the click it is about, so the model reads it first.
        if unread() { throw SwoopNo("The user said something in the meantime. Their words come with this. Read them before you go on.") }
        await makeRoom()
        try ready()
        if let left = pass?.left {
            if left > 0 { pass?.left = left - 1 } else { pass = nil }
        }
        switch act {
        case .look, .zoom:
            return "OK"
        case .pointer:
            guard let frame else { throw SwoopNo("There is no picture yet.") }
            let at = frame.pixel(Self.pointer)
            return "X=" + String(at.x) + ", Y=" + String(at.y)
        case .click(let button, let times, let at, let holding):
            let point = try place(at)
            // The right button only opens a menu.
            let landing = try await clear(point, asking: button != .right)
            typed = ""
            guard await click(button, at: point, on: landing, times: times, flags: Self.flags(holding)) else { throw Self.covered }
        case .drag(let from, let to, let through, let holding):
            let start = try place(from), end = try place(to), between = try through.map(place)
            let landing = try await clear(start, asking: false)
            try await clear(end, asking: true, dropping: true)
            guard await drag(from: start, on: landing, along: between + [end], flags: Self.flags(holding)) else { throw Self.covered }
        case .move(let at):
            await glide(to: try place(at), flags: [])
        case .press(let down):
            let point = Self.pointer
            if down {
                let landing = try await clear(point, asking: true)
                let pressed = await SwoopStage.shared.aside { () -> Bool in
                    guard self.landing(at: point).fits(landing) else { return false }
                    self.mouse(.leftMouseDown, at: point)
                    self.held = true
                    await Self.pause(0.05)
                    return true
                }
                guard pressed else { throw Self.covered }
            } else {
                mouse(.leftMouseUp, at: point)
                held = false
                moved = Date()
            }
        case .scroll(let way, let amount, let at, let holding):
            let point = try at.map(place) ?? Self.pointer
            guard !landing(at: point).perch else { throw Self.perch }
            if at != nil { await glide(to: point, flags: []) }
            await scroll(way, amount, at: point, flags: Self.flags(holding))
        case .type(let text):
            try await type(text)
        case .keys(let strokes, let times):
            for stroke in strokes { try await press(stroke, times: times) }
        case .hold(let strokes, let seconds):
            try await hold(strokes, seconds)
        case .wait(let seconds):
            try await Task.sleep(for: .seconds(seconds))
        case .openApp(let name):
            return try await open(name)
        case .openPage(let page):
            typed = ""
            guard NSWorkspace.shared.open(page) else { throw SwoopNo("The page could not be opened.") }
            try await Task.sleep(for: .seconds(1.2))
            return "Opened. The page may still be loading."
        case .ask(let words, let kind):
            return try await ask(words, kind)
        }
        return "OK"
    }

    private static let perch = SwoopNo("That is a part of Perch, which cannot be clicked. Use open_app to open an app or bring it to the front.")
    private static let covered = SwoopNo("Another window came up at that place just before the click, so nothing was clicked. Look again.")

    private func place(_ at: CGPoint?) throws -> CGPoint {
        guard let at else { return Self.pointer }
        guard let frame else { throw SwoopNo("There is no picture yet. Take a screenshot first.") }
        guard let point = frame.point(Double(at.x), Double(at.y)) else {
            throw SwoopNo("That place is outside the picture, which is " + String(frame.width) + " by " + String(frame.height) + ".")
        }
        return point
    }

    /// Makes sure a click may land here, and asks the person first when it has to. Says which window it is for.
    @discardableResult
    private func clear(_ point: CGPoint, asking: Bool, dropping: Bool = false) async throws -> Landing {
        let landing = landing(at: point), window = landing.window
        guard !landing.perch else { throw Self.perch }
        var spot = await Task.detached { SwoopEyes.spot(at: point, window: window, around: asking) }.value
        // A page that was just opened may not have named its parts yet. And a browser made from Chromium
        // answers with what it knew of the place, and looks there properly only then.
        let end = Date().addingTimeInterval(0.5)
        var looks = 1
        while asking, !spot.closed, looks < 2 || SwoopRules.isNameless(spot.thing), Date() < end {
            looks += 1
            await Self.pause(0.12)
            try Task.checkCancellation()
            spot = await Task.detached { SwoopEyes.spot(at: point, window: window, around: true) }.value
        }
        guard !spot.closed else { throw SwoopNo("A password manager or a question from macOS is there. It is kept out of the pictures and cannot be clicked. The user has to do that part.") }
        // Text dropped on a password field, and Paste chosen from a menu, would fill it in.
        if dropping, spot.thing?.secure == true { throw Self.secret }
        if let thing = spot.thing, SwoopRules.pastes(thing) { _ = try await writing() }
        guard asking, let thing = spot.thing, let stake = SwoopRules.click(thing, in: spot.form) else { return landing }
        guard try await consent(stake, SwoopRules.question(stake, thing), foreign: SwoopRules.isForeign(thing)) else { return landing }
        // Time went by while the person read it. A browser needs two looks here as well: at the first one it
        // may still name what was there before.
        _ = await Task.detached { SwoopEyes.spot(at: point, window: window) }.value
        await Self.pause(0.12)
        try Task.checkCancellation()
        let now = await Task.detached { SwoopEyes.spot(at: point, window: window) }.value
        guard let there = now.thing, SwoopRules.isSame(there, thing), self.landing(at: point).fits(landing) else { throw SwoopNo("The user agreed, but the screen has changed since. Look again before you click.") }
        return landing
    }

    /// True when a question was asked and answered with yes, false when none was needed.
    @discardableResult
    private func consent(_ stake: SwoopStake, _ words: String, foreign: Bool = false) async throws -> Bool {
        guard asks || stake.always, !granted.contains(stake) else { return false }
        if let pass, SwoopRules.covers(pass.question, stake, words, foreign: foreign) {
            self.pass = nil
            return false
        }
        switch try await question(words, .confirm) {
        case .yes:
            if stake.once { granted.insert(stake) }
            // "Make it two", said just before the yes. The words may have changed the step, so it is asked
            // about again once the model has read them.
            if unread() {
                throw SwoopNo("The user agreed, and also said something. Their words come with this. Read them before you go on.")
            }
            return true
        case .no:
            throw SwoopNo("The user said no to this.")
        case .words(let said):
            throw SwoopNo("The user did not agree to this. They said: " + said)
        }
    }

    private func ask(_ words: String, _ kind: SwoopAct.Question) async throws -> String {
        let answer = try await question(words, kind)
        switch (kind, answer) {
        case (.confirm, .yes):
            // Words said just before the yes may have changed the step.
            pass = unread() ? nil : (words, 6)
            return "The user said yes."
        case (_, .yes): return "The user said yes."
        case (.confirm, .no): return "The user said no."
        case (.answer, .no): return "The user gave no answer."
        case (_, .words(let said)): return "The user said: " + said
        }
    }

    /// The window a click lands in.
    private struct Landing {
        /// 0 when that is not known.
        var window = CGWindowID(0)
        /// It is one of Perch: the dock, the panel, the settings.
        var perch = false

        /// Whether a click that was meant for that window still gets there.
        func fits(_ meant: Landing) -> Bool { !perch && (window == meant.window || window == 0 || meant.window == 0) }
    }

    /// Only the window that is first here counts. The settings of Perch may well lie behind the app in front.
    private func landing(at point: CGPoint) -> Landing {
        let spot = NSPoint(x: point.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - point.y)
        let own = SwoopStage.shared.windows
        func takes(_ window: NSWindow) -> Bool {
            guard window.isVisible, window.alphaValue > 0.01, !window.ignoresMouseEvents, window.frame.contains(spot),
                  !own.contains(CGWindowID(max(window.windowNumber, 0))) else { return false }
            if window.isOpaque || window.styleMask.contains(.titled) { return true }
            // A clear window lets a click through where nothing is drawn.
            guard let content = window.contentView else { return false }
            let inside = window.convertPoint(fromScreen: spot)
            return content.hitTest(content.superview?.convert(inside, from: nil) ?? inside) != nil
        }
        // macOS says which window a click would hit. Swoop's own box lets it through.
        var number = NSWindow.windowNumber(at: spot, belowWindowWithWindowNumber: 0)
        while number > 0, let window = NSApp.window(withWindowNumber: number) {
            if takes(window) { return Landing(window: CGWindowID(number), perch: true) }
            let next = NSWindow.windowNumber(at: spot, belowWindowWithWindowNumber: number)
            number = next == number ? 0 : next
        }
        if number > 0 { return Landing(window: CGWindowID(number)) }
        // At times it says nothing, and then the list of all windows has to do.
        let taking = Set(NSApp.windows.filter(takes).map { CGWindowID(max($0.windowNumber, 0)) })
        let first = SwoopRules.pane(at: point, in: SwoopEyes.panes(), displays: SwoopEyes.displays(), own: getpid(), taking: taking)
        return Landing(window: first?.id ?? 0, perch: first.map { $0.pid == getpid() } ?? !taking.isEmpty)
    }

    private func open(_ name: String) async throws -> String {
        typed = ""
        // The first time, the list of apps is still being read.
        for _ in 0..<12 {
            let outcome = Launcher.shared.controlOpenApp(name)
            if !outcome.failed {
                try await Task.sleep(for: .seconds(0.8))
                return outcome.text
            }
            guard outcome.text.hasPrefix("The list of apps") else { throw SwoopNo(outcome.text) }
            try await Task.sleep(for: .seconds(0.4))
        }
        throw SwoopNo("The list of apps could not be read.")
    }

    // MARK: Pointer

    /// Waits a moment. It never throws, so what was pressed is always let go again.
    private static func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private static func flags(_ mods: Set<SwoopStroke.Mod>) -> CGEventFlags {
        var flags: CGEventFlags = []
        if mods.contains(.command) { flags.insert(.maskCommand) }
        if mods.contains(.option) { flags.insert(.maskAlternate) }
        if mods.contains(.control) { flags.insert(.maskControl) }
        if mods.contains(.shift) { flags.insert(.maskShift) }
        if mods.contains(.function) { flags.insert(.maskSecondaryFn) }
        return flags
    }

    private func mouse(_ type: CGEventType, at point: CGPoint, button: CGMouseButton = .left, clicks: Int = 1, flags: CGEventFlags = []) {
        guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: button) else { return }
        if type != .mouseMoved { event.setIntegerValueField(.mouseEventClickState, value: Int64(clicks)) }
        event.flags = flags
        event.post(tap: .cghidEventTap)
    }

    /// Moves the pointer there in a few steps, so an app sees it come and the person sees where.
    private func glide(to end: CGPoint, flags: CGEventFlags) async {
        let start = Self.pointer
        SwoopStage.shared.point(at: end)
        let distance = hypot(end.x - start.x, end.y - start.y)
        let steps = min(max(Int(distance / 60), 2), 14)
        for index in 1...steps {
            let t = CGFloat(index) / CGFloat(steps)
            let ease = t * t * (3 - 2 * t)
            mouse(held ? .leftMouseDragged : .mouseMoved, at: CGPoint(x: start.x + (end.x - start.x) * ease, y: start.y + (end.y - start.y) * ease), flags: flags)
            await Self.pause(0.011)
        }
        await Self.pause(0.06)
    }

    /// False when nothing was clicked, because another window came up there in the meantime.
    private func click(_ button: SwoopAct.Button, at point: CGPoint, on landing: Landing, times: Int, flags: CGEventFlags) async -> Bool {
        let down: CGEventType, up: CGEventType, which: CGMouseButton
        switch button {
        case .left: (down, up, which) = (.leftMouseDown, .leftMouseUp, .left)
        case .right: (down, up, which) = (.rightMouseDown, .rightMouseUp, .right)
        case .middle: (down, up, which) = (.otherMouseDown, .otherMouseUp, .center)
        }
        return await SwoopStage.shared.aside { () -> Bool in
            await self.glide(to: point, flags: flags)
            guard !Task.isCancelled else { return true }
            guard self.landing(at: point).fits(landing) else { return false }
            for count in 1...times {
                self.mouse(down, at: point, button: which, clicks: count, flags: flags)
                await Self.pause(0.03)
                self.mouse(up, at: point, button: which, clicks: count, flags: flags)
                self.moved = Date()
                await Self.pause(0.04)
            }
            return true
        }
    }

    private func drag(from start: CGPoint, on landing: Landing, along path: [CGPoint], flags: CGEventFlags) async -> Bool {
        await SwoopStage.shared.aside { () -> Bool in
            await self.glide(to: start, flags: flags)
            guard !Task.isCancelled else { return true }
            guard self.landing(at: start).fits(landing) else { return false }
            self.mouse(.leftMouseDown, at: start, flags: flags)
            self.held = true
            await Self.pause(0.12)
            var last = start
            // Slow enough for an app to follow, and no slower for a path of many places.
            let steps = max(24 / path.count, 4)
            for next in path {
                for index in 1...steps where !Task.isCancelled {
                    let t = CGFloat(index) / CGFloat(steps)
                    self.mouse(.leftMouseDragged, at: CGPoint(x: last.x + (next.x - last.x) * t, y: last.y + (next.y - last.y) * t), flags: flags)
                    await Self.pause(0.014)
                }
                last = next
            }
            await Self.pause(0.15)
            self.mouse(.leftMouseUp, at: Task.isCancelled ? Self.pointer : last, flags: flags)
            self.held = false
            self.moved = Date()
            return true
        }
    }

    private func scroll(_ way: SwoopAct.Way, _ amount: Int, at point: CGPoint, flags: CGEventFlags) async {
        let step: Int32 = 80
        let (down, across): (Int32, Int32)
        switch way {
        case .up: (down, across) = (step, 0)
        case .down: (down, across) = (-step, 0)
        case .left: (down, across) = (0, step)
        case .right: (down, across) = (0, -step)
        }
        await SwoopStage.shared.aside {
            for _ in 0..<amount where !Task.isCancelled {
                guard let event = CGEvent(scrollWheelEvent2Source: self.source, units: .pixel, wheelCount: 2, wheel1: down, wheel2: across, wheel3: 0) else { return }
                event.location = point
                event.flags = flags
                event.post(tap: .cghidEventTap)
                await Self.pause(0.016)
            }
        }
    }

    // MARK: Keys

    /// Where the keys go now. Throws when that is a place Swoop does not type in.
    /// - Parameter keys: what is to be pressed there.
    private func hand(pressing keys: [SwoopStroke] = []) async throws -> (app: NSRunningApplication?, hand: SwoopEyes.Hand) {
        // A launcher left open would take the keys.
        if Launcher.shared.shown {
            Launcher.shared.hide()
            await Self.pause(0.15)
        }
        guard let app = front else { return (nil, SwoopEyes.Hand()) }
        if SwoopRules.isClosed(app: app.bundleIdentifier ?? "", name: app.localizedName ?? "") { throw SwoopNo("A password manager is in front. Nothing is typed there. The user has to do that part.") }
        if app.processIdentifier == getpid() { throw SwoopNo("A window of Perch is in front. Use open_app to bring the app to the front that you want to type in.") }
        let pid = app.processIdentifier
        return (app, await Task.detached { SwoopEyes.hand(pid: pid, pressing: keys) }.value)
    }

    private static let secret = SwoopNo("A password field has the keyboard, or an app keeps the keys to itself as one does (secure input). This was not done. Ask the user to do this part.")

    /// The same for something that would be written there. Throws when that is a password field.
    private func writing(pressing keys: [SwoopStroke] = []) async throws -> (app: NSRunningApplication?, hand: SwoopEyes.Hand) {
        // An app needs a moment to say that a click or a Tab went to another field.
        let left = 0.25 - Date().timeIntervalSince(moved)
        if left > 0 { await Self.pause(left) }
        var now = try await hand(pressing: keys)
        if now.hand.silent {
            await Self.pause(0.5)
            now = try await hand(pressing: keys)
        }
        let end = Date().addingTimeInterval(0.5)
        while keys.contains(where: \.presses), !now.hand.silent, SwoopRules.isNameless(now.hand.focus), Date() < end {
            await Self.pause(0.12)
            try Task.checkCancellation()
            now = try await hand(pressing: keys)
        }
        // The person may have taken over during the wait.
        try Task.checkCancellation()
        guard now.hand.focus?.secure != true, !FocusCheck.secureInput else { throw Self.secret }
        guard !now.hand.silent else { throw SwoopNo("The app in front is busy and does not say which field has the keyboard, so this was not done. Wait a little and look again.") }
        return now
    }

    /// Time went by while the person read a question, and they may have clicked elsewhere.
    private func still(_ app: NSRunningApplication?, writes: Bool) async throws {
        await makeRoom()
        let now = try await writes ? writing() : hand()
        guard now.app?.processIdentifier == app?.processIdentifier else { throw SwoopNo("The user agreed, but another app is in front now. Look again before you go on.") }
    }

    private func type(_ text: String) async throws {
        let (app, hand) = try await writing()
        let bundle = app?.bundleIdentifier ?? ""
        let place = SwoopThing(app: bundle, appName: app?.localizedName ?? "")
        if SwoopRules.hasCard(text), try await consent(.card, SwoopRules.question(.card, place)) { try await still(app, writes: true) }
        // A line break at the end is a press of Return, and is treated like one.
        var body = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var returns = 0
        while body.hasSuffix("\n") {
            body.removeLast()
            returns += 1
        }
        let lines = SwoopRules.runs(bundle, focus: hand.focus) && body.contains("\n")
        if lines, try await consent(.run, SwoopRules.question(.run, place, typed: typed + body)) { try await still(app, writes: true) }
        if !body.isEmpty {
            await insert(body)
            typed += body
        }
        if returns > 0 {
            await Self.pause(0.1)
            do {
                try await press(SwoopStroke(key: .code(SwoopStroke.returnKey), name: "Return"), times: min(returns, 5), agreed: lines)
            } catch let no as SwoopNo where !body.isEmpty {
                throw SwoopNo("The text was typed, but Return was not pressed. Do not type it again. " + no.text)
            }
        }
    }

    /// Typed or pasted, as the snippets do it. It waits on the app in front.
    private func insert(_ text: String) async {
        let paste = KeyNames.code(for: "v").map { CGKeyCode($0) } ?? CGKeyCode(kVK_ANSI_V)
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            DispatchQueue.global(qos: .userInteractive).async {
                SnippetExpander.insert(text, key: paste, source: Synthetic.source())
                done.resume()
            }
        }
        await Self.pause(0.05)
    }

    private func code(_ stroke: SwoopStroke) -> CGKeyCode? {
        switch stroke.key {
        case .code(let code): return CGKeyCode(code)
        case .character(let sign): return KeyNames.code(for: sign).map { CGKeyCode($0) }
        }
    }

    /// The flags a real keyboard sends with this key. The arrows and their neighbours carry two more.
    private static func flags(_ stroke: SwoopStroke) -> CGEventFlags {
        var flags = flags(stroke.mods)
        if case .code(let code) = stroke.key {
            if (123...126).contains(code) { flags.formUnion([.maskSecondaryFn, .maskNumericPad]) }
            if [115, 116, 117, 119, 121].contains(code) || KeyNames.functionKeys.contains(Int(code)) { flags.insert(.maskSecondaryFn) }
        }
        return flags
    }

    /// `agreed`: the person was asked about running these lines a moment ago.
    private func press(_ stroke: SwoopStroke, times: Int, agreed: Bool = false) async throws {
        // Return and Space would press the button of a password question, and letters would fill it in.
        let writes = stroke.isReturn || stroke.writes
        // Return and Space also press what has the keyboard, or send the form it is in.
        let (app, hand) = try await writes ? writing(pressing: [stroke]) : hand()
        let code = code(stroke)
        if let code {
            var mods: UInt32 = 0
            if stroke.mods.contains(.command) { mods |= KeyCombo.command }
            if stroke.mods.contains(.option) { mods |= KeyCombo.option }
            if stroke.mods.contains(.control) { mods |= KeyCombo.control }
            if stroke.mods.contains(.shift) { mods |= KeyCombo.shift }
            if let owner = HotkeyCenter.shared.owner(of: KeyCombo(Int(code), mods)) {
                throw SwoopNo(stroke.display + " belongs to Perch here (" + owner + "). Do it another way. Apps open with open_app.")
            }
        }
        let bundle = app?.bundleIdentifier ?? ""
        let stake = SwoopRules.key(stroke, front: bundle, focus: hand.focus, standard: hand.standard, form: hand.form)
        if let stake, !(agreed && stake == .run) {
            var place = hand.focus ?? SwoopThing(app: bundle)
            place.appName = app?.localizedName ?? ""
            if try await consent(stake, SwoopRules.question(stake, place, press: stroke.display, typed: typed, form: hand.form)) { try await still(app, writes: writes) }
        }
        guard let code else {
            // No key of this layout types it by itself.
            guard case .character(let sign) = stroke.key, stroke.mods.subtracting([.shift]).isEmpty else { throw SwoopNo("This keyboard has no key for " + stroke.display + ".") }
            for _ in 0..<times { await insert(sign) }
            return
        }
        for _ in 0..<times where !Task.isCancelled {
            Synthetic.press(code, flags: Self.flags(stroke), source: source)
            await Self.pause(0.025)
        }
        if stroke.isReturn || stake == .run { typed = "" }
        if !stroke.writes { moved = Date() }
    }

    private func hold(_ strokes: [SwoopStroke], _ seconds: Double) async throws {
        let (app, hand) = try await writing(pressing: strokes)
        let bundle = app?.bundleIdentifier ?? ""
        guard !strokes.contains(where: { $0.isReturn || $0.mods.contains(.command) || SwoopRules.key($0, front: bundle, focus: hand.focus, standard: hand.standard, form: hand.form) != nil }) else {
            throw SwoopNo("Return, shortcuts with Command and keys that need a question first are pressed with the key action, not held.")
        }
        let codes = strokes.compactMap { stroke in code(stroke).map { ($0, Self.flags(stroke)) } }
        for down in [true, false] {
            for (code, flags) in codes {
                guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { continue }
                event.flags = flags
                event.post(tap: .cgSessionEventTap)
            }
            if down { await Self.pause(seconds) }
        }
    }
}

// MARK: The person's own hand

/// Watches for a key or a click that is not Swoop's while it works. Esc ends it, and so does any
/// other: two hands on one mouse only get in each other's way.
final class SwoopWatch: @unchecked Sendable {
    private let lock = NSLock()
    private var tap: KeyTap?
    private var waiting = false
    private var own = CGRect.null
    private var combo: KeyCombo?
    private var swallowed = false
    /// On the main thread. True for Esc.
    private let noticed: @MainActor (Bool) -> Void

    init(noticed: @escaping @MainActor (Bool) -> Void) { self.noticed = noticed }

    /// While a question is up, the person clicks and types where they like. Esc still counts.
    var paused: Bool {
        get { lock.withLock { waiting } }
        set { lock.withLock { waiting = newValue } }
    }

    /// Where Swoop's box is, counted from the top left. A click on its button is no interruption.
    var box: CGRect {
        get { lock.withLock { own } }
        set { lock.withLock { own = newValue } }
    }

    /// The key that opens the line to write in. It brings a word in and stops nothing.
    var key: KeyCombo? {
        get { lock.withLock { combo } }
        set { lock.withLock { combo = newValue } }
    }

    /// False when macOS does not let Perch see the keys. Nothing starts that Esc cannot stop.
    func start() -> Bool {
        guard tap == nil else { return true }
        let made = KeyTap(name: "perch.swoop", events: [.keyDown, .keyUp, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] type, event in
            self?.handle(type, event) ?? false
        }
        // Closed for a while although Perch may have it: Esc would not be seen, so Swoop stops.
        // Without the permission its next step says what is wrong.
        made.reset = { [weak self, weak made] in
            if made?.running == false, AX.trusted { self?.tell(false) }
        }
        guard made.start() else { return false }
        tap = made
        return true
    }

    func stop() {
        tap?.stop()
        tap = nil
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        // Other programs send keys and clicks too. Only a hand on the keyboard has no sender.
        guard !Synthetic.isOurs(event), event.getIntegerValueField(.eventSourceUnixProcessID) == 0 else { return false }
        let esc = event.getIntegerValueField(.keyboardEventKeycode) == 53
        switch type {
        case .keyDown:
            // The Return that began it may still be down.
            guard event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return esc && lock.withLock { swallowed } }
            if esc {
                lock.withLock { swallowed = true }
                tell(true)
                return true
            }
            let held = event.flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift])
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            let free: Bool = lock.withLock { waiting || combo.map { Int64($0.code) == code && $0.flags == held } ?? false }
            if !free { tell(false) }
        case .keyUp:
            guard esc else { return false }
            let ours: Bool = lock.withLock {
                let was = swallowed
                swallowed = false
                return was
            }
            return ours
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            let free: Bool = lock.withLock { waiting || own.contains(event.location) }
            if !free { tell(false) }
        default:
            break
        }
        return false
    }

    private func tell(_ esc: Bool) {
        let noticed = noticed
        DispatchQueue.main.async {
            MainActor.assumeIsolated { noticed(esc) }
        }
    }
}
