# Temporary: Safari with the phone page, in the order a person does it. safari2.py SERVER-PROGRAM FOLDER
import json, os, subprocess, sys, time, urllib.request, urllib.error
app, folder = sys.argv[1], sys.argv[2]; keys = []; servers = []
def out(*a):
    s = " ".join(str(x) for x in a)
    for k in keys: s = s.replace(k, "<key>")
    print(s, flush=True)
def serve(port):
    log = open(f"{folder}-{port}-{len(servers)}.txt", "w+"); p = subprocess.Popen([app, "--carrier-serve", folder, "--port", str(port)], stdout=log, stderr=log); servers.append(p); time.sleep(3)
    log.seek(0); key = next((l.split()[1] for l in log.read().splitlines() if l.startswith("key")), ""); keys.append(key); return p, key
driver = subprocess.Popen(["safaridriver", "-p", "47790"]); time.sleep(2)
def ask(method, path, body=None, wait=130):
    r = urllib.request.Request("http://127.0.0.1:47790" + path, None if body is None else json.dumps(body).encode(), {"Content-Type": "application/json"}, method=method)
    try: return json.load(urllib.request.urlopen(r, timeout=wait))["value"]
    except urllib.error.HTTPError as e: return {"trouble": e.read().decode()[:200]}
    except Exception as e: return {"trouble": repr(e)}
s = ask("POST", "/session", {"capabilities": {"alwaysMatch": {"browserName": "safari"}}})
if not isinstance(s, dict) or "sessionId" not in s: out("no session:", s); driver.kill(); sys.exit(1)
S = "/session/" + s["sessionId"]; out("Safari", s["capabilities"].get("browserVersion")); ask("POST", S + "/timeouts", {"script": 100000})
def run(js, *a): return ask("POST", S + "/execute/sync", {"script": js, "args": list(a)})
def later(js, *a): return ask("POST", S + "/execute/async", {"script": js, "args": list(a)})
def words():
    w = run("return document.body.innerText"); return " | ".join(x for x in w.split("\n") if x.strip()) if isinstance(w, str) else str(w)
def load(port, key): ask("POST", S + "/url", {"url": f"http://127.0.0.1:{port}/?k={key}"}); time.sleep(1.5); out("  loaded:", words())
CHOOSE = """const [n, side, done] = arguments; const c = document.createElement('canvas'); c.width = c.height = side; const g = c.getContext('2d'), d = g.createImageData(side, side);
for (let i = 0; i < d.data.length; i++) d.data[i] = i % 4 == 3 ? 255 : Math.random() * 256; g.putImageData(d, 0, 0);
c.toBlob(b => { const t = new DataTransfer(); for (let i = 0; i < n; i++) t.items.add(new File([b], 'Pic ' + (i + 1) + '.png', { type: 'image/png' }));
const p = document.querySelector('input[type=file]'); p.files = t.files; const m = p.files.length; p.dispatchEvent(new Event('change', { bubbles: true })); done(m + ' files of ' + b.size + ' bytes'); }, 'image/png');"""
def watch(limit):
    t, last = time.time(), None
    while time.time() - t < limit:
        w = words()
        if w != last: out("  %5.1f s: %s" % (time.time() - t, w)); last = w
        if last and ("ends" not in last) and any(x in last.lower() for x in ("delivered", "old", "reach", "did not", "problem")) and time.time() - t > 4: break
        time.sleep(0.7)
    return last
def net(port): out("  connections:", subprocess.run(f"netstat -an -p tcp | grep '\\.{port} ' | awk '{{print $6}}' | sort | uniq -c | tr '\\n' ' '", shell=True, capture_output=True, text=True).stdout)
def files(): out("  arrived so far:", len([f for f in os.listdir(folder) if not f.startswith(".")]))
out("1. a new server, one picture, then three, then one large"); p, k = serve(47711)
for n, side in ((1, 600), (3, 600), (1, 1800)): load(47711, k); out("  ", later(CHOOSE, n, side)); watch(40); files()
out("2. the code is renewed while the page is open, four pages"); tabs = []
for i in range(4):
    if i: h = ask("POST", S + "/window/new", {"type": "tab"}); ask("POST", S + "/window", {"handle": h["handle"]}) if "handle" in h else out(h)
    tabs.append(ask("GET", S + "/window")); load(47711, k)
p.kill(); p.wait(); time.sleep(1); p, k2 = serve(47711); out("  a new code:", k2 != k)
for i, h in enumerate(tabs):
    ask("POST", S + "/window", {"handle": h}); out("  page", i + 1, later(CHOOSE, 1, 600 if i % 2 else 1200)); watch(80); net(47711)
out("3. uploads with an old code, one after another, a new server"); q, k3 = serve(47712); load(47712, k3)
SEND = """const [k, kb, done] = arguments; const t = Date.now(), x = new XMLHttpRequest(); x.open('POST', 'send?k=' + k + '&name=a.jpg');
x.onload = () => done('status ' + x.status + ' after ' + (Date.now() - t) + ' ms'); x.onerror = () => done('ERROR after ' + (Date.now() - t) + ' ms'); x.send(new Blob([new Uint8Array(kb * 1024)]));"""
for kb in (100, 1000, 1000, 4000, 4000, 1000, 4000):
    out("  ", kb, "KB:", later(SEND, "0" * 32, kb))
net(47712); out("4. then a right picture on the same server"); load(47712, k3); out("  ", later(CHOOSE, 1, 600)); watch(40); files()
ask("DELETE", S); driver.kill(); [x.kill() for x in servers]
