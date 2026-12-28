# What the steps have in common: a second display, the app whose windows are looked at, the pointer that comes and goes, pictures of a part.
import datetime
from pt import *
VD, SHEET = [None], APPS + "/Sheets.app"
LOG = OUT + "/sheets.log"; CAL = "/System/Applications/Calendar.app"; APP = "Sheets:1200,160,420,300"
V26 = int((sh("sw_vers", "-productVersion") or "15").split(".")[0]) >= 26
def il(*a): return sh("iconlook", *a, t=40)
def snap(r, name):
    """A picture of a part of the main display, or of what lies right of it."""
    SHOTS[0] += 1; f = "%s/%03d-%s.png" % (OUT, SHOTS[0], name); sh("screencapture", "-x", "-R%d,%d,%d,%d" % tuple(r), f, t=12); return f
def drop(*fs): [os.path.exists(f) and os.remove(f) for f in fs]
def ocr(f, *r): return il("ocr", f, *r).translate(str.maketrans("МоТеАСЅаОСКНВРЕ", "MoTeACSaOCKHBPE"))     # an M is taken for a Russian one
def letters(s): return re.sub(r"[^a-z0-9]", "", s.lower())
def drawn(f, *rs):
    try: return [float(x) for x in tk("drawn", f, *[int(v) for r in rs for v in r]).split()]
    except ValueError: return []
def marks(rs): return "".join("+" if x else "-" for x in rs)

# --- displays
def scr(i=0): s = screens(); return s[i] if i < len(s) else None
def pull():
    if VD[0]: VD[0].terminate(); VD[0].wait(); VD[0] = None
def unplugged():
    if VD[0]: pull(); wait(lambda: len(screens()) == 1, 8)
def plugged(*sizes):
    """A second display to the right with these sizes, the first of them now."""
    unplugged(); VD[0] = subprocess.Popen(["bin/vd" if not FAKE else "vd", *sizes], stdout=open(OUT + "/vd.log", "a"), stderr=subprocess.STDOUT)
    ok = wait(lambda: len(screens()) == 2, 10); nap(0.8); print("  ", tk("place", "base")); nap(2)
    m = scr(0); print("   displays", [(x["w"], x["h"], x["x"], x["y"]) for x in screens()]); return ok and m and m["w"] == 1920

# --- the app whose windows are looked at, with a log of the keys and clicks it gets
def sheets(*spec):
    sh("pkill", "-x", "Sheets"); wait(lambda: not running("Sheets"), 4); sh("open", "-a", SHEET, "--args", "--log", LOG, *spec); wait(lambda: running("Sheets"), 8); nap(1.2)
def bare(front=False): tell("Finder", "close every window", *(["activate"] if front else []))          # a window of the Finder fills with the pictures of this very run
def nosheets(): sh("pkill", "-x", "Sheets"); wait(lambda: not running("Sheets"), 4)
def lines(): return open(LOG).read().split("\n")[:-1] if os.path.exists(LOG) else []
def prep():
    if all(os.path.exists(x) for x in (SHEET, APPS + "/Birch.app", S + "/F19/note 1.txt", S + "/Trip/map.txt")): return
    shutil.rmtree(APPS, ignore_errors=True); [mk(n) for n in ("Sheets", "Dummy", "Acorn", "Birch")]; fresh(S + "/F19", ["note %d.txt" % i for i in range(1, 20)]); fresh(S + "/Trip", ["map.txt", "list.txt"])

# --- the dock, a preview, a card
def shown(i=0):
    """The dock of a display stands there, seen."""
    s = scr(i); return s and next((w for w in wins(layer=20) if w["alpha"] > 0.9 and s["x"] <= w["x"] + w["w"] / 2 < s["x"] + s["w"] and s["y"] < w["y"] and w["y"] + w["h"] <= s["y"] + s["h"] + 1), None)
def up(c, i=0):
    """Brings a hidden dock up with the pointer."""
    s = scr(i); f = (s["x"] + s["w"] // 2, s["y"] + s["h"] - 1); move((f[0], f[1] - 300)); move(f); w = wait(lambda: shown(i), 3); c.there(w, "the dock of display %d is up" % (i + 1)); nap(0.35); return w
def rest(i=0): s = scr(i); move((s["x"] + s["w"] // 2, s["y"] + s["h"] // 3))
def layer21(whole):
    s = screens(); return next((w for w in wins(layer=21) if w["alpha"] > 0.5 and any(w["w"] == d["w"] for d in s) == whole), None)
def card(): return layer21(True)
def preview(): return layer21(False)
def away(i=0):
    """The pointer goes to the middle of the display, and the preview with it."""
    rest(i); g = wait(lambda: not preview(), 2.5); nap(0.7); return bool(g)
def button(text, i=0):
    d = docks(); w = d[i][0] if i < len(d) else None; r = [r for r in (inside(w, tree()) if w else []) if r["desc"] == text and r["w"]]; return mid(r[0]) if r else None
def saw(text, rows=None): return [r for r in (tree() if rows is None else rows) if any(text in r[k] for k in ("value", "desc", "title"))]
def dock(hide=False, grow=False, size=None):
    """The dock stands or hides, its icons grow or not, and how large they are."""
    put("autohide", "-bool", str(hide).lower()); put("magnify", "-bool", str(grow).lower())
    put("iconSize", "-float", size) if size else sh("defaults", "delete", D, "iconSize")
def goodbye():
    """Quits Perch the way a person does. The first process is gone afterwards."""
    p = pid(); sh("osascript", "-e", 'tell application id "%s" to quit' % D, t=20); g = wait(lambda: p not in pids(), 12)
    return bool(p and g) or (quit() and False)
ICON = 52
def places(tiles, icon=ICON):
    """Where each tile of the bar stands: x, y, width, height. A widget has no name of its own to look for."""
    unit = dict(compact=1, medium=2.3, wide=4.2); ws = [unit[t["size"]] * icon for t in tiles]; x = 960 - (sum(ws) + 8 * (len(ws) - 1)) / 2; out = []
    for w in ws: out.append((round(x), 1080 - 19 - icon, round(w), icon)); x += w + 8
    # The tile of the open apps has a name, so it says whether the others stand where they are thought to.
    k = next((i for i, t in enumerate(tiles) if t["kind"] == "activeApps"), None); q = tile("^Active apps") if k is not None else None; d = q[0] - out[k][0] - out[k][2] // 2 if q else 0
    if abs(d) > 2: note("the tiles stand %d points beside where they were thought to" % d)
    return [(x + d, y, w, h) for x, y, w, h in out]
