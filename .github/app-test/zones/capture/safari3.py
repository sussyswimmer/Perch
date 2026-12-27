# Temporary: Safari with the phone page, through a relay that writes down what goes by. safari3.py SERVER-PROGRAM FOLDER PICTURE-FOLDER
import json, os, socket, subprocess, sys, threading, time, urllib.request, urllib.error
app, folder, send = sys.argv[1:4]; keys = []; servers = []; taken = []
def out(*a):
    s = " ".join(str(x) for x in a)
    for k in keys: s = s.replace(k, "<key>")
    print(s, flush=True)
def serve(port):
    log = open(f"{folder}-{len(servers)}.txt", "w+"); p = subprocess.Popen([app, "--carrier-serve", folder, "--port", str(port)], stdout=log, stderr=log); servers.append(p); time.sleep(3)
    log.seek(0); key = next((l.split()[1] for l in log.read().splitlines() if l.startswith("key")), ""); keys.append(key); return p, key
def relay(c, to):
    # one request, one answer; both are written down
    try:
        c.settimeout(60); buf = b""
        while b"\r\n\r\n" not in buf:
            d = c.recv(65536)
            if not d: c.close(); return
            buf += d
        head, body = buf.split(b"\r\n\r\n", 1); lines = head.decode("latin1").split("\r\n"); first = lines[0]
        if first.startswith("GET /test/"):
            data = open(os.path.join(send, first.split()[1].split("/")[2]), "rb").read(); c.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: image/png\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % len(data) + data); c.close(); return
        size = next((int(l.split(":")[1]) for l in lines if l.lower().startswith("content-length:")), 0)
        u = socket.create_connection(("127.0.0.1", to)); u.sendall(buf); answer = b""
        def back():
            nonlocal answer
            try:
                while True:
                    d = u.recv(65536)
                    if not d: break
                    answer += d; c.sendall(d)
            except OSError: pass
            try: c.shutdown(socket.SHUT_WR)
            except OSError: pass
        t = threading.Thread(target=back); t.start()
        try:
            while len(body) < size:
                d = c.recv(262144)
                if not d: break
                body += d; u.sendall(d)
        except OSError as e: out("    relay:", e)
        t.join(20)
        if first.startswith("POST"):
            n = len(taken) + 1; p = f"{folder}-body-{n}"; open(p, "wb").write(body); taken.append(p)
            out(f"    relay: {first.split('?')[0]} ...{first[first.find('&'):][:80]} size said {size}, came {len(body)}, begins {body[:8]!r}, type {[l for l in lines if l.lower().startswith('content-type')]}, answer {answer.split(chr(13).encode())[0].decode()} {answer.split(b'{', 1)[-1][:90]!r}")
        c.close(); u.close()
    except Exception as e: out("    relay trouble:", repr(e))
def listen(port, to):
    s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("127.0.0.1", port)); s.listen(50)
    threading.Thread(target=lambda: [threading.Thread(target=relay, args=(s.accept()[0], to), daemon=True).start() for _ in iter(int, 1)], daemon=True).start()
driver = subprocess.Popen(["safaridriver", "-p", "47790"]); time.sleep(2)
def ask(method, path, body=None, wait=60):
    r = urllib.request.Request("http://127.0.0.1:47790" + path, None if body is None else json.dumps(body).encode(), {"Content-Type": "application/json"}, method=method)
    try: return json.load(urllib.request.urlopen(r, timeout=wait))["value"]
    except urllib.error.HTTPError as e: return {"trouble": e.read().decode()[:200]}
    except Exception as e: return {"trouble": repr(e)}
s = ask("POST", "/session", {"capabilities": {"alwaysMatch": {"browserName": "safari"}}})
if not isinstance(s, dict) or "sessionId" not in s: out("no session:", s); driver.kill(); sys.exit(1)
S = "/session/" + s["sessionId"]; out("Safari", s["capabilities"].get("browserVersion"))
def run(js, *a): return ask("POST", S + "/execute/sync", {"script": js, "args": list(a)})
def words():
    w = run("return document.body.innerText + (window.said ? ' ## ' + window.said : '')"); return " | ".join(x for x in w.split("\n") if x.strip()) if isinstance(w, str) else str(w)
def load(port, key): ask("POST", S + "/url", {"url": f"http://127.0.0.1:{port}/?k={key}"}); time.sleep(1.5); out("  loaded:", words())
def watch(limit=30):
    t, last = time.time(), None
    while time.time() - t < limit:
        w = words()
        if w != last: out("  %5.1f s: %s" % (time.time() - t, w)); last = w
        if time.time() - t > 6 and any(x in last.lower() for x in ("delivered", "stopped", "refused", "offline")): break
        time.sleep(0.4)
def files(): out("  arrived:", sorted(f for f in os.listdir(folder) if not f.startswith(".")))
PICK = """const names = arguments[0]; window.said = 'getting'; setTimeout(async () => { try { const t = new DataTransfer();
for (const n of names) { const b = await (await fetch('/test/' + encodeURIComponent(n).replace(/%20/g, '_'))).arrayBuffer(); t.items.add(new File([b], n, { type: 'image/png' })); window.said = n + ' ' + b.byteLength; }
const p = document.querySelector('input[type=file]'); p.files = t.files; window.said = p.files.length + ' chosen'; p.dispatchEvent(new Event('change', { bubbles: true })); window.said += ', told the page'; } catch (e) { window.said = 'trouble ' + e; } }, 0); return 'started';"""
def pick(*names): out("  choosing", names, run(PICK, list(names))); watch(); files()
p, k = serve(47711); listen(47721, 47711)
out("1. one picture, then three"); load(47721, k); pick("Pic 1.png"); load(47721, k); pick("Pic 1.png", "Pic 3.png", "Pic 4.png")
out("2. three, the second is not a picture"); load(47721, k); pick("Pic 1.png", "Pic 2.png", "Pic 3.png")
out("3. the same without the relay"); load(47711, k); run("window.said = 'x'"); pick("Pic 1.png")
out("4. files chosen by the driver")
for port in (47721, 47711):
    load(port, k); e = ask("POST", S + "/element", {"using": "css selector", "value": "input[type=file]"})
    out("  told:", ask("POST", S + "/element/" + list(e.values())[0] + "/value", {"text": os.path.join(send, "Pic_1.png")})); watch(); files()
out("5. a new code while the page is open"); load(47721, k); p.kill(); p.wait(); time.sleep(1); p, k2 = serve(47711); pick("Pic 1.png"); pick("Pic 4.png")
ask("DELETE", S); driver.kill(); [x.kill() for x in servers]
for b in taken[:8]: out(os.path.basename(b), subprocess.run(["sips", "-g", "pixelWidth", "-g", "format", b], capture_output=True, text=True).stdout.replace("\n", " ")[-70:])
