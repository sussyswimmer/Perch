# Temporary: what every part of this zone uses. A try counts only when the thing to act on was there and the action took place; anything else is VOID.
import glob, hashlib, json, os, plistlib, re, shutil, signal, subprocess, sys, time, traceback, uuid
FAKE = os.environ.get("FAKE", "")          # on Linux: a world that does not answer (fake.py)
OUT, HOME, Z = os.environ["OUT"], os.path.expanduser("~"), os.path.dirname(os.path.abspath(__file__))
SUP = HOME + "/Library/Application Support/Perch"; F = SUP + "/layout.json"; D = "dev.perch.Perch"
S = HOME + "/Stuff"; TRASH = HOME + "/.Trash"; APPS = "/Applications/Perchtest" if not FAKE else HOME + "/Applications/Perchtest"
def sh(*a, t=30, env=None):
    try: r = subprocess.run([str(x) for x in a], capture_output=True, text=True, errors="replace", timeout=t, env=dict(os.environ, **(env or {})))
    except subprocess.TimeoutExpired: print("   (no answer in %d s: %s)" % (t, " ".join(map(str, a))[:90])); return ""
    if r.returncode and r.stderr.strip() and a[0] not in ("ls", "pgrep", "defaults"): print("   (%s: %s)" % (a[0], r.stderr.strip()[:160]))
    return r.stdout.strip()
def tk(*a, t=30): return sh("tk", *a, t=t)
def js(*a):
    o = tk(*a)
    try: return json.loads(o)
    except ValueError: print("   (tk %s: %s)" % (a[0], o[:120])); return []
def puppet(*a, env=None): return sh("puppet", *a, env=env)
def nap(s): time.sleep(s if not FAKE else 0)
def wait(f, secs=4, step=0.25):
    """The first true answer of f within so many seconds, or its last one."""
    end = time.time() + (secs if not FAKE else 0)
    while True:
        r = f()
        if r or time.time() >= end: return r
        time.sleep(step)

# --- the judge
RES, SHOTS, DEADLINE = [], [0], time.monotonic() + float(os.environ.get("BUDGET", "1380"))
class Void(Exception): pass
class Case:
    def __init__(self, name): self.name, self.verdicts, self.saw = name, [], set()
    def __enter__(self): print("\n-- %s (%s)" % (self.name, time.strftime("%T"))); return self
    def there(self, ok, what):
        if time.monotonic() > DEADLINE: raise Void("no time left")
        if not ok: raise Void("not there: " + what)
        self.saw.add("there"); print("   there:", what)
    def took(self, ok, what):
        if not ok: raise Void("did not take place: " + what)
        self.saw.add("took"); print("   took place:", what)
    def right(self, ok, what):
        self.verdicts.append((bool(ok), what)); print("   %s: %s" % ("right" if ok else "WRONG", what))
    def __exit__(self, kind, err, tb):
        bad = [w for ok, w in self.verdicts if not ok]
        if kind is not None and not issubclass(kind, Exception): return False
        if kind is Void: v = ("FAIL", "; ".join(bad) + " (then stopped, " + str(err) + ")") if bad and len(self.saw) > 1 else ("VOID", str(err))
        elif kind: v = "VOID", "the test itself broke: %s, line %s" % (repr(err)[:200], traceback.extract_tb(tb)[-1].lineno)
        elif len(self.saw) < 2: v = "VOID", "no proof that anything was there and took place"
        elif not self.verdicts: v = "VOID", "nothing was judged"
        else: v = ("FAIL", "; ".join(bad)) if bad else ("PASS", "; ".join(w for _, w in self.verdicts))
        RES.append((v[0], self.name, v[1])); print("%s %s: %s" % (v[0], self.name, v[1][:600]))
        if v[0] != "PASS": shot("at-" + re.sub(r"\W+", "-", self.name)[:40])
        return True
def summary(want):
    c = {k: sum(r[0] == k for r in RES) for k in ("PASS", "FAIL", "VOID")}
    print("\n=== %d tries of %d: %d PASS, %d FAIL, %d VOID" % (len(RES), want, c["PASS"], c["FAIL"], c["VOID"]))
    for r in RES: print("  %s  %s%s" % (r[0], r[1], "" if r[0] == "PASS" else ": " + r[2][:300]))
    counted = c["PASS"] + c["FAIL"]
    if counted < 0.8 * want: print("FAIL too few tries counted: %d of %d" % (counted, want)); return 1
    return 1 if c["FAIL"] else 0
def section(s): print("\n=== %s (%s)" % (s, time.strftime("%T")))
def note(s): print("NOTE " + s)

# --- eyes
def shot(name, display=1):
    SHOTS[0] += 1; f = "%s/%03d-%s.png" % (OUT, SHOTS[0], name)
    sh("screencapture", "-x", "-D%d" % display, f, t=12); print("   shot", os.path.basename(f)); return f
def differ(a, b, r=None): return float(tk("same", a, b, *(r or [])) or -1)
def pids(): return [int(x) for x in sh("pgrep", "-x", "Perch").split()]
def pid(): p = pids(); return p[0] if p else 0
def wins(p=None, layer=None):
    p = p or pid(); return [w for w in js("wins") if (w["pid"] == p if isinstance(p, int) else w["owner"] == p) and (layer is None or w["layer"] == layer)]
def screens(): return js("screens")
def tree(p=None): return js("tree", p or pid(), "Perch Settings")
def sett(): return js("win", pid(), "Perch Settings")     # the window of Settings alone
def says(r): return r["desc"] or r["title"] or r["value"] or r["help"]
def find(pattern, rows=None, role=None, p=None):
    return [r for r in (tree(p) if rows is None else rows) if any(re.search(pattern, r[k]) for k in ("desc", "title", "value", "help")) and (role is None or r["role"] == role)]
def inside(w, rows):
    """The elements of the window at the place of a window of the list."""
    at = [r["win"] for r in rows if r["depth"] == 0 and abs(r["x"] - w["x"]) < 3 and abs(r["y"] - w["y"]) < 3 and abs(r["w"] - w["w"]) < 3 and abs(r["h"] - w["h"]) < 3]
    return [r for r in rows if r["win"] in at and r["depth"] > 0]
def mid(r): return r["x"] + r["w"] // 2, r["y"] + r["h"] // 2
def docks(p=None):
    """The docks, that of the main display first: the window, and its tiles from left to right."""
    rows, m = tree(p), screens(); m = m[0] if m else dict(x=0, y=0, w=1920, h=1080)
    def tiles(w):
        t = []
        for r in sorted((r for r in inside(w, rows) if r["h"] >= 24 and r["w"] < w["w"] - 30 and r["y"] > w["y"] and (r["desc"] or r["help"])), key=lambda r: (r["x"], -r["w"])):
            if not any(q["desc"] == r["desc"] and abs(mid(q)[0] - mid(r)[0]) < 8 for q in t): t.append(r)     # a part of the same tile
        return t
    out = [(w, tiles(w)) for w in wins(p, 20)]
    onmain = lambda d: m["x"] <= d[0]["x"] + d[0]["w"] / 2 < m["x"] + m["w"] and m["y"] <= d[0]["y"] < m["y"] + m["h"] + 60
    a, b = [d for d in out if onmain(d)], [d for d in out if not onmain(d)]
    return (a or ([(dict(x=0, y=0, w=0, h=0), [])] if b else [])) + b     # the main one keeps its place in the list while it is away
def tile(pattern, dock=0, p=None, n=0):
    d = docks(p)
    hits = [r for r in (d[dock][1] if dock < len(d) else []) if re.search(pattern, r["desc"]) or re.search(pattern, r["help"])]
    return mid(hits[n]) if n < len(hits) else None
def edge(dock=0, p=None):
    """A free place of the bar: left of its first tile."""
    d = docks(p)
    if dock >= len(d) or not d[dock][1]: return None
    r = next((r for r in d[dock][1] if r["h"] > 30), None)
    return (r["x"] - 6, r["y"] + r["h"] // 2) if r else None
def tiles_seen(dock=0, p=None): d = docks(p); return [r["desc"] or r["help"] for r in d[dock][1]] if dock < len(d) else []
def pane(p=None): return next(iter(wins(p, 19)), None)     # an open folder or group
def cells(p=None):
    """What an open folder or group shows: name and place."""
    w = pane(p); return [r for r in inside(w, tree(p)) if r["desc"] or r["value"] or r["title"]] if w else []
def cell(name, p=None):
    c = sorted((r for r in cells(p) if name in (r["desc"], r["value"], r["title"]) and r["w"] > 20), key=lambda r: -r["w"]); return mid(c[0]) if c else None
class Watch:
    """Reads the notices beside the other steps, until it is asked for them."""
    def __init__(self, p=None):
        import threading
        self.on, self.seen, self.p = True, [], p; self.t = threading.Thread(target=self.go, daemon=True); self.t.start()
    def go(self):
        t0 = time.time()
        while self.on and not (FAKE and time.time() - t0 > 0.1): merge(self.seen, tree(self.p), time.time() - t0); time.sleep(0.2)
    def end(self): self.on = False; self.t.join(8); return self.seen
def merge(seen, rows, now, words="The dock |The notch panel "):
    """Adds what stands there now to the notices: [from, to, text]. One that was away for a while is a new one."""
    for text in {r[k] for r in rows for k in ("desc", "value", "title") if re.search("^(%s)(could|cannot)" % words, r[k])}:
        last = next((s for s in reversed(seen) if s[2] == text), None)
        if last and now - last[1] < 1.8: last[1] = now
        else: seen.append([now, now, text]); print("   notice at %.1f s: %s" % (now, text)); shot("notice") if rows else None
def notices(secs, p=None):
    w = Watch(p); nap(secs); return w.end()

# --- hands
def click(at, times=1): puppet("click", at[0], at[1], times)
def rclick(at): puppet("rclick", at[0], at[1])
def move(at, steps=12): puppet("move", at[0], at[1], steps)
def idle(): move((1500, 500)); nap(0.4)
def esc(): puppet("key", "esc"); nap(0.7)
def shut():
    """Closes an open folder or group: by Escape, or else by a click beside it."""
    w = pane()
    if not w: return True
    esc()
    if not wait(pane, 0) or wait(lambda: not pane(), 1): return True
    print("   (Escape did not close it, a click beside it does)"); click((w["x"] + 60, w["y"] + w["h"] // 2)); return bool(wait(lambda: not pane(), 2))
def drag(a, b, *via, secs=0.6, picture=None, display=1, esc=None):
    """Drags along the stops and says what the drag carried: {before, held, files}."""
    f = "-"
    if picture: SHOTS[0] += 1; f = "%s/%03d-%s.png" % (OUT, SHOTS[0], picture); print("   shot", os.path.basename(f), "(before the button comes up)")
    pts = [a, *via, b]; x = ["drag", secs, f, display, *[c for q in pts for c in q]]; o = sh("tk", *x, t=30, env=dict(os.environ, ESC_AFTER=str(esc)) if esc else None)
    try: r = json.loads(o)
    except ValueError: print("   (tk drag: %s)" % o[:120]); r = None
    return r if isinstance(r, dict) else dict(before=0, held=0, files=[])
def carried(d, name): return d["held"] > d["before"] and any(os.path.basename(f.rstrip("/")) == name for f in d["files"])
def menu(at, *names):
    """Opens the menu at a place and picks from it. True when the item was clicked."""
    if not at: return False
    rclick(at); nap(0.5); o = tk("menu", *names)
    if not o.startswith("menu:"): print("  ", o[:300]); esc(); return False
    nap(0.6); return True
def items(at):
    rclick(at); nap(0.6); m = js("items"); return [i["title"] for x in m for i in x if i["title"]]
def finder(folder, *bounds):
    b = ", ".join(map(str, bounds or (60, 120, 760, 560)))
    sh("osascript", "-e", 'tell application "Finder"\nactivate\nclose every window\nopen POSIX file "%s"\nset bounds of front window to {%s}\nset current view of front window to icon view\nend tell' % (folder, b), t=25); nap(1.2)
def infinder(name):
    o = puppet("center", name, "--exact", env=dict(AXAPP="Finder")).split("\n")[0].split(); return (int(o[0]), int(o[1])) if len(o) == 2 else None
def fdrag(name, to, **k):
    """Drags a thing out of the Finder window, by its name or else by its icon."""
    at = infinder(name); d = drag(at, to, **k)
    if not carried(d, name) and not carried(d, name + ".app"): print("   (not by its name)"); d = drag((at[0], at[1] - 48), to, **k)
    return d
def fwin(): return tell("Finder", "get name of every window")
def tell(app, *lines): return sh("osascript", "-e", 'tell application "%s"\n%s\nend tell' % (app, "\n".join(lines)), t=20)

# --- Perch
def put(key, *v): sh("defaults", "write", D, key, *v)
def start(home=None, more=(), settle=1.0, eyes=None, windowless=True):
    """Opens Perch, a second copy when one runs, with a home of its own and settings only for this run. Gives its pid."""
    old = set(pids())
    a = ["open"] + (["-n"] if old or home else []) + ["-a", "/Applications/Perch.app", "--stdout", OUT + "/perch-out.log", "--stderr", OUT + "/perch-err.log"]
    if home: a += ["--env", "CFFIXED_USER_HOME=" + home]
    if more: a += ["--args", *more]
    sh(*a); p = wait(lambda: next(iter(set(pids()) - old), 0), 12)
    if not p: print("   PERCH DID NOT START"); return 0
    if eyes is not None: eyes.append(Watch(p))
    wait(lambda: wins(p, 20), 15); nap(settle)
    if windowless: wait(lambda: tk("closewin", p, "Perch Settings").startswith("closed"), 3, 0.4)     # the first start of all shows Settings
    return p
def start_seen(secs):
    """Opens Perch and reads the notices of its first seconds: (pid, notices)."""
    e = []; p = start(settle=0, eyes=e); nap(secs); return p, e[0].end() if e else []
def quit(p=None):
    p = p or pid()
    if not p: return True
    try: os.kill(p, signal.SIGTERM)
    except OSError: pass
    gone = wait(lambda: p not in pids(), 12)
    if not gone and not FAKE: print("   still running, killed"); os.kill(p, 9); nap(1)
    return bool(gone)
def restart(): quit(); return start()

# --- the layout
LOOK = dict(accentHex="#FFFFFF", barHex="#1C1C1C", barOpacity=1, blur=False, border=0.12, mono=True, palette="Dark", radius=24, tileHex="#FFFFFF", tileOpacity=0.06)
def T(kind, size="compact", **k): return dict(id=str(uuid.uuid4()).upper(), kind=kind, size=size, **k)
def app(name): return T("app", path=name if "/" in name else "/System/Applications/%s.app" % name)
def group(label, *names): return T("appGroup", label=label, paths=[n if "/" in n else "/System/Applications/%s.app" % n for n in names])
def space(*t): return dict(id=str(uuid.uuid4()).upper(), pinned=[], look=dict(LOOK), tiles=list(t))
def layout(*spaces, **more): return dict(version=1, current=0, displays={}, spaces=list(spaces), **more)
def write(d, path=F):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path + ".new", "w") as f: json.dump(d, f, indent=1) if not isinstance(d, str) else f.write(d)
    os.replace(path + ".new", path)
def lay(d): quit(); os.path.lexists(F) and os.remove(F); write(d); return start()
def read(path=F):
    try: return json.load(open(path))
    except Exception: return None
def data(path):
    try: return open(path, "rb").read()
    except OSError: return None
base = lambda p: os.path.basename(p.rstrip("/"))
def look(d=None):
    """The Spaces as text, one list of tiles for each."""
    d = d or read(); out = []
    for s in (d or {}).get("spaces", []):
        t = []
        for x in s["tiles"]:
            k = x["kind"]
            if x.get("paths") is not None: k = "%s{%s}" % (x.get("label") or k, ",".join(base(p)[:-4] for p in x["paths"]))
            elif x.get("path"): k += "(%s)" % (x["path"] if k == "link" else base(x["path"]))
            t.append(k)
        out.append(t)
    return out
def members(label, d=None):
    for s in (d or read() or {}).get("spaces", []):
        for t in s["tiles"]:
            if t["kind"] == "appGroup" and t.get("label") == label: return [base(p)[:-4] for p in t["paths"]]
def looks():
    for k in ("film.lookMigrated", "soft.lookMigrated", "drawer.appsMoved", "didFirstRun"): put(k, "-bool", "true")
    put("migrations.heal", "-int", "3")

# --- test files
def fresh(folder, names):
    shutil.rmtree(folder, ignore_errors=True); os.makedirs(folder)
    for n in names: open(folder + "/" + n, "w").write(n + "\n")
def mk(name, folder=APPS):
    """A small app of its own that a test may lose."""
    a = "%s/%s.app" % (folder, name); shutil.rmtree(a, ignore_errors=True); os.makedirs(a + "/Contents/MacOS")
    if os.path.exists("bin/wins"): shutil.copy("bin/wins", a + "/Contents/MacOS/" + name)
    plistlib.dump(dict(CFBundleName=name, CFBundleIdentifier="test." + name, CFBundleExecutable=name, CFBundlePackageType="APPL", CFBundleVersion="1", NSHighResolutionCapable=True, NSPrincipalClass="NSApplication"), open(a + "/Contents/Info.plist", "wb"))
    sh("codesign", "-s", "-", "--force", a); return a
def intrash(name): return sorted(n for n in (os.listdir(TRASH) if os.path.isdir(TRASH) else []) if n.startswith(name))
def running(name): return bool(sh("pgrep", "-x", name))
def drive(name, *dirs):
    """A small drive of its own, as a disk image. Returns the image."""
    img = "%s/%s.dmg" % (S, name); sh("hdiutil", "create", "-size", "30m", "-fs", "HFS+", "-volname", name, "-ov", img, t=60); plug(name)
    for d in dirs: os.makedirs("/Volumes/%s/%s" % (name, d), exist_ok=True) if not FAKE else None
    return img
def plug(name): sh("hdiutil", "attach", "%s/%s.dmg" % (S, name), t=40); return wait(lambda: os.path.ismount("/Volumes/" + name), 8)
def unplug(name):
    for i in range(4):
        sh("hdiutil", "detach", "/Volumes/" + name, t=30)
        if not os.path.ismount("/Volumes/" + name): break
        if i == 0: note("the drive was busy at the first try: " + sh("lsof", "/Volumes/" + name).replace("\n", " | ")[:400])
        nap(1.5)
    else: sh("hdiutil", "detach", "/Volumes/" + name, "-force", t=30)
    return wait(lambda: not os.path.exists("/Volumes/" + name), 5)
