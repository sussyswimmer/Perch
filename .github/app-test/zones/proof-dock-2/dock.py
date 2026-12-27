# Temporary: what the group "dock" repaired: Calendar's icon, rests on an icon, Escape after the Trash, names at the ends, folders that are gone, the launcher's dates.
import datetime
from pt import *
import displays as ds
from displays import *
from rest_ import *
TRACE = "/tmp/perch-trace.log"; CAL = "/System/Applications/Calendar.app"
V26 = int((sh("sw_vers", "-productVersion") or "15").split(".")[0]) >= 26 if not FAKE else FAKE == "26"
def il(*a): return sh("iconlook", *a, t=40)
def since(t, most=60):
    """What the build for this test wrote down since then."""
    try: l = [x for x in open(TRACE, errors="replace").read().split("\n") if x and float(x.split(" ", 1)[0]) >= t - 0.05]
    except (OSError, ValueError): return []
    return ["%.3f %s" % (float(x.split(" ", 1)[0]) - t, x.split(" ", 1)[1]) for x in l][:most]
def told(t, most=60): [print("      |", x[:230]) for x in since(t, most)]
def traced(): return os.path.exists(TRACE)
def snap(r, name):
    """A picture of a part of the display."""
    SHOTS[0] += 1; f = "%s/%03d-%s.png" % (OUT, SHOTS[0], name); sh("screencapture", "-x", "-R%d,%d,%d,%d" % tuple(r), f, t=12); return f

def rising(c, t0):
    """The check says nothing of a tile while the dock is still on its way up: its window stands lower then."""
    if not traced(): return
    l = [x for x in since(t0, 9999) if "TELL true by check" in x]; low = [x for x in l if (m := re.search(r"window \([-\d.]+, ([-\d.]+),", x)) and float(m[1]) < -1]
    c.right(not low, "no icon was told of the pointer while the dock rose: %d of %d %s" % (len(low), len(l), low[:2]))

# --- rests
def edge_():
    """From the edge to an icon, and to the edge to stay there, with a dock that hides."""
    section("rests from the edge"); prep(); lay(pair()); sheets(APP)
    for blind, n in ((True, 12), (False, 20)) if traced() else ((False, 20),):
        put("proofBlind", "-bool", str(blind).lower()); nap(0.4)
        with Case("%d rests from the edge%s" % (n, " as it was before, without the check (this shows the fault)" if blind else "")) as c:
            T0 = time.time()
            up(c); i = tile("^Sheets$"); c.there(i and running("Sheets"), "the icon at %s and the app runs" % (i,)); hid, ups, came, lag = [], [], [], []
            for k in range(n):
                rest(); hid.append(bool(wait(lambda: not shown() and not preview(), 4))); nap(0.3); stay = 0.15 + 0.07 * (k % 5); t = time.time()
                move((i[0], 700)); move((i[0], 1079), 6); nap(stay); move(i, 2 + k % 3); t1 = time.time(); p = wait(preview, 1.8, 0.05); lag.append(time.time() - t1); came.append(bool(p)); ups.append(bool(shown()))
                if not p and not blind: print("   rest %d: none, stayed %.2f s at the edge, the dock is %s" % (k, stay, "up" if ups[-1] else "NOT up")); told(t, 40)
            c.took(all(hid), "each time the dock had hidden: %s" % marks(hid)); c.took(sum(ups) >= n * 0.7, "the dock came %d of %d times: %s" % (sum(ups), n, marks(ups)))
            r = [a for a, u in zip(came, ups) if u]; c.right(all(r) != blind, "with the dock up it came %d of %d times: %s, after %.1f s at most" % (sum(r), len(r), marks(came), max([l for l, a in zip(lag, came) if a] or [0])))
            c.right(all(ups), "the dock came at every touch of the edge"); rising(c, T0)
    sh("defaults", "delete", D, "proofBlind")
    with Case("the pointer reaches the edge and stays, 20 times") as c:
        s = scr(); w = docks()[0][0]; hid, came, held, lag = [], [], [], []; T0 = time.time()
        c.there(w["w"] > 200, "a dock %d wide at %d" % (w["w"], w["x"]))
        for k in range(20):
            rest(); hid.append(bool(wait(lambda: not shown(), 4))); nap(0.2); x = w["x"] + int(w["w"] * (0.1, 0.5, 0.9, 0.3)[k % 4]); y = s["h"] - 1 - k % 2; t = time.time()
            move((x, (300, 900)[k % 2]), 4); move((x, y), (2, 6, 14, 40)[k // 4 % 4]); t1 = time.time(); u = wait(shown, 1.5, 0.05); lag.append(time.time() - t1); came.append(bool(u))
            held.append(bool(u) and all([nap(0.25), shown()][1] for _ in range(4)))
            if not u or not held[-1]: print("   time %d at %d,%d: came %s, stayed %s" % (k, x, y, bool(u), held[-1])); told(t, 30)
        rising(c, T0); c.took(all(hid), "each time it had hidden: %s" % marks(hid)); c.right(all(came), "it came %d of 20 times: %s, after %.2f s at most" % (sum(came), marks(came), max(lag))); c.right(all(held), "and stayed as long as the pointer: %s" % marks(held))
def stand():
    section("rests on a standing dock"); put("autohide", "-bool", "false"); put("magnify", "-bool", "false"); lay(pair()); sheets(APP)
    def twenty(c):
        i = tile("^Sheets$"); c.there(i and running("Sheets"), "the icon at %s and the app runs" % (i,)); gone, came = [], []
        for k in range(20):
            gone.append(away() and not preview()); t = time.time(); move((i[0] + (k % 5 - 2) * 8, i[1] + (k % 3 - 1) * 10), 2 + 3 * (k % 6)); came.append(bool(wait(preview, 1.6, 0.05)))
            if not came[-1] and not blind: print("   rest %d: none" % k); told(t, 30)
        c.took(all(gone), "each time none was there before: %s" % marks(gone)); return came
    blind = False
    with Case("20 rests, the preview") as c: came = twenty(c); c.right(all(came), "it came %d of 20 times: %s" % (sum(came), marks(came))); c.right(away(), "and goes when the pointer leaves")
    if traced():
        put("proofBlind", "-bool", "true"); blind = True; nap(0.5)
        with Case("20 rests as it was before, without the check (this shows the fault)") as c: came = twenty(c); c.right(not all(came), "some bring nothing: %d of 20 %s" % (sum(came), marks(came)))
        sh("defaults", "delete", D, "proofBlind"); nap(0.5)
    with Case("a menu of the dock is open") as c:
        i, m = tile("^Sheets$"), tile("^Calculator$"); gone = away(); c.there(i and m and not preview(), "the icon at %s, no preview (%s)" % (i, gone)); rclick(m); nap(0.7); c.there(js("items"), "the menu of Calculator"); move(i, 12); nap(1.5); p = preview(); shot("menu-open")
        c.took(js("items"), "the pointer rests on the other icon with the menu open"); c.right(not p, "no preview comes"); puppet("key", "esc"); c.right(wait(preview, 2, 0.05), "it comes once the menu is closed"); away()
def names20(c, d, tiles, n):
    s = scr(d); at = {}
    for x in tiles: at[x] = tile("^%s$" % x, d); c.there(at[x] and not running(x), "%s at %s, not open" % (x, at[x]))
    rest(d); nap(0.8); none, came, went = {}, [], []
    box = lambda p: (p[0] - 45, p[1] - 66, 90, 28)
    for x in tiles: none[x] = snap(box(at[x]), "none-" + x)
    for k in range(n):
        x = tiles[k % len(tiles)]; t = time.time(); move(at[x], 2 + k % 7); nap(0.55); a = snap(box(at[x]), "name-%d-%s" % (d + 1, x)); rest(d); nap(0.55); b = snap(box(at[x]), "gone-%d-%s" % (d + 1, x)); p, q = differ(none[x], a), differ(none[x], b); came.append(p > 5); went.append(0 <= q < 1)
        if not came[-1] or not went[-1]: print("   rest %d on %s: %.1f %% other with the pointer on it, %.1f %% after" % (k, x, p, q)); told(t, 30)
        if k >= 3: [os.path.exists(f) and os.remove(f) for f in (a, b)]
    c.took(len(came) == n, "%d rests" % n); c.right(all(came), "the name came %d of %d times: %s" % (sum(came), n, marks(came))); c.right(all(went), "and went: %s" % marks(went))
def second():
    section("rests on two displays"); put("autohide", "-bool", "false"); put("magnify", "-bool", "false"); lay(layout(space(*[app(n) for n in "Calculator Notes Chess Maps Photos".split()]), space(*[app(n) for n in "Notes Chess Maps Photos".split()]))); sh("pkill", "-x", "Sheets")
    with Case("20 rests on a second display, the names") as c: c.there(plugged("1440x900"), "two displays"); names20(c, 1, ("Notes", "Photos", "Chess", "Maps"), 20)
    with Case("8 rests on the main one beside it") as c: c.there(len(screens()) == 2, "two displays"); names20(c, 0, ("Chess", "Photos", "Maps"), 8)
    unplugged()
def ways():
    section("ten ways up to a preview, with a dock that hides"); put("autohide", "-bool", "true"); put("magnify", "-bool", "false"); lay(pair()); sheets(APP)
    with Case("ten ways up to the preview, the dock hides") as c:
        up(c); i = tile("^Sheets$"); c.there(i and running("Sheets"), "the icon at %s" % (i,)); on, stay, went, tries = [], [], [], 0
        for k in range(10):
            away(); up(c); on.append(summon(i, preview, 2)); p = preview()
            if not p: stay.append(False); went.append(True); continue
            nap(0.5); p = preview() or p; t = time.time(); move((i[0], p["y"] + p["h"] - (20, 60, 100)[k % 3]), (3, 8, 20, 14)[k % 4]); stay.append(all([preview(), nap(0.2)][0] for _ in range(8))); went.append(away())
            if not stay[-1]: told(t, 40)
        c.took(all(on), "the preview was there each time: %s" % marks(on)); c.right(all(stay), "it stays while the pointer is on it: %s" % marks(stay)); c.right(all(went), "and goes after it: %s" % marks(went))
    def slow(k, old, secs):
        """The preview stands, and the pointer goes up to it in so many seconds."""
        put("proofOld", "-bool", str(old).lower()); away(); up(c); i = tile("^Sheets$"); ok = summon(i, preview, 3); nap(0.5); p = preview()
        if not ok or not p: return None, None
        t = time.time(); print("  ", tk("glide", i[0], p["y"] + p["h"] - 20, secs)); on = all([preview(), nap(0.2)][0] for _ in range(6)); told(t, 14); return bool(on), away()
    for old, n, name in ((False, (1.3, 1.6, 1.9, 2.2, 2.6), "a slow way up to the preview"), (True, (1.6, 2.2), "a slow way up as it was before (this shows the fault)")) if traced() else ((False, (1.3, 1.6, 1.9, 2.2, 2.6), "a slow way up to the preview"),):
        with Case(name) as c:
            c.there(running("Sheets"), "the app runs"); r = [slow(k, old, s) for k, s in enumerate(n)]; c.took(all(x is not None for x, _ in r), "the preview was there each time, %d ways" % len(r))
            if old: c.right(not all(x for x, _ in r), "it closes under way at least once: %s" % marks([x for x, _ in r]))
            else: c.right(all(x for x, _ in r), "it stays until the pointer is on it: %s" % marks([x for x, _ in r])); c.right(all(g for _, g in r), "and goes after it: %s" % marks([g for _, g in r]))
    put("proofOld", "-bool", "false")
    with Case("the pointer stops halfway to the preview") as c:
        away(); up(c); i = tile("^Sheets$"); c.there(summon(i, preview, 3), "a preview"); nap(0.5); p = preview(); c.there(p, "it stands at %s" % (p,)); y = p["y"] + p["h"] + 8; t = time.time(); print("  ", tk("glide", i[0], y, 0.6)); c.took(True, "the pointer rests 8 points under it"); g = wait(lambda: not preview(), 2.5, 0.05); c.right(g, "it closes, %.1f s after" % (time.time() - t)); told(t, 14); away()
    put("autohide", "-bool", "false")

# --- Escape after the Trash
def under(*pts): return tk("under", *[c for p in pts for c in p]).split()
def grid_():
    """Whose window a press goes to, over the open folder and beside it: o is Perch, x another one."""
    w = pane(); xs, ys = range(700, 1350, 60), (300, 590, 640, 700, 760, 820, 880, 940); u = under(*[(x, y) for y in ys for x in xs]); k = len(xs)
    rows = ["".join("o" if q.startswith("Perch") else "x" for q in u[i * k:i * k + k]) for i in range(len(ys))]; print("   a press goes to:", " ".join(rows)); return "".join(rows)
# in front, the whole window takes presses, how the keys come back (1 as it was, 0 as it is now, 2 and 3 other ways), the file from the pasteboard, when Escape is pressed after the button came up
F, G = "Finder", "Sheets"
TRIES = [(F, 1, 0, 0, .5), (F, 0, 0, 0, .3), (F, 1, 1, 0, .5), (F, 1, 0, 0, .15), (F, 0, 0, 0, .5), (F, 1, 0, 0, .3), (F, 1, 1, 0, .3), (F, 1, 0, 0, .7),
         (G, 1, 0, 0, .3), (G, 0, 0, 0, .5), (G, 1, 1, 0, .3), (G, 1, 0, 0, .5), (G, 0, 0, 0, .15), (G, 1, 0, 0, .15), (G, 1, 1, 0, .5), (G, 1, 0, 0, .9)]
def once(n, front, whole_, way, board, secs):
    """One file onto the Trash and Escape after it. Says what came of it; "why" when it cannot be judged."""
    put("proofKeys", "-int", str(way)); put("proofWhole", "-bool", str(bool(whole_)).lower()); put("proofBoard", "-bool", str(bool(board)).lower())
    r = dict(front=front, whole=whole_, way=way, board=board, secs=secs, why="", closed=None, gone=None, held=None, x=0, leak=[])
    def no(w): r["why"] = w; print("   cannot be judged:", w); return r
    print("\n   try %d: %s in front, whole %d, keys %d, board %d, Escape after %.2f s (%s)" % (n, front, whole_, way, board, secs, time.strftime("%T")))
    if front == F: sh("pkill", "-x", G); tell("Finder", "close every window", "activate"); nap(0.8)
    else:
        if not running(G): sheets("Sheets:1200,160,420,300")
        click((1400, 300)); nap(0.4)
    if puppet("front") != front: return no("%s is in front" % puppet("front"))
    if not shut(): return no("a folder was open")
    at = tile("^F19$"); click(at)
    if not at or not wait(pane, 3): return no("the folder at %s does not open" % (at,))
    nap(0.6); left = [says(q) for q in cells() if re.match(r"note \d+\.txt", says(q))]
    if len(left) < 10: return no("only %s in it" % left)
    name = left[(n * 7) % len(left)]; a = cell(name)
    if not a or not os.path.exists(S + "/F19/" + name): return no("%s is not there" % name)
    r["x"] = grid_().count("x"); had = under(a); t = time.time(); m = len(lines()); d = drag(a, tile(BIN), secs=(0.6, 0.3)[n % 2], esc=secs)
    r["held"] = carried(d, name); print("   %s at %s, a press there goes to %s, the drag carried %s" % (name, a, had, d["files"]))
    if not r["held"]: told(t, 25); shot("not-held-%d" % n); return no("the press did not take hold of the file")
    if not wait(lambda: intrash(name), 3): told(t, 25); return no("it is not in the Trash")
    r["gone"] = not os.path.exists(S + "/F19/" + name); r["closed"] = bool(wait(lambda: not pane(), 1.2, 0.1)); r["leak"] = [q for q in lines()[m:] if "KEY 53" in q]
    print("   it lies in the Trash, %s its folder, and the folder %s%s" % ("no longer in" if r["gone"] else "STILL IN", "closed" if r["closed"] else "STAYED OPEN", ", the key went to %s" % front if r["leak"] else ""))
    if not r["closed"]: shot("stayed-%d" % n); tk("escape"); print("   a second Escape, 1.5 s later: %s" % ("closes it" if wait(lambda: not pane(), 1.2, 0.1) else "does not close it either"))
    told(t, 45); return r
def trash():
    section("Escape after a file went onto the Trash tile"); prep(); fresh(S + "/F19", ["note %d.txt" % i for i in range(1, 46)]); put("autohide", "-bool", "false"); lay(one()); idle()
    with Case("the key works: Escape without a drag") as c: c.there(tile("^F19$"), "the folder"); click(tile("^F19$")); c.there(wait(pane, 3), "it is open"); nap(0.6); c.took(tk("escape") == "pressed", "Escape"); c.right(wait(lambda: not pane(), 1.5, 0.1), "it closes the folder")
    all_ = []
    for n, v in enumerate(TRIES if traced() else [(f, 0, 0, 0, s_) for f in (F, G) for s_ in (.15, .3, .5, .7, .9)], 1):
        try: all_.append(once(n, *v))
        except Exception as e: print("   the try broke:", repr(e)[:200], "line", traceback.extract_tb(e.__traceback__)[-1].lineno)
        shut()
    for k in ("proofKeys", "proofWhole", "proofBoard"): sh("defaults", "delete", D, k)
    sh("pkill", "-x", G); good = [r for r in all_ if not r["why"]]; say = lambda rs: " ".join("%s%.2f%s" % (r["front"][0], r["secs"], "+" if r["closed"] else "-") for r in rs)
    def judge(name, way, want, f):
        rs = [r for r in good if r["way"] == way]
        with Case(name) as c: c.there(all_, "%d tries, %d can be judged" % (len(all_), len(good))); c.took(len(rs) >= want, "%d files went onto the Trash" % len(rs)); f(c, rs)
    if traced(): judge("Escape after the Trash with the keys as they were (this shows the fault)", 1, 3, lambda c, rs: c.right(not all(r["closed"] for r in rs), "the folder stays open at least once: " + say(rs)))
    judge("Escape after the Trash", 0, 7, lambda c, rs: (c.right(all(r["closed"] for r in rs), "it closes the folder every time: " + say(rs)), c.right(not any(r["leak"] for r in rs), "and never reaches the app in front")))
    with Case("the file itself goes to the Trash") as c: c.there(all_, "the folder"); c.took(len(good) >= 4, "%d files" % len(good)); c.right(all(r["gone"] for r in good), "none is left in its folder: " + "".join("+" if r["gone"] else "-" for r in good))
    twice(); presses()
def opened(c):
    c.there(shut(), "no folder is open"); at = tile("^F19$"); click(at); c.there(wait(pane, 3), "the folder is open"); nap(0.6); return [n for n in (says(q) for q in cells()) if re.match(r"note \d+\.txt", n)]
def twice():
    """Two files one right after the other: the second drag begins while the first file still lands."""
    put("proofWhole", "-bool", "true"); finder(S + "/Desk")
    for secs in (.3, .6):
        with Case("two files onto the Trash one right after the other, Escape %.1f s later" % secs) as c:
            left = opened(c); a, b = left[1], left[8]; p, q, bin_ = cell(a), cell(b), tile(BIN); c.there(p and q and bin_, "%s at %s, %s at %s" % (a, p, b, q)); t = time.time(); drag(p, bin_, secs=0.3); d = drag(q, bin_, secs=0.3, esc=secs)
            c.took(wait(lambda: intrash(a) and intrash(b), 3), "both lie in the Trash: %s, %s, the second drag carried %s" % (intrash(a), intrash(b), d["files"])); c.right(wait(lambda: not pane(), 1.2, 0.1), "Escape closes the folder"); told(t, 45)
    with Case("a file is let go beside the open folder") as c:
        left = opened(c); a = left[2]; p = cell(a); t = time.time(); d = drag(p, (250, 300), secs=0.3, esc=0.5); c.took(carried(d, a), "%s was let go there" % a); c.right(os.path.exists(S + "/F19/" + a) and not intrash(a), "it stays where it was"); c.right(wait(lambda: not pane(), 1.2, 0.1), "Escape closes the folder"); told(t, 30)
    sh("defaults", "delete", D, "proofWhole")
def presses():
    """A press on every file of the first two rows: does it take hold of it? With the folder's window as it is, and with one that takes every press."""
    for w in (0, 1) if traced() else (0,):
        put("proofWhole", "-bool", str(bool(w)).lower())
        with Case("a press on a file of the open folder takes hold of it" + (", the whole window takes presses" if w else "")) as c:
            left = opened(c)[:12]; held, x = [], grid_().count("x"); rows = cells(); at = {n: next((mid(r) for r in sorted(rows, key=lambda r: -r["w"]) if says(r) == n and r["w"] > 20), None) for n in left}; free = (pane()["x"] + 300, 300)
            for n in left:
                if not pane(): click(tile("^F19$")); wait(pane, 3); nap(0.5)
                d = drag(at[n], free, secs=0.12); held.append(carried(d, n)); nap(0.35)
            c.took(len(held) >= 10, "%d presses" % len(held)); c.right(all(held), "every one: " + marks(held)); c.right(not x, "and no place in it belongs to another window: %d" % x); shut()
    sh("defaults", "delete", D, "proofWhole")

# --- names at the ends
def pads(f, w, h, word):
    """Free at the left and the right of the letters, where the pane begins and ends, what it says."""
    o = il("pads", f, 0, 0, w, h, word).split(" ", 4)
    try: return (*map(int, o[:4]), o[4])
    except (ValueError, IndexError): return (-1, -1, -1, -1, "nothing")
def whole(p): return p[2] >= 0 and p[3] - p[2] > 15 + 4 * len(p[4]) and p[0] >= 7 and p[1] >= 7
def ends():
    section("the names at the ends of a full dock"); put("autohide", "-bool", "false")
    with Case("the measure itself") as c:
        p = pads(Z + "/cut.png", 300, 60, "Settings"); c.there(p[3] > p[2] > 0, "the name in the picture of the dock before: %s" % (p,)); c.took(True, "measured"); c.right(not whole(p), "it counts as cut off")
    A = "/System/Applications/"; names = [d + n for d in (A, A + "Utilities/") for n in sorted(os.listdir(d)) if n.endswith(".app") and n not in ("System Settings.app", "Migration Assistant.app", "Calculator.app", "Launchpad.app", "Apps.app")] if not FAKE else ["/A%d.app" % i for i in range(60)]
    full = lambda n: [app(A + "Utilities/Migration Assistant.app")] + [app(x) for x in names[:n - 2]] + [app(A + "System Settings.app")]
    def look_(c, d, n):
        s = scr(d); c.there(s, "the display is %s" % s); k = docks(); t = k[d][1] if d < len(k) else []; c.there(len(t) >= n, "%d tiles, from %s to %s" % (len(t), t and says(t[0]), t and says(t[-1]))); w = k[d][0]; done = 0
        for r, x in ((t[0], "Migration Assistant"), (t[-1], "System Settings"), (t[-2], says(t[-2]))):
            q = mid(r); rest(d); nap(0.4); move(q, 8); nap(0.7); lo = max(q[0] - 170, s["x"]); hi = min(q[0] + 170, s["x"] + s["w"]); f = snap((lo, r["y"] - 100, hi - lo, 90), "end-%d-%s" % (d + 1, x.split()[0])); p = pads(f, hi - lo, 90, x.split()[0][:5]); done += p[2] >= 0
            c.right(whole(p) and p[4].strip().lower() == x.lower(), "%s is whole: %d free at the left of the letters, %d at the right, from %d to %d of the display, reads %s" % (x, p[0], p[1], lo - s["x"] + p[2], lo - s["x"] + p[3], p[4]))
            shot("end-whole-%d-%s" % (d + 1, x.split()[0]), d + 1)
        c.took(done == 3, "three names were there: %d" % done)
    n = min((scr() or dict(w=1920))["w"] // 37, len(names) + 2)
    for m in ("false", "true"):
        put("magnify", "-bool", m); lay(layout(space(*full(n)), space(app("Notes"))))
        with Case("%d apps on the main display, %s" % (n, "icons that grow" if m == "true" else "icons that do not grow")) as c: look_(c, 0, n)
    put("magnify", "-bool", "false"); lay(layout(space(app("Notes")), space(*full(36))))
    with Case("36 apps on a second display") as c: c.there(plugged("1440x900"), "two displays"); look_(c, 1, 36)
    unplugged()

# --- a folder that is gone
def gone():
    section("a folder tile whose folder is gone"); put("autohide", "-bool", "false"); g, k = S + "/Going", S + "/Closed"; fresh(g, ["a.txt"]); fresh(k, ["b.txt"]); lay(layout(space(app("Calculator"), T("folder", path=g), T("folder", path=k), T("trash")))); idle()
    words = lambda: [says(r) for r in cells()]
    with Case("a folder is deleted") as c:
        i = tile("^Going$"); c.there(i, "its tile at %s" % (i,)); m = items(i); esc(); c.there("Open in Finder" in m, "its menu has Open in Finder: %s" % m[:4]); click(i); c.there(wait(lambda: "a.txt" in words(), 4) and "Open in Finder" in words(), "open, it shows its file and the button"); c.there(shut(), "closed"); idle(); box = (i[0] - 28, i[1] - 28, 56, 56); a = snap(box, "folder-there")
        shutil.rmtree(g); nap(0.5); move(i); nap(0.6); idle(); b = snap(box, "folder-gone"); c.took(not os.path.exists(g), "the folder is deleted"); x = differ(a, b); c.right(0 <= x < 2, "the tile has the picture of a folder: %.1f %% other" % x)
        m = items(i); shot("folder-gone-menu"); esc(); c.right(m and "Open in Finder" not in m, "its menu has no Open in Finder: %s" % m); click(i); w = wait(lambda: [x for x in words() if "moved or deleted" in x] and words(), 4); shot("folder-gone-open"); c.right(w, "open, it says what is wrong: %s" % (w or words())); c.right(w and "Open in Finder" not in w, "and has no Open in Finder"); c.right(w and any("Remove from Dock" in x for x in w), "and a button to remove the tile"); shut()
    with Case("a folder Perch may not read") as c:
        i = tile("^Closed$"); os.chmod(k, 0); c.there(i, "its tile at %s" % (i,)); click(i); w = wait(lambda: [x for x in words() if "No access" in x] and words(), 4); c.took(w, "it says so: %s" % (w or words())); c.right(w and "Open in Finder" in w, "Open in Finder is there"); shot("folder-shut"); shut(); os.chmod(k, 0o755)

# --- Calendar's icon
def icon_in_list(c, f):
    """The icon beside the first answer of the launcher is nearer to today's picture than to the one macOS hands out."""
    o = il("nearest", f, 580, 250, 480, 150, OUT + "/icons/ours-today.png", OUT + "/icons/ws-Calendar.png"); print("   the nearest place:", o); o = o.split()
    c.right(len(o) == 4 and float(o[2]) < float(o[3]), "the icon at %s looks like today's: %s off, the other one %s" % (tuple(o[:2]), *(o[2:] if len(o) == 4 else ("?", "?"))))
def style_():
    """The icon style of macOS 26 changes while Perch runs."""
    section("another icon style while Perch runs"); G = lambda k, *v: sh("defaults", "write", "-g", k, *v); put("autohide", "-bool", "false"); put("magnify", "-bool", "false"); put("iconSize", "-float", "64"); put("proofIcons", "-bool", "true")
    lay(layout(space(app("Calendar"), app("Notes"), app("Clock"), T("trash")))); idle()
    def light(name):
        a, b = tile("^Calendar$"), tile("^Notes$"); idle(); f = snap((a[0] - 40, a[1] - 40, 260, 76), "style-" + name); g = f; m = lambda x, y, w, h: float((il("mean", g, x, y, w, h).split() or ["-1"])[0]); dx = b[0] - a[0]
        r = m(40 - 24, 40 - 4, 4, 12), m(40 + dx - 8, 40 + 8, 16, 8); print("   %s: the paper of Calendar %.2f, of Notes %.2f" % (name, *r)); return r
    def turn(v, secs=14):
        t = time.time(); (G("AppleIconAppearanceTheme", v) if v else sh("defaults", "delete", "-g", "AppleIconAppearanceTheme")); nap(secs); told(t, 9); return t
    try:
        with Case("the icons go along with another style") as c:
            a = light("before"); c.there(a[0] > 0.8 and a[1] > 0.8, "both are light"); turn("RegularDark"); b = light("dark"); w = [x for x in since(time.time() - 8) if "ICONS style RegularDark" in x]; c.took(w, "Perch sees the other style: %s" % w[-1:])
            if b[1] > 0.5: print("   not yet; the service for icons is started anew"); sh("killall", "iconservicesagent"); G("AppleIconAppearanceTheme", "ClearDark"); nap(5); turn("RegularDark", 9); b = light("dark-2")
            c.right(b[0] < 0.4, "Calendar is dark: %.2f" % b[0]); c.right(b[1] < 0.4, "Notes is dark: %.2f" % b[1]); turn(""); a = light("back"); c.right(a[0] > 0.8 and a[1] > 0.8, "and both are light again")
        put("proofStill", "-bool", "true")
        with Case("another style without the change (what it was before)") as c:
            a = light("still-before"); c.there(a[0] > 0.8 and a[1] > 0.8, "both are light"); turn("RegularDark"); b = light("still-dark"); c.took(True, "the style is another one"); c.right(True, "Calendar %.2f, Notes %.2f" % b)
        sh("defaults", "delete", D, "proofStill"); turn("", 5)
        t = time.time(); G("AppleIconAppearanceTheme", "RegularAutomatic"); sh("osascript", "-e", 'tell application "System Events" to tell appearance preferences to set dark mode to true', t=15); nap(9); told(t, 8); light("automatic-dark"); sh("osascript", "-e", 'tell application "System Events" to tell appearance preferences to set dark mode to false', t=15); nap(6); light("automatic-light")
    finally: sh("defaults", "delete", "-g", "AppleIconAppearanceTheme"); [sh("defaults", "delete", D, k) for k in ("proofStill", "proofIcons", "iconSize")]
def day(d=None): d = d or datetime.date.today(); return str(d.day), (d.strftime("%a") if V26 else d.strftime("%b").upper())
def reads(f): o = il("ocr", f).translate(str.maketrans("МоТеАСЅа", "MoTeACSa")); print("      reads:", o); return o     # an M is taken for a Russian one
def shows(o, d=None):
    n, w = day(d); return bool(re.search(r"(?<!\d)%s(?!\d)" % n, o)) and w.lower() in o.lower()
def icon(at, name, half=28): move((300, 300)); nap(0.4); return snap((at[0] - half, at[1] - half, 2 * half, 2 * half), "cal-" + name)
def calendar():
    section("Calendar's icon"); put("autohide", "-bool", "false"); put("magnify", "-bool", "false"); put("iconSize", "-float", "64"); sh("pkill", "-x", "Calendar")
    days = lambda: layout(space(app("Calendar"), app("Notes"), group("Days", "Calendar", "Clock"), T("trash")), space(app("Calendar"), app("Notes"))); lay(days()); f0 = OUT + "/cal-from-macos.png"; il("ws", CAL, f0, 256)
    print("   today: %s" % (day(),))
    with Case("today on it, in the dock and in a group") as c:
        c.there(os.path.exists(f0) and not shows(reads(f0)), "macOS hands out one without today"); i = tile("^Calendar$"); c.there(i, "the icon at %s" % (i,)); o = reads(icon(i, "dock")); c.took(o != "", "it can be read"); c.right(shows(o), "it says %s: %s" % (" ".join(day()), o)); g = tile("^Days"); c.there(g, "a group at %s" % (g,)); icon(g, "group-tile")
        click(g); k = wait(lambda: cell("Calendar"), 4); nap(0.8); c.there(k, "the group is open, Calendar at %s" % (k,)); shot("cal-group-open"); o = reads(snap((k[0] - 40, k[1] - 100, 80, 130), "cal-group")); c.right(shows(o), "in the open group too: %s" % o); shut()
    with Case("today on it, on a second display") as c:
        c.there(plugged("1440x900"), "two displays"); i = tile("^Calendar$", 1); c.there(i, "the icon at %s" % (i,)); o = reads(icon(i, "second")); c.took(o != "", "it can be read"); c.right(shows(o), "it says today: %s" % o)
    unplugged()
    with Case("today on it, in the launcher and the switcher") as c:
        puppet("key", "alt+space"); nap(0.9); puppet("type", "calendar"); nap(1.2); f = shot("launcher-calendar"); o = il("ocr", f, 400, 100, 1120, 760); print("   the launcher reads:", o[:400]); c.there(o.lower().count("calendar") > 2 and "Application" in o, "it is typed and listed"); c.took(True, "the launcher answers"); l = [r for r in find("^Calendar$") if r["y"] < 800 and r["w"] > 8]; print("   in the list at", [(r["role"], r["x"], r["y"], r["w"], r["h"]) for r in l][:6]); esc(); esc(); icon_in_list(c, f)
        sh("open", "-a", "Calendar"); sh("open", "-a", "Notes"); nap(4); p = subprocess.Popen(["puppet", "hold", "cmd", "--"] + ["tab"] * 8) if not FAKE else None; nap(1.5); f = shot("switcher"); p and p.wait(); o = il("ocr", f, 0, 200, 1920, 700); print("   on the switcher: %s" % o[:400]); note("the switcher is judged by the picture"); [sh("pkill", "-x", x) for x in ("Calendar", "Notes")]
    t0, m0 = time.time(), time.monotonic(); right_time = lambda: datetime.datetime.fromtimestamp(t0 + time.monotonic() - m0)
    def setclock(d): sh("sudo", "date", d.strftime("%m%d%H%M%Y.%S"))
    try:
        with Case("midnight passes") as c:
            i = tile("^Calendar$"); n = right_time(); setclock(n.replace(hour=23, minute=59, second=48)); before = datetime.date.today(); nap(1.5); o = reads(icon(i, "before-midnight")); c.there(shows(o, before), "before midnight it says %s: %s" % (day(before), o)); wait(lambda: datetime.date.today() != before, 20, 0.5); nap(2.5); c.took(datetime.date.today() != before, "it is %s now" % datetime.datetime.now()); o = reads(icon(i, "after-midnight")); c.right(shows(o), "it says %s: %s" % (day(), o)); shot("after-midnight")
        setclock(right_time()); nap(2)
        with Case("the clock is set to another month") as c:
            i = tile("^Calendar$"); o = reads(icon(i, "clock-before")); c.there(shows(o), "it says %s: %s" % (day(), o)); was = datetime.date.today(); setclock(right_time() + datetime.timedelta(days=6)); c.took(datetime.date.today() != was, "the date is %s" % datetime.date.today()); nap(3); o = reads(icon(i, "clock-after")); c.right(shows(o), "it says %s: %s" % (day(), o))
    finally: setclock(right_time()); nap(2)
    with Case("another time zone, where it is another day") as c:
        i = tile("^Calendar$"); o = reads(icon(i, "zone-before")); c.there(shows(o), "it says %s: %s" % (day(), o)); was = sh("sudo", "systemsetup", "-gettimezone").split(": ")[-1]; z = "Pacific/Kiritimati" if time.gmtime().tm_hour >= 11 else "Pacific/Pago_Pago"; u = datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(hours=14 if "Kiri" in z else -11); before = datetime.date.today(); sh("sudo", "systemsetup", "-settimezone", z); nap(4)
        try: c.took(sh("date", "+%d") == u.strftime("%d") and u.date() != before, "it is the %s there" % u.date()); o = reads(icon(i, "zone-after")); c.right(shows(o, u.date()), "it says %s: %s" % (day(u.date()), o))
        finally: sh("sudo", "systemsetup", "-settimezone", was or "GMT"); nap(2)
    quit(); put("AppleLanguages", "-array", "fr-FR"); start()
    with Case("in French") as c:
        i = tile("^(Calendar|Calendrier)$"); c.there(i, "the icon at %s" % (i,)); o = reads(icon(i, "french")); c.took(o != "", "it can be read"); c.right(re.search(r"(?<!\d)%s(?!\d)" % day()[0], o), "the day is on it: %s" % o); note("the word is judged by the picture")
    quit(); put("AppleLanguages", "-array", "fa-IR"); put("AppleLocale", "fa_IR@calendar=gregorian"); start(); i = tile("Calendar|تقویم", 0) or tile(".", 0); i and icon(i, "persian-gregorian"); sh("defaults", "delete", D, "AppleLocale")
    quit(); sh("defaults", "delete", D, "AppleLanguages"); os.makedirs(SUP + "/Icons", exist_ok=True); shutil.copy(Z + "/blue.png", SUP + "/Icons/proof.png"); put("customIcons", "-dict", CAL, "proof.png"); start()
    with Case("an icon chosen in Perch stays") as c:
        i = tile("^Calendar$"); c.there(i and "proof.png" in sh("defaults", "read", D, "customIcons"), "one is chosen"); f = icon(i, "custom", 14); m = il("mean", f).split(); c.took(len(m) == 3, "its color is %s" % m); c.right(len(m) == 3 and float(m[2]) > 0.7 and float(m[0]) < 0.3, "it is the blue one")
    quit(); sh("defaults", "delete", D, "customIcons"); sh("defaults", "delete", D, "iconSize"); start()

# --- the launcher's dates
def dates():
    section("the launcher's dates"); f = lambda d: "%d day%s" % (d, "" if d == 1 else "s"); t = datetime.date.today(); y = next(y for y in range(t.year, t.year + 9) if y % 4 == 0 and (y % 100 or y % 400 == 0) and datetime.date(y, 2, 29) >= t); x = datetime.date(t.year, 12, 25); x = x if x >= t else x.replace(year=t.year + 1)
    from zoneinfo import ZoneInfo
    five = datetime.datetime.now().astimezone().replace(hour=17, minute=0); there = five.astimezone(ZoneInfo("Asia/Tokyo")).strftime("%-I:%M %p")
    leap = f((datetime.date(y, 2, 29) - t).days); tight = lambda w: re.sub(r"[^a-z0-9:]", "", w.lower())
    for q, want in (("days until feb 29", leap), ("days until 02/29", leap), ("days until dec 25", f((x - t).days) if x != t else "Today"), ("5pm in tokyo", there)):
        with Case("the launcher: " + q) as c:
            puppet("key", "alt+space"); nap(0.8); puppet("type", q); nap(1); p = shot("launcher-" + re.sub(r"\W", "-", q)); o = il("ocr", p, 580, 240, 760, 260); esc(); esc(); nap(0.4); print("   it reads:", o[:300]); c.there(tight(q) in tight(o), "it is typed"); c.took(len(o) > len(q) + 6, "the launcher answers"); c.right(tight(want) in tight(o), "%s: %s" % (want, o[:160]))
    o = sh("/Applications/Perch.app/Contents/MacOS/Perch", "--calc-check", t=90); print("  ", "\n   ".join(o.split("\n")[-6:] + [l for l in o.split("\n") if "FAIL" in l][:10])); 
    with Case("the calculator's own check") as c: c.there(o, "it ran"); c.took("checks" in o, "to its end"); c.right("All " in o.split("\n")[-1] and "passed" in o.split("\n")[-1], o.split("\n")[-1])
