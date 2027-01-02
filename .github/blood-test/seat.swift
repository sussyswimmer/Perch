import CryptoKit
import Foundation
import IOKit

// Temporary: makes a license for this test Mac alone. seat key DIR : a new pair of keys. seat write DIR FILE [over] : a
// license from an hour ago, for 30 days; with "over" one whose 30 days ended yesterday.
let a = Array(CommandLine.arguments.dropFirst()), keyFile = URL(fileURLWithPath: a[1] + "/seat.key")
func short(_ d: Data) -> String { d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
if a[0] == "key" {
    let k = Curve25519.Signing.PrivateKey(); try! k.rawRepresentation.write(to: keyFile); print(k.publicKey.rawRepresentation.base64EncodedString())
} else {
    let k = try! Curve25519.Signing.PrivateKey(rawRepresentation: Data(contentsOf: keyFile))
    let entry = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
    let uuid = IORegistryEntryCreateCFProperty(entry, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)!.takeRetainedValue() as! String
    let dev = String(SHA256.hash(data: Data(("perch-device:" + uuid).utf8)).map { String(format: "%02x", $0) }.joined().prefix(32)), now = Date().timeIntervalSince1970
    let from = a.count > 3 && a[3] == "over" ? now - 31 * 86400 : now - 3600
    let facts = try! JSONSerialization.data(withJSONObject: ["v": 1, "lic": "test", "name": "App Test", "dev": dev, "iat": from, "until": from + 30 * 86400] as [String: Any])
    let text = short(facts) + "." + short(try! k.signature(for: facts))
    // Checked just now: the next question to the real server, which knows nothing of this key, is 20 hours away.
    let file = URL(fileURLWithPath: a[2]), saved: [String: Any] = ["key": "PERCH-TEST1-TEST2-TEST3-TEST4", "receipt": text, "checkedAt": from < now - 86400 ? from : now]
    try! FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! JSONSerialization.data(withJSONObject: saved).write(to: file); print("a license for this Mac")
}
