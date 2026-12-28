# The three edges: an open folder on the display, Escape in the notch panel when Perch itself has the keyboard, a window key while Perch starts.
import collections, statistics
from world import *
import panel
MEASURE = os.environ.get("MEASURE") == "1"      # the version made for measuring: it knows several ways to open a folder, and writes a log
LOGF = "/tmp/edges/log"
def edgelog(): return data(LOGF).decode("utf8", "replace").split("\n")[:-1] if data(LOGF) else []

# --- 1. the open folder
def ready():
    prep(); dock(size=64); bare(); sheets("Sheets:0,60,1920,880")
    lay(layout(space(app("Calendar"), app("Notes"), group("Days", "Calendar", "Clock"), group("First", *[APPS + "/%s.app" % n for n in ("Dummy", "Acorn", "Birch")]), T("folder", path=S + "/F19"), T("trash")), space(app("Notes")))); nap(2)
    sh("open", "-a", SHEET); nap(0.5); t = dict(F19=(tile("^F19$"), 3, 6), Days=(tile("^Days"), 1, 3), First=(tile("^First"), 1, 3)); print("   the tiles:", t); return t
def reel(plan, how="stream", secs=600):
    """Goes through openings, one after the other, and gives what each of them showed."""
    f = "/tmp/plan.txt"; r = OUT + "/reel.txt"; n = len((data(r) or b"").split(b"\n")) - 1 if data(r) else 0; open(f, "w").write("\n".join(" ".join(map(str, p)) for p in plan) + "\n")
    if os.environ.get("REEL") == "app":
        o = "/tmp/reel-out.txt"; drop(o); sh("open", "-W", "-n", "-a", "/Applications/Reel.app", "--stdout", o, "--stderr", o, "--args", "run", OUT, pid(), f, how, secs, t=secs + 60); print((data(o) or b"").decode("utf8", "replace"))
    else: print(sh("reel", "run", OUT, pid(), f, how, secs, t=secs + 60))
    return [l.split() for l in (data(r) or b"").decode().split("\n")[:-1]][n:]
def table(rows, title):
    print("\n   %s\n   %-8s %-6s %5s %6s %8s %8s %8s   %s" % (title, "variant", "what", "times", "never", "over .45", "middle", "longest", "how far at 0.3 s"))
    by = collections.OrderedDict()
    for r in sorted(rows, key=lambda r: (r[1], int(r[0]))): by.setdefault((r[1], int(r[0])), []).append(r)
    for (what, v), l in by.items():
        t = [float(r[3]) for r in l if r[3] != "never"]
        print("   %-8s %-6s %5d %6d %8d %8s %8s   %s" % (v, what, len(l), len(l) - len(t), sum(x > 0.45 for x in t), "%.2f" % statistics.median(t) if t else "-", "%.2f" % max(t) if t else "-", " ".join(r[6] for r in l)))
def places_(t, what): (x, y), rows, columns = t[what]; return [what, x, y, rows, columns]
def ways():
    """Which way of opening is on the display, and when. The ways take turns, so that a change of the Mac meets all of them."""
    section("which way of opening a folder is on the display, and when"); t = ready(); os.makedirs("/tmp/edges", exist_ok=True)
    if not all(x[0] for x in t.values()): print("VOID a tile is not there"); return
    V = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
    if not V26: rows = reel([[v, "light"] + places_(t, "F19") for _ in range(2) for v in V], secs=130); table(rows, "macOS 15, the folder"); return
    turn = lambda n: V[n % len(V):] + V[:n % len(V)]
    rows = reel([[v, "dark" if k % 2 else "light"] + places_(t, "F19") for k in range(6) for v in turn(3 * k)], secs=300)
    table(rows, "the folder, recorded"); [table([r for r in rows if r[2] == l], "of these with the light " + ("on" if l == "light" else "off")) for l in ("light", "dark")]
    rows = reel([[v, "dark" if k % 2 else "light"] + places_(t, "Days") for k in range(3) for v in turn(2 * k)] + [[0, "light"] + places_(t, "First") for _ in range(3)], secs=170); table(rows, "the groups, recorded")
    rows = reel([[v, "dark"] + places_(t, "F19") for k in range(3) for v in turn(4 * k)], "still", secs=170); table(rows, "the folder, not recorded, one single picture 0.5 s after the press")
    open("/tmp/edges/look", "w").write("1"); n = len(edgelog()); rows = reel([[v, "dark"] + places_(t, "F19") for v in [0, 0, 0, 1, 7, 8, 5, 4]], secs=60); table(rows, "with looks at the layers")
    print("\n".join(edgelog()[n:])); os.remove("/tmp/edges/look")
def folders20():
    """The version as it is: does the folder come, each time? For the old version beside the new one."""
    section("an open folder on the display"); t = ready()
    if not all(x[0] for x in t.values()): print("VOID a tile is not there"); return
    a, b, c = (24, 14, 6) if V26 else (5, 5, 3)
    with Case("the folder and the groups are on the display soon after the press") as k:
        k.there(True, "the tiles stand there"); rows = reel([[0, "light" if i % 2 else "dark"] + places_(t, w) for w, m in (("F19", a), ("Days", b), ("First", c)) for i in range(m)], secs=270); table(rows, "recorded")
        k.took(len(rows) >= 0.8 * (a + b + c), "%d of %d presses opened it for the list of windows" % (len(rows), a + b + c)); late = [r for r in rows if r[3] == "never" or float(r[3]) > 0.45]
        k.right(not late, "each is wholly there within 0.45 s: %d of %d" % (len(rows) - len(late), len(rows)))
    with Case("the same without a recording, one picture 0.5 s after the press") as k:
        k.there(True, "the tiles stand there"); n = 10 if V26 else 5; rows = reel([[0, "dark"] + places_(t, "F19" if i % 2 else "Days") for i in range(n)], "still", secs=80); table(rows, "one picture"); k.took(len(rows) >= 0.8 * n, "%d of %d presses opened it" % (len(rows), n)); k.right(all(r[3] != "never" for r in rows), "it is on the only picture: %d of %d" % (sum(r[3] != "never" for r in rows), len(rows)))

# --- 2. Escape
def hyper(code): return sh("hand", "hot", code)
MODS = 256 + 512 + 2048 + 4096
ACT = dict(maximize=0, left=4, right=5, top=6, bottom=7, topLeft=8, topRight=9, bottomLeft=11, bottomRight=39)
def keys():
    """The window actions, the launcher and a screenshot on all four modifiers and a key, through Settings' own file."""
    l = [dict(id="t" + a, combo=dict(code=c, mods=MODS), action=dict(kind="feature", value="tile." + a)) for a, c in ACT.items()]
    l += [dict(id="x" + v, combo=dict(code=c, mods=MODS), action=dict(kind="feature", value=v)) for v, c in (("launcher", 40), ("shot.area", 41))]
    write(l, SUP + "/shortcuts.json"); put("shortcuts.enabled", "-bool", "true"); put("launcher.enabled", "-bool", "true"); put("launcher.guideShown", "-bool", "true"); put("shots.enabled", "-bool", "true"); put("tools.tallyKey", "-bool", "true")
def nums(): return {w["num"]: w for w in wins() if w["alpha"] > 0.05}
def escape():
    section("Escape in the panel, opened by the pointer"); prep(); dock(); quit(); keys(); start(); sheets("Sheets:1300,500,420,300"); n0 = len(edgelog())
    for what, front, words, press, times in (("another program in front", panel.other, "another program has the keyboard", False, 2), ("right after Settings was closed", panel.own, "Settings was open and is closed", False, 4), ("right after Settings was closed, after a press on a tab", panel.own, "Settings was open and is closed", True, 4)):
        with Case("Escape closes the panel: " + what) as c:
            ok = []
            for name in ("Timer", "Shelf", "Now", "Calendar")[:times]:
                c.there(leave_(), "the panel is closed"); c.there(front(), words); c.there(hover(), "it opens under the pointer")
                if press: b = tab(name); c.there(b, "its tab " + name); click(mid(b)); c.there(wait(lambda: (tab(name) or dict(w=0))["w"] > 48, 2), "the tab is the open one"); nap(0.4)
                c.there(isopen(), "it is open"); n = len(lines()); puppet("key", "esc"); ok.append(bool(wait(lambda: not isopen(), 2.5))); print("      Escape: %s; the other program got %s" % ("it closes" if ok[-1] else "it STAYS", got(n, " KEY 53") or "nothing")); len(ok) == 1 and shot("escape-closed" if ok[-1] else "escape-stays")
                if ok[-1]: nap(1); c.right(not isopen(), "and it stays closed with the pointer where it was")
                leave_(); nap(0.3)
            c.took(len(ok) == times, "Escape, %d times" % times); c.right(all(ok), "it closes: %s" % marks(ok))
    # Escape belongs to what lies over the panel or has the keys
    def setts(): sh("open", "-a", "/Applications/Perch.app"); return wait(sett, 5) and (nap(0.8) or True)
    with Case("Escape with Settings in front does not close the panel") as c:
        c.there(leave_(), "the panel is closed"); c.there(setts(), "Settings is open and has the keyboard"); c.there(hover(), "the panel opens under the pointer"); nap(0.4); puppet("key", "esc"); nap(1.2); c.took(True, "Escape"); c.right(isopen(), "the panel stays"); c.right(sett(), "Settings stays"); shot("escape-settings"); tk("closewin", pid(), "Perch Settings"); wait(lambda: not sett(), 3); leave_()
    def over_(name, go, gone=True, undo=None):
        with Case("Escape ends %s, and the panel under it stays" % name) as c:
            c.there(leave_(), "the panel is closed"); panel.other(); c.there(hover(), "it opens under the pointer"); nap(0.4); a = nums(); go(); new = wait(lambda: {k: w for k, w in nums().items() if k not in a and w["w"] * w["h"] > 9000}, 4); c.there(new, "%s is there: %s" % (name, ["%dx%d layer %d" % (w["w"], w["h"], w["layer"]) for w in (new or {}).values()])); nap(0.7); c.there(isopen(), "the panel is still open"); shot("over-" + name.split()[-1]); puppet("key", "esc"); c.took(True, "Escape")
            left = wait(lambda: not set(new) & set(nums()), 2.5); print("      %s: %s" % (name, "gone" if left else "still there")); gone and c.right(left, name + " is gone"); c.right(isopen(), "the panel stays"); [(undo or (lambda: puppet("key", "esc")))() for _ in range(2) if set(new) & set(nums()) and nap(0.4) is None]; leave_(); nap(0.4)
    over_("the launcher", lambda: hyper(40)); over_("the choice of a screenshot", lambda: hyper(41)); over_("the calculator", lambda: puppet("key", "ctrl+opt+cmd+k"), gone=False, undo=lambda: puppet("key", "ctrl+opt+cmd+k"))
    with Case("Escape while a city is typed in a card of the dock leaves the panel alone") as c:
        put("world.cities", "-string", "Europe/Oslo|Oslo|59.92|10.75"); kinds = panel.row("dotClock:m,date:m,cpu:m,activeApps:c"); lay(layout(space(*kinds))); sh("open", "-a", SHEET); nap(0.6); panel.over(kinds, "dotClock"); c.there(card(), "the card of the clock is open"); nap(0.8)
        f = lambda: next((r for w in [card()] if w for r in inside(w, tree()) if r["role"] == "AXTextField"), None); b = f(); c.there(b, "it has a field for a city"); click(mid(b)); nap(0.4); puppet("type", "Par"); nap(0.6); c.there("Par" in (f() or dict(value=""))["value"], "typed: %s" % (f() or {}).get("value")); c.there(hover(), "the panel opens under the pointer, the card stays: %s" % bool(card())); c.there(card(), "the card is still there"); puppet("key", "esc"); nap(1); c.took(True, "Escape"); c.right(isopen(), "the panel stays"); shot("escape-card"); leave_()
    if MEASURE: print("\n".join(l for l in edgelog()[n0:] if l.startswith("ESCAPE")))
    nosheets()
def hover(): return panel.hover()
def leave_(): return panel.leave_()
def isopen(): return panel.isopen()
def tab(n): return panel.tab(n)
def got(n, k): return panel.got(n, k)

# --- 3. a window key while Perch starts
W0 = "303 207 701 503"
def areas(): o = sh("eye", "areas").split("\n")[0].split(); return [int(float(x)) for x in o] if len(o) == 4 else None
def frame(): return sh("hand", "frame", "Sheets", "Alpha")
def begin():
    sh("hand", "set", "Sheets", "Alpha", *W0.split()); sh("hand", "raise", "Sheets", "Alpha"); nap(0.2); return frame()
FREE = 20       # macOS's own Dock, parked and hidden, takes no more than this of the lower edge
def room(): r = areas(); return 1080 - r[1] - r[3] if r else -1
def dockage(): p = sh("pgrep", "-x", "Dock").split(); return "runs since " + sh("ps", "-o", "etime=", "-p", p[0]).strip() if p else "does NOT run"
def follow(secs, more=1.6):
    """Watches the room macOS's own Dock takes and the window, until the room is free and a moment longer. Gives the seconds it took, or None."""
    t = time.monotonic(); was = None; free = None
    while time.monotonic() - t < secs:
        now = (room(), frame())
        if now != was: print("      +%.1f s: macOS's own Dock takes %d points, the window %s" % (time.monotonic() - t, now[0], now[1])); was = now
        if free is None and 0 <= now[0] < FREE: free = time.monotonic() - t
        if free is not None and time.monotonic() - t > free + more: return free
        nap(0.15)
    print("      %.0f s later the room is still not free; the Dock %s; its settings: %s" % (secs, dockage(), " ".join(sh("defaults", "read", "com.apple.dock", k).strip() for k in ("autohide", "autohide-delay", "orientation")))); return None
def bigdock(*more): goodbye(); [sh("defaults", "write", "com.apple.dock", *x) for x in (("tilesize", "-int", "104"), ("autohide", "-bool", "false"), ("orientation", "bottom"), ("magnification", "-bool", "false"), *more)]; sh("killall", "Dock"); nap(3)
def early():
    section("one window key while Perch starts, with a large Dock of macOS's own"); prep(); dock(); goodbye(); keys(); put("tiling.gap", "-float", 0); put("tiling.animate", "-bool", "true"); sheets("Alpha:300,200,700,500"); bigdock()
    # what the place is once Perch's dock stands and the room of the other is free: measured with the same key, long after the start
    begin(); start(); free = follow(25); print("   the room was free %s after the start" % ("%.1f s" % free if free is not None else "never")); begin(); hyper(0); nap(1.5); full = frame(); print("   Maximize long after the start: %s, free for macOS then: %s" % (full, areas())); shot("full")
    try: fx, fy, fw, fh = map(float, full.split())
    except ValueError: print("VOID no window to measure with"); return
    bar = 1080 - fy - fh; print("   Perch's dock takes %d points; macOS's own must take more than that to matter" % bar)
    if (fx, fw) != (0, 1920) or free is None or not 60 < bar < 95: print("VOID the measured place is not the room beside Perch's dock"); return
    names = ["maximize", "left", "topLeft", "maximize", "right", "topRight", "maximize", "bottom", "bottomLeft", "maximize", "top", "bottomRight"] * 2; waited = []
    def before(c):
        goodbye(); big = wait(lambda: room() > bar + 8, 12); c.there(big, "macOS's own Dock takes %d points and %s" % (room(), dockage())); nap(0.5); f0 = begin(); c.there(f0 == W0 and puppet("front") == "Sheets", "the window at %s, its program is in front" % f0)
    def press(c, act, i, secs=4.5):
        n = len(lines()); r = sh("eye", "early", "Sheets", "Alpha", ACT[act], (1.1, 1.3, 1.5)[i % 3], secs); print("      " + r.replace("\n", "\n      ")); past = [l for l in lines()[n:] if " KEY %d " % ACT[act] in l]
        c.took(re.search("pressed .* in front Sheets, window at " + W0, r) and not past, "Perch had the key, the program did not get it (%d)" % len(past)); m = re.search(r"was ready (\d+) ms after the press, code 0", r); c.took(m and int(m[1]) >= 100, "Perch was not ready yet, it was %s ms later" % (m and m[1]))
    for i, act in enumerate(names):
        with Case("%d. %s pressed while Perch starts" % (i + 1, act)) as c:
            before(c); press(c, act, i); print("      from here on 4.5 s after the press:"); free = follow(20); c.took(free is not None, "the room of macOS's own Dock is free"); waited.append(free)
            f = frame(); o = sh("python3", Z + "/tile.py", "fit", act, full, 0, f, "120x80"); c.right(o.startswith("wanted") and all(abs(p - q) <= 2 for p, q in zip(*[list(map(float, re.sub("[a-z]", "", x).split())) for x in o.split(", is ")])), "the place it has later too: %s" % o); i < 2 and shot("early-" + act)
            tk("closewin", pid(), "Perch Settings"); nap(0.3)
    print("   the room was free so many seconds after the look began: %s" % " ".join("-" if x is None else "%.1f" % x for x in waited))
    with Case("a window moved by hand before the room is free stays there") as c:
        for i in range(3):      # the room can be free too soon for this
            before(c); press(c, "maximize", i, 1.8); r = room(); sh("hand", "set", "Sheets", "Alpha", 400, 150, 900, 600); nap(0.3); r2 = room(); f = frame()
            if r > bar + 8 and r2 > bar + 8: break
            print("      too late, the room was free already: %d, %d" % (r, r2)); tk("closewin", pid(), "Perch Settings")
        c.there(r > bar + 8 and r2 > bar + 8, "moved by hand while macOS's own Dock still takes %d points" % r2); c.took(f == "400 150 900 600", "it is at %s" % f); c.took(follow(20) is not None, "the room is free"); c.right(frame() == f, "it is where the hand put it: %s" % frame())
    # not judged: a Dock without tiles of its own, whose room stayed counted for long
    print("   with a Dock without tiles:"); bigdock(("persistent-apps", "-array")); begin(); start(); hyper(0); follow(30); print("   Maximize 1 s after the start ends at %s" % frame())
    goodbye(); [sh("defaults", "delete", "com.apple.dock", x) for x in ("tilesize", "magnification", "persistent-apps")]; sh("killall", "Dock"); nosheets()
