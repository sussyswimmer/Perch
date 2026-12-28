import AppKit
import SwiftUI

// Starts and stops the tools of the menu bar panel, and gives each its key. The development
// modes never call start, so a snapshot run takes no key and watches no input.

@MainActor
enum Tools {
    private(set) static var running = false
    private static var timer: Timer?

    static func start() {
        running = true
        // Before anything is read or set: the helper of a copy that just ended may still be about to
        // put things back, and these lines keep it from doing that under this one.
        DefaultsKeeper.arm()
        applyAll()
        // Accessibility can be granted while Perch runs. The taps that waited for it start then.
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { _ in
            MainActor.assumeIsolated { sync() }
        }
        timer?.tolerance = 1
    }

    static func applyAll() {
        // Read here and not at the next look below: it may come or go in between, and a switch moved
        // while it is away for a moment stops what waits for it.
        hadAccess = AX.trusted
        InputTweaks.shared.apply()
        FocusFollows.shared.apply()
        BluetoothSleep.shared.apply()
        QuitOnClose.shared.apply()
        GreenButton.shared.apply()
        FileTools.shared.apply()
        AppVolumes.shared.apply()
        SoundKeys.shared.apply()
        ColorPick.shared.apply()
        CameraMirror.shared.apply()
        TallyWindow.shared.apply()
        Monitor.shared.apply()
        Tweaks.applyAll()
    }

    private static var hadAccess = AX.trusted

    private static func sync() {
        guard Power.shared.awake else { return }
        // Another copy of Perch quit and gave back what this one shows as on.
        let lost = DefaultsKeeper.lost()
        if lost { CapsLockRemap.looked = false }
        guard lost || AX.trusted != hadAccess else { return }
        applyAll()
    }

    /// Gives every key, tap and system change back. Called when Perch quits.
    static func stop() {
        timer?.invalidate()
        timer = nil
        running = false
        DefaultsKeeper.leave()
        applyAll()
        InputTweaks.shared.stop()
        AppVolumes.shared.closeAll()
        CameraMirror.shared.close()
        TallyWindow.shared.stop()
        MenuPanel.shared.close()
        KeepAwake.shared.release()
        Tweaks.stop()
    }

    /// Takes the key of a tool while its switch is on, and gives it back while it is off.
    static func bind(_ id: String, title: String, on: Bool, action: @escaping () -> Void) {
        HotkeyCenter.shared.set("tool." + id, on && running ? ToolKeys.combo(id) : nil, title: title, action: action)
    }
}
