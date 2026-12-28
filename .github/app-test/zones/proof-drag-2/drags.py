# Temporary: what a drag out of each of the five places of Perch carries, and what comes of it on every target.
from pt import *
from bench import copies, short, CACHES
TRACE = "/tmp/perch-trace.log"; F19 = S + "/F19"; DESK = S + "/Desk"; TRASHTILE = "^trash$|^Trash$"; SHELF = "File Shelf|Inbox"
V26 = int((sh("sw_vers", "-productVersion") or "15").split(".")[0]) >= 26 if not FAKE else FAKE == "26"
WAYS = {0: "as it was", 1: "swap", 2: "swap light", 3: "refill", 4: "refill light", 9: "the build"}
APPS9 = ["Dummy", "Acorn", "Birch", "Cedar", "Daisy", "Elm", "Fir", "Gorse", "Hazel"]
ACTIVE = ["Reader"] + ["Late%d" % i for i in range(1, 13)]; GONE = []     # apps that run and have no tile; those used up
W = [0]
def way(w):
    W[0] = w
    if w != 9: put("proofDrag", "-int", str(w)); nap(0.2)
def il(*a): return sh("iconlook", *a, t=40)
def since(t):
    try: return ["%.3f %s" % (float(x.split(" ", 1)[0]) - t, x.split(" ", 1)[1]) for x in open(TRACE, errors="replace").read().split("\n") if x and float(x.split(" ", 1)[0]) >= t - 0.05]
    except (OSError, ValueError): return []
def text(p):
    try: return open(p, errors="replace").read()
    except OSError: return None
def left(): return DEADLINE - time.monotonic()

# --- what there is to act on
def prepare():
    shutil.rmtree(APPS, ignore_errors=True); [mk(n) for n in APPS9 + ACTIVE]
    notes(1); fresh(DESK, ["park %d.txt" % i for i in range(1, 9)] + ["paste %d.txt" % i for i in range(1, 31)]); fresh(S + "/In", []); fresh(S + "/InOpt", []); fresh(S + "/Box", ["inside.txt"])
    for k in ("launcher.guideShown", "launcher.enabled", "clips.enabled"): put(k, "-bool", "true")
    looks(); put("autohide", "-bool", "false"); put("magnify", "-bool", "false"); shelf_of(["park %d.txt" % i for i in range(1, 9)])
def notes(n):
    """The open folder shows 18: two folders and 16 files."""
    fresh(F19, ["note %d.txt" % i for i in range(n, n + 16)]); [os.makedirs(F19 + "/00 folder%s/deep" % x) for x in ("", " 1")]
def shelf_of(names): put("shelf", "-array", *[DESK + "/" + n for n in names])
def the(): return layout(space(app("Calculator"), app("TextEdit"), group("First", *[APPS + "/%s.app" % n for n in APPS9]), group("Second", "Chess"), group("Third", "Stickies"), T("folder", path=F19), T("activeApps"), T("shelf"), T("trash")))
def shelf():
    try: return plistlib.loads(subprocess.run(["defaults", "export", D, "-"], capture_output=True, timeout=10).stdout).get("shelf", [])
    except Exception: return []
def tiles_(): return [t for s in (read() or {}).get("spaces", []) for t in s["tiles"]]
def group_(label): return next((t.get("paths") or [] for t in tiles_() if t.get("label") == label), [])

# --- taking hold: each gives the place on the display to press, with what is needed open
def closed_():
    shut(); k = find("^Shelf$|^park \\d+.txt$", role="AXStaticText")
    if any(r["y"] > 330 for r in k): esc(); nap(0.2)
    if any(r["y"] > 330 for r in k) and any(r["y"] > 330 for r in find("^Shelf$", role="AXStaticText")): click((200, 860)); nap(0.4)
def opened(c, name_of_tile, what):
    c.there(shut(), "no folder is open"); at = tile(name_of_tile); c.there(at, "the tile %s at %s" % (name_of_tile, at)); click(at); c.there(wait(pane, 3), "it is open"); nap(0.6)
    p = wait(lambda: cell(what), 3); c.there(p, "%s in it at %s" % (what, p)); return p
def notch(c, tab, what):
    for k in range(3):
        move((700, 300)); nap(0.3); move((960, 14)); nap(0.7)
        if wait(lambda: find("Open as a window"), 2): break
    c.there(find("Open as a window"), "the notch panel is open"); puppet("clickon", tab, "--role", "AXButton", "--exact"); nap(0.6)
    p = wait(lambda: next((mid(r) for r in find("^" + re.escape(what) + "$") if r["y"] < 330 and r["w"] > 14), None), 3); c.there(p, "%s on its %s tab at %s" % (what, tab, p)); return p
def from_folder(c, name): p = opened(c, "^F19$", name); return p, F19 + "/" + name
def from_group(c, name): p = opened(c, "^First", name); return p, APPS + "/%s.app" % name
def next_app(): GONE.append(ACTIVE[len(GONE)]); return GONE[-1]
def from_active(c, name):
    if not running(name): sh("open", "-g", "-a", APPS + "/%s.app" % name, "--args", "%s:1500,700,300,160" % name); wait(lambda: running(name), 5); nap(0.8); tell("Finder", "activate"); nap(0.4)
    p = opened(c, "^Active apps", name); return p, APPS + "/%s.app" % name
def from_shelf(c, name):
    closed_(); at = tile(SHELF); c.there(at, "the shelf tile at %s" % (at,)); click(at); p = wait(lambda: next((mid(r) for r in find("^" + re.escape(name) + "$") if r["y"] > 330), None), 3); c.there(p, "%s in the list of the shelf at %s" % (name, p)); nap(0.3); return p, DESK + "/" + name
def from_notch(c, name): return notch(c, "Shelf", name), DESK + "/" + name
def from_clip(c, name): c.there(tk("copyfiles", DESK + "/" + name).startswith("copied true"), "it was copied"); nap(1.6); return notch(c, "Clipboard", name), DESK + "/" + name
def from_finder(c, name): p = infinder(name); c.there(p, "%s in the Finder window at %s" % (name, p)); return p, S + "/Out/" + name
FROM = dict(folder=from_folder, group=from_group, active=from_active, shelf=from_shelf, notch=from_notch, clip=from_clip, finder=from_finder)
def pull(c, place, name, to, *via, opt=False, picture=None, secs=0.35, says_=True):
    """Drags it there. Writes down what is there before, that the drag took place, and what it carried."""
    p, orig = FROM[place](c, name); c.there(os.path.lexists(orig), "the original at %s" % orig.replace(HOME, "~")); to = to() if callable(to) else to; c.there(to, "the target at %s" % (to,)); t = time.time()
    d = drag(p, to, *via, secs=secs, picture=picture, env=dict(OPT="1") if opt else None); c.took(d["held"] > d["before"], "a drag: the pasteboard was filled")
    if says_: print("      it carried %s, types %s" % ([short(f) for f in d["files"]], d.get("types", [])[:9])); [print("      | " + x[:260]) for x in since(t)[:12]]
    c.right([os.path.realpath(f) for f in d["files"]] == [os.path.realpath(orig)], "the drag carries the file itself" if [os.path.realpath(f) for f in d["files"]] == [os.path.realpath(orig)] else "it carries %s, not the file itself" % ([short(f) for f in d["files"]] or "no file")); return orig, d
class Try(Case):
    def __init__(self, name): super().__init__("[%s] %s" % (WAYS[W[0]], name)); self.way = W[0]
def enough(secs, what):
    if left() > secs: return True
    print("NOTE no time left for", what); return False

# --- where it goes
def trash_(place, name):
    with Try("%s onto the Trash tile" % place) as c:
        n = base(name); o, _ = pull(c, place, name, lambda: tile(TRASHTILE)); wait(lambda: not os.path.lexists(o) and intrash(n), 3); c.right(not os.path.lexists(o), "it is gone from its folder"); c.right(intrash(n), "it lies in the Trash"); c.ok = True
def onto_group(place, name, label):
    with Try("%s onto a group" % place) as c:
        o, _ = pull(c, place, name, lambda: tile("^" + label)); wait(lambda: any(base(p) == name + ".app" for p in group_(label)), 2.5); g = [p for p in group_(label) if base(p) == name + ".app"]; c.right(g == [o], "the group holds %s" % [short(p) for p in g])
        if place == "group": c.right(o not in group_("First"), "and the other group no longer")
def textedit(place, name):
    with Try("%s onto TextEdit in the dock, a line added and saved" % place) as c:
        added = lambda: [f for x in copies()[0] for f in glob.glob(x + "/*") if os.path.isfile(f) and (text(f) or "").startswith("ADDED")]; old = added(); o, _ = pull(c, place, name, lambda: tile("^TextEdit$")); was = text(o); w = wait(lambda: [x for x in fwin_("TextEdit") if name[:-4] in x], 8, 0.3); c.took(w, "TextEdit shows %s" % w); nap(0.6); wait(lambda: puppet("front") == "TextEdit", 3)
        path = tell("TextEdit", 'get path of document 1'); print("      TextEdit says its file is at", short(path)); puppet("key", "cmd+up"); puppet("type", "ADDED "); nap(0.2); puppet("key", "cmd+s"); nap(1); now = text(o); c.right(now == "ADDED " + (was or ""), "the original has the new line" if now != was else "THE ORIGINAL IS AS IT WAS")
        d = [f for f in added() if f not in old]; c.right(not d, "no copy took it" if not d else "the change went into %s" % [f.replace(HOME, "~") for f in d][:2]); puppet("key", "cmd+w"); nap(0.4); tell("TextEdit", "close every document saving no"); tell("Finder", "activate"); nap(0.3)
def fwin_(a): return [x.strip() for x in tell(a, "get name of every window").split(",") if x.strip()]
WHAT = {}      # what Finder made of it
def into_finder(place, name, opt=False, folder=False):
    box = S + ("/InOpt" if opt else "/In"); n = name + (".app" if place in ("group", "active") else "")
    with Try("%s into a Finder window%s" % (place, ", with Option" if opt else "")) as c:
        c.there(box.split("/")[-1] in fwin(), "Finder shows the folder: %s" % fwin()); c.there(not os.path.lexists(box + "/" + n), "nothing of that name in it"); o, _ = pull(c, place, name, (1720, 600), opt=opt); wait(lambda: os.path.lexists(box + "/" + n), 4); got, still = os.path.lexists(box + "/" + n), os.path.lexists(o)
        r = "nothing came" if not got else "copied" if still else "moved"; WHAT[(W[0], place, opt)] = r; c.right(got, "it came: " + r); print("      FINDER %s" % r)
def onto_shelf(place, name, which):
    with Try("%s onto the shelf in the %s" % (place, which)) as c:
        to, via = (lambda: tile(SHELF), ()) if which == "dock" else ((1200, 130), ((960, 14),)); had = shelf(); o, _ = pull(c, place, name, to, *via, picture="over-notch-shelf" if which == "notch" else None); new = wait(lambda: [p for p in shelf() if p not in had], 2.5) or []; c.right(new == [o], "the shelf got %s" % [p.replace(HOME, "~") for p in new])
def onto_bar(place, name, to="bar"):
    with Try("%s onto the %s" % (place, to)) as c:
        had = [t.get("path") for t in tiles_()]; hads = shelf(); o, _ = pull(c, place, name, (lambda: edge()) if to == "bar" else (lambda: tile("^F19$"))); new = wait(lambda: [t.get("path") for t in tiles_() if t.get("path") not in had] + [p for p in shelf() if p not in hads], 2.5) or []; c.right(new == [o], "the dock got %s" % [p.replace(HOME, "~") for p in new])
def terminal(place, name):
    with Try("%s onto a Terminal window" % place) as c:
        sh("osascript", "-e", 'tell application "Terminal"\nactivate\nif (count windows) is 0 then do script ""\nset bounds of front window to {60, 640, 760, 940}\nend tell', t=20); nap(1.5); tell("Finder", "activate"); c.there(any("Terminal" == w["owner"] for w in js("wins")), "a Terminal window"); had = tell("Terminal", "get contents of selected tab of front window")
        o, _ = pull(c, place, name, (400, 850)); nap(0.6); now = tell("Terminal", "get contents of selected tab of front window"); line = [x for x in now.replace("\\ ", " ").split("\n") if name in x] or [""]; line = " ".join(now.replace("\\ ", " ").split()); c.took(now != had, "Terminal got a text"); c.right(o in line, "the path is that of the file" if o in line else "ANOTHER PATH: %s" % line[-160:]); shot("terminal")
def inside_group(name, out):
    with Try("an app of a group let go %s" % ("beside the open group" if out else "in the open group again")) as c:
        had = group_("First"); o, _ = pull(c, "group", name, (300, 300) if out else (lambda: mid(pane_card()))); nap(0.8); now = group_("First"); c.right(now == ([p for p in had if p != o] if out else had), "the group %s; new in it %s, gone from it %s" % ("lost it" if out else "is as it was", [short(p) for p in now if p not in had], [short(p) for p in had if p not in now]))
def pane_card():
    """A free place of the open group: just above its first row, by the right edge."""
    r = [r for r in cells() if r["w"] > 14 and says(r) in APPS9]; x, y = max(q["x"] + q["w"] for q in r), min(q["y"] for q in r); return dict(x=x - 40, y=y - 14, w=8, h=8)

def carries(ways):
    """What each of the places carries, in each of the ways."""
    section("what a drag out of the five places carries"); good = {}; n = p = 1; free9 = list(APPS9)
    for w in ways:
        way(w); had = len(RES)
        trash_("folder", "note %d.txt" % n); trash_("clip", "paste %d.txt" % n); trash_("shelf", "park %d.txt" % (n * 2 - 1)) if n <= 4 else None; trash_("notch", "park %d.txt" % (n * 2)) if n <= 4 else None
        if n > 4: shelf_again(); trash_("shelf", "park 1.txt"); trash_("notch", "park 2.txt")
        onto_group("group", free9.pop(0), "Second"); onto_group("active", next_app(), "Second" if n < 5 else "Third"); r = RES[had:]; good[w] = [x[0] for x in r]; print("\n   WAY %d %s: %s" % (w, WAYS[w], " ".join(good[w]))); n += 1
    return good, free9
def shelf_again(): quit(); [open(DESK + "/park %d.txt" % i, "w").write("park %d.txt\n" % i) for i in range(1, 9)]; shelf_of(["park %d.txt" % i for i in range(1, 9)]); start()
def consequences(w, n, spare):
    """Everything else a drag can be let go on."""
    section("what comes of it, %s" % WAYS[w]); way(w); notes(n); nap(0.5); names = iter("note %d.txt" % i for i in range(n, n + 9)); folder = "00 folder" if w == 0 else "00 folder 1"; clip = iter("paste %d.txt" % i for i in range(n, n + 9)); r0 = 110
    steps = [lambda: textedit("folder", next(names)), lambda: (finder(S + "/In", 1480, 60, 1900, 660), into_finder("folder", next(names)), into_finder("clip", next(clip)), into_finder("active", next_app())), lambda: (finder(S + "/InOpt", 1480, 60, 1900, 660), into_finder("folder", next(names), True)),
             lambda: onto_shelf("folder", next(names), "dock"), lambda: onto_shelf("folder", next(names), "notch"), lambda: onto_bar("folder", folder), lambda: onto_bar("folder", next(names), "folder tile"), lambda: terminal("folder", next(names)),
             lambda: inside_group(spare[0], False), lambda: inside_group(spare[0], True), lambda: textedit("clip", next(clip)), lambda: onto_group("active", next_app(), "Third")]
    for s in steps:
        if not enough(r0 if w == 0 and V26 else 160 if V26 else 30, "the rest of it"): break
        try: s()
        except Exception as e: print("   the step broke:", repr(e)[:200], "line", traceback.extract_tb(e.__traceback__)[-1].lineno)
        closed_()
def lasting():
    """The copies, and what of Perch leads to one."""
    section("what stays of the copies"); d, size = copies(); print("   %d folders for drags in Library/Caches, %.2f MB" % (len(d), size / 1e6)); p = [x for x in shelf() if "SwiftUI.Drag" in x] + [t["path"] for t in tiles_() if "SwiftUI.Drag" in (t.get("path") or "")] + [q for t in tiles_() for q in t.get("paths") or [] if "SwiftUI.Drag" in q]
    for x in p: print("   SAVED %s: %s" % (x.replace(HOME, "~"), "is there" if os.path.exists(x) else "IS GONE"))
    return p
def firsts(n=10):
    section("the first group opened after a restart"); seen, gone = 0, []
    for i in range(1, n + 1):
        if not enough(14, "the rest of the restarts"): break
        quit(); start(); at = tile("^First"); 
        if not at: print("   %d: VOID, no tile" % i); continue
        move((300, 500)); a = shot("first-%d-before" % i); click(at); w = wait(pane, 3, 0.1); nap(0.8); b = shot("first-%d" % i); box = (pane() or w or {}); t = il("ocr", b, 500, 620, 920, 330) if w else ""; hits = [x for x in APPS9 if x.lower() in t.lower()]; ch = differ(a, b, (760, 700, 400, 220)); print("   %d: window %s, names read %s, changed %.0f %%" % (i, "there" if w else "NOT THERE", hits, ch))
        if len(hits) >= 3: seen += 1
        else: nap(1.5); shot("first-%d-later" % i); told = since(time.time() - 4); gone.append(i); [print("      |", x[:200]) for x in told[:12]]
        shut()
    print("   FIRST GROUP: on the picture %d times of %d, not there at %s" % (seen, seen + len(gone), gone))
def dates():
    import datetime
    section("the launcher's dates"); f = lambda d: "%d day%s" % (d, "" if d == 1 else "s"); t = datetime.date.today(); y = next(y for y in range(t.year, t.year + 9) if y % 4 == 0 and (y % 100 or y % 400 == 0) and datetime.date(y, 2, 29) >= t); x = datetime.date(t.year, 12, 25); x = x if x >= t else x.replace(year=t.year + 1); tight = lambda w: re.sub(r"[^a-z0-9:]", "", w.lower())
    for q, want in (("days until 12/25", f((x - t).days) if x != t else "Today"), ("days until 02/29", f((datetime.date(y, 2, 29) - t).days))):
        with Case("the launcher: " + q) as c:
            puppet("key", "alt+space"); nap(1.0); puppet("type", q); nap(1.2); p = shot("launcher-" + re.sub(r"\W", "-", q)); o = il("ocr", p, 580, 240, 760, 260); esc(); esc(); nap(0.4); print("      it reads:", o[:300]); c.there(tight(q) in tight(o), "it is typed"); c.took(len(o) > len(q) + 4, "the launcher answers"); c.right(tight(want) in tight(o), "%s: %s" % (want, o[:160]))
