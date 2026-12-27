# A file server on this Mac that sends at a chosen pace: /name.zip?size=BYTES&secs=S&stall=T (T seconds of silence halfway)
import http.server, sys, time, urllib.parse as u
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        p = u.urlparse(self.path); q = {k: float(v[0]) for k, v in u.parse_qs(p.query).items()}
        if not p.path.endswith(".zip"): self.send_response(404); self.send_header("Content-Length", "0"); self.end_headers(); return
        size, secs, n = int(q.get("size", 900000)), q.get("secs", 2), 20
        self.send_response(200); self.send_header("Content-Type", "application/zip"); self.send_header("Content-Length", str(size)); self.end_headers()
        for i in range(n):
            self.wfile.write(b"P" * (size * (i + 1) // n - size * i // n)); self.wfile.flush(); time.sleep(secs / n)
            if i == n // 2: time.sleep(q.get("stall", 0))
        print(time.strftime("%T"), "sent the whole of", p.path, size, flush=True)
http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
