import AppKit
import WebKit
// Temporary, two uses. As an app: a page that plays a tone by itself, as an app that shows web pages does.
// As a tool, phone ADDRESS FOLDER MEGABYTES: the phone page in Safari's engine. It sends one large picture, says each change, and presses Try Again when FOLDER/again appears.
setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments, phone = args.count > 3
let app = NSApplication.shared
final class Phone: NSObject, WKNavigationDelegate {
    var last = "", shots = 0; let began = Date()
    func say(_ s: String) { print(String(format: "%.3f ", Date().timeIntervalSince1970) + s) }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        let js = """
        for (let i = 0; i < 50 && document.getElementById('title').textContent !== 'Ready to carry'; i++) await new Promise(r => setTimeout(r, 100));
        const c = document.createElement('canvas'); c.width = 900; c.height = 600; const g = c.getContext('2d'); g.fillStyle = '#c33'; g.fillRect(0, 0, 900, 600); g.fillStyle = '#fff'; g.fillRect(100, 100, 300, 200);
        const b = await new Promise(r => c.toBlob(r, 'image/png')), t = new DataTransfer();
        t.items.add(new File([b, new Uint8Array(size * 1048576)], 'Large picture.png', { type: 'image/png' }));
        const p = document.querySelector('input[type=file]'); const n = t.files[0].size; p.files = t.files; p.dispatchEvent(new Event('change', { bubbles: true })); return 'sends ' + n + ' bytes';
        """
        w.callAsyncJavaScript(js, arguments: ["size": Int(args[3]) ?? 30], in: nil, in: .page) { r in self.say("\(r)"); self.watch(w) }
    }
    func watch(_ w: WKWebView) {
        Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in
            let again = args[2] + "/again", done = args[2] + "/done"
            if FileManager.default.fileExists(atPath: again) { try? FileManager.default.removeItem(atPath: again); w.evaluateJavaScript("document.getElementById('retry').click()"); self.say("Try Again pressed") }
            w.evaluateJavaScript("document.getElementById('title').textContent + ' | ' + document.getElementById('detail').textContent") { v, _ in
                let now = v as? String ?? "?"; guard now != self.last else { return }
                self.last = now; self.say(now); self.shots += 1; let file = args[2] + "/phone-\(self.shots).png"
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { w.takeSnapshot(with: nil) { image, _ in
                    if let tiff = image?.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) { try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file)) }
                } }
            }
            if FileManager.default.fileExists(atPath: done) || Date().timeIntervalSince(self.began) > 100 { exit(0) }
        }
    }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { say("no page " + e.localizedDescription); if phone { exit(1) } }
}
app.setActivationPolicy(phone ? .accessory : .regular)
let set = WKWebViewConfiguration(); set.mediaTypesRequiringUserActionForPlayback = []
let size = phone ? NSRect(x: 60, y: 200, width: 390, height: 664) : NSRect(x: 1300, y: 300, width: 400, height: 300)
let keeper = Phone(), page = WKWebView(frame: NSRect(origin: .zero, size: size.size), configuration: set)
if phone { page.navigationDelegate = keeper }
let window = NSWindow(contentRect: size, styleMask: [.titled], backing: .buffered, defer: false)
window.title = phone ? "A phone" : "Web"; window.contentView = page; window.orderFrontRegardless()
page.load(URLRequest(url: URL(string: phone ? args[1] : "http://127.0.0.1:8123/w.html")!)); app.run()
