# Talks to `Perch --mcp` by hand, one line of JSON at a time.
import json, os, subprocess, sys, time, threading, queue, base64, zlib, struct
P = "/Applications/Perch.app/Contents/MacOS/Perch"
OUT = os.environ.get("OUT", "/tmp"); W = os.path.join(os.environ.get("RUNNER_TEMP", "/tmp"), "mcp"); os.makedirs(W, exist_ok=True)
MODE = sys.argv[1]
class S:
    def __init__(self):
        self.p = subprocess.Popen([P, "--mcp"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        self.q = queue.Queue()
        threading.Thread(target=lambda: [self.q.put(l) for l in self.p.stdout] + [self.q.put(None)], daemon=True).start()
        self.n = 0
    def raw(self, data, wait=2.0):
        try: self.p.stdin.write(data); self.p.stdin.flush()
        except Exception as e: return "WRITE FAILED %r" % e
        try: r = self.q.get(timeout=wait)
        except queue.Empty: return None
        return "EOF" if r is None else r.decode("utf8", "replace").rstrip("\n")
    def ask(self, method, params=None, wait=60, **more):
        self.n += 1
        m = {"jsonrpc": "2.0", "id": self.n, "method": method, **more}
        if params is not None: m["params"] = params
        return self.raw((json.dumps(m) + "\n").encode(), wait)
    def tool(self, name, args=None, wait=90):
        t = time.time(); r = self.ask("tools/call", {"name": name, "arguments": args or {}}, wait)
        took = time.time() - t
        rss = subprocess.run(["ps", "-o", "rss=", "-p", str(self.p.pid)], capture_output=True, text=True).stdout.strip()
        try: j = json.loads(r)
        except Exception: return "%s  [%.1fs rss %s]" % (short(r), took, rss)
        if "error" in j: return "ERROR %s  [%.1fs]" % (j["error"], took)
        c = j["result"]["content"]; pic = [x for x in c if x["type"] == "image"]
        self.pic = base64.b64decode(pic[0]["data"]) if pic else None
        return "%s%s%s  [%.1fs rss %s kB]" % ("isError " if j["result"].get("isError") else "", short(c[0]["text"], 330), " +picture %d bytes" % len(self.pic) if pic else "", took, rss)
def short(t, n=230): t = str(t).replace("\n", " / "); return t if len(t) <= n else t[:n] + "… (%d)" % len(t)
def png(path, w, h, channels=3, cut=None, noise=False):
    raw = zlib.compressobj(1); ct = {1: 0, 3: 2, 4: 6}[channels]
    with open(path, "wb") as f:
        def chunk(k, d): f.write(struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d)))
        f.write(b"\x89PNG\r\n\x1a\n"); chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, ct, 0, 0, 0))
        row = b"\0" + (os.urandom(w * channels) if noise else bytes([255, 120, 40, 255][:channels]) * w); data = b""
        for y in range(h):
            data += raw.compress(row)
            if len(data) > 1 << 20: chunk(b"IDAT", data); data = b""
        chunk(b"IDAT", data + raw.flush()); chunk(b"IEND", b"")
    if cut: b = open(path, "rb").read(); open(path, "wb").write(b[:int(len(b) * cut)])
    return path
def gif(path, frames, side=64, delay=5, cut=None):
    b = b"GIF89a" + struct.pack("<HHBBB", side, side, 0xF6, 0, 0) + b"".join(bytes([i * 2, 255 - i * 2, (i * 5) % 256]) for i in range(128)) + b"!\xff\x0bNETSCAPE2.0\x03\x01\0\0\0"
    for n in range(frames):
        b += b"!\xf9\x04\x04" + struct.pack("<H", delay) + b"\0\0," + struct.pack("<HHHHB", 0, 0, side, side, 0) + b"\x07"
        codes = []; px = [(n * 6 + (x + y) // 8) % 128 for y in range(side) for x in range(side)]
        for i in range(0, len(px), 100): codes += [128] + px[i:i + 100]
        codes.append(129); acc = k = 0; o = bytearray()
        for c in codes:
            acc |= c << k; k += 8
            while k >= 8: o.append(acc & 255); acc >>= 8; k -= 8
        if k: o.append(acc & 255)
        for i in range(0, len(o), 255): b += bytes([len(o[i:i + 255])]) + bytes(o[i:i + 255])
        b += b"\0"
    b += b";"
    if cut: b = b[:int(len(b) * cut)]
    open(path, "wb").write(b); return path
def say(label, r): print("  %-46s %s" % (label, r if isinstance(r, str) else repr(r)))
INIT = {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "hand", "version": "1"}}
if MODE == "talk":
    s = S()
    say("tools/list before initialize", short(s.ask("tools/list"), 120))
    say("initialize", short(s.ask("initialize", INIT), 400))
    say("initialize, unknown version", short(s.ask("initialize", {**INIT, "protocolVersion": "1999-01-01"}), 130))
    say("initialize without params", short(s.ask("initialize"), 130))
    say("notifications/initialized (no answer)", s.raw(b'{"jsonrpc":"2.0","method":"notifications/initialized"}\n', 1))
    say("ping", s.ask("ping"))
    r = s.ask("tools/list"); open(OUT + "/mcp-tools.json", "w").write(json.dumps(json.loads(r), indent=1)); say("tools/list", [t["name"] for t in json.loads(r)["result"]["tools"]].__repr__())
    for m in ("resources/list", "prompts/list", "logging/setLevel", "server/discover", ""): say("method %r" % m, short(s.ask(m)))
    say("text id", s.raw(b'{"jsonrpc":"2.0","id":"abc","method":"ping"}\n'))
    say("large number id", s.raw(b'{"jsonrpc":"2.0","id":9007199254740993,"method":"ping"}\n'))
    say("fraction id", s.raw(b'{"jsonrpc":"2.0","id":1.5,"method":"ping"}\n'))
    say("null id", s.raw(b'{"jsonrpc":"2.0","id":null,"method":"ping"}\n'))
    say("true as id", s.raw(b'{"jsonrpc":"2.0","id":true,"method":"ping"}\n'))
    say("list as id", s.raw(b'{"jsonrpc":"2.0","id":[1],"method":"ping"}\n'))
    say("no jsonrpc field", s.raw(b'{"id":5,"method":"ping"}\n'))
    say("params as a list", s.raw(b'{"jsonrpc":"2.0","id":6,"method":"tools/call","params":[1,2]}\n'))
    say("method as a number", s.raw(b'{"jsonrpc":"2.0","id":7,"method":7}\n'))
    say("an answer sent to the server", s.raw(b'{"jsonrpc":"2.0","id":8,"result":{}}\n', 1))
    say("not JSON", s.raw(b'hello\n')); say("half a line of JSON", s.raw(b'{"jsonrpc":"2.0","id":1,\n'))
    say("a number", s.raw(b'42\n')); say("text", s.raw(b'"x"\n')); say("empty object", s.raw(b'{}\n')); say("empty batch", s.raw(b'[]\n'))
    say("batch", s.raw(b'[{"jsonrpc":"2.0","id":1,"method":"ping"},{"jsonrpc":"2.0","method":"x"},{"jsonrpc":"2.0","id":2,"method":"nope"},7]\n'))
    say("batch of notifications", s.raw(b'[{"jsonrpc":"2.0","method":"x"}]\n', 1))
    say("empty lines, then ping", s.raw(b'\n   \n\r\n{"jsonrpc":"2.0","id":9,"method":"ping"}\r\n'))
    say("bytes that are not UTF-8", s.raw(b'{"jsonrpc":"2.0","id":10,"method":"\xff\xfe"}\n'))
    say("zero byte in the line", s.raw(b'{"jsonrpc":"2.0","id":11,"method":"pi\x00ng"}\n'))
    say("1200 lists inside each other", short(s.raw(b'{"jsonrpc":"2.0","id":12,"method":"ping","params":' + b'[' * 1200 + b']' * 1200 + b'}\n')))
    say("a line of 20 MB", short(s.raw(b'{"jsonrpc":"2.0","id":13,"method":"ping","params":{"x":"' + b'a' * 20_000_000 + b'"}}\n', 30)))
    say("alive after all that", s.ask("ping"))
    M = {"io.modelcontextprotocol/protocolVersion": "2026-07-28", "io.modelcontextprotocol/clientCapabilities": {}}
    say("new style: discover", short(s.ask("server/discover", {"_meta": M}), 330)); say("new style: tools/list", short(s.ask("tools/list", {"_meta": M}), 90))
    say("new style: initialize", short(s.ask("initialize", {"_meta": M}))); say("new style, wrong version", short(s.ask("tools/list", {"_meta": {**M, "io.modelcontextprotocol/protocolVersion": "2030-01-01"}})))
    s.p.stdin.write(b'{"jsonrpc":"2.0","id":99,"method":"ping"}'); s.p.stdin.close()
    say("last line without a line end", s.q.get(timeout=5)); time.sleep(1); say("ends when the assistant hangs up", str(s.p.poll()))
    s = S(); s.p.stdout.close() if False else None; s.p.kill()
elif MODE == "off":
    s = S(); s.ask("initialize", INIT)
    good = png(W + "/good.png", 512, 512)
    say("list_apps", s.tool("list_apps")); say("get_app_icon Safari", s.tool("get_app_icon", {"app": "Safari"}))
    say("set_app_icon", s.tool("set_app_icon", {"app": "Safari", "file": good})); say("reset_app_icon", s.tool("reset_app_icon", {"app": "Safari"})); s.p.kill()
elif MODE == "on":
    s = S(); s.ask("initialize", INIT)
    say("list_apps", s.tool("list_apps"))
    say("no such tool", s.tool("delete_everything")); say("get, nothing named", s.tool("get_app_icon")); say("get, a number", s.tool("get_app_icon", {"app": 7}))
    for a in ("Safari", "safari.app", "SAFARI", "Saf", "Chrome", "Nope", "", " ", "/Applications/Safari.app", "/Applications/Nope.app", "/etc", "/etc/hosts", "~/Music", "~", "../..", "Downloads", "Finder", "A", "/", "System Settings/"):
        say("get %r" % a, s.tool("get_app_icon", {"app": a}))
    good, clear = png(W + "/good.png", 512, 512), png(W + "/clear.png", 300, 200, 4)
    T = "Notes"
    say("set, no file", s.tool("set_app_icon", {"app": T})); say("set, relative path", s.tool("set_app_icon", {"app": T, "file": "good.png"}))
    say("set, no such file", s.tool("set_app_icon", {"app": T, "file": W + "/none.png"})); say("set, wrong app", s.tool("set_app_icon", {"app": "Nope", "file": good}))
    open(W + "/text.png", "w").write("not a picture"); open(W + "/zero.png", "w").close(); open(W + "/zero.gif", "w").close(); open(W + "/bad.mp4", "wb").write(os.urandom(5000))
    for f in ("text.png", "zero.png", "zero.gif", "bad.mp4"): say("set, " + f, s.tool("set_app_icon", {"app": T, "file": W + "/" + f}))
    os.makedirs(W + "/none", exist_ok=True); os.makedirs(W + "/one", exist_ok=True); png(W + "/one/1.png", 64, 64); os.makedirs(W + "/seq", exist_ok=True)
    for i in range(12): png(W + "/seq/%d.png" % (i + 1), 200 + i * 10, 200, 3)
    say("set, empty folder", s.tool("set_app_icon", {"app": T, "file": W + "/none"})); say("set, folder with one", s.tool("set_app_icon", {"app": T, "file": W + "/one"}))
    for f in (None, 0, -5, 1e9, "abc", 12): say("set, folder of 12, fps %r" % f, s.tool("set_app_icon", {"app": T, "file": W + "/seq", **({} if f is None else {"fps": f})}))
    say("set, half of a PNG", s.tool("set_app_icon", {"app": T, "file": png(W + "/half.png", 512, 512, noise=True, cut=0.5)})); 
    if s.pic: open(OUT + "/mcp-half.png", "wb").write(s.pic)
    say("set, PNG", s.tool("set_app_icon", {"app": T, "file": good})); say("set, one pixel", s.tool("set_app_icon", {"app": T, "file": png(W + "/pixel.png", 1, 1)}))
    say("set, 20000 by 10", s.tool("set_app_icon", {"app": T, "file": png(W + "/wide.png", 20000, 10)}))
    say("set, GIF of 30", s.tool("set_app_icon", {"app": T, "file": gif(W + "/film.gif", 30)}))
    if s.pic: open(OUT + "/mcp-film.png", "wb").write(s.pic)
    say("set, half a GIF", s.tool("set_app_icon", {"app": T, "file": gif(W + "/halffilm.gif", 30, cut=0.5)})); say("set, GIF of 400", s.tool("set_app_icon", {"app": T, "file": gif(W + "/long.gif", 400, delay=3)}))
    say("set, GIF without times", s.tool("set_app_icon", {"app": T, "file": gif(W + "/fast.gif", 20, delay=0)}))
    say("get, animated", s.tool("get_app_icon", {"app": T}))
    say("set a folder", s.tool("set_app_icon", {"app": "Downloads", "file": gif(W + "/film.gif", 30)}))
    say("set, file:// address", s.tool("set_app_icon", {"app": "Maps", "file": "file://" + good})); say("reset", s.tool("reset_app_icon", {"app": "Maps"})); say("reset again", s.tool("reset_app_icon", {"app": "Maps"}))
    say("remove_background of a flat picture", s.tool("set_app_icon", {"app": "Maps", "file": good, "remove_background": True})); say("remove_background of a film", s.tool("set_app_icon", {"app": "Maps", "file": W + "/film.gif", "remove_background": True}))
    for w, h in ((8000, 8000), (16000, 16000), (30000, 30000)):
        t = time.time(); f = png(W + "/huge.png", w, h, 3); say("made %dx%d" % (w, h), "%.0fs %d kB" % (time.time() - t, os.path.getsize(f) // 1024))
        say("set %dx%d" % (w, h), s.tool("set_app_icon", {"app": "Maps", "file": f}, 150)); os.remove(f)
        if s.p.poll() is not None: say("the server is gone", str(s.p.poll())); s = S(); s.ask("initialize", INIT)
    say("alive", s.ask("ping")); s.p.kill()
elif MODE == "hold":  # stays connected while the switch is turned off
    s = S(); s.ask("initialize", INIT); say("with the switch on", s.tool("get_app_icon", {"app": "Notes"})); open(W + "/ready", "w").close()
    while not os.path.exists(W + "/go"): time.sleep(0.2)
    say("after the switch went off", s.tool("get_app_icon", {"app": "Notes"})); s.p.kill()
