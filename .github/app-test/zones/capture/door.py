# Temporary: asks the phone page's server many questions. door.py PORT KEY FOLDER [quick]
import os, socket, sys, time, threading, zlib, struct, urllib.parse
port, key, folder = int(sys.argv[1]), sys.argv[2], sys.argv[3]
quick = "quick" in sys.argv
host = "127.0.0.1"
for a in sys.argv:
    if a.startswith("host="): host = a[5:]

def ask(raw, body=b"", wait=6, half=False, h=None):
    s = socket.create_connection((h or host, port), timeout=wait); t = time.time()
    try:
        s.sendall(raw + body)
    except OSError as e:
        pass
    if half: s.shutdown(socket.SHUT_WR)
    out, end = b"", "closed"
    try:
        while True:
            d = s.recv(65536)
            if not d: break
            out += d
    except socket.timeout: end = "timeout"
    except OSError as e: end = type(e).__name__
    s.close()
    head, _, rest = out.partition(b"\r\n\r\n")
    return head.split(b"\r\n")[0].decode("latin1"), rest, end, time.time() - t, head

def show(what, r, n=90):
    print(f"{what:58} {r[0] or '(nothing)'} | {len(r[1])} bytes {r[1][:n]!r} {r[2]} {r[3]:.1f}s")

def png(w, h, bits=None, noise=0):
    def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    if bits is None:
        rows = b"".join(b"\0" + bytes((x * 5 + y + noise) & 255 for x in range(w) for _ in range(3)) for y in range(h))
        return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")
    c = zlib.compressobj(9); line = b"\0" + b"\0" * ((w + 7) // 8); d = b"".join(c.compress(line) for _ in range(h)) + c.flush()
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 1, 0, 0, 0, 0)) + chunk(b"IDAT", d) + chunk(b"IEND", b"")

def send(q, body, extra="", length=None, k=None, h=None, half=False, wait=8):
    q = "k=" + (key if k is None else k) + ("&" + q if q else "")
    n = len(body) if length is None else length
    cl = "" if length == "none" else f"Content-Length: {n}\r\n"
    return ask(f"POST /send?{q} HTTP/1.1\r\nHost: x\r\n{cl}{extra}\r\n".encode(), body, wait=wait, h=h, half=half)

def get(path, extra="", method="GET", h=None): return ask(f"{method} {path} HTTP/1.1\r\nHost: x\r\n{extra}\r\n".encode(), h=h)

pic = png(60, 40)
print("--- without the key")
for p in ["/", "/index.html", "/?k=", "/?k=" + key[:-1], "/?k=" + key + "0", "/?k=" + key.upper(), "/?K=" + key, "/hello", "/manifest.webmanifest", "/icon.png",
          "/jetbrains-mono.woff2", "/line-field.js", "/favicon.ico", "/robots.txt"]:
    show("GET " + p.replace(key, "<key>").replace(key[:-1], "<short>"), get(p), 60)
show("POST /send no key", send("name=a.png", pic, k=""))
print("--- paths")
for p in ["/../../../../etc/passwd", "/..%2f..%2f..%2fetc/passwd", "//etc/passwd", "/jetbrains-mono.woff2/../index.html", "/%6aetbrains-mono.woff2", "/index.html%00.png",
          "/OFL-jetbrainsmono.txt", "/Carrier/index.html", "http://x/?k=" + key, "/send?k=" + key, "/hello?k=" + key + "&k=1", "/hello?k=1&k=" + key]:
    show("GET " + p.replace(key, "<key>"), get(p), 60)
print("--- methods, and from another site")
for m in ["HEAD", "OPTIONS", "PUT", "DELETE", "PATCH", "TRACE", "get", "CONNECT"]: show(m + " /?k=<key>", get("/?k=" + key, method=m), 60)
r = get("/hello?k=" + key, "Origin: http://evil.example\r\n"); show("GET /hello, Origin evil", r); print("   allows other sites:", b"access-control" in r[4].lower())
r = ask(f"GET /hello?k={key} HTTP/1.1\r\nHost: evil.example\r\n\r\n".encode()); show("GET /hello, Host evil", r)
show("POST /send from another site, right key", send("name=cross.png", pic, "Origin: http://evil.example\r\nContent-Type: text/plain\r\n"))
print("--- headers of the page"); print(get("/?k=" + key)[4].decode("latin1"))
print("--- not HTTP")
show("garbage", ask(b"\x16\x03\x01\x02\x00\x01\x00\x01\xfc\x03\x03" * 20 + b"\r\n\r\n"))
show("empty line only", ask(b"\r\n\r\n"))
show("one word", ask(b"GET\r\n\r\n"))
show("33 KB of headers", ask(b"GET / HTTP/1.1\r\nX: " + b"a" * 33000 + b"\r\n\r\n"))
show("LF only", ask(b"GET / HTTP/1.1\n\n", wait=12))
print("--- names")
def named(label, q):
    before = set(os.listdir(folder)) if os.path.isdir(folder) else set()
    r = send(q, pic); after = set(os.listdir(folder)) if os.path.isdir(folder) else set()
    print(f"{label:46} {r[0]} {r[1][:160]!r} new files {sorted(after - before)!r}")
qt = urllib.parse.quote
named("plain", "name=beach.png"); named("the same again", "name=beach.png")
named("../../evil.png", "name=" + qt("../../evil.png", safe="")); named("/etc/evil.png", "name=" + qt("/etc/evil.png", safe=""))
named("..", "name=.."); named(".hidden.png", "name=.hidden.png"); named("CR LF NUL in it", "name=a%0d%0aX:%20y%00b.png"); named("a:b\\c", "name=a%3Ab%5Cc.png")
named("with + for spaces, as the page sends", "name=My+Photo+1.png"); named("with %20 for spaces", "name=My%20Photo%201.png")
named("Screenshot 2026-12-27 at 10.05.33.png", "name=Screenshot+2026-12-27+at+10.05.33.png")
named("image.jpg", "name=image.jpg"); named("no name", ""); named("only emoji", "name=" + qt("🌅🌅.png")); named("right to left mark", "name=" + qt("a\u202Egnp.exe"))
named("name of a script", "name=run.command"); named("10000 letters", "name=" + "a" * 10000 + ".png"); named("80 rare Chinese letters", "name=" + qt("𠀀" * 80 + ".png"))
named("300 marks on one letter", "name=" + qt("a" + "\u0301" * 300 + ".png")); named("Vietnamese", "name=" + qt("Ảnh biển Đà Nẵng.png"))
named("n=huge batch=long", "name=n.png&n=99999999999999999999&batch=" + "b" * 5000); named("n=-3", "name=n.png&n=-3")
print("--- what is not a picture")
for label, body in [("text", b"hello " * 50), ("html", b"<html><script>alert(1)</script></html>"), ("svg", b'<svg xmlns="http://www.w3.org/2000/svg" width="9" height="9"><rect width="9" height="9"/></svg>'),
                    ("pdf", b"%PDF-1.1\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj 2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj 3 0 obj<</Type/Page/MediaBox[0 0 9 9]/Parent 2 0 R>>endobj trailer<</Root 1 0 R>>"),
                    ("half a png", pic[:len(pic) // 2]), ("only a png head", pic[:33]), ("png with a program behind it", pic + b"\xcf\xfa\xed\xfe" * 100),
                    ("png 30000x30000, 900 million pixels", png(30000, 30000, 1)), ("png 41000x10", png(41000, 10, 1)), ("tiff head", b"II*\0" + b"\0" * 100)]:
    show(label, send("name=what.png", body))
print("--- sizes")
show("no Content-Length", send("name=l.png", pic, length="none"))
show("chunked", ask(f"POST /send?k={key}&name=c.png HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n".encode(), b"%x\r\n" % len(pic) + pic + b"\r\n0\r\n\r\n"))
for n in ["0", "-5", "abc", "1e9", "99999999999999999999", str(300 * 1024 * 1024 + 1)]: show("Content-Length " + n, send("name=l.png", pic, length=n))
show("says less than it sends", send("name=less.png", pic + b"GET /hello HTTP/1.1\r\n\r\n", length=len(pic)))
tmp = os.environ.get("TMPDIR", "/tmp/")
left = lambda: [f for f in os.listdir(tmp) if f.startswith("perch-carrier-")]
show("says more than it sends, then hangs up", send("name=more.png", pic, length=len(pic) + 5000, half=True)); time.sleep(0.5); print("   pieces left behind:", left())
big = b"\xff" * (20 * 1024 * 1024)
r = send("name=big.jpg", big, k="0" * 32, wait=15); show("20 MB with an old key: does the answer arrive", r)
r = send("name=big.jpg", b"\xff" * (4 * 1024 * 1024), length=400 * 1024 * 1024, wait=15); show("says 400 MB, 4 MB sent at once: does the answer arrive", r)
print("--- many at once")
res = []
def one(i): res.append(send("name=same.png&batch=b&n=6", png(60, 40, noise=i))[0])
ts = [threading.Thread(target=one, args=(i,)) for i in range(6)]; [t.start() for t in ts]; [t.join() for t in ts]
print("6 at once, one name:", res, sorted(f for f in os.listdir(folder) if f.startswith("same")))
hold = []
for i in range(12):
    try: s = socket.create_connection((host, port), timeout=3); hold.append(s)
    except OSError as e: print("   refused at", i, e)
time.sleep(0.5); show("one more while 12 are held open by this device", get("/hello?k=" + key))
t = time.time()
for s in hold: s.settimeout(12)
try: hold[0].recv(10); print(f"   the first silent one was dropped after {time.time() - t + 0.5:.1f}s")
except OSError as e: print("   silent one still open after 12 s", e)
[s.close() for s in hold]; time.sleep(0.4); show("after they are gone", get("/hello?k=" + key))
if not quick:
    print("--- slow senders")
    s = socket.create_connection((host, port)); t = time.time()
    try:
        for c in b"GET /hello?k=" + b"x" * 200: s.sendall(bytes([c])); time.sleep(0.5)
    except OSError: pass
    print(f"a head of one letter each half second: dropped after {time.time() - t:.1f}s"); s.close()
    s = socket.create_connection((host, port)); t = time.time(); s.sendall(f"POST /send?k={key}&name=drip.png HTTP/1.1\r\nContent-Length: 100000\r\n\r\n".encode())
    try:
        for i in range(60): s.sendall(b"x"); time.sleep(2)
        print("a picture of one byte each 2 s: still open after 120 s")
    except OSError: print(f"a picture of one byte each 2 s: dropped after {time.time() - t:.1f}s")
    s.close(); time.sleep(0.5); print("   pieces left behind:", left())
print("--- in the folder now"); print(len(os.listdir(folder)), "files")
for f in sorted(os.listdir(folder)): print("  ", repr(f), os.path.getsize(os.path.join(folder, f)), oct(os.stat(os.path.join(folder, f)).st_mode & 0o777))
