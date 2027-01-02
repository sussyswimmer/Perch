import AppKit
import SwiftUI

// Temporary: measures in windows of SwiftUI, made the way Perch's Swift makes them, what the Blood build draws by itself.
// One line each: how far under the top edge of the window the first thing stands and how high the window is, then how a
// text field of many lines treats its scroll bar, and how big the knob of a slider is. The windows cannot be seen.
final class Mark: NSView {}
struct MarkView: NSViewRepresentable {
    func makeNSView(context: Context) -> Mark { Mark() }
    func updateNSView(_ view: Mark, context: Context) {}
}

struct LicenseLike: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MarkView().frame(width: 64, height: 64)
            Color.clear.frame(height: 197)
        }
        .padding(.horizontal, 28).padding(.top, 34).padding(.bottom, 24)
        .frame(width: 460)
        .background(Color.black)
    }
}

struct NewsLike: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                MarkView().frame(width: 760, height: 176)
                Color.clear.frame(height: 2000)
            }
        }
        .background(Color.black)
    }
}

struct InspectorLike: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MarkView().frame(maxWidth: .infinity).frame(height: 30).padding(.top, 18)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20).padding(.bottom, 16)
        .frame(width: 420, height: 300)
        .background(Color.black)
    }
}

struct PickerLike: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MarkView().frame(width: 88, height: 88).padding(.horizontal, 24).padding(.top, 40).padding(.bottom, 18)
        }
        .frame(width: 620, height: 170, alignment: .topLeading)
        .background { Color.black.ignoresSafeArea() }
    }
}

struct NotesLike: View {
    @State var text = "Hello from Swift"
    @State var value = 0.5
    var body: some View {
        VStack(spacing: 0) {
            MarkView().frame(height: 30)
            TextEditor(text: $text).font(.system(size: 14)).lineSpacing(3).scrollContentBackground(.hidden)
                .padding(.horizontal, 10).padding(.top, 8)
            Slider(value: $value, in: 0...1) { Text("Size") }.labelsHidden().frame(width: 180)
        }
        .background { Color.black.ignoresSafeArea() }
    }
}

@MainActor func found<T: NSView>(_ kind: T.Type, in view: NSView) -> [T] {
    var out: [T] = []
    for part in view.subviews {
        if let one = part as? T { out.append(one) }
        out += found(kind, in: part)
    }
    return out
}

@MainActor func dressed(_ host: NSViewController, _ size: NSSize?) -> NSWindow {
    let made = NSWindow(contentViewController: host)
    made.styleMask = [.titled, .closable, .fullSizeContentView]
    made.titlebarAppearsTransparent = true
    made.titleVisibility = .hidden
    if let size { made.setContentSize(size) }
    return made
}

@MainActor func tell(_ name: String, _ made: NSWindow) {
    made.isReleasedWhenClosed = false
    made.alphaValue = 0
    made.ignoresMouseEvents = true
    made.orderFrontRegardless()
    made.layoutIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.8))
    guard let room = made.contentView, let mark = found(Mark.self, in: room).first else { print(name, "nothing"); return }
    let box = mark.convert(mark.bounds, to: nil)
    print(name, Int((made.frame.height - box.maxY).rounded()), Int(made.frame.height.rounded()))
    for scroll in found(NSScrollView.self, in: room) where scroll.documentView is NSTextView {
        let bar = scroll.verticalScroller
        print("text bar there \(scroll.hasVerticalScroller) hidden \(bar?.isHidden ?? true) alpha \(bar?.alphaValue ?? 0) overlay \(scroll.scrollerStyle == .overlay) goes by itself \(scroll.autohidesScrollers) wide \(Int(scroll.frame.width)) clip \(Int(scroll.contentView.frame.width)); overlay is the Mac's choice \(NSScroller.preferredScrollerStyle == .overlay)")
    }
    for slider in found(NSSlider.self, in: room) {
        if let cell = slider.cell as? NSSliderCell { print("knob \(cell.knobRect(flipped: false).size) of a slider \(slider.frame.size)") }
    }
    made.orderOut(nil)
}

MainActor.assumeIsolated {
    NSApplication.shared.setActivationPolicy(.accessory)
    NSApplication.shared.finishLaunching()
    tell("license", dressed(NSHostingController(rootView: LicenseLike()), nil))
    let news = NSHostingController(rootView: NewsLike()); news.sizingOptions = []
    tell("news", dressed(news, NSSize(width: 760, height: 600)))
    let inspector = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 300), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
    inspector.titlebarAppearsTransparent = true
    inspector.contentView = NSHostingView(rootView: InspectorLike())
    tell("inspector", inspector)
    let picker = NSHostingController(rootView: PickerLike()); picker.sizingOptions = []
    tell("picker", dressed(picker, NSSize(width: 620, height: 170)))
    let notes = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 420), styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
    notes.titleVisibility = .hidden
    notes.titlebarAppearsTransparent = true
    notes.contentView = NSHostingView(rootView: NotesLike())
    tell("notes", notes)
}
