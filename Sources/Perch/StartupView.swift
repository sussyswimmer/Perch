import AppKit
import SwiftUI

// Startup & Extensions in the Cleaner window: the first screen, a summary by kind, and the list,
// where the user's launch agents turn off and on, and ticked items go to the Trash after the same
// question as everything else.

struct StartupModule: View {
    /// For pictures: the first screen, whatever was found.
    var start = false
    @ObservedObject private var center = StartupCenter.shared

    var body: some View {
        if start || (!center.reviewing && center.items.isEmpty && (center.scanning || center.scannedAt == nil)) {
            CleanerStage(section: .startup, line: center.scanning && !start ? "Reading launchd, browsers and plug-ins" : "Launch agents, background services, browser extensions and plug-ins",
                         running: center.scanning && !start) {
                center.scan()
            }
        } else if center.reviewing {
            StartupList()
        } else {
            summary
        }
    }

    private func open(_ group: StartupGroup?) {
        center.focus = group
        center.reviewing = true
    }

    private var summary: some View {
        var lines: [CleanerSummaryLine] = []
        for group in StartupGroup.allCases {
            let list = center.items(group)
            guard !list.isEmpty else { continue }
            let value: String
            if group.launched {
                let running = list.filter(\.running).count
                let off = list.filter(\.off).count
                value = [running > 0 ? String(running) + " running" : nil, off > 0 ? String(off) + " off" : nil].compactMap { $0 }.joined(separator: " · ")
            } else {
                value = DiskSize.text(list.reduce(0) { $0 + $1.bytes })
            }
            lines.append(CleanerSummaryLine(id: group.rawValue, title: group.title, count: String(list.count), value: value) { open(group) })
        }
        let missing = center.items.filter(\.programMissing).count
        if missing > 0 {
            lines.append(CleanerSummaryLine(id: "missing", title: "Start a program that is gone", count: String(missing), value: "") { open(.agents) })
        }
        let running = center.items.filter(\.running).count
        return CleanerSummary(
            section: .startup, number: String(center.items.count), unit: "items · " + String(running) + " running",
            measured: center.scanning ? nil : center.scannedAt, note: center.note, lines: lines, again: { center.scan() }
        ) {
            Button("Login Items…") { center.openLoginItems() }
                .buttonStyle(CleanerLineButton(height: 40))
            Button("Review") { open(nil) }
                .buttonStyle(CleanerSolidButton())
        }
    }
}

private struct StartupList: View {
    @ObservedObject private var center = StartupCenter.shared

    var body: some View {
        VStack(spacing: 0) {
            top
            Rectangle().fill(CleanerStyle.hair).frame(height: 1)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        ForEach(StartupGroup.allCases) { group in
                            let list = center.items(group)
                            if !list.isEmpty || group == .agents || group == .extensions {
                                Section {
                                    if group == .agents { PerchLoginRow() }
                                    ForEach(list) { item in row(item) }
                                    if group == .extensions { SafariRow() }
                                } header: {
                                    header(group, list)
                                }
                                .id(group)
                            }
                        }
                    }
                }
                .onAppear {
                    if let focus = center.focus { reader.scrollTo(focus, anchor: .top) }
                }
            }
            Rectangle().fill(CleanerStyle.hair).frame(height: 1)
            footer
        }
    }

    private var top: some View {
        HStack(alignment: .center, spacing: 16) {
            CleanerBackButton { center.reviewing = false }
            Text(CleanupSection.startup.title)
                .font(.system(size: 22, weight: .semibold))
                .tracking(-0.8)
                .foregroundStyle(CleanerStyle.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 12)
            if center.scanning { CleanerLabel("Reading") }
            Button("Scan Again") { center.scan() }
                .buttonStyle(CleanerLineButton(height: 32))
                .disabled(center.scanning || center.moving)
        }
        .padding(.horizontal, 24)
        .padding(.top, 30)
        .padding(.bottom, 14)
    }

    private func header(_ group: StartupGroup, _ list: [StartupItem]) -> some View {
        HStack(spacing: 10) {
            CleanerLabel(group.title, color: CleanerStyle.ink2)
            CleanerLabel(String(list.count))
            Spacer()
            if group == .agents {
                Button("Login Items…") { center.openLoginItems() }
                    .buttonStyle(CleanerLineButton(height: 26))
            }
        }
        .padding(.horizontal, 28)
        .frame(height: 44)
        .background(Color.black)
        .overlay(alignment: .bottom) { Rectangle().fill(CleanerStyle.hair).frame(height: 1) }
    }

    private func row(_ item: StartupItem) -> some View {
        let chosen = Binding(
            get: { center.chosen.contains(item.id) },
            set: { on in if on { center.chosen.insert(item.id) } else { center.chosen.remove(item.id) } }
        )
        return CleanerItemRow(item: center.row(item), chosen: chosen, symbol: item.owner == nil ? item.group.symbol : nil) {
            HStack(spacing: 10) {
                if item.group.launched {
                    CleanerLabel(item.off ? "Off" : item.running ? "Running" : "On", color: item.off ? CleanerStyle.ink3 : CleanerStyle.ink2)
                        .frame(width: 64, alignment: .trailing)
                }
                if item.group == .agents, !item.admin {
                    Button(item.off ? "Turn On" : "Turn Off") { center.toggle(item) }
                        .buttonStyle(CleanerLineButton(height: 28))
                        .frame(width: 92)
                } else if item.group.launched {
                    Color.clear.frame(width: 92, height: 1)
                }
            }
        }
    }

    private var footer: some View {
        let rows = center.chosenRows
        let bytes = rows.reduce(Int64(0)) { $0 + $1.bytes }
        return HStack(spacing: 12) {
            if let note = center.note {
                Text(note).font(.system(size: 12.5)).foregroundStyle(CleanerStyle.ink2).lineLimit(2)
            } else {
                CleanerLabel(rows.isEmpty ? "Nothing ticked" : String(rows.count) + " ticked · " + DiskSize.text(bytes))
            }
            Spacer(minLength: 12)
            Button(rows.isEmpty ? "Move to Trash…" : "Move " + String(rows.count) + (rows.count == 1 ? " Item" : " Items") + " to the Trash…") { center.review() }
                .buttonStyle(CleanerSolidButton(height: 36))
                .disabled(rows.isEmpty || center.moving)
        }
        .padding(.horizontal, 28)
        .frame(height: 64)
    }
}

/// Perch's own login item, the one login item an app can see and change.
private struct PerchLoginRow: View {
    @ObservedObject private var center = StartupCenter.shared

    var body: some View {
        HStack(spacing: 14) {
            Color.clear.frame(width: 15, height: 15)
            Image(nsImage: GreyIcons.icon(Bundle.main.bundlePath))
                .resizable()
                .interpolation(.high)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Perch").font(.system(size: 13)).foregroundStyle(CleanerStyle.ink)
                Text("Login item").font(.system(size: 11, design: .monospaced)).foregroundStyle(CleanerStyle.ink3)
            }
            Spacer(minLength: 12)
            CleanerLabel(center.perchAtLogin ? "On" : "Off", color: center.perchAtLogin ? CleanerStyle.ink2 : CleanerStyle.ink3)
                .frame(width: 64, alignment: .trailing)
            Button(center.perchAtLogin ? "Turn Off" : "Turn On") { center.togglePerch() }
                .buttonStyle(CleanerLineButton(height: 28))
                .frame(width: 92)
        }
        .padding(.horizontal, 28)
        .frame(minHeight: 50)
    }
}

/// Safari keeps its extensions inside the apps that bring them, so they are changed in Safari.
private struct SafariRow: View {
    var body: some View {
        HStack(spacing: 14) {
            Color.clear.frame(width: 15, height: 15)
            Image(systemName: "safari")
                .font(.system(size: 13, weight: .light))
                .foregroundStyle(CleanerStyle.ink3)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Safari").font(.system(size: 13)).foregroundStyle(CleanerStyle.ink)
                Text("Safari > Settings > Extensions").font(.system(size: 11, design: .monospaced)).foregroundStyle(CleanerStyle.ink3)
            }
            Spacer(minLength: 12)
            Button("Open Safari") {
                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Safari") {
                    NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
                }
            }
            .buttonStyle(CleanerLineButton(height: 28))
        }
        .padding(.horizontal, 28)
        .frame(minHeight: 50)
    }
}
