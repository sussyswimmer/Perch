import AppKit
// Temporary: opens Perch the way macOS does at login: no Settings window comes up.
let how = NSWorkspace.OpenConfiguration(); how.activates = false
let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEOpenApplication), targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
event.setParam(NSAppleEventDescriptor(enumCode: OSType(keyAELaunchedAsLogInItem)), forKeyword: AEKeyword(keyAEPropData))
how.appleEvent = event
let done = DispatchSemaphore(value: 0)
NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/Applications/Perch.app"), configuration: how) { app, error in
    if let error { print("Perch was not opened: \(error.localizedDescription)") }
    done.signal()
}
_ = done.wait(timeout: .now() + 12)
