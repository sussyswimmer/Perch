# Temporary: the phone page in Safari, against the real server.
section "the phone page in Safari"
mkdir -p "$HOME/safari-in" "$HOME/send"; "$P" --carrier-serve "$HOME/safari-in" --port 47701 > "$OUT/serve2.txt" 2>&1 & SV=$!; sleep 3; KEY=$(awk '/^key/{print $2}' "$OUT/serve2.txt"); rm -f "$OUT/serve2.txt"
kit tall 400 300 "$HOME/send/My Photo 1.png"; echo "not a picture" > "$HOME/send/My Photo 2.png"; kit tall 500 300 "$HOME/send/My Photo 3.png"
# The page's own upload code in Safari's engine, with the key of the server and with an old one.
cat > "$HOME/try.swift" <<'SW'
import AppKit
import WebKit
setvbuf(stdout, nil, _IOLBF, 0)
let base = CommandLine.arguments[1], key = CommandLine.arguments[2]
final class D: NSObject, WKNavigationDelegate {
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        let js = """
        const go = (k, mb, says) => new Promise(r => { const x = new XMLHttpRequest(); x.open('POST', 'send?k=' + k + '&name=a.jpg'); x.onload = () => r(says + ': status ' + x.status); x.onerror = () => r(says + ': ERROR, no answer'); x.send(new Blob([new Uint8Array(mb * 1048576)])); });
        const out = [];
        for (let i = 0; i < 3; i++) { out.push(await go(old, 1, 'old key 1 MB')); out.push(await go(old, 8, 'old key 8 MB')); out.push(await go(old, 40, 'old key 40 MB')); }
        out.push(await go(key, 310, 'right key 310 MB')); out.push(await go(key, 310, 'right key 310 MB'));
        return out.join('\\n');
        """
        w.callAsyncJavaScript(js, arguments: ["key": key, "old": String(repeating: "0", count: 32)], in: nil, in: .page) { r in
            switch r { case .success(let v): print(v as? String ?? "nothing"); case .failure(let e): print("failed", e) }
            exit(0)
        }
    }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { print("no page", e); exit(1) }
}
let app = NSApplication.shared; app.setActivationPolicy(.accessory)
let d = D(), w = WKWebView(frame: NSRect(x: 0, y: 0, width: 393, height: 700)); w.navigationDelegate = d
w.load(URLRequest(url: URL(string: base + "/?k=" + key)!)); app.run()
SW
swiftc -swift-version 5 "$HOME/try.swift" -o bin/webtry 2>&1 | grep -A5 error: | head -20
guard 90 bin/webtry "http://127.0.0.1:47701" "$KEY" 2>&1 | sed "s/$KEY/<key>/g"
kill $SV; ls "$HOME/safari-in"
