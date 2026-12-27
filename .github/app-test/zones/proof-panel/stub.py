# A small https server on this Mac: answers from files in the folder given, and notes each request.
import http.server, ssl, sys, os, json, time
folder, cert, key, log = sys.argv[1:5]
class H(http.server.BaseHTTPRequestHandler):
    def note(self, body=b''):
        with open(log, 'a') as f: f.write(f"{time.strftime('%T')} {self.command} {self.headers.get('Host')}{self.path} ua={self.headers.get('User-Agent')} {body.decode(errors='replace')[:400]}\n")
    def send(self, name):
        p = os.path.join(folder, name)
        if not os.path.exists(p): self.send_response(404); self.end_headers(); return
        code = 200
        if os.path.exists(p + '.code'): code = int(open(p + '.code').read())
        size = os.path.getsize(p)
        self.send_response(code); self.send_header('Content-Length', str(size)); self.end_headers()
        cut = int(open(p + '.cut').read()) if os.path.exists(p + '.cut') else size
        with open(p, 'rb') as f:
            sent = 0
            while sent < cut:
                b = f.read(min(1 << 20, cut - sent))
                if not b: break
                self.wfile.write(b); sent += len(b)
                if os.path.exists(p + '.slow'): time.sleep(float(open(p + '.slow').read()))
        if cut < size: self.connection.close()
    def do_GET(self):
        self.note(); self.send('Perch.zip' if self.path.endswith('Perch.zip') else 'latest.json')
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get('Content-Length') or 0)); self.note(body); self.send('license.json')
    def log_message(self, *a): pass
s = http.server.ThreadingHTTPServer(('127.0.0.1', 443), H)
c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain(cert, key)
s.socket = c.wrap_socket(s.socket, server_side=True)
s.serve_forever()
