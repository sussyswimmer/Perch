// Temporary: asks an address the way an app does and says what went wrong. fetch URL
import Foundation
let done = DispatchSemaphore(value: 0)
var request = URLRequest(url: URL(string: CommandLine.arguments[1])!); request.httpMethod = "POST"; request.timeoutInterval = 15
request.httpBody = Data(#"{"messages":[{"role":"user","content":"hello"}]}"#.utf8)
URLSession.shared.dataTask(with: request) { data, response, error in
    if let e = error as NSError? {
        print("error", e.domain, e.code, "stream", e.userInfo["_kCFStreamErrorCodeKey"] ?? "-", "under", (e.userInfo[NSUnderlyingErrorKey] as? NSError)?.description.prefix(200) ?? "-")
    } else { print("answer", (response as? HTTPURLResponse)?.statusCode ?? 0, data?.count ?? 0, "bytes") }
    done.signal()
}.resume()
done.wait()
