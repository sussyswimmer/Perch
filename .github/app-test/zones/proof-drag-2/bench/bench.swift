import AppKit
import ObjectiveC
import SwiftUI
import UniformTypeIdentifiers
// Temporary: every way to start a drag of a file, side by side, and what arrives of it.
// bench source LOG VARIANT=PATH … : a window with one cell for each, a zone in the same window and one in a second window
// bench target LOG : another app, with an AppKit view that writes down all a drag carries, and a zone as Perch has them
let arguments = Array(CommandLine.arguments.dropFirst())
let who = arguments.first ?? "", logPath = arguments.count > 1 ? arguments[1] : "/dev/null"
let logFile: FileHandle? = { FileManager.default.createFile(atPath: logPath, contents: nil); return FileHandle(forWritingAtPath: logPath) }()
let logLock = NSLock()
func say(_ what: String, _ more: [String: Any] = [:]) {
    var d = more; d["t"] = Date().timeIntervalSince1970; d["who"] = who; d["what"] = what
    if let j = try? JSONSerialization.data(withJSONObject: d, options: [.sortedKeys]) { logLock.lock(); logFile?.write(j + Data([10])); logLock.unlock() }
}
let caches = FileManager.default.homeDirectoryForCurrentUser.path + "/Library/Caches"
func copies() -> Int { ((try? FileManager.default.contentsOfDirectory(atPath: caches)) ?? []).filter { $0.hasPrefix("com.apple.SwiftUI.Drag-") }.count }
/// All of a pasteboard: each item with its types and what stands under them.
func all(_ p: NSPasteboard, deep: Bool = true) -> [String: Any] {
    let start = Date()
    var items: [[String: Any]] = []
    for item in p.pasteboardItems ?? [] {
        var d: [String: Any] = [:]
        for t in item.types {
            guard deep else { d[t.rawValue] = "-"; continue }
            guard let data = item.data(forType: t) else { d[t.rawValue] = "nothing"; continue }
            let s = String(data: data, encoding: .utf8)
            d[t.rawValue] = "\(data.count) bytes " + (s.map { String($0.prefix(260)) } ?? "")
        }
        items.append(d)
    }
    var urls: [String] = [], promises: [String] = []
    if deep {
        let found: [NSURL] = p.readObjects(forClasses: [NSURL.self], options: nil) as? [NSURL] ?? []
        for u in found { urls.append(((u.filePathURL ?? u as URL) as URL).path) }
        let promised: [NSFilePromiseReceiver] = p.readObjects(forClasses: [NSFilePromiseReceiver.self], options: nil) as? [NSFilePromiseReceiver] ?? []
        for q in promised { promises.append(q.fileTypes.joined(separator: ",")) }
    }
    var d: [String: Any] = [:]
    d["count"] = p.changeCount; d["types"] = (p.types ?? []).map(\.rawValue); d["items"] = items; d["urls"] = urls; d["promises"] = promises
    d["ms"] = Int(Date().timeIntervalSince(start) * 1000)
    return d
}

// MARK: a zone as Perch has them
struct Zone: View {
    let name: String
    @State private var over = false
    var body: some View {
        Text(name).frame(maxWidth: .infinity, maxHeight: .infinity).background(over ? Color.green : Color.gray)
            .onDrop(of: [.fileURL], isTargeted: $over) { providers in
                say("zone", ["zone": name, "providers": providers.map(\.registeredTypeIdentifiers)])
                for p in providers {
                    guard p.canLoadObject(ofClass: URL.self) else { say("landed", ["zone": name, "path": "cannot be loaded"]); continue }
                    _ = p.loadObject(ofClass: URL.self) { url, error in say("landed", ["zone": name, "path": url?.path ?? "nothing", "error": error.map { "\($0)" } ?? ""]) }
                }
                return true
            }
    }
}
final class Host<C: View>: NSHostingView<C> { override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true } }
@MainActor func host<C: View>(_ v: C) -> NSView { let h = Host(rootView: v); h.sizingOptions = []; return h }
final class KeyPanel: NSPanel { override var canBecomeKey: Bool { true } }
@MainActor func window(_ title: String, _ r: CGRect, _ view: NSView) -> NSWindow {
    let high = NSScreen.screens[0].frame.height
    let w = KeyPanel(contentRect: NSRect(x: r.minX, y: high - r.maxY, width: r.width, height: r.height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    w.title = title; w.level = .floating; w.isReleasedWhenClosed = false; w.hidesOnDeactivate = false; w.contentView = view; w.orderFrontRegardless(); return w
}

// MARK: the target
final class Probe: NSView {
    override init(frame: NSRect) { super.init(frame: frame); 
        var types: [NSPasteboard.PasteboardType] = [.fileURL, .URL, .string, .tiff, .png]
        for t in ["NSFilenamesPboardType", "public.data", "public.item", "public.content"] { types.append(NSPasteboard.PasteboardType(t)) }
        for t in NSFilePromiseReceiver.readableDraggedTypes { types.append(NSPasteboard.PasteboardType(t)) }
        registerForDraggedTypes(types)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ r: NSRect) { NSColor.systemBlue.setFill(); bounds.fill() }
    var lastMask: UInt = 0
    override func draggingEntered(_ s: NSDraggingInfo) -> NSDragOperation {
        lastMask = s.draggingSourceOperationMask.rawValue
        say("probe", ["mask": lastMask, "copies": copies(), "board": all(s.draggingPasteboard), "copiesAfter": copies()]); return .copy
    }
    override func draggingUpdated(_ s: NSDraggingInfo) -> NSDragOperation {
        let m = s.draggingSourceOperationMask.rawValue
        if m != lastMask { lastMask = m; say("mask", ["mask": m]) }
        return .copy
    }
    override func performDragOperation(_ s: NSDraggingInfo) -> Bool { say("probe dropped", ["board": all(s.draggingPasteboard)]); return true }
}

// MARK: the source
/// Writes down where a cell is on the display, from the top left.
struct Spot: NSViewRepresentable {
    let name: String
    final class Mark: NSView {
        var name = ""
        override func hitTest(_ p: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() { for s in [0.3, 1.0] { DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in self?.tell() } } }
        func tell() {
            guard let w = window else { return }
            let r = w.convertToScreen(convert(bounds, to: nil)), high = NSScreen.screens[0].frame.height
            say("place", ["name": name, "x": Int(r.midX), "y": Int(high - r.midY)])
        }
    }
    func makeNSView(context: Context) -> Mark { let m = Mark(); m.name = name; return m }
    func updateNSView(_ v: Mark, context: Context) {}
}
/// The file the next session of AppKit is to carry.
@MainActor enum Next { static var wanted: URL? }
extension NSView {
    @objc dynamic func bench_begin(with items: [NSDraggingItem], event: NSEvent, source: NSDraggingSource) -> NSDraggingSession {
        var d: [String: Any] = [:]
        d["view"] = NSStringFromClass(Swift.type(of: self)); d["source"] = NSStringFromClass(Swift.type(of: source as AnyObject)); d["copies"] = copies(); d["event"] = Int(event.type.rawValue)
        var writers: [String] = [], frames: [String] = [], parts: [Int] = []
        for i in items { writers.append(NSStringFromClass(Swift.type(of: i.item as AnyObject))); frames.append("\(i.draggingFrame)"); parts.append(i.imageComponents?.count ?? -1) }
        d["writers"] = writers; d["frames"] = frames; d["components"] = parts
        say("begins", d)
        var mine = items
        if let url = Next.wanted, let old = items.first {
            Next.wanted = nil
            let new = NSDraggingItem(pasteboardWriter: url as NSURL)
            new.draggingFrame = old.draggingFrame
            let parts = old.imageComponents
            new.imageComponentsProvider = old.imageComponentsProvider ?? { parts ?? [] }
            mine = [new]
        }
        let s = bench_begin(with: mine, event: event, source: source)
        say("begun", ["count": NSPasteboard(name: .drag).changeCount, "copies": copies(), "formation": s.draggingFormation.rawValue]); return s
    }
}
extension NSPasteboard {
    @objc dynamic func bench_write(_ objects: [NSPasteboardWriting]) -> Bool {
        let done = bench_write(objects)
        if name == .drag {
            var by: [String] = [], what: [String] = []
            for l in Thread.callStackSymbols.dropFirst(2).prefix(14) { by.append(l.split(separator: " ").dropFirst().prefix(8).joined(separator: " ")) }
            for o in objects { what.append(NSStringFromClass(Swift.type(of: o as AnyObject))) }
            say("written", ["objects": what, "count": changeCount, "copies": copies(), "by": by])
        }
        return done
    }
}
func exchange(_ c: AnyClass, _ a: String, _ b: Selector) {
    guard let x = class_getInstanceMethod(c, NSSelectorFromString(a)), let y = class_getInstanceMethod(c, b) else { say("no method", ["name": a]); return }
    method_exchangeImplementations(x, y)
}
func methods(_ c: AnyClass, _ word: String) -> [String] {
    var n: UInt32 = 0; guard let l = class_copyMethodList(c, &n) else { return [] }; defer { free(l) }
    return (0..<Int(n)).map { NSStringFromSelector(method_getName(l[$0])) }.filter { $0.contains(word) }
}
@MainActor final class Own: NSObject, NSDraggingSource {
    static let shared = Own(); var on = false, may: NSDragOperation = [.copy, .move, .link, .generic]
    func begin(_ url: URL, _ v: String) {
        may = v == "own1" ? [.copy] : v == "own17" ? [.copy, .move] : v == "own7" ? [.copy, .link, .generic] : [.copy, .move, .link, .generic]
        guard !on, let e = NSApp.currentEvent, let v = e.window?.contentView else { say("no event"); return }
        on = true
        let item = NSDraggingItem(pasteboardWriter: url as NSURL), at = v.convert(e.locationInWindow, from: nil)
        item.setDraggingFrame(NSRect(x: at.x - 16, y: at.y - 16, width: 32, height: 32), contents: NSWorkspace.shared.icon(forFile: url.path))
        v.beginDraggingSession(with: [item], event: e, source: self)
    }
    func draggingSession(_ s: NSDraggingSession, sourceOperationMaskFor c: NSDraggingContext) -> NSDragOperation { may }
    func draggingSession(_ s: NSDraggingSession, endedAt p: NSPoint, operation o: NSDragOperation) { on = false; say("own ended", ["operation": o.rawValue]) }
}
/// Follows the pasteboard of drags for a moment: when it is filled, with what, and how many copies there are.
@MainActor func follow(_ from: Int, _ until: Date, then: @escaping @MainActor () -> Void) {
    let c = NSPasteboard(name: .drag).changeCount
    if c != from { say("filled", ["count": c, "types": (NSPasteboard(name: .drag).types ?? []).map(\.rawValue), "copies": copies()]); then(); return }
    if Date() < until { DispatchQueue.main.asyncAfter(deadline: .now() + 0.002) { MainActor.assumeIsolated { follow(from, until, then: then) } } } else { say("never filled") }
}
@MainActor func rewrite(_ url: URL) {
    let p = NSPasteboard(name: .drag); p.clearContents(); let ok = p.writeObjects([url as NSURL]); say("rewritten", ["ok": ok, "count": p.changeCount])
    let c = p.changeCount
    for s in [0.05, 0.3] { DispatchQueue.main.asyncAfter(deadline: .now() + s) { if NSPasteboard(name: .drag).changeCount != c { say("filled again", ["after": s]) } } }
}
@MainActor func provider(_ v: String, _ url: URL) -> NSItemProvider {
    let file = UTType.fileURL.identifier, bytes = url.dataRepresentation, count = NSPasteboard(name: .drag).changeCount
    say("asked", ["variant": v, "name": url.lastPathComponent, "count": count, "copies": copies()])
    let p: NSItemProvider
    switch v {
    case "now", "swap", "rewrite", "popnow", "popswap": p = NSItemProvider(object: url as NSURL)
    case "data": p = NSItemProvider(); p.registerDataRepresentation(forTypeIdentifier: file, visibility: .all) { done in done(bytes, nil); return nil }
    case "named": p = NSItemProvider(); p.suggestedName = url.lastPathComponent; p.registerDataRepresentation(forTypeIdentifier: file, visibility: .all) { done in done(bytes, nil); return nil }
    case "item": p = NSItemProvider(item: url as NSURL, typeIdentifier: file)
    case "itemdata": p = NSItemProvider(item: bytes as NSData, typeIdentifier: file)
    case "place": p = NSItemProvider(); p.registerFileRepresentation(forTypeIdentifier: UTType.data.identifier, fileOptions: [.openInPlace], visibility: .all) { done in done(url, true, nil); return nil }
    case "contents": p = NSItemProvider(contentsOf: url) ?? NSItemProvider()
    case "names": p = NSItemProvider(); let l = try? PropertyListSerialization.data(fromPropertyList: [url.path], format: .xml, options: 0); p.registerDataRepresentation(forTypeIdentifier: "NSFilenamesPboardType", visibility: .all) { done in done(l, nil); return nil }
    case "address": p = NSItemProvider(); p.registerDataRepresentation(forTypeIdentifier: UTType.url.identifier, visibility: .all) { done in done(bytes, nil); return nil }
    default: p = NSItemProvider(object: url.path as NSString)     // swaptext, rewritetext, text
    }
    say("registered", ["types": p.registeredTypeIdentifiers])
    if v.contains("swap") { Next.wanted = url }
    let again = v.contains("rewrite")
    follow(count, Date().addingTimeInterval(1.5)) { if again { rewrite(url) } }
    return p
}
#if TRANSFER
struct ByProxy: Transferable { let url: URL; static var transferRepresentation: some TransferRepresentation { ProxyRepresentation<ByProxy, URL>(exporting: { (x: ByProxy) in x.url }) } }
struct ByData: Transferable { let url: URL; static var transferRepresentation: some TransferRepresentation { DataRepresentation<ByData>(exportedContentType: .fileURL) { (x: ByData) in x.url.dataRepresentation } } }
struct ByFile: Transferable { let url: URL; static var transferRepresentation: some TransferRepresentation { FileRepresentation<ByFile>(exportedContentType: .data) { (x: ByFile) in SentTransferredFile(x.url, allowAccessingOriginalFile: true) } } }
#endif
struct Face: View {
    let v: String, url: URL
    var body: some View {
        VStack(spacing: 1) { Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 30, height: 30); Text(v).font(.system(size: 9)) }
            .frame(width: 92, height: 50).background(Color.orange.opacity(0.4)).background(Spot(name: v + "=" + url.lastPathComponent)).contentShape(Rectangle())
            .onTapGesture { say("tap", ["variant": v]) }
    }
}
@MainActor func cell(_ v: String, _ url: URL) -> AnyView {
    let face = Face(v: v, url: url)
    #if TRANSFER
    if v == "tproxy" { return AnyView(face.draggable(ByProxy(url: url))) }
    if v == "tdata" { return AnyView(face.draggable(ByData(url: url))) }
    if v == "tfile" { return AnyView(face.draggable(ByFile(url: url))) }
    if v == "turl" { return AnyView(face.draggable(url)) }
    #endif
    #if CONFIG
    if v == "cfg" { return AnyView(face.onDrag { provider("now", url) }.dragConfiguration(DragConfiguration(allowMove: true))) }
    #endif
    if v.hasPrefix("own") { return AnyView(face.gesture(DragGesture(minimumDistance: 4).onChanged { _ in Own.shared.begin(url, v) }.onEnded { _ in say("gesture ended") })) }
    return AnyView(face.onDrag { provider(v, url) })
}
struct Entry: Identifiable { let id: Int, v: String, url: URL }
struct Bench: View {
    let cells: [Entry]
    @State private var open = false
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Button("popover") { open = true }.background(Spot(name: "popover"))
                    .popover(isPresented: $open, arrowEdge: .bottom) { VStack { ForEach(cells.filter { $0.v.hasPrefix("pop") }) { e in cell(e.v, e.url) } }.padding(10) }
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(96), spacing: 2), count: 8), spacing: 4) {
                    ForEach(cells.filter { !$0.v.hasPrefix("pop") }) { e in cell(e.v, e.url) }
                }
                Spacer()
            }.frame(width: 800)
            Zone(name: "same window")
        }.background(Color.white)
    }
}
@MainActor final class Main: NSObject, NSApplicationDelegate {
    var windows: [NSWindow] = []
    func applicationDidFinishLaunching(_ n: Notification) {
        if who == "target" {
            windows = [window("probe", CGRect(x: 1060, y: 280, width: 190, height: 420), Probe(frame: .zero)), window("zone", CGRect(x: 1260, y: 280, width: 190, height: 420), host(Zone(name: "other app")))]
        } else {
            exchange(NSView.self, "beginDraggingSessionWithItems:event:source:", #selector(NSView.bench_begin(with:event:source:)))
            exchange(NSPasteboard.self, "writeObjects:", #selector(NSPasteboard.bench_write(_:)))
            say("methods", ["NSView": methods(NSView.self, "ragging"), "hosting": methods(NSHostingView<Text>.self, "ragg")])
            var cells: [Entry] = []
            for (i, a) in arguments.dropFirst(2).enumerated() { let p = a.split(separator: "=", maxSplits: 1).map(String.init); if p.count == 2 { cells.append(Entry(id: i, v: p[0], url: URL(fileURLWithPath: p[1]))) } }
            windows = [window("bench", CGRect(x: 40, y: 60, width: 1000, height: 640), host(Bench(cells: cells))), window("second", CGRect(x: 1060, y: 60, width: 390, height: 200), host(Zone(name: "second window")))]
        }
        say("ready", ["windows": windows.count])
    }
}
