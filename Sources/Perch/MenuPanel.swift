import AppKit
import Carbon.HIToolbox
import SwiftUI

// The panel that opens under Perch's icon in the menu bar: tabs of readings and switches, the
// tools, and the way to Settings. A right click, or a click with ⌥, still shows the short menu.

enum PanelTab: String, CaseIterable, Identifiable {
    case awake, mixer, system, network, disks, power, tools, controls
    var id: String { rawValue }

    var title: String {
        switch self {
        case .awake: return "Keep Awake"
        case .mixer: return "Volume Mixer"
        case .system: return "System"
        case .network: return "Network"
        case .disks: return "Disks"
        case .power: return "Power"
        case .tools: return "Tools"
        case .controls: return "Controls"
        }
    }

    var symbol: String {
        switch self {
        case .awake: return "moon.zzz.fill"
        case .mixer: return "slider.horizontal.3"
        case .system: return "cpu"
        case .network: return "globe"
        case .disks: return "internaldrive"
        case .power: return "bolt.fill"
        case .tools: return "wrench.and.screwdriver.fill"
        case .controls: return "switch.2"
        }
    }
}

/// A screen inside the panel, one level below the Tools tab.
enum PanelPage: String, CaseIterable, Identifiable {
    case cleaner, uninstaller, brew, media, processes, ports, images, colors, layout
    var id: String { rawValue }

    var title: String {
        switch self {
        case .cleaner: return "Cleaner"
        case .uninstaller: return "Uninstaller"
        case .brew: return "Homebrew"
        case .media: return "Compress Media"
        case .processes: return "Processes"
        case .ports: return "Ports"
        case .images: return "Disk Images"
        case .colors: return "Colors"
        case .layout: return "Window Layout"
        }
    }
}

/// A borderless panel that takes the keyboard, so Esc and typing reach it.
final class PanelWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class MenuPanel: NSObject, ObservableObject {
    static let shared = MenuPanel()
    @Published var tab: PanelTab = PanelTab(rawValue: ToolPrefs.shared.panelTab) ?? .system {
        didSet { if !plain { ToolPrefs.shared.panelTab = tab.rawValue } }
    }
    @Published var page: PanelPage?
    @Published private(set) var isOpen = false
    /// The most room the scrolling part may take on this screen.
    @Published private(set) var bodyLimit: CGFloat = 520
    /// A snapshot draws the panel without the blur behind it and without scrolling.
    var plain = false

    private var panel: PanelWindow?
    private weak var item: NSStatusItem?
    private var menu: NSMenu?
    private weak var anchor: NSView?
    private var monitors: [Any] = []
    private var timer: Timer?
    private var closedAt = Date.distantPast

    private override init() { super.init() }

    /// The tabs in the strip, in order, without the ones taken out in Settings.
    var tabs: [PanelTab] {
        let hidden = Set(ToolPrefs.list(ToolPrefs.shared.panelHidden))
        let shown = PanelTab.allCases.filter { !hidden.contains($0.rawValue) }
        return shown.isEmpty ? [.controls] : shown
    }

    /// Makes the icon open the panel. The menu it had is kept for a right click.
    func attach(_ item: NSStatusItem, menu: NSMenu) {
        self.item = item
        self.menu = menu
        item.menu = nil
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        let wantsMenu = event?.type == .rightMouseUp || event?.modifierFlags.contains(.option) == true || !ToolPrefs.shared.panel
        if wantsMenu {
            close()
            showMenu()
        } else {
            toggle(from: item?.button)
        }
    }

    private func showMenu() {
        guard let item, let menu else { return }
        // A status item with a menu shows it on every click, so the menu is lent for this one.
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    func toggle(from view: NSView?) {
        if isOpen {
            close()
        } else if Date().timeIntervalSince(closedAt) > 0.25 {
            // The click that closed the panel a moment ago was on the icon: it must not reopen it.
            open(from: view ?? item?.button)
        }
    }

    func show(_ tab: PanelTab) {
        self.tab = tab
        page = nil
        if !isOpen { open(from: item?.button) }
    }

    /// Opens the panel on one of the screens of the Tools tab.
    func show(page: PanelPage) {
        tab = tabs.contains(.tools) ? .tools : tab
        if !isOpen { open(from: item?.button) }
        self.page = page
    }

    func open(from view: NSView?) {
        guard !isOpen else { return }
        anchor = view ?? item?.button
        if !tabs.contains(tab) { tab = tabs[0] }
        let screen = view?.window?.screen ?? NSScreen.main
        if let screen { bodyLimit = max(260, screen.visibleFrame.height - 230) }
        if panel == nil {
            let made = PanelWindow(contentRect: NSRect(x: 0, y: 0, width: PanelStyle.width, height: 400), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            made.isOpaque = false
            made.backgroundColor = .clear
            made.hasShadow = true
            made.level = .popUpMenu
            made.isReleasedWhenClosed = false
            made.hidesOnDeactivate = false
            made.isMovable = false
            made.animationBehavior = .utilityWindow
            made.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            let host = SizingHostingView(rootView: PanelRoot())
            host.sizingOptions = [.intrinsicContentSize]
            host.onIdealSize = { [weak self] size in self?.place(size) }
            made.contentView = host
            panel = made
            host.layoutSubtreeIfNeeded()
        }
        isOpen = true
        refresh()
        if let host = panel?.contentView {
            host.layoutSubtreeIfNeeded()
            place(host.intrinsicContentSize)
        }
        panel?.makeKeyAndOrderFront(nil)
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
            MainActor.assumeIsolated { MenuPanel.shared.refresh() }
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown], handler: { _ in
            MainActor.assumeIsolated { MenuPanel.shared.close() }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown], handler: { event in
            MainActor.assumeIsolated { MenuPanel.shared.local(event) }
        }) { monitors.append(local) }
    }

    private func local(_ event: NSEvent) -> NSEvent? {
        if event.type == .keyDown {
            guard event.window === panel, Int(event.keyCode) == kVK_Escape else { return event }
            if page != nil { page = nil } else { close() }
            return nil
        }
        // A click in another window of Perch closes the panel. A click on the icon is left to
        // the icon, and a menu opened from the panel is part of it.
        guard let window = event.window, window !== panel else { return event }
        if window === anchor?.window || window === item?.button?.window { return event }
        if window.level.rawValue >= NSWindow.Level.popUpMenu.rawValue, window.className.contains("Menu") { return event }
        close()
        return event
    }

    /// Reads what the tab on show needs. The stats themselves come from SystemStats, which
    /// samples while the panel is open.
    private func refresh() {
        guard isOpen, !plain else { return }
        Monitor.shared.refresh()
        switch tab {
        case .mixer:
            AppVolumes.shared.refresh()
            SoundKeys.shared.read()
        case .disks:
            DiskImages.shared.scan()
        default:
            break
        }
        if page == .processes || page == .ports { ProcessTools.shared.refresh() }
    }

    private func place(_ size: CGSize) {
        guard let panel, size.width > 1, size.height > 1 else { return }
        let screen = anchor?.window?.screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return }
        let area = screen.visibleFrame
        var middle = area.maxX - size.width / 2 - 8
        var top = area.maxY - 6
        if let window = anchor?.window, let view = anchor {
            let frame = window.convertToScreen(view.convert(view.bounds, to: nil))
            middle = frame.midX
            top = min(frame.minY - 6, area.maxY - 2)
        }
        let x = min(max(area.minX + 8, middle - size.width / 2), area.maxX - size.width - 8)
        let height = min(size.height, top - area.minY - 8)
        panel.setFrame(NSRect(x: x, y: top - height, width: size.width, height: height), display: true)
        panel.invalidateShadow()
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        closedAt = Date()
        timer?.invalidate()
        timer = nil
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        panel?.orderOut(nil)
        page = nil
    }

    /// Closes the panel, then runs what was chosen: a tool that draws on the screen must not
    /// have the panel in its picture.
    func run(_ action: @escaping () -> Void) {
        close()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { action() }
    }

    func openSettings(_ pane: SettingsPane? = nil) {
        close()
        AppDelegate.shared?.showSettings(pane: pane)
    }
}

struct PanelRoot: View {
    @ObservedObject private var model = MenuPanel.shared
    @ObservedObject private var prefs = ToolPrefs.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 10) {
            header
            if let page = model.page {
                PanelPageView(page: page)
            } else {
                strip
                FittedScroll(limit: model.plain ? 4000 : model.bodyLimit) {
                    PanelTabView(tab: model.tab)
                        .id(model.tab)
                        .transition(.opacity)
                }
            }
            footer
        }
        .padding(PanelStyle.pad)
        .frame(width: PanelStyle.width)
        .background(backdrop)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        .environment(\.colorScheme, .dark)
        .tint(PanelStyle.accent)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: model.tab)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var backdrop: some View {
        if model.plain {
            Color(white: 0.1)
        } else {
            ZStack {
                VisualEffect(material: .hudWindow)
                Color.black.opacity(0.42)
            }
        }
    }

    private var header: some View {
        ZStack {
            HStack(spacing: 7) {
                PerchMarkShape(wing: false).frame(width: 19, height: 15).accessibilityHidden(true)
                // The name of the open tab: the strip below shows its tabs as symbols only.
                Text(model.tab.title).font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(Color.white)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if let page = model.page {
                HStack {
                    Button { model.page = nil } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                            Text("Tools").font(.system(size: 12, weight: .medium))
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 26)
                    }
                    .buttonStyle(PanelButtonStyle(compact: true))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityLabel("Back to Tools")
                    Spacer()
                    Text(page.title).font(.system(size: 12, weight: .medium)).foregroundStyle(PanelStyle.dim)
                }
            }
        }
        .frame(height: 28)
    }

    private var strip: some View {
        HStack(spacing: 2) {
            ForEach(model.tabs) { tab in
                Button { model.tab = tab } label: {
                    Image(systemName: tab.symbol)
                        .font(.system(size: 14, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                }
                .buttonStyle(PanelButtonStyle(selected: model.tab == tab, compact: true))
                .help(tab.title)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(model.tab == tab ? .isSelected : [])
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: PanelStyle.radius, style: .continuous).fill(PanelStyle.card))
    }

    private var footer: some View {
        HStack(spacing: PanelStyle.gap) {
            Button { model.openSettings() } label: {
                Label("Settings", systemImage: "gearshape.fill").font(.system(size: 12, weight: .medium)).frame(maxWidth: .infinity).frame(height: 34)
            }
            .buttonStyle(PanelButtonStyle())
            Button { NSApp.terminate(nil) } label: {
                Label("Quit Perch", systemImage: "power").font(.system(size: 12, weight: .medium)).frame(maxWidth: .infinity).frame(height: 34)
            }
            .buttonStyle(PanelButtonStyle())
        }
    }
}
