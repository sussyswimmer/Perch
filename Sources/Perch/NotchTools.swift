import AppKit
import ImageIO
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers
import Vision

// The tools of the open notch panel: a plain countdown timer, the file shelf with its quick
// actions, and the search for apps and files.

// MARK: Countdown

/// A single countdown. Shared, so the panel at rest shows it running.
@MainActor
final class Countdown: ObservableObject {
    static let shared = Countdown()

    @Published var minutes: Double {
        didSet {
            UserDefaults.standard.set(minutes, forKey: "countdown.minutes")
            if !active { remaining = minutes * 60 }
        }
    }
    @Published private(set) var remaining: Double
    @Published private(set) var running = false
    /// True from Start until the time is up or the timer is cancelled.
    @Published private(set) var active = false
    private var length = 0.0
    private var endsAt: Date?
    private var timer: Timer?

    private init() {
        let saved = UserDefaults.standard.object(forKey: "countdown.minutes") as? Double ?? 25
        minutes = saved
        remaining = saved * 60
    }

    var progress: Double { length > 0 ? 1 - remaining / length : 0 }

    func start() {
        // One timer at a time: a focus session holds the others.
        guard !FocusSession.shared.active else { return }
        if !active {
            length = minutes * 60
            remaining = length
            active = true
        }
        guard remaining > 0 else { return }
        running = true
        endsAt = Date().addingTimeInterval(remaining)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func pause() {
        guard running else { return }
        running = false
        timer?.invalidate()
        timer = nil
        if let endsAt { remaining = max(0, endsAt.timeIntervalSinceNow) }
    }

    func toggle() { running ? pause() : start() }

    func cancel() {
        timer?.invalidate()
        timer = nil
        running = false
        active = false
        remaining = minutes * 60
    }

    private func tick() {
        guard running, let endsAt else { return }
        remaining = max(0, endsAt.timeIntervalSinceNow)
        guard remaining <= 0 else { return }
        Chimes.play(Pomodoro.shared.settings.sound, volume: Pomodoro.shared.settings.volume)
        NoticeCenter.shared.post(.done("Timer"), hold: 4)
        cancel()
    }

    /// A running timer for the snapshot development aid.
    func showDemo() {
        length = 1500
        remaining = 1164
        active = true
        running = true
    }
}

/// A ruler from 1 to 120 minutes. Drag along it to set the time.
private struct MinuteRuler: View {
    @Binding var minutes: Double
    let color: Color
    let ink: Color
    private let top = 120.0

    var body: some View {
        GeometryReader { geometry in
            Canvas { context, size in
                let step = size.width / CGFloat(top)
                for minute in 0...Int(top) {
                    let x = CGFloat(minute) * step
                    let major = minute % 10 == 0
                    let height: CGFloat = major ? size.height * 0.55 : minute % 5 == 0 ? size.height * 0.4 : size.height * 0.24
                    var tick = Path()
                    tick.move(to: CGPoint(x: x, y: size.height))
                    tick.addLine(to: CGPoint(x: x, y: size.height - height))
                    let passed = Double(minute) <= minutes
                    context.stroke(tick, with: .color(passed ? color : ink.opacity(major ? 0.5 : 0.25)), lineWidth: 1)
                    if major, minute > 0, minute < Int(top) {
                        context.draw(
                            Text(String(minute)).font(.system(size: 8, weight: .semibold, design: .monospaced)).foregroundColor(ink.opacity(0.5)),
                            at: CGPoint(x: x, y: 5)
                        )
                    }
                }
                let x = CGFloat(minutes) * step
                context.fill(Path(roundedRect: CGRect(x: x - 1.5, y: 12, width: 3, height: size.height - 12), cornerRadius: 1.5), with: .color(color))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                minutes = min(max((Double(value.location.x / max(geometry.size.width, 1)) * top).rounded(), 1), top)
            })
        }
        .accessibilityElement()
        .accessibilityLabel("Minutes")
        .accessibilityValue(String(Int(minutes)))
        .accessibilityAdjustableAction { direction in
            minutes = min(max(minutes + (direction == .increment ? 1 : -1), 1), top)
        }
    }
}

/// The Timer tab: the countdown on the left, the Pomodoro on the right.
struct TimerTab: View {
    @ObservedObject private var countdown = Countdown.shared
    @ObservedObject private var pomodoro = Pomodoro.shared
    @Environment(\.tile) private var t

    private var orange: Color { t.look.mono ? t.accent : Color(hex: "#FF9F2E") }

    var body: some View {
        HStack(spacing: 10) {
            timer
            pomodoroCard.frame(width: 260)
        }
    }

    private var timer: some View {
        let shape = RoundedRectangle(cornerRadius: t.radius, style: .continuous)
        return VStack(spacing: 6) {
            MinuteRuler(minutes: $countdown.minutes, color: orange, ink: t.fg)
                .frame(height: 34)
                .disabled(countdown.active)
                .opacity(countdown.active ? 0.45 : 1)
            HStack(spacing: 8) {
                Text(Fmt.clock(countdown.remaining.rounded(.up)))
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(orange)
                    .fixedSize()
                Spacer(minLength: 0)
                if !countdown.active {
                    ForEach([5, 15, 25, 45], id: \.self) { preset in
                        // The ruler above gives the unit, so the number alone is enough here.
                        chip(String(preset), filled: false) { countdown.minutes = Double(preset) }
                            .help("Set " + String(preset) + " minutes")
                            .accessibilityLabel(String(preset) + " minutes")
                    }
                }
                if countdown.active { chip("Cancel", filled: false) { countdown.cancel() } }
                chip(countdown.running ? "Pause" : countdown.active ? "Resume" : "Start timer", filled: true) { countdown.toggle() }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(t.fill, in: shape)
    }

    private func chip(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(filled ? (orange.luminance > 0.55 ? Color.black : Color.white) : t.fg)
                .padding(.horizontal, 11)
                .frame(height: 26)
                .background(filled ? orange : t.faint, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
    }

    private var pomodoroCard: some View {
        let shape = RoundedRectangle(cornerRadius: t.radius, style: .continuous)
        let cycle = max(pomodoro.settings.cycle, 1)
        let color = pomodoro.phase == .focus ? orange : (t.look.mono ? t.accent : Color(hex: "#7CF29A"))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Text((pomodoro.isIdle && pomodoro.phase == .focus ? "Ready" : pomodoro.phase.title).uppercased())
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .tracking(1)
                        .foregroundStyle(t.dim)
                    Text(Fmt.clock(pomodoro.remaining.rounded(.up)))
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(color)
                        .fixedSize()
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 6) {
                    Button { DockUI.shared.toggle("notch.pomodoro") } label: {
                        Image(systemName: "ellipsis").font(.system(size: 11, weight: .bold)).frame(width: 26, height: 22).background(t.faint, in: Capsule())
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Pomodoro settings")
                    .tilePopover("notch.pomodoro") { PomodoroSettings() }
                    Text("Today " + String(pomodoro.today.sessions) + " · " + String(Int(pomodoro.today.focusSeconds / 60)) + " min")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(t.dim)
                    HStack(spacing: 5) {
                        ForEach(0..<cycle, id: \.self) { index in
                            Circle().fill(index < pomodoro.done % cycle ? color : t.faint).frame(width: 6, height: 6)
                        }
                    }
                }
            }
            Spacer(minLength: 4)
            HStack(spacing: 8) {
                chip(pomodoro.running ? "Pause" : "Start", filled: true) { pomodoro.toggle() }
                chip("Skip", filled: false) { pomodoro.skip() }
                chip("Reset", filled: false) { pomodoro.reset() }
            }
        }
        .foregroundStyle(t.fg)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(t.fill, in: shape)
        .overlay {
            if !pomodoro.isIdle {
                shape.inset(by: 1).trim(from: 0, to: pomodoro.progress).stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        }
    }
}

// MARK: Shelf actions

/// What the quick actions of the shelf do to files. Results go to a folder of Perch's own, and
/// onto the shelf, so nothing is written beside the originals.
enum ShelfActions {
    struct Format: Sendable {
        let title: String
        let identifier: String
        let ext: String
    }

    static let formats = [
        Format(title: "PNG", identifier: UTType.png.identifier, ext: "png"),
        Format(title: "JPEG", identifier: UTType.jpeg.identifier, ext: "jpg"),
        Format(title: "HEIC", identifier: UTType.heic.identifier, ext: "heic"),
        Format(title: "TIFF", identifier: UTType.tiff.identifier, ext: "tiff"),
    ]

    static var outputDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support")
        let url = base.appendingPathComponent("Perch/Shelf Output", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func free(_ name: String, _ ext: String) -> URL {
        let folder = outputDirectory
        var candidate = folder.appendingPathComponent(name).appendingPathExtension(ext)
        var count = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent(name + " " + String(count)).appendingPathExtension(ext)
            count += 1
        }
        return candidate
    }

    static func isImage(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) ?? false
    }

    /// Cuts the subject of a picture out of its background and writes it as a PNG.
    static func removeBackground(_ url: URL) -> URL? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(url: url)
        guard (try? handler.perform([request])) != nil,
              let result = request.results?.first,
              let buffer = try? result.generateMaskedImage(ofInstances: result.allInstances, from: handler, croppedToInstancesExtent: false)
        else { return nil }
        let image = CIImage(cvPixelBuffer: buffer)
        let target = free(url.deletingPathExtension().lastPathComponent + " cutout", "png")
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              (try? CIContext().writePNGRepresentation(of: image, to: target, format: .RGBA8, colorSpace: space)) != nil
        else { return nil }
        return target
    }

    static func convert(_ url: URL, to format: Format) -> URL? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        let target = free(url.deletingPathExtension().lastPathComponent, format.ext)
        guard let destination = CGImageDestinationCreateWithURL(target as CFURL, format.identifier as CFString, 1, nil) else { return nil }
        // Only the rotation is carried over. Where and with what a picture was taken stays behind.
        var properties: [CFString: Any] = [:]
        if let all = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any], let turn = all[kCGImagePropertyOrientation] {
            properties[kCGImagePropertyOrientation] = turn
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        return CGImageDestinationFinalize(destination) ? target : nil
    }

    /// One zip of the files, made with ditto.
    static func archive(_ urls: [URL]) -> URL? {
        guard let first = urls.first else { return nil }
        let name = urls.count == 1 ? first.deletingPathExtension().lastPathComponent : "Archive"
        let target = free(name, "zip")
        if urls.count == 1 {
            return runProcess("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", first.path, target.path]).status == 0 ? target : nil
        }
        let staging = FileManager.default.temporaryDirectory.appendingPathComponent("perch-archive-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: staging) }
        do {
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
            for url in urls { try FileManager.default.copyItem(at: url, to: staging.appendingPathComponent(url.lastPathComponent)) }
        } catch {
            return nil
        }
        return runProcess("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", staging.path, target.path]).status == 0 ? target : nil
    }
}

/// The Shelf tab: four quick actions, and the files parked on the shelf.
struct ShelfTab: View {
    @ObservedObject private var shelf = Shelf.shared
    @Environment(\.tile) private var t
    @State private var selected = Set<String>()
    @State private var busy: String?
    @State private var message: String?
    @State private var targeted = false

    private var chosen: [URL] {
        // A selected file that has left the shelf no longer counts.
        let picked = shelf.paths.filter(selected.contains)
        return (picked.isEmpty ? shelf.paths : picked).map { URL(fileURLWithPath: $0) }
    }

    var body: some View {
        HStack(spacing: 10) {
            let side = (NotchStore.tileHeight - 8) / 2
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    action("Remove BG", "person.crop.rectangle", side) { removeBackground($0) }
                    action("Convert", "arrow.triangle.2.circlepath", side) { convert($0) }
                    action("Copy Text", "text.viewfinder", side) { urls in
                        let pictures = urls.filter(ShelfActions.isImage)
                        if pictures.isEmpty { say("Drop a picture on Copy Text") } else { TextReader.copyText(from: pictures) }
                    }
                }
                HStack(spacing: 8) {
                    action("AirDrop", "dot.radiowaves.left.and.right", side) { airdrop($0) }
                    action("Archive", "doc.zipper", side) { archive($0) }
                    action("Grab Text", "viewfinder", side) { _ in TextGrab.shared.begin() }
                }
            }
            files
        }
    }

    private func action(_ title: String, _ symbol: String, _ side: CGFloat, run: @escaping ([URL]) -> Void) -> some View {
        ShelfActionTile(title: title, symbol: symbol, side: side, busy: busy == title) { dropped in
            run(dropped ?? chosen)
        }
    }

    private var files: some View {
        let shape = RoundedRectangle(cornerRadius: t.radius, style: .continuous)
        return Group {
            if shelf.paths.isEmpty {
                VStack(spacing: 4) {
                    Image(systemName: "tray.and.arrow.down").font(.system(size: 20)).foregroundStyle(t.dim)
                    Text("Drop files here").font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(t.fg)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHGrid(rows: [GridItem(.fixed(58), spacing: 6), GridItem(.fixed(58), spacing: 6)], spacing: 6) {
                        ForEach(shelf.paths, id: \.self) { path in
                            ShelfThumb(path: path, selected: selected.contains(path)) {
                                if selected.contains(path) { selected.remove(path) } else { selected.insert(path) }
                            }
                        }
                    }
                    .padding(8)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(t.fill, in: shape)
        .overlay(shape.strokeBorder(t.accent.opacity(targeted ? 0.9 : 0), lineWidth: 2))
        .overlay(alignment: .bottomTrailing) {
            if let message {
                Text(message)
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 9)
                    .frame(height: 22)
                    .background(Color.black.opacity(0.7), in: Capsule())
                    .foregroundStyle(.white)
                    .padding(8)
                    .transition(.opacity)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            loadURLs(providers) { shelf.add($0) }
            return true
        }
        .contextMenu {
            Button("Clear the Shelf") {
                shelf.clear()
                selected = []
            }
            Button("Show Results in Finder") { NSWorkspace.shared.open(ShelfActions.outputDirectory) }
        }
    }

    private func say(_ text: String) {
        withAnimation(.easeOut(duration: 0.15)) { message = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
            if message == text { withAnimation(.easeOut(duration: 0.2)) { message = nil } }
        }
    }

    /// Runs one action off the main thread and puts what it made on the shelf.
    private func work(_ title: String, on urls: [URL], empty: String, _ job: @escaping @Sendable ([URL]) -> [URL]) {
        guard !urls.isEmpty else {
            say(empty)
            return
        }
        guard busy == nil else { return }
        busy = title
        Task.detached(priority: .userInitiated) {
            let made = job(urls)
            await MainActor.run {
                busy = nil
                for url in made { Shelf.shared.add(url) }
                say(made.isEmpty ? title + " did not work for these files" : title + ": " + String(made.count) + " on the shelf")
            }
        }
    }

    private func removeBackground(_ urls: [URL]) {
        work("Remove BG", on: urls.filter(ShelfActions.isImage), empty: "Drop a picture on Remove BG") { files in
            files.compactMap { ShelfActions.removeBackground($0) }
        }
    }

    private func convert(_ urls: [URL]) {
        let images = urls.filter(ShelfActions.isImage)
        guard !images.isEmpty else {
            say("Drop a picture on Convert")
            return
        }
        let menu = NSMenu()
        for format in ShelfActions.formats {
            menu.addItem(ActionItem("Convert to " + format.title) {
                work("Convert", on: images, empty: "") { files in files.compactMap { ShelfActions.convert($0, to: format) } }
            })
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    private func archive(_ urls: [URL]) {
        work("Archive", on: urls, empty: "Drop files on Archive") { files in ShelfActions.archive(files).map { [$0] } ?? [] }
    }

    private func airdrop(_ urls: [URL]) {
        guard !urls.isEmpty else {
            say("Drop files on AirDrop")
            return
        }
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) else {
            say("AirDrop is not available")
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        service.perform(withItems: urls)
    }
}

private struct ShelfActionTile: View {
    let title: String
    let symbol: String
    let side: CGFloat
    let busy: Bool
    /// Called with the dropped files, or nil for a click.
    let run: ([URL]?) -> Void
    @Environment(\.tile) private var t
    @State private var targeted = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: min(t.radius, 16), style: .continuous)
        Button { run(nil) } label: {
            VStack(spacing: 4) {
                if busy {
                    ProgressView().controlSize(.small).frame(height: 20)
                } else {
                    Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(t.accent).frame(height: 20)
                }
                Text(title).font(.system(size: 10, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(t.fg)
            .frame(width: side + 14, height: side)
            .background(t.fill, in: shape)
            .overlay(shape.strokeBorder(t.accent.opacity(targeted ? 0.9 : 0), lineWidth: 2))
            .contentShape(shape)
        }
        .buttonStyle(PressableStyle())
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            let box = URLBox()
            let group = DispatchGroup()
            for provider in providers where provider.canLoadObject(ofClass: URL.self) {
                group.enter()
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url { box.add(url) }
                    group.leave()
                }
            }
            group.notify(queue: .main) { run(box.urls) }
            return true
        }
        .help(title)
    }
}

/// Collects URLs from several loaders at once.
private final class URLBox: @unchecked Sendable {
    private let lock = NSLock()
    private var list: [URL] = []

    func add(_ url: URL) {
        lock.lock()
        list.append(url)
        lock.unlock()
    }

    var urls: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return list
    }
}

private struct ShelfThumb: View {
    let path: String
    let selected: Bool
    let toggle: () -> Void
    @Environment(\.tile) private var t
    @State private var thumbnail: NSImage?
    @State private var hovering = false

    private var url: URL { URL(fileURLWithPath: path) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Image(nsImage: thumbnail ?? NSWorkspace.shared.icon(forFile: path))
            .resizable()
            .aspectRatio(contentMode: thumbnail == nil ? .fit : .fill)
            .frame(width: 58, height: 58)
            .clipShape(shape)
            .overlay(shape.strokeBorder(selected ? t.accent : t.fg.opacity(hovering ? 0.3 : 0.08), lineWidth: selected ? 2 : 1))
            .contentShape(shape)
            .onHover { hovering = $0 }
            .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
            .onTapGesture(perform: toggle)
            .onDrag { NSItemProvider(object: url as NSURL) }
            .contextMenu {
                Button("Open") { NSWorkspace.shared.open(url) }
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                Button("Quick Look") { QuickLook.shared.show(url) }
                Divider()
                Button("Remove from Shelf") { Shelf.shared.remove(path) }
            }
            .help(url.lastPathComponent)
            .accessibilityLabel(url.lastPathComponent)
            .task(id: path) {
                let request = QLThumbnailGenerator.Request(
                    fileAt: url, size: CGSize(width: 58, height: 58),
                    scale: NSScreen.main?.backingScaleFactor ?? 2, representationTypes: .thumbnail
                )
                if let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) {
                    thumbnail = representation.nsImage
                }
            }
    }
}

// MARK: Search

/// Finds apps by name, and files through Spotlight.
@MainActor
final class NotchSearch: ObservableObject {
    static let shared = NotchSearch()

    struct Hit: Identifiable, Equatable {
        let path: String
        let name: String
        var id: String { path }
    }

    @Published var query = "" {
        didSet { if query != oldValue { changed() } }
    }
    @Published private(set) var apps: [Hit] = []
    @Published private(set) var files: [Hit] = []
    /// The result of a sum or a conversion typed into the field, if it is one.
    @Published private(set) var answer: Calculator.Answer?
    private var installed: [Hit]?
    private var spotlight: NSMetadataQuery?
    private var observer: NSObjectProtocol?
    private var pending: DispatchWorkItem?
    private var demo = false

    private init() {}

    /// The best matching app, opened by Return. A file is opened only by a click on it: the
    /// files arrive a moment later, and Return must not open one that just took the first place.
    var top: Hit? { apps.first }

    private func changed() {
        guard !demo else { return }
        pending?.cancel()
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else {
            apps = []
            files = []
            answer = nil
            stopSpotlight()
            return
        }
        answer = Calculator.answer(for: text)
        let all = installed ?? Self.scanApps()
        installed = all
        let lower = text.lowercased()
        let starts = all.filter { $0.name.lowercased().hasPrefix(lower) }
        let contains = all.filter { !$0.name.lowercased().hasPrefix(lower) && $0.name.localizedCaseInsensitiveContains(text) }
        apps = Array((starts + contains).prefix(6))
        // Spotlight is asked a moment after the typing stops.
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.searchFiles(text) }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    private static func scanApps() -> [Hit] {
        var out: [Hit] = []
        var seen = Set<String>()
        let folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities", "/Applications/Utilities", NSHomeDirectory() + "/Applications"]
        for folder in folders {
            for name in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [] where name.hasSuffix(".app") {
                let path = folder + "/" + name
                if seen.insert(path).inserted { out.append(Hit(path: path, name: String(name.dropLast(4)))) }
            }
        }
        return out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func stopSpotlight() {
        spotlight?.stop()
        spotlight = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }

    private func searchFiles(_ text: String) {
        stopSpotlight()
        let search = NSMetadataQuery()
        search.predicate = NSPredicate(format: "kMDItemDisplayName CONTAINS[cd] %@ AND kMDItemContentTypeTree != 'com.apple.application-bundle'", text)
        search.searchScopes = [NSMetadataQueryUserHomeScope]
        search.sortDescriptors = [NSSortDescriptor(key: NSMetadataItemFSContentChangeDateKey, ascending: false)]
        observer = NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidFinishGathering, object: search, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.spotlight === search else { return }
                search.disableUpdates()
                var found: [Hit] = []
                for index in 0..<min(search.resultCount, 8) {
                    guard let item = search.result(at: index) as? NSMetadataItem,
                          let path = item.value(forAttribute: NSMetadataItemPathKey) as? String
                    else { continue }
                    found.append(Hit(path: path, name: (path as NSString).lastPathComponent))
                }
                self.files = found
                self.stopSpotlight()
            }
        }
        spotlight = search
        search.start()
    }

    /// Return: copies the answer of a sum or conversion, else opens the first app.
    func submit() {
        if let answer {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(answer.copy, forType: .string)
            NoticeCenter.shared.post(.info(symbol: "equal.circle.fill", title: answer.text, detail: "Copied"))
            query = ""
            NotchController.shared.collapseAll()
        } else if let top {
            open(top)
        }
    }

    func open(_ hit: Hit) {
        NSWorkspace.shared.open(URL(fileURLWithPath: hit.path))
        query = ""
        NotchController.shared.collapseAll()
    }

    /// Fixed results for the snapshot development aid.
    func showDemo() {
        demo = true
        query = "no"
        apps = [Hit(path: "/System/Applications/Notes.app", name: "Notes"), Hit(path: "/System/Applications/Numbers.app", name: "Numbers")]
        files = [Hit(path: NSHomeDirectory() + "/Documents/Notes on the build.txt", name: "Notes on the build.txt")]
    }
}

/// What the open panel shows while there is text in the search field.
struct SearchResults: View {
    @ObservedObject private var search = NotchSearch.shared
    @Environment(\.tile) private var t

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: t.radius, style: .continuous)
        VStack(alignment: .leading, spacing: 6) {
            if let answer = search.answer { AnswerRow(answer: answer) }
            HStack(alignment: .top, spacing: 10) {
                column("Applications", search.apps, empty: "No app with that name")
                column("Files", search.files, empty: "No files found yet")
            }
        }
        .foregroundStyle(t.fg)
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(t.fill, in: shape)
    }

    private func column(_ title: String, _ hits: [NotchSearch.Hit], empty: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased()).font(.system(size: 9, weight: .semibold, design: .monospaced)).tracking(1).foregroundStyle(t.dim)
            if hits.isEmpty {
                Text(empty).font(.system(size: 12)).foregroundStyle(t.dim)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], alignment: .leading, spacing: 3) {
                    ForEach(hits.prefix(6)) { hit in
                        SearchRow(hit: hit, top: hit == search.top)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

private struct SearchRow: View {
    let hit: NotchSearch.Hit
    let top: Bool
    @Environment(\.tile) private var t
    @State private var hovering = false

    var body: some View {
        Button { NotchSearch.shared.open(hit) } label: {
            HStack(spacing: 7) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: hit.path)).resizable().frame(width: 22, height: 22)
                Text(hit.name).font(.system(size: 12, weight: .medium)).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 2)
                if top {
                    Text("↩ Open").font(.system(size: 10, weight: .semibold)).foregroundStyle(t.dim).fixedSize()
                }
            }
            .padding(.horizontal, 7)
            .frame(height: 30)
            .background(t.fg.opacity(hovering || top ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .onDrag { NSItemProvider(object: URL(fileURLWithPath: hit.path) as NSURL) }
        .help(hit.path)
    }
}
