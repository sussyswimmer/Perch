// Temporary: the phone page in Safari's engine, at the size of a phone. phone ADDRESS PICTURE.png SCRIPT-ARGS(names, "bad:" for one that is no picture, "big:" for one over 300 MB)
import AppKit
import WebKit
setvbuf(stdout, nil, _IOLBF, 0)
let address = CommandLine.arguments[1], out = CommandLine.arguments[2], names = Array(CommandLine.arguments.dropFirst(3))
final class D: NSObject, WKNavigationDelegate {
    var last = "", since = Date(), began = Date()
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        let js = """
        for (let i = 0; i < 50 && document.getElementById('title').textContent !== 'Ready to carry'; i++) await new Promise(r => setTimeout(r, 100));
        const c = document.createElement('canvas'); c.width = 500; c.height = 400; const g = c.getContext('2d'), t = new DataTransfer(), sizes = [];
        // As after New Code on the Mac while the page is open: the address says a key that is not the Mac's any more.
        if (names[0] === 'oldcode') { names.shift(); const o = XMLHttpRequest.prototype.open; XMLHttpRequest.prototype.open = function (m, u) { return o.call(this, m, u.replace(/k=[^&]*/, 'k=gone')); }; }
        for (const n of names) {
          const name = n.replace(/^(bad|big):/, '');
          if (n.startsWith('bad:')) { t.items.add(new File(['this is not a picture'], name, { type: 'image/jpeg' })); continue; }
          const noise = n.match(/^noise(\\d+):/);
          if (noise) {
            const e = document.createElement('canvas'), s = +noise[1]; e.width = e.height = s; const h = e.getContext('2d'), d = h.createImageData(s, s);
            for (let i = 0; i < d.data.length; i++) d.data[i] = i % 4 === 3 ? 255 : Math.random() * 256;
            h.putImageData(d, 0, 0); const b = await new Promise(r => e.toBlob(r, 'image/png')); sizes.push(name + ' ' + Math.round(b.size / 1000) + ' KB');
            t.items.add(new File([b], name.replace(/.*:/, ''), { type: 'image/png' })); continue;
          }
          if (n.startsWith('big:')) { t.items.add(new File([new Uint8Array(310 * 1048576)], name, { type: 'image/jpeg' })); continue; }
          g.fillStyle = 'hsl(' + t.items.length * 40 + ',80%,50%)'; g.fillRect(0, 0, 500, 400);
          const b = await new Promise(r => c.toBlob(r, 'image/png')); t.items.add(new File([b], name, { type: 'image/png' }));
        }
        const p = document.querySelector('input[type=file]'); p.files = t.files; p.dispatchEvent(new Event('change', { bubbles: true })); return p.files.length + ' files chosen ' + sizes.join(', ');
        """
        w.callAsyncJavaScript(js, arguments: ["names": names], in: nil, in: .page) { r in print("  ", r); self.watch(w) }
    }
    func watch(_ w: WKWebView) {
        Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { t in
            w.evaluateJavaScript("document.getElementById('title').textContent + ' | ' + document.getElementById('detail').textContent") { v, _ in
                let now = v as? String ?? "?"
                if now != self.last { print(String(format: "  %5.1f s: ", Date().timeIntervalSince(self.began)) + now); self.last = now; self.since = Date() }
                let quiet = Date().timeIntervalSince(self.since) > 5 && !now.hasPrefix("Carrying")
                guard quiet || Date().timeIntervalSince(self.began) > (Double(ProcessInfo.processInfo.environment["PATIENCE"] ?? "") ?? 110) else { return }
                t.invalidate()
                w.takeSnapshot(with: nil) { image, _ in
                    if let image, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) { try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out)) }
                    exit(0)
                }
            }
        }
    }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { print("no page", e.localizedDescription); exit(1) }
}
let app = NSApplication.shared; app.setActivationPolicy(.accessory)
let d = D(), w = WKWebView(frame: NSRect(x: 0, y: 0, width: 390, height: 664)); w.navigationDelegate = d
let window = NSWindow(contentRect: NSRect(x: 60, y: 200, width: 390, height: 664), styleMask: [.titled], backing: .buffered, defer: false)
window.contentView = w; window.orderFrontRegardless()
w.load(URLRequest(url: URL(string: address)!)); app.run()
