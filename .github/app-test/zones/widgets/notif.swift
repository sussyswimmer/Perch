import Foundation
// notif listen SECONDS NAME... | notif post NAME
let a = CommandLine.arguments
let c = DistributedNotificationCenter.default()
if a[1] == "post" { c.postNotificationName(.init(a[2]), object: nil, userInfo: nil, deliverImmediately: true); RunLoop.main.run(until: Date().addingTimeInterval(0.3)); exit(0) }
setvbuf(stdout, nil, _IOLBF, 0)
let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
for n in a.dropFirst(3) { c.addObserver(forName: .init(n), object: nil, queue: .main) { print(f.string(from: Date()), $0.name.rawValue, $0.userInfo ?? [:]) } }
print(f.string(from: Date()), "listening")
RunLoop.main.run(until: Date().addingTimeInterval(Double(a[2])!))
