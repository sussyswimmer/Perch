import AppKit
import SwiftUI

// The switch of every tool, for the Features pane in Settings and the Controls tab of the panel.
// A switch that needs a permission asks for it when it is turned on, and says why.

@MainActor
enum ToolCatalog {
    private static let access = "macOS allows that only with Accessibility."

    private static func tool(
        _ id: String, _ title: String, _ path: ReferenceWritableKeyPath<ToolPrefs, Bool>,
        accessibility why: String? = nil, then: @escaping @MainActor (Bool) -> Void = { _ in }
    ) -> FeatureSwitch {
        FeatureSwitch(id: "tool." + id, title: title, isOn: { ToolPrefs.shared[keyPath: path] }, set: { on in
            ToolPrefs.shared[keyPath: path] = on
            if on, let why { PermissionAsk.accessibility(why + " " + access) }
            then(on)
            Tools.applyAll()
        })
    }

    static let symbols: [String: String] = [
        "tool.panel": "menubar.arrow.down.rectangle", "tool.readouts": "textformat.123", "tool.alerts": "bell.badge.fill",
        "tool.quitOnClose": "xmark.app.fill", "tool.maximize": "arrow.up.left.and.arrow.down.right", "tool.dockMinimize": "dock.arrow.down.rectangle",
        "tool.dockCycle": "rectangle.stack.fill", "tool.focusFollows": "cursorarrow.motionlines",
        "tool.scrollInvert": "arrow.up.arrow.down", "tool.scrollSideways": "arrow.left.arrow.right", "tool.scrollSmooth": "wave.3.forward",
        "tool.scrollLinear": "line.diagonal", "tool.sideButtons": "computermouse.fill", "tool.buttonKeys": "keyboard.badge.ellipsis", "tool.clickFilter": "cursorarrow.click.2",
        "tool.keyDebounce": "keyboard.fill", "tool.superKey": "capslock.fill", "tool.quitHold": "hand.raised.fill", "tool.closeHold": "hand.raised.square.fill",
        "tool.pastePlain": "doc.plaintext.fill", "tool.cleanURL": "link", "tool.renameKey": "pencil.line", "tool.dmgInstall": "shippingbox.fill", "tool.clearClipboard": "timer",
        "tool.mixer": "slider.horizontal.3", "tool.outputKey": "hifispeaker.2.fill", "tool.devicePriority": "list.number", "tool.micKey": "mic.slash.fill", "tool.musicBlock": "music.note.list",
        "tool.bluetoothSleep": "moon.zzz.fill", "tool.awakeDisplay": "display",
        "tool.quickPanel": "square.grid.3x3.fill", "tool.radial": "circle.dotted.circle", "tool.colorKey": "eyedropper.halffull", "tool.scratchKey": "note.text", "tool.cameraKey": "web.camera.fill",
    ]

    static let panel = FeatureGroup(id: "tool.panel", title: "Menu Bar Panel", switches: [
        tool("panel", "Panel under the menu bar icon", \.panel),
        tool("readouts", "Readings in the menu bar", \.readouts),
        tool("alerts", "Alerts for heat, load and a full disk", \.alerts),
    ])

    static let windows = FeatureGroup(id: "tool.windows", title: "Window Fixes", switches: [
        tool("quitOnClose", "Quit an app when its last window closes", \.quitOnClose, accessibility: "To see when the last window of an app closes, Perch has to read the windows of other apps."),
        tool("maximize", "Green button fills the screen", \.maximize, accessibility: "To size the window whose green button you click, Perch has to see the click and move the window."),
        tool("dockMinimize", "Dock click minimizes", \.dockMinimize, accessibility: "To put the windows of an app away, Perch has to reach them."),
        tool("dockCycle", "Dock click goes round the windows", \.dockCycle, accessibility: "To bring the next window of an app forward, Perch has to reach its windows."),
        tool("focusFollows", "Window under the pointer comes forward", \.focusFollows, accessibility: "To bring the window under the pointer forward, Perch has to reach the windows of other apps."),
    ])

    static let mouse = FeatureGroup(id: "tool.mouse", title: "Mouse", switches: [
        tool("scrollInvert", "Reverse the mouse wheel", \.scrollInvert, accessibility: "To change what the wheel does, Perch has to see the wheel turn."),
        tool("scrollSideways", "Scroll sideways while holding a key", \.scrollSideways, accessibility: "To turn the wheel sideways, Perch has to see the wheel turn."),
        tool("scrollSmooth", "Smooth wheel scrolling", \.scrollSmooth, accessibility: "To smooth the wheel, Perch has to see the wheel turn."),
        tool("scrollLinear", "Same distance for every notch", \.scrollLinear, accessibility: "To even out the wheel, Perch has to see the wheel turn."),
        tool("sideButtons", "Side buttons go back and forward", \.sideButtons, accessibility: "To turn a mouse button into keys, Perch has to see the button."),
        tool("buttonKeys", "Keys on the extra mouse buttons", \.buttonKeys, accessibility: "To turn a mouse button into keys, Perch has to see the button."),
        tool("clickFilter", "Ignore double clicks from a worn button", \.clickFilter, accessibility: "To drop a click, Perch has to see the clicks."),
    ])

    static let keyboard = FeatureGroup(id: "tool.keyboard", title: "Keyboard", switches: [
        tool("keyDebounce", "Ignore a key that repeats by itself", \.keyDebounce, accessibility: "To drop a key press, Perch has to see the keys."),
        tool("superKey", "One key for ⌃⌥⇧⌘", \.superKey, accessibility: "To turn one key into four, Perch has to see the keys."),
        tool("quitHold", "Hold ⌘Q to quit", \.quitHold, accessibility: "To hold ⌘Q back, Perch has to see the keys."),
        tool("closeHold", "Hold ⌘W to close", \.closeHold, accessibility: "To hold ⌘W back, Perch has to see the keys."),
    ])

    static let files = FeatureGroup(id: "tool.files", title: "Clipboard and Files", switches: [
        tool("pastePlain", "Paste as plain text", \.pastePlain, accessibility: "To paste for you, Perch has to press ⌘V."),
        tool("cleanURL", "Take tracking out of copied links", \.cleanURL),
        tool("clearClipboard", "Empty the clipboard after a while", \.clearClipboard),
        tool("renameKey", "F2 renames in Finder", \.renameKey, accessibility: "To start the rename, Perch has to press Return in Finder."),
        tool("dmgInstall", "Offer to install downloaded disk images", \.dmgInstall),
    ])

    static let sound = FeatureGroup(id: "tool.sound", title: "Sound", switches: [
        FeatureSwitch(id: "tool.mixer", title: "Volume for each app", isOn: { ToolPrefs.shared.mixer }, set: { on in
            ToolPrefs.shared.mixer = on
            if on { PermissionAsk.systemAudio("To change the volume of one app, Perch takes that app's sound and plays it at the level you set. macOS calls that System Audio Recording. Nothing is recorded or kept.") }
            Tools.applyAll()
        }),
        tool("outputKey", "Key for the next output", \.outputKey),
        tool("devicePriority", "Preferred devices first", \.devicePriority),
        tool("micKey", "Key that mutes the microphone", \.micKey),
        tool("musicBlock", "Keep Music closed", \.musicBlock, accessibility: "To tell a press of the play key from you opening Music, Perch has to see the key."),
    ])

    static let energy = FeatureGroup(id: "tool.energy", title: "Energy", switches: [
        tool("awakeDisplay", "Keep Awake holds the display on", \.awakeDisplay) { _ in KeepAwake.shared.refresh() },
        tool("bluetoothSleep", "Bluetooth off while the Mac sleeps", \.bluetoothSleep),
    ])

    static let keys = FeatureGroup(id: "tool.keys", title: "Tools on a Key", switches: [
        tool("quickPanel", "Quick panel", \.quickPanel),
        tool("radial", "Tool ring", \.radial),
        tool("colorKey", "Key for the color picker", \.colorKey),
        tool("scratchKey", "Key for the scratchpad", \.scratchKey),
        tool("cameraKey", "Key for the camera mirror", \.cameraKey),
    ])

    static let groups: [FeatureGroup] = [panel, windows, mouse, keyboard, files, sound, energy, keys]
    /// The groups in the Controls tab of the panel.
    static let controls: [FeatureGroup] = [windows, mouse, keyboard, files, sound, energy, keys]
}
