# Temporary: drives Safari with the phone page. safari.py BASE KEY FILE FILE FILE
import json, subprocess, sys, time, urllib.request
base, key, files = sys.argv[1], sys.argv[2], sys.argv[3:]
driver = subprocess.Popen(["safaridriver", "-p", "47790"]); time.sleep(2)
def ask(method, path, body=None, wait=60):
    data = None if body is None else json.dumps(body).encode()
    r = urllib.request.Request("http://127.0.0.1:47790" + path, data, {"Content-Type": "application/json"}, method=method)
    try: return json.load(urllib.request.urlopen(r, timeout=wait))["value"]
    except urllib.error.HTTPError as e: return {"trouble": e.read().decode()[:300].replace(key, "<key>")}
    except Exception as e: return {"trouble": repr(e)}
s = ask("POST", "/session", {"capabilities": {"alwaysMatch": {"browserName": "safari"}}})
if "sessionId" not in s: print("no session:", s); driver.kill(); sys.exit(1)
S = "/session/" + s["sessionId"]; print("Safari", s["capabilities"].get("browserVersion"))
def go(): print("open:", ask("POST", S + "/url", {"url": base + "/?k=" + key})); time.sleep(1.5)
def run(js, *a): return ask("POST", S + "/execute/sync", {"script": js, "args": list(a)})
def words(): return " | ".join((run("return document.body.innerText") or "").split("\n")) if True else ""
ask("POST", S + "/timeouts", {"script": 30000}); go(); print("page:", words())
js = """const [k, mb, done] = arguments; const t = Date.now(), x = new XMLHttpRequest(); x.open('POST', 'send?k=' + k + '&name=a.jpg');
x.onload = () => done('status ' + x.status + ' after ' + (Date.now() - t) + ' ms ' + x.responseText.slice(0, 80)); x.onerror = () => done('no answer after ' + (Date.now() - t) + ' ms'); x.send(new Blob([new Uint8Array(mb * 1048576)]));"""
for who, k in (("old key", "0" * 32), ("right key", key)):
    for mb in ((1, 8, 40) * 3 if who == "old key" else (1, 310)):
        print(who, mb, "MB:", ask("POST", S + "/execute/async", {"script": js, "args": [k, mb]}), flush=True)
def choose(names):
    e = ask("POST", S + "/element", {"using": "css selector", "value": "input[type=file]"})
    if "trouble" in e: return print("no input:", e)
    print("chosen:", ask("POST", S + "/element/" + list(e.values())[0] + "/value", {"text": "\n".join(names)}))
    for i in range(6): time.sleep(1.2); print("  page:", words(), flush=True)
go(); choose(files[:1]); go(); choose(files)
ask("DELETE", S); driver.kill()
