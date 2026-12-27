import Foundation
// Temporary: tell NAME [OBJECT] : a notice for every app, as macOS sends one when the screen is locked.
let a = Array(CommandLine.arguments.dropFirst())
guard let name = a.first else { print("tell NAME [OBJECT]"); exit(2) }
DistributedNotificationCenter.default().postNotificationName(Notification.Name(name), object: a.count > 1 ? a.dropFirst().joined(separator: " ") : nil, userInfo: nil, deliverImmediately: true)
RunLoop.main.run(until: Date().addingTimeInterval(0.15))
