import CryptoKit
import Foundation
import IOKit

// Temporary: makes a license for this test Mac alone. seat key DIR : a new pair of keys. seat write DIR FILE : a license from an hour ago, for 30 days.
let a = Array(CommandLine.arguments.dropFirst()), keyFile = URL(fileURLWithPath: a[1] + "/seat.key")
func short(_ d: Data) -> String { d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
if a[0] == "key" {
    let k = Curve25519.Signing.PrivateKey(); try! k.rawRepresentation.write(to: keyFile); print(k.publicKey.rawRepresentation.base64EncodedString())
} else {
    let k = try! Curve25519.Signing.PrivateKey(rawRepresentation: Data(contentsOf: keyFile))
    let entry = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
    let uuid = IORegistryEntryCreateCFProperty(entry, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)!.takeRetainedValue() as! String
    let dev = String(SHA256.hash(data: Data(("perch-device:" + uuid).utf8)).map { String(format: "%02x", $0) }.joined().prefix(32)), now = Date().timeIntervalSince1970
    let facts = try! JSONSerialization.data(withJSONObject: ["v": 1, "lic": "test", "name": "App Test", "dev": dev, "iat": now - 3600, "until": now + 30 * 86400])
    let text = short(facts) + "." + short(try! k.signature(for: facts))
    try! JSONSerialization.data(withJSONObject: ["key": "PERCH-TEST1-TEST2-TEST3-TEST4", "receipt": text, "checkedAt": now]).write(to: URL(fileURLWithPath: a[2])); print("a license for this Mac")
}
