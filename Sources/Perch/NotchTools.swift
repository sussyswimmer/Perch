import AppKit
import ImageIO
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers
import Vision

// The tools of the open notch panel: a plain countdown timer, and the file shelf with its quick
// actions.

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

    /// - Parameter seconds: a new timer of this length, as the launcher asks for. The minutes set
    ///   on the ruler stay as they are for the next one.
    func start(for seconds: Double? = nil) {
        // One timer at a time: a focus session holds the others.
        guard !FocusSession.shared.active else { return }
        if seconds != nil, active { cancel() }
        if !active {
            length = seconds ?? minutes * 60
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
                            Text(String(minute)).font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundColor(ink.opacity(0.5)),
                            at: CGPoint(x: x, y: 5)
                        )
                    }
                }
                let x = CGFloat(minutes) * step
                context.fill(Path(CGRect(x: x - 1, y: 12, width: 2, height: size.height - 12)), with: .color(color))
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
    /// The tab can be open in the panel and in a window of its own.
    @State private var place = UUID().uuidString

    /// The time and its ruler are white; a break is the quieter white.
    private var ink: Color { Film.ink }

    var body: some View {
        HStack(spacing: 10) {
            timer
            pomodoroCard.frame(width: 260)
        }
    }

    private var timer: some View {
        VStack(spacing: 6) {
            MinuteRuler(minutes: $countdown.minutes, color: ink, ink: Film.ink)
                .frame(height: 34)
                .disabled(countdown.active)
                .opacity(countdown.active ? 0.45 : 1)
            HStack(spacing: 8) {
                Text(Fmt.clock(countdown.remaining.rounded(.up)))
                    .filmHeading(44)
                    .monospacedDigit()
                    .foregroundStyle(ink)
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
        .filmPane(radius: t.radius)
    }

    /// The film's buttons: the white block for the one main action, hairline boxes for the rest.
    private func chip(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(FilmButtonStyle(kind: filled ? .primary : .secondary, height: 26))
    }

    private var pomodoroCard: some View {
        let cycle = max(pomodoro.settings.cycle, 1)
        let color = pomodoro.phase == .focus ? ink : Film.secondary
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    FilmLabel(pomodoro.isIdle && pomodoro.phase == .focus ? "Ready" : pomodoro.phase.title)
                    Text(Fmt.clock(pomodoro.remaining.rounded(.up)))
                        .filmHeading(36)
                        .monospacedDigit()
                        .foregroundStyle(color)
                        .fixedSize()
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 6) {
                    Button { DockUI.shared.toggle("notch.pomodoro." + place) } label: {
                        Image(systemName: "ellipsis").font(.system(size: 11, weight: .bold)).frame(width: 26, height: 22)
                            .background(Film.control, in: Film.shape(Film.Radius.s))
                            .overlay(Film.shape(Film.Radius.s).strokeBorder(Film.hairline, lineWidth: 1))
                            .contentShape(Film.shape(Film.Radius.s))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Pomodoro settings")
                    .tilePopover("notch.pomodoro." + place) { PomodoroSettings() }
                    Text("Today " + String(pomodoro.today.sessions) + " · " + String(pomodoro.today.focusMinutes) + " min")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Film.secondary)
                    HStack(spacing: 5) {
                        ForEach(0..<cycle, id: \.self) { index in
                            Circle().fill(index < pomodoro.done % cycle ? Film.ink : Film.strong).frame(width: 6, height: 6)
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
        .foregroundStyle(Film.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .filmPane(radius: t.radius)
        .overlay {
            // The edge of the pane lights up in white as the session runs.
            if !pomodoro.isIdle {
                Film.shape(t.radius).inset(by: 0.5).trim(from: 0, to: pomodoro.progress).stroke(color, style: StrokeStyle(lineWidth: 1))
                    .allowsHitTesting(false)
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

    /// The pictures an action takes when nobody chose any: all on the shelf but those it made
    /// itself, which joined the others there. When there are only its own, it takes them.
    static func fresh(_ urls: [URL], without made: (URL) -> Bool) -> [URL] {
        let pictures = urls.filter(isImage)
        let others = pictures.filter { !made($0) }
        return others.isEmpty ? pictures : others
    }

    private static func isResult(_ url: URL) -> Bool {
        url.deletingLastPathComponent().path == outputDirectory.path
    }

    /// A picture Remove BG made: "cat cutout.png", and "cat cutout 2.png" the second time.
    static func isCutout(_ url: URL) -> Bool {
        cutoutName(url.deletingPathExtension().lastPathComponent, url.pathExtension) && isResult(url)
    }

    private static func cutoutName(_ name: String, _ ext: String) -> Bool {
        ext == "png" && name.range(of: " cutout( [0-9]+)?$", options: .regularExpression) != nil
    }

    /// What Convert calls a picture: its own name. A cutout that stays a PNG gets a word more, so it
    /// is not taken for one of Remove BG's and converted again the next time.
    static func convertedName(_ url: URL, to ext: String) -> String {
        let name = url.deletingPathExtension().lastPathComponent
        return cutoutName(name, ext) ? name + " converted" : name
    }

    /// A picture Convert made: any other in the folder of the results.
    static func isConverted(_ url: URL) -> Bool { isResult(url) && !isCutout(url) }

    /// Does one thing to each file, and tells which it did not work for.
    static func each(_ urls: [URL], _ job: (URL) -> URL?) -> (made: [URL], failed: [URL]) {
        var made: [URL] = [], failed: [URL] = []
        for url in urls {
            if let result = job(url) { made.append(result) } else { failed.append(url) }
        }
        return (made, failed)
    }

    /// "“notes.jpg” and 2 more did not work". A long name keeps its start and its end.
    static func missed(_ failed: [URL]) -> String {
        guard let name = failed.first?.lastPathComponent else { return "" }
        let short = name.count > 22 ? String(name.prefix(10)) + "…" + String(name.suffix(10)) : name
        return "“" + short + "”" + (failed.count == 1 ? "" : " and " + String(failed.count - 1) + " more") + " did not work"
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
        let target = free(convertedName(url, to: format.ext), format.ext)
        guard let destination = CGImageDestinationCreateWithURL(target as CFURL, format.identifier as CFString, 1, nil) else { return nil }
        // Only the rotation is carried over. Where and with what a picture was taken stays behind.
        var properties: [CFString: Any] = [:]
        if let all = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any], let turn = all[kCGImagePropertyOrientation] {
            properties[kCGImagePropertyOrientation] = turn
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        return CGImageDestinationFinalize(destination) ? target : nil
    }

    /// True for a file that is still on the disk. A link counts, wherever it leads.
    static func isThere(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path)) != nil
    }

    /// Where a file goes in a folder that may hold one of that name: the second is "same 2.txt".
    static func place(for url: URL, in folder: URL) -> URL {
        let name = url.deletingPathExtension().lastPathComponent, ext = url.pathExtension
        var place = folder.appendingPathComponent(url.lastPathComponent)
        var count = 2
        while isThere(place) {
            place = folder.appendingPathComponent(name + " " + String(count) + (ext.isEmpty ? "" : "." + ext))
            count += 1
        }
        return place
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
            for url in urls { try FileManager.default.copyItem(at: url, to: place(for: url, in: staging)) }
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

    /// The selected files, or all when none is. `made` tells which ones the action made itself.
    private func chosen(without made: ((URL) -> Bool)?) -> [URL] {
        // A selected file that has left the shelf no longer counts.
        let picked = shelf.paths.filter(selected.contains).map { URL(fileURLWithPath: $0) }
        guard picked.isEmpty else { return picked }
        let all = shelf.paths.map { URL(fileURLWithPath: $0) }
        return made.map { ShelfActions.fresh(all, without: $0) } ?? all
    }

    var body: some View {
        HStack(spacing: 10) {
            let side = (NotchStore.tileHeight - 8) / 2
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    action("Remove BG", "person.crop.rectangle", side, made: ShelfActions.isCutout) { removeBackground($0) }
                    action("Convert", "arrow.triangle.2.circlepath", side, made: ShelfActions.isConverted) { convert($0) }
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

    private func action(_ title: String, _ symbol: String, _ side: CGFloat, made: ((URL) -> Bool)? = nil, run: @escaping ([URL]) -> Void) -> some View {
        ShelfActionTile(title: title, symbol: symbol, side: side, busy: busy == title) { dropped in
            run(dropped ?? chosen(without: made))
        }
    }

    private var files: some View {
        Group {
            if shelf.paths.isEmpty {
                // The empty shelf: the film's level lines, still, in a band of their own, and the
                // words below them on the plain fill.
                VStack(spacing: 8) {
                    LineField(shape: .level, size: 0.6, y: 0.86, lines: 4, gap: 14, light: .still, rest: 0.18)
                        .frame(height: 40)
                    HStack(spacing: 6) {
                        Image(systemName: "tray.and.arrow.down").font(.system(size: 13)).foregroundStyle(Film.secondary)
                        Text("Drop files here").font(.system(size: 12, weight: .semibold))
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Film.ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHGrid(rows: [GridItem(.fixed(ShelfThumb.side), spacing: 6), GridItem(.fixed(ShelfThumb.side), spacing: 6)], spacing: 6) {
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
        .filmPane(edge: targeted ? Film.ink : Film.hairline, radius: t.radius)
        .animation(Film.ease, value: targeted)
        .overlay(alignment: .bottomTrailing) {
            if let message {
                Text(message)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .frame(height: 22)
                    .filmPane(Film.lifted, edge: Film.strong, radius: Film.Radius.s)
                    .foregroundStyle(Film.ink)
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

    private func say(_ text: String, hold: Double = 2.6) {
        withAnimation(.easeOut(duration: 0.15)) { message = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + hold) {
            if message == text { withAnimation(.easeOut(duration: 0.2)) { message = nil } }
        }
    }

    /// Runs one action off the main thread and puts what it made on the shelf. `rest` is said after
    /// it, and so is which files it did not work for.
    private func work(_ title: String, on urls: [URL], empty: String, rest: String = "", _ job: @escaping @Sendable ([URL]) -> (made: [URL], failed: [URL])) {
        guard !urls.isEmpty else {
            say(empty)
            return
        }
        guard busy == nil else { return }
        busy = title
        Task.detached(priority: .userInitiated) {
            let (made, failed) = job(urls)
            await MainActor.run {
                busy = nil
                for url in made { Shelf.shared.add(url) }
                if made.isEmpty {
                    say(title + " did not work for these files")
                } else {
                    let missed = failed.isEmpty ? "" : ", " + ShelfActions.missed(failed)
                    say(title + ": " + String(made.count) + " on the shelf" + rest + missed, hold: failed.isEmpty ? 2.6 : 5)
                }
            }
        }
    }

    private func removeBackground(_ urls: [URL]) {
        work("Remove BG", on: urls.filter(ShelfActions.isImage), empty: "Drop a picture on Remove BG") { files in
            ShelfActions.each(files) { ShelfActions.removeBackground($0) }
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
                work("Convert", on: images, empty: "") { files in ShelfActions.each(files) { ShelfActions.convert($0, to: format) } }
            })
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    private func archive(_ urls: [URL]) {
        // A file that is gone from the disk does not stop the others, but the zip lacks it.
        let there = urls.filter(ShelfActions.isThere)
        let gone = urls.count - there.count
        let rest = gone == 0 ? "" : ", " + String(gone) + (gone == 1 ? " file is gone" : " files are gone")
        work("Archive", on: there, empty: gone == 0 ? "Drop files on Archive" : "Nothing left to archive", rest: rest) { files in
            (ShelfActions.archive(files).map { [$0] } ?? [], [])
        }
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
        FolderOverlay.shared.close()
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
    @State private var targeted = false
    @State private var hovering = false

    var body: some View {
        Button { run(nil) } label: {
            VStack(spacing: 4) {
                if busy {
                    ProgressView().controlSize(.small).frame(height: 20)
                } else {
                    Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(Film.ink).frame(height: 20)
                }
                Text(title).font(.system(size: 10, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(Film.ink)
            .frame(width: side + 14, height: side)
            .background(hovering ? Film.hover : Color.clear)
            .filmPane(edge: targeted ? Film.ink : hovering ? Film.strong : Film.hairline)
            .contentShape(Film.shape())
            .onHover { hovering = $0 }
            .animation(Film.ease, value: hovering)
            .animation(Film.ease, value: targeted)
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
    /// Two rows, the gap between them and the padding are as high as the tab.
    static let side = (NotchStore.tileHeight - 6 - 2 * 8) / 2

    let path: String
    let selected: Bool
    let toggle: () -> Void
    @Environment(\.tile) private var t
    @State private var thumbnail: NSImage?
    @State private var hovering = false

    private var url: URL { URL(fileURLWithPath: path) }
    private var hint: String {
        let name = url.lastPathComponent
        return LeavingFile.isCopy(path) ? name + ": a copy, not the original" : name
    }

    var body: some View {
        Image(nsImage: thumbnail ?? NSWorkspace.shared.icon(forFile: path))
            .resizable()
            .aspectRatio(contentMode: thumbnail == nil ? .fit : .fill)
            .frame(width: Self.side, height: Self.side)
            .clipShape(Film.shape(Film.Radius.m))
            .overlay(Film.shape(Film.Radius.m).strokeBorder(selected ? Film.ink : hovering ? Film.strong : Film.hairline, lineWidth: selected ? 2 : 1))
            .contentShape(Film.shape(Film.Radius.m))
            .onHover { hovering = $0 }
            .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
            .onTapGesture(perform: toggle)
            .onDrag { LeavingFile.provider(url) }
            .contextMenu {
                Button("Open") { NSWorkspace.shared.open(url) }
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                Button("Quick Look") { QuickLook.shared.show(url) }
                Divider()
                Button("Remove from Shelf") { Shelf.shared.remove(path) }
            }
            .help(hint)
            .accessibilityLabel(url.lastPathComponent)
            .task(id: path) {
                let request = QLThumbnailGenerator.Request(
                    fileAt: url, size: CGSize(width: Self.side, height: Self.side),
                    scale: NSScreen.main?.backingScaleFactor ?? 2, representationTypes: .thumbnail
                )
                if let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) {
                    thumbnail = representation.nsImage
                }
            }
    }
}
