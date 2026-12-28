# What the repair of the three edges still left. Every part writes down what was there, what was done, and judges last.
import statistics
from edges import *
def tiles_at():
    """The dock with a folder and a group over a white page, as in the zone before."""
    t = ready(); return t if all(x[0] for x in t.values()) else None
def closing():
    section("a folder closes: what is left at the end, and a second click beside it"); t = tiles_at()
    if not t: print("VOID a tile is not there"); return
    (x, y) = t["F19"][0]
    with Case("a folder that Escape closes ends without a step") as c:
        o = sh("reel", "ends", OUT, pid(), x, y, 8, t=60); print("   " + o.replace("\n", "\n   ")); l = [r.split() for r in o.split("\n") if r.startswith("CLOSED ")]
        c.there(len(l) >= 5, "it was open on the display and is gone after Escape, %d of 8 times" % len(l)); steps = [float(r[3]) for r in l]; c.took(True, "the last step before nothing is left, in percent of the veil: %s; it stood so long before, in ms: %s" % (" ".join("%.1f" % s for s in steps), " ".join(r[5] for r in l)))
        c.right(statistics.median(steps) < 1.8, "no step is left at the end, the middle one is %.1f %%" % statistics.median(steps))
    with Case("a second click beside a closing folder does not keep its window for longer") as c:
        g = {}
        for k in range(3):
            for times in ("0", "0,0.15", "0,0.1,0.25"):
                o = sh("reel", "clicks", pid(), x, y, times, t=30); print("      clicks at %-10s s: %s" % (times, o.replace("\n", " / "))); m = re.search(r"CLICKS \d gone (\d+)", o); m and g.setdefault(times, []).append(int(m[1]))
        c.there(len(g.get("0", [])) >= 2, "after one click the window is put away after %s ms" % g.get("0")); more = g.get("0,0.15", []) + g.get("0,0.1,0.25", []); c.took(len(more) >= 4, "after more clicks: %s" % {k: v for k, v in g.items() if k != "0"})
        c.right(max(more) - statistics.median(g["0"]) < 90, "at most %d ms later than after one click" % (max(more) - statistics.median(g["0"])))

# --- window keys while Perch starts, on one clock
def starts():
    section("window keys while Perch starts: a slow app, a second press, a hand"); prep(); dock(); goodbye(); keys(); put("tiling.gap", "-float", 0); put("tiling.animate", "-bool", "true"); sheets("Alpha:300,200,700,500"); bigdock()
    begin_(); start(); free = follow(25); begin_(); hyper(0); nap(1.5); full = frame(); print("   Maximize long after the start: %s, free for macOS then: %s" % (full, areas())); shot("full")
    try: fx, fy, fw, fh = map(float, full.split())
    except ValueError: print("VOID no window to measure with"); return
    bar = 1080 - fy - fh; print("   Perch's dock takes %d points; macOS's own must take more than that to matter" % bar)
    if (fx, fw) != (0, 1920) or free is None or not 60 < bar < 95: print("VOID the measured place is not the room beside Perch's dock"); return
    def fits(act, f):
        o = sh("python3", Z + "/tile.py", "fit", act, full, 0, f, "120x80")
        return o.startswith("wanted") and all(abs(p - q) <= 2 for p, q in zip(*[list(map(float, re.sub("[a-z]", "", x).split())) for x in o.split(", is ")])), o
    H = ("hand", 400, 150, 900, 600)
    # the action, how fast the app answers, when, and what else is done
    plan = [("maximize", 0, "birth", 1.4, ()), ("maximize", 0.35, "birth", 1.4, ()), ("left", 0.35, "birth", 1.7, ()), ("maximize", 0, "ready", 0.05, ()), ("right", 0, "birth", 1.4, ("then", 0, 0.25)), ("maximize", 0, "birth", 1.4, H),
            ("topLeft", 0.35, "birth", 1.4, ()), ("maximize", 0.35, "ready", 0.05, ()), ("bottom", 0, "birth", 1.6, ()), ("maximize", 0.35, "birth", 1.9, ()), ("maximize", 0, "birth", 1.7, H), ("right", 0.35, "birth", 1.2, ()),
            ("maximize", 0, "ready", 0.3, ()), ("maximize", 0.35, "birth", 1.6, ()), ("bottomRight", 0.35, "birth", 1.4, ()), ("left", 0, "birth", 1.8, ("then", 0, 0.4)), ("maximize", 0.35, "birth", 1.2, ()), ("maximize", 0, "birth", 1.2, ())]
    slow_ = 0
    for i, (act, slow, since, delay, more) in enumerate(plan):
        with Case("%d. %s%s, %.2f s after %s%s" % (i + 1, act, " in a slow app" if slow else "", delay, "Perch began" if since == "birth" else "Perch answers", ", then Maximize" if more[:1] == ("then",) else ", then moved by hand" if more else "")) as c:
            goodbye(); big = wait(lambda: room() > bar + 8, 12); c.there(big, "macOS's own Dock takes %d points" % room())
            if slow != slow_: sheets(*(["--slow", slow] if slow else []), "Alpha:300,200,700,500"); slow_ = slow
            put("tiling.animate", "-bool", "false" if more[:1] == ("hand",) or i == 8 else "true")      # without the glide it stands short for longer
            nap(0.5); f0 = begin_(); nap(slow * 2); c.there(f0 == W0, "the window at %s" % f0); n = len(lines())
            o = sh("begin", "Sheets", "Alpha", ACT[act], since, delay, 9, *more, t=60); print("      " + o); d = json.loads(o); s = d["stands"]; key = " KEY %d " % ACT[act]
            c.there(d["front"] == "Sheets", "its program is in front: %s" % d["front"]); c.there(d["room"] > bar + 8, "macOS's own Dock still takes %d points when the key goes down, %.2f s after Perch began, %s" % (d["room"], d["birth"], "Perch not yet ready" if d["ready"] is None or d["ready"] < 0 else "%d ms after it answered" % d["ready"]))
            past = [l for l in lines()[n:] if key in l]; c.took(s and not past, "Perch had the key, the window moved to %s after %.2f s" % (s and s[0][1:], s[0][0] if s else -1))
            free = next((r for r in reversed(d["rooms"]) if r[1] <= FREE), None); c.took(d["rooms"] and d["rooms"][-1][1] <= FREE, "macOS's own Dock takes no room any more, %.2f s after the key" % (free or [-1])[0])
            short = s[0][2] + s[0][4] < 1080 - bar - 8 if act not in ("top", "topLeft", "topRight") else s[0][4] < fh / 2 - 4; print("      it first stood %s" % ("SHORT" if short else "right"))
            if more[:1] == ("hand",):
                c.there(short and d["hand"] is not None and free and free[0] > d["hand"], "moved by hand %.2f s after the key, while it stood short, and the room came free later" % (d["hand"] or -1)); c.right(d["end"] == list(H[1:]), "it is where the hand put it: %s" % d["end"])
            else:
                if more: c.took(d["second"] is not None, "Maximize, %.2f s later" % (d["second"] or -1))
                ok, o = fits("maximize" if more else act, " ".join(map(str, d["end"]))); c.right(ok, "9 s later it is where it would be long after the start: %s" % o); i < 3 and shot("start-%d" % (i + 1))
            tk("closewin", pid(), "Perch Settings"); nap(0.3)
    goodbye(); [sh("defaults", "delete", "com.apple.dock", x) for x in ("tilesize", "magnification")]; sh("killall", "Dock"); nosheets()
def begin_():
    sh("hand", "set", "Sheets", "Alpha", *W0.split()); sh("hand", "raise", "Sheets", "Alpha"); nap(0.4); return frame()

# --- opening, as in the zone before, for this version
def folders():
    section("an open folder on the display, this version"); t = tiles_at()
    if not t: print("VOID a tile is not there"); return
    a, b = (14, 10) if V26 else (4, 3)
    with Case("the folder and a group are on the display soon after the press") as k:
        k.there(True, "the tiles stand there"); rows = reel([[0, "light" if i % 2 else "dark"] + places_(t, w) for w, m in (("F19", a), ("Days", b)) for i in range(m)], secs=130); table(rows, "recorded")
        k.took(len(rows) >= 0.8 * (a + b), "%d of %d presses opened it" % (len(rows), a + b)); late = [r for r in rows if r[3] == "never" or float(r[3]) > 0.45]; k.right(len(late) <= 1, "wholly there within 0.45 s: %d of %d" % (len(rows) - len(late), len(rows)))
    with Case("the same without a recording, one picture 0.5 s after the press") as k:
        k.there(True, "the tiles stand there"); n = 8 if V26 else 4; rows = reel([[0, "dark"] + places_(t, "F19" if i % 2 else "Days") for i in range(n)], "still", secs=60); k.took(len(rows) >= 0.8 * n, "%d of %d presses opened it" % (len(rows), n)); k.right(all(r[3] != "never" for r in rows), "it is on the only picture: %d of %d" % (sum(r[3] != "never" for r in rows), len(rows)))
def second():
    section("an open folder on a second display"); prep(); dock(size=64); bare()
    with Case("on a second display, one picture 0.5 s after the press") as k:
        k.there(plugged("1920x1080"), "two displays"); sheets("Sheets:0,60,1920,880", "Other:1920,60,1920,880"); lay(layout(space(app("Calendar"), app("Notes"), T("folder", path=S + "/F19"), T("trash")))); nap(2); sh("open", "-a", SHEET); nap(0.5)
        k.there(len(docks()) == 2, "each with a dock"); at = tile("^F19$", 1); k.there(at and at[0] > 1920, "the folder in the dock of the second at %s" % (at,)); os.environ["SHOWN"] = "2"
        rows = reel([[0, "dark", "F19", at[0], at[1], 3, 6] for i in range(6)], "still", secs=60); k.took(len(rows) >= 4, "%d of 6 presses opened it" % len(rows)); k.right(all(r[3] != "never" for r in rows), "it is on the only picture: %d of %d" % (sum(r[3] != "never" for r in rows), len(rows)))
    os.environ.pop("SHOWN", None); unplugged(); nosheets()
