import AppKit
import SwiftUI

// The switch of every tool, for the Features pane in Settings and the Controls tab of the panel.
// A switch that needs a permission asks for it when it is turned on, and says why.

@MainActor
enum ToolCatalog {
    private static let access = "macOS allows that only with Accessibility."

    private static func tool(
        _ id: String, _ title: String, _ path: ReferenceWritableKeyPath<ToolPrefs, Bool>, needs: String? = nil,
        accessibility why: String? = nil, then: @escaping @MainActor (Bool) -> Void = { _ in }
    ) -> FeatureSwitch {
        FeatureSwitch(id: "tool." + id, title: title, needs: needs, isOn: { ToolPrefs.shared[keyPath: path] }, set: { on in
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
        "tool.quickPanel": "square.grid.3x3.fill", "tool.radial": "circle.dotted.circle", "tool.colorKey": "eyedropper.halffull", "tool.scratchKey": "note.text", "tool.tallyKey": "plus.forwardslash.minus", "tool.cameraKey": "web.camera.fill",
        "tool.unminimize": "macwindow.badge.plus", "tool.yellowHides": "minus.circle.fill", "tool.redHides": "xmark.circle.fill", "tool.redBlocked": "nosign",
        "tool.poof": "smoke.fill", "tool.modifierDrag": "arrow.up.and.down.and.arrow.left.and.right", "tool.missionControlKeys": "rectangle.3.group.fill",
        "tool.dockMiddle": "computermouse", "tool.dockShiftNew": "plus.rectangle.on.rectangle", "tool.dockFolderReveal": "folder.badge.gearshape", "tool.dockFinderAlt": "folder.circle.fill",
        "tool.centerOnWake": "dot.circle.viewfinder", "tool.autoHidePointer": "cursorarrow.slash", "tool.trackpadMiddle": "hand.tap.fill", "tool.trackpadEdges": "rectangle.portrait.lefthalf.inset.filled",
        "tool.quitDoubleTap": "2.circle.fill", "tool.quitShift": "shift.fill", "tool.capsNoDelay": "capslock", "tool.shortcutSounds": "speaker.wave.2.bubble.fill",
        "tool.fineSteps": "slider.horizontal.below.square.filled.and.square", "tool.keyboardLightKeys": "light.max",
        "tool.clearOnLock": "lock.rectangle.stack.fill", "tool.noUniversalClipboard": "iphone.slash", "tool.airdropMove": "arrow.down.doc.fill", "tool.airdropNoFinder": "rectangle.on.rectangle.slash",
        "tool.airdropTarget": "antenna.radiowaves.left.and.right", "tool.downloadsArchive": "archivebox.fill", "tool.downloadsLowercase": "textformat.abc", "tool.icsAutoOpen": "calendar.badge.plus",
        "tool.mediaKeysTarget": "playpause.fill", "tool.muteWhileTyping": "keyboard.badge.ellipsis", "tool.volumeCapOnWake": "speaker.badge.exclamationmark.fill", "tool.inputKey": "mic.fill",
        "tool.muteQuickLook": "eye.slash.circle.fill", "tool.translateKey": "character.bubble.fill", "tool.qrKey": "qrcode.viewfinder",
        "tool.returnOpens": "return", "tool.deleteTrash": "trash.fill", "tool.deleteBack": "delete.left.fill", "tool.escUp": "arrow.up.doc.fill", "tool.pasteAsFile": "doc.on.clipboard.fill",
        "tool.reopenTab": "arrow.uturn.backward.circle.fill", "tool.middleClick": "sidebar.left", "tool.fitColumns": "rectangle.split.3x1.fill", "tool.finderNewWindow": "macwindow",
        "tool.quitCloses": "xmark.rectangle.fill", "tool.finderVisor": "folder.fill", "tool.terminalVisor": "terminal.fill", "tool.invert": "checklist", "tool.moveCopy": "folder.badge.plus",
        "tool.sidebarSpacers": "line.3.horizontal", "tool.autoQuit": "timer.circle.fill", "tool.dmgLicense": "signature", "tool.hideShortcutsBanners": "bell.slash.fill",
        "tool.accentColors": "paintpalette.fill", "tool.noTextClippings": "doc.text.fill", "tool.safariDeleteNav": "safari.fill", "tool.textEditBlank": "doc.fill", "tool.mapsLanguage": "map.fill",
        "tool.shotsAutoEdit": "pencil.tip.crop.circle", "tool.shotsPointer": "cursorarrow", "tool.shotsArchive": "archivebox",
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
        tool("unminimize", "Coming back to an app brings back its minimized windows", \.unminimizeOnActivate, accessibility: "To bring windows back from the Dock, Perch has to reach the windows of other apps."),
        tool("yellowHides", "Yellow button hides the app", \.yellowHides, accessibility: "To see a click on the yellow button, Perch has to see the clicks and read the button under them."),
        tool("redHides", "Red button hides chosen apps after the last window", \.redHides, accessibility: "To see a click on the red button, Perch has to see the clicks and read the button under them."),
        tool("redBlocked", "Red button does nothing in chosen apps", \.redBlocked, accessibility: "To hold a click on the red button back, Perch has to see the clicks and read the button under them."),
        tool("poof", "A puff of smoke when a window closes", \.poof, accessibility: "To see a click on the red button, Perch has to see the clicks and read the button under them."),
        tool("modifierDrag", "Move and size windows with keys held", \.modifierDrag, accessibility: "To move the window under the pointer, Perch has to see the pointer and reach the windows of other apps."),
        tool("missionControlKeys", "Keys act on the window under the pointer in Mission Control (Experimental)", \.missionControlKeys, accessibility: "To find the window under the pointer in Mission Control, Perch has to read Mission Control and see the keys."),
        tool("dockMiddle", "Middle click on an app in Perch's dock", \.dockMiddle, accessibility: "To put the windows of an app away, Perch has to reach them."),
        tool("dockShiftNew", "⇧-click on an open app in Perch's dock opens a new window", \.dockShiftNew, accessibility: "To open a new window, Perch has to press ⌘N in that app."),
        tool("dockFolderReveal", "⌥-click on a folder in Perch's dock shows it in Finder", \.dockFolderReveal),
        tool("dockFinderAlt", "Finder in Perch's dock opens another file manager", \.dockFinderAlt),
    ])

    static let mouse = FeatureGroup(id: "tool.mouse", title: "Mouse", switches: [
        tool("scrollInvert", "Reverse the mouse wheel", \.scrollInvert, accessibility: "To change what the wheel does, Perch has to see the wheel turn."),
        tool("scrollSideways", "Scroll sideways while holding a key", \.scrollSideways, accessibility: "To turn the wheel sideways, Perch has to see the wheel turn."),
        tool("scrollSmooth", "Smooth wheel scrolling", \.scrollSmooth, accessibility: "To smooth the wheel, Perch has to see the wheel turn."),
        tool("scrollLinear", "Same distance for every notch", \.scrollLinear, accessibility: "To even out the wheel, Perch has to see the wheel turn."),
        tool("sideButtons", "Side buttons go back and forward", \.sideButtons, accessibility: "To turn a mouse button into keys, Perch has to see the button."),
        tool("buttonKeys", "Keys on the extra mouse buttons", \.buttonKeys, accessibility: "To turn a mouse button into keys, Perch has to see the button."),
        tool("clickFilter", "Ignore double clicks from a worn button", \.clickFilter, accessibility: "To drop a click, Perch has to see the clicks."),
        tool("centerOnWake", "Pointer to the middle of the screen after waking", \.centerOnWake),
        tool("autoHidePointer", "Hide the pointer while it rests (Experimental)", \.autoHidePointer),
        tool("trackpadMiddle", "A tap with three or more fingers is a middle click (Experimental)", \.trackpadMiddle, accessibility: "To click for you, Perch has to make clicks, and macOS allows that only with Accessibility."),
        tool("trackpadEdges", "Slide along a trackpad edge for volume and brightness (Experimental)", \.trackpadEdges),
    ])

    static let keyboard = FeatureGroup(id: "tool.keyboard", title: "Keyboard", switches: [
        tool("keyDebounce", "Ignore a key that repeats by itself", \.keyDebounce, accessibility: "To drop a key press, Perch has to see the keys."),
        tool("superKey", "One key for ⌃⌥⇧⌘", \.superKey, accessibility: "To turn one key into four, Perch has to see the keys."),
        tool("quitHold", "Hold ⌘Q to quit", \.quitHold, accessibility: "To hold ⌘Q back, Perch has to see the keys."),
        tool("closeHold", "Hold ⌘W to close", \.closeHold, accessibility: "To hold ⌘W back, Perch has to see the keys."),
        tool("quitDoubleTap", "Press ⌘Q or ⌘W twice instead of holding", \.quitDoubleTap, accessibility: "To hold ⌘Q and ⌘W back, Perch has to see the keys.") { on in
            if on { ToolPrefs.shared.quitShift = false }
        },
        tool("quitShift", "⇧⌘Q quits and ⇧⌘W closes instead", \.quitShift, accessibility: "To hold ⌘Q and ⌘W back, Perch has to see the keys.") { on in
            if on { ToolPrefs.shared.quitDoubleTap = false }
        },
        tool("capsNoDelay", "Caps Lock reacts at once", \.capsNoDelay),
        tool("shortcutSounds", "A sound for chosen key combinations", \.shortcutSounds, accessibility: "To hear a key combination, Perch has to see the keys."),
        tool("fineSteps", "Volume and brightness keys move in small steps (Experimental)", \.fineSteps, accessibility: "To take over the volume and brightness keys, Perch has to see them."),
        tool("keyboardLightKeys", "Keys for the keyboard light (Experimental)", \.keyboardLightKeys),
    ])

    static let files = FeatureGroup(id: "tool.files", title: "Clipboard and Files", switches: [
        tool("pastePlain", "Paste as plain text", \.pastePlain, accessibility: "To paste for you, Perch has to press ⌘V."),
        tool("cleanURL", "Take tracking out of copied links", \.cleanURL),
        tool("clearClipboard", "Empty the clipboard after a while", \.clearClipboard),
        tool("clearOnLock", "Also empty it when the Mac sleeps or locks", \.clearOnLock, needs: "tool.clearClipboard"),
        tool("noUniversalClipboard", "Keep the clipboard off other devices", \.noUniversalClipboard),
        tool("dmgInstall", "Offer to install downloaded disk images", \.dmgInstall),
        tool("airdropMove", "Move AirDrop arrivals out of Downloads", \.airdropMove),
        tool("airdropNoFinder", "Finder stays back when AirDrop delivers", \.airdropNoFinder),
        tool("airdropTarget", "Choose an AirDrop device by itself (Experimental)", \.airdropTarget, accessibility: "To pick the device in the AirDrop window, Perch has to read and press its buttons."),
        tool("downloadsArchive", "Move old downloads into a folder", \.downloadsArchive),
        tool("downloadsLowercase", "Lowercase file endings in Downloads", \.downloadsLowercase),
        tool("icsAutoOpen", "Add downloaded invites to Calendar, then trash them", \.icsAutoOpen),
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
        tool("mediaKeysTarget", "Media keys go to a chosen player", \.mediaKeysTarget, accessibility: "To send the play keys to one player, Perch has to see them."),
        tool("muteWhileTyping", "Mute the microphone while typing", \.muteWhileTyping, accessibility: "To know when you type, Perch has to see the keys. It does not keep them."),
        tool("volumeCapOnWake", "Lower a loud volume after waking", \.volumeCapOnWake),
        tool("inputKey", "Key for the next input", \.inputKey),
        FeatureSwitch(id: "tool.muteQuickLook", title: "Silence Quick Look previews (Experimental)", isOn: { ToolPrefs.shared.muteQuickLook }, set: { on in
            ToolPrefs.shared.muteQuickLook = on
            if on { _ = PermissionAsk.systemAudio("To silence Quick Look, Perch takes its sound and plays it at no volume. macOS calls that System Audio Recording. Nothing is recorded or kept.") }
            Tools.applyAll()
        }),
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
        tool("tallyKey", "Key for Tally", \.tallyKey, needs: "tally"),
        tool("cameraKey", "Key for the camera mirror", \.cameraKey),
        tool("translateKey", "Key for Capture and Translate", \.translateKey),
        tool("qrKey", "Key for scanning a QR code", \.qrKey),
    ])

    static let finder = FeatureGroup(id: "tool.finder", title: "Finder", switches: [
        tool("returnOpens", "Return opens, ⇧Return renames", \.finderReturnOpens, accessibility: "To change what Return does in Finder, Perch has to see the keys."),
        tool("renameKey", "F2 renames in Finder", \.renameKey, accessibility: "To start the rename, Perch has to press Return in Finder."),
        tool("deleteTrash", "Delete moves to the Trash", \.finderDeleteTrash, accessibility: "To change what Delete does in Finder, Perch has to see the keys.") { on in
            if on { ToolPrefs.shared.finderDeleteBack = false }
        },
        tool("deleteBack", "Delete goes back a folder", \.finderDeleteBack, accessibility: "To change what Delete does in Finder, Perch has to see the keys.") { on in
            if on { ToolPrefs.shared.finderDeleteTrash = false }
        },
        tool("escUp", "Esc goes up a folder", \.finderEscUp, accessibility: "To change what Esc does in Finder, Perch has to see the keys."),
        tool("pasteAsFile", "⌘V with a picture or text makes a file", \.finderPasteAsFile, accessibility: "To see ⌘V in Finder, Perch has to see the keys."),
        tool("reopenTab", "⇧⌘T reopens a closed window", \.finderReopenTab, accessibility: "To see ⇧⌘T in Finder, Perch has to see the keys."),
        tool("middleClick", "Middle click on a sidebar item opens a tab", \.finderMiddleClick, accessibility: "To see the click and the item under it, Perch has to see the clicks and read Finder's sidebar."),
        tool("fitColumns", "Fit column widths to names (Experimental)", \.finderFitColumns, accessibility: "To reach the column edges, Perch has to read Finder's windows and click for you."),
        tool("finderNewWindow", "Finder opens a window when it comes forward with none", \.finderNewWindow),
        tool("quitCloses", "⌘Q closes Finder's windows", \.finderQuitCloses, accessibility: "To see ⌘Q in Finder, Perch has to see the keys."),
        tool("finderVisor", "Key that shows and hides Finder", \.finderVisor),
        tool("terminalVisor", "Key that shows and hides the terminal", \.terminalVisor),
        tool("invert", "Key that inverts the selection", \.finderInvert),
        tool("moveCopy", "Keys that move or copy the selection to a folder", \.finderMoveCopy),
        tool("sidebarSpacers", "Gaps between sidebar favorites (Experimental)", \.finderSidebarSpacers),
    ])

    static let apps = FeatureGroup(id: "tool.apps", title: "Apps", switches: [
        tool("autoQuit", "Quit or hide apps left unused", \.autoQuit),
        tool("dmgLicense", "Agree to disk image licenses (Experimental)", \.dmgLicense, accessibility: "To press Agree, Perch has to read and press the buttons of the license window."),
    ])

    static let notify = FeatureGroup(id: "tool.notify", title: "Notifications", switches: [
        tool("hideShortcutsBanners", "Close the banners of running shortcuts", \.hideShortcutsBanners, accessibility: "To close a banner, Perch has to read and press the buttons of Notification Center."),
    ])

    static let system = FeatureGroup(id: "tool.system", title: "System", switches: [
        tool("accentColors", "Hidden accent colors", \.accentColors),
        tool("noTextClippings", "Dragged text never makes a clipping file", \.noTextClippings),
    ])

    static let appleApps = FeatureGroup(id: "tool.appleApps", title: "Apple Apps", switches: [
        tool("safariDeleteNav", "Delete goes back in Safari", \.safariDeleteNav, accessibility: "To change what Delete does in Safari, Perch has to see the keys."),
        tool("textEditBlank", "TextEdit opens a blank document", \.textEditBlank),
        tool("mapsLanguage", "Maps in another language", \.mapsLanguage),
    ])

    static let shots = FeatureGroup(id: "tool.shots", title: "Screenshot Options", switches: [
        tool("shotsAutoEdit", "Open the editor after each capture", \.shotsAutoEdit, needs: "shots"),
        tool("shotsPointer", "Pointer in screenshots", \.shotsPointer, needs: "shots"),
        tool("shotsArchive", "Move old screenshots into a folder", \.shotsArchive),
    ])

    static let groups: [FeatureGroup] = [panel, windows, finder, mouse, keyboard, apps, files, sound, energy, keys, shots, notify, system, appleApps]
    /// The groups in the Controls tab of the panel.
    static let controls: [FeatureGroup] = [windows, finder, mouse, keyboard, apps, files, sound, energy, keys, shots, notify, system, appleApps]
}
