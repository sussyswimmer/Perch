import AppKit
import SwiftUI

// The globe of the world clock: land in dots, the night side dim, and a pin for each chosen city.
// Drag turns it, scrolling comes nearer, and a click chooses the place under the pointer.

struct GlobeView: View {
    let home: WorldPlace
    let places: [WorldPlace]
    /// The city the next click replaces, if one is chosen. The globe turns to it.
    let selected: WorldPlace?
    let date: Date
    @Binding var pointed: WorldPlace?
    let choose: (WorldPlace) -> Void

    @Environment(\.tile) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var camera: GlobeCamera
    @State private var zoom = 1.0
    @State private var dragStart: GlobeCamera?
    @State private var wheel = WheelSteps()

    init(home: WorldPlace, places: [WorldPlace], selected: WorldPlace?, date: Date, pointed: Binding<WorldPlace?>, choose: @escaping (WorldPlace) -> Void) {
        self.home = home
        self.places = places
        self.selected = selected
        self.date = date
        _pointed = pointed
        self.choose = choose
        _camera = State(initialValue: Self.camera(on: home))
    }

    private static func camera(on place: WorldPlace) -> GlobeCamera {
        // A little above the place, so the globe does not stand flat on the equator.
        GlobeCamera(latitude: min(max(place.latitude * 0.7 + 8, -60), 60), longitude: place.longitude)
    }

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            GlobeCanvas(camera: camera, zoom: zoom, home: home, places: places, selected: selected, pointed: pointed, date: date, style: t)
                .frame(width: side, height: side)
                .contentShape(Circle())
                .background(PointerTracker { point in
                    guard dragStart == nil else { return }
                    pointed = point.flatMap { place(at: $0, side: side) }
                })
                .gesture(
                    // One gesture for both: it is a drag once it has moved, else a click.
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard dragStart != nil || hypot(value.translation.width, value.translation.height) >= 3 else { return }
                            let start = dragStart ?? camera
                            if dragStart == nil {
                                dragStart = camera
                                pointed = nil
                            }
                            // The land stays under the pointer at the middle of the globe.
                            let turn = 180 / (Double.pi * Double(side) / 2 * zoom)
                            camera = GlobeCamera(
                                latitude: min(max(start.latitude + Double(value.translation.height) * turn, -85), 85),
                                longitude: start.longitude - Double(value.translation.width) * turn / max(cos(start.latitude * .pi / 180), 0.35)
                            )
                        }
                        .onEnded { value in
                            if dragStart == nil, let place = place(at: value.startLocation, side: side) { choose(place) }
                            dragStart = nil
                        }
                )
                .onHoverAlways { inside in
                    if inside {
                        wheel.start { steps in zoom = min(max(zoom * pow(1.09, Double(steps)), 1), 6) }
                    } else {
                        wheel.stop()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onDisappear { wheel.stop() }
        .onChange(of: selected) { _, place in
            if let place { turn(to: place) }
        }
        .accessibilityElement()
        .accessibilityLabel("Globe")
        .accessibilityHint("Click a place to see its time. The search field below finds a city by name.")
    }

    private func turn(to place: WorldPlace) {
        var next = Self.camera(on: place)
        // The short way around.
        next.longitude = camera.longitude + Globe.wrap(place.longitude - camera.longitude)
        withAnimation(reduceMotion ? nil : .timingCurve(0.3, 0, 0.1, 1, duration: 0.7)) { camera = next }
    }

    private func place(at point: CGPoint, side: CGFloat) -> WorldPlace? {
        let radius = Double(side) / 2 - 1
        let x = Double(point.x - side / 2), y = Double(side / 2 - point.y)
        guard x * x + y * y <= radius * radius, let spot = camera.place(x: x / radius / zoom, y: y / radius / zoom) else { return nil }
        return Globe.place(latitude: spot.latitude, longitude: spot.longitude, reach: 5 / zoom + 0.4)
    }
}

/// The drawing of the globe. Animatable, so it can turn to a city.
private struct GlobeCanvas: View, Animatable {
    var camera: GlobeCamera
    var zoom: Double
    let home: WorldPlace
    let places: [WorldPlace]
    let selected: WorldPlace?
    let pointed: WorldPlace?
    let date: Date
    let style: TileStyle

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { .init(camera.latitude, .init(camera.longitude, zoom)) }
        set {
            camera.latitude = newValue.first
            camera.longitude = newValue.second.first
            zoom = newValue.second.second
        }
    }

    var body: some View {
        let sun = Globe.sun(at: date)
        Canvas { context, size in
            let radius = Double(min(size.width, size.height)) / 2 - 1
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            let reach = radius * zoom
            let disk = Path(ellipseIn: CGRect(x: middle.x - CGFloat(radius), y: middle.y - CGFloat(radius), width: CGFloat(radius * 2), height: CGFloat(radius * 2)))
            context.fill(disk, with: .color(style.fg.opacity(0.06)))

            func spot(_ point: GlobePoint) -> CGPoint? {
                guard let p = camera.project(point) else { return nil }
                let x = p.x * reach, y = p.y * reach
                guard x * x + y * y < (radius - 1.5) * (radius - 1.5) else { return nil }
                return CGPoint(x: middle.x + CGFloat(x), y: middle.y - CGFloat(y))
            }

            var day = Path(), night = Path()
            let near = zoom > 1.5
            // Nearer, the dots stand farther apart, so they grow with the globe.
            let dot = CGFloat(near ? min(reach * 0.0086, 4.5) : 1.9)
            for point in near ? Globe.fineDots : Globe.coarseDots {
                guard let at = spot(point) else { continue }
                let rect = CGRect(x: at.x - dot / 2, y: at.y - dot / 2, width: dot, height: dot)
                if sun.dot(point) > 0 { day.addEllipse(in: rect) } else { night.addEllipse(in: rect) }
            }
            context.fill(night, with: .color(style.fg.opacity(0.26)))
            context.fill(day, with: .color(style.fg.opacity(0.78)))
            context.stroke(disk, with: .color(style.fg.opacity(0.16)), lineWidth: 1)

            func pin(_ place: WorldPlace, _ d: CGFloat, _ color: Color, ring: CGFloat? = nil) {
                guard let at = spot(GlobePoint(latitude: place.latitude, longitude: place.longitude)) else { return }
                let rect = CGRect(x: at.x - d / 2, y: at.y - d / 2, width: d, height: d)
                // A gap in the bar's color keeps a pin apart from the dots around it.
                context.fill(Path(ellipseIn: rect.insetBy(dx: -1.5, dy: -1.5)), with: .color(style.look.barColors[0]))
                context.fill(Path(ellipseIn: rect), with: .color(color))
                if let ring { context.stroke(Path(ellipseIn: rect.insetBy(dx: -ring, dy: -ring)), with: .color(color), lineWidth: 1.2) }
            }
            for place in places where place != selected { pin(place, 6, CardInk.sun(style)) }
            pin(home, 6, CardInk.red(style, 3))
            if let selected { pin(selected, 7, CardInk.sun(style), ring: 3.5) }
            if let pointed { pin(pointed, 5, style.fg, ring: 3) }
        }
    }
}

/// Reports where the pointer is over a view, y down, also while another app is in front. Nil when it leaves.
private struct PointerTracker: NSViewRepresentable {
    let onMove: (CGPoint?) -> Void

    func makeNSView(context: Context) -> Tracker {
        let view = Tracker()
        view.onMove = onMove
        return view
    }

    func updateNSView(_ view: Tracker, context: Context) { view.onMove = onMove }

    final class Tracker: NSView {
        var onMove: ((CGPoint?) -> Void)?
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil
            ))
        }

        override func mouseEntered(with event: NSEvent) { onMove?(convert(event.locationInWindow, from: nil)) }
        override func mouseMoved(with event: NSEvent) { onMove?(convert(event.locationInWindow, from: nil)) }
        override func mouseExited(with event: NSEvent) { onMove?(nil) }
    }
}
