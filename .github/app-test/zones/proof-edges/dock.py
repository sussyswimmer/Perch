# The dock: the first group after a restart, rests on icons, open folders, Calendar beside the real Dock, tiles added, moved and removed, and all of it after a restart.
from world import *
SHEETS = (700, 560, 700, 380)          # where an open folder of the main dock stands
READ = (700, 560, 700, 418)            # the same down to the numbers of the Spaces: the names of a small group stand low
def words_in(f, names, r=READ):
    """Which of these names are read in that part of the picture."""
    o = ocr(f, *r); got = letters(o); return [n for n in names if letters(n) in got], o

# --- the first group after a restart
def first():
    section("the first group after a restart of Perch"); prep(); dock(size=64); nosheets(); bare(True)
    a, b = ("Days", ("Calendar", "Clock")), ("First", ("Dummy", "Acorn", "Birch"))
    lay(layout(space(app("Calendar"), app("Notes"), group(a[0], *a[1]), group(b[0], *[APPS + "/%s.app" % n for n in b[1]]), T("trash")), space(app("Calendar"), app("Notes"))))
    # which group, how long Perch has been up, whether another program is in front
    for k, ((label, names), secs, front) in enumerate(((a, 1.0, 0), (b, 1.0, 1), (a, 0.2, 0), (b, 3.0, 0), (a, 1.0, 1)), 1):
        with Case("restart %d, the group %s" % (k, label)) as c:
            old = pid(); gone = goodbye(); t0 = time.time(); p = start(settle=secs, windowless=secs > 0.5); c.there(old and gone and p and p != old, "Perch %d quit and %d is the one now" % (old, p))
            if front: sheets(APP)
            else: nosheets(); bare(True)
            if secs < 0.5: print("      Settings, which opens with Perch, is there:", bool(wait(lambda: [w for w in wins() if w["name"] == "Perch Settings"], 2.5, 0.1))); nap(0.5)      # it stays open behind the group, on both pictures
            move((300, 300)); nap(0.4); f0 = shot("restart-%d-closed" % k); at = tile("^%s" % label); c.there(at and not pane(), "its tile at %s, nothing is open" % (at,))
            click(at); print("      pressed %.1f s after the start" % (time.time() - t0)); w = wait(pane, 3, 0.05); nap(0.9); seen = [n for n in names if cell(n)]; f1 = shot("restart-%d-open" % k); c.took(True, "a press on it"); c.right(w and len(seen) == len(names), "it is open for VoiceOver, with %s" % (", ".join(seen) or "nothing"))
            on, o = words_in(f1, names); d = differ(f0, f1, SHEETS); print("      reads: %s; %.1f %% other than before the click" % (o[:160], d))
            ok = len(on) == len(names) and d > 5; c.right(ok, "and on the display: %s, %.0f %% other" % (", ".join(on) or "nothing of it", d))
            if not ok:
                q = pane(); print("      the window:", q); f = "%s/%03d-restart-%d-the-window-alone.png" % (OUT, SHOTS[0], k); q and sh("screencapture", "-x", "-o", "-l%d" % q["num"], f, t=12); print("      alone it reads:", ocr(f)[:160] if os.path.exists(f) else "no picture")
                for s_ in (1.5, 3): nap(s_); print("      %.1f s later it reads: %s" % (s_, words_in(shot("restart-%d-later" % k), names)[1][:160]))
            esc(); c.right(wait(lambda: not pane(), 2), "Escape closes it"); nap(0.4); f2 = snap((0, 0, 1920, 1080), "restart-%d-after" % k); d = differ(f0, f2, SHEETS); c.right(0 <= d < 1, "and it leaves the display: %.1f %% other" % d); ok and 0 <= d < 1 and drop(f2)
            if not ok:
                click(at); wait(pane, 3, 0.05); nap(0.9); print("      the second time it reads:", words_in(shot("restart-%d-again" % k), names)[1][:160]); shut()

# --- rests on icons
def pair(): return layout(space(app("Calculator"), app(SHEET), T("digitalClock"), T("folder", path=S + "/F19"), T("pomodoro", "medium"), T("trash")), space(app("Notes"), T("digitalClock"), T("trash")))
def five(): return layout(space(*[app(n) for n in "Calculator Notes Chess Maps Photos".split()], app(SHEET), T("trash")), space(*[app(n) for n in "Notes Chess Maps Photos".split()], app(SHEET), T("dotClock", "medium"), T("trash")))
def previews(c, n=12, hides=False):
    """Rests on the icon of the running app: the pane with its window comes each time, and goes."""
    if hides: up(c)
    i = tile("^Sheets$"); c.there(i and running("Sheets"), "the icon at %s and the app runs" % (i,)); gone, ups, came, went, lag, seen = [], [], [], [], [], []
    r = (i[0] - 110, i[1] - 230, 220, 150)
    for k in range(n):
        if hides: rest(); gone.append(bool(wait(lambda: not shown() and not preview(), 4))); nap(0.3)
        else: gone.append(away() and not preview())
        f0 = snap(r, "preview-none") if k % 4 == 0 else None; stay = 0.15 + 0.07 * (k % 5)
        if hides: move((i[0], 700)); move((i[0], 1079), 6); nap(stay); move(i, 2 + k % 3)
        else: move((i[0] + (k % 5 - 2) * 8, i[1] + (k % 3 - 1) * 10), 2 + 3 * (k % 6))
        t = time.time(); p = wait(preview, 1.8, 0.05); lag.append(time.time() - t); came.append(bool(p)); ups.append(bool(shown()))
        if f0: nap(0.7); f1 = snap(r, "preview-%d" % (k + 1)); seen.append(differ(f0, f1)); drop(f0)
        if not p: print("   rest %d: none%s" % (k + 1, ", stayed %.2f s at the edge, the dock is %s" % (stay, "up" if ups[-1] else "NOT up") if hides else "")); shot("no-preview-%d" % (k + 1))
    shot("preview-last"); c.took(all(gone) and len(came) == n, "%d rests, each time none was there before: %s" % (n, marks(gone))); c.right(all(came), "it came %d of %d times: %s, after %.1f s at most" % (sum(came), n, marks(came), max(lag)))
    c.right(seen and min(seen) > 5, "and is on the display: %s %% other there" % seen); c.right(all(ups), "the dock is up each time: %s" % marks(ups)); c.right(away(), "it goes when the pointer leaves")
def names_(c, d, tiles, n=12, hides=False, runs=()):
    """Rests on icons: the name comes over each of them, and goes."""
    s = scr(d); at = {}
    if hides: up(c, d)
    for x in tiles: at[x] = tile("^%s$" % x, d); c.there(at[x] and bool(running(x)) == (x in runs), "%s at %s, %s" % (x, at[x], "open" if x in runs else "not open"))
    box = lambda p: (p[0] - 45, p[1] - 66, 90, 28); off = tile("^[Tt]rash$", d); c.there(off, "the Trash at %s, to rest on in between" % (off,))
    none, bare, came, went, ups, gone, said = {}, {}, [], [], [], [], []
    move(off, 6); nap(0.8)
    for x in tiles: none[x] = snap(box(at[x]), "none-" + x)          # the pointer is on the dock, on another tile
    rest(d); nap(0.8 if not hides else 1.8)
    for x in tiles: bare[x] = snap(box(at[x]), "bare-" + x)
    for k in range(n):
        x = tiles[k % len(tiles)]
        if hides: rest(d); gone.append(bool(wait(lambda: not shown(d), 4))); nap(0.2); move((at[x][0], s["y"] + 700)); move((at[x][0], s["y"] + s["h"] - 1), 6); nap(0.15 + 0.07 * (k % 5)); move(at[x], 2 + k % 3)
        else: gone.append(True); move(at[x], 2 + k % 7)
        nap(0.65); a = snap(box(at[x]), "name-%d-%s" % (d + 1, x)); ups.append(bool(shown(d))); rest(d)
        if hides: wait(lambda: not shown(d), 4); nap(0.3)
        else: nap(0.6)
        b = snap(box(at[x]), "gone-%d-%s" % (d + 1, x)); p, q = differ(none[x], a), differ(bare[x], b); came.append(p > 5); went.append(0 <= q < 1)
        if k < len(tiles): o = ocr(a); said.append(letters(x)[:4] in letters(o)); print("   over %s it reads: %s" % (x, o))
        if not came[-1] or not went[-1]: print("   rest %d on %s: %.1f %% other with the pointer on it, %.1f %% after, the dock is %s" % (k + 1, x, p, q, "up" if ups[-1] else "NOT up"))
        elif k >= len(tiles): drop(a, b)
    drop(*none.values(), *bare.values())
    c.took(len(came) == n and all(gone), "%d rests%s" % (n, ", the dock had hidden before each" if hides else "")); c.right(all(came), "the name came %d of %d times: %s" % (sum(came), n, marks(came))); c.right(all(went), "and went: %s" % marks(went)); c.right(all(said), "it is the right name: %s" % marks(said)); c.right(all(ups), "the dock is up each time: %s" % marks(ups))
def stand():
    section("rests on a standing dock"); prep(); dock(); lay(pair()); sheets(APP)
    with Case("12 rests on a standing dock, the preview") as c: previews(c)
    lay(five()); sheets(APP)
    with Case("12 rests on a standing dock, the names") as c: names_(c, 0, ("Chess", "Photos", "Maps"))
def hide():
    section("rests from the edge, with a dock that hides"); prep(); dock(hide=True); lay(pair()); sheets(APP)
    with Case("12 rests from the edge, the preview") as c: previews(c, hides=True)
    lay(five()); sheets(APP)
    with Case("12 rests from the edge, the names") as c: names_(c, 0, ("Chess", "Photos", "Maps"), hides=True)
    dock()
def second():
    section("rests with a second display"); prep(); dock(); lay(five()); sheets(APP)
    with Case("12 rests on a second display, the names") as c: c.there(plugged("1440x900") and len(docks()) == 2, "two displays, each with a dock"); names_(c, 1, ("Maps", "Photos", "Sheets"), runs=("Sheets",))
    with Case("12 rests on the main one beside it, the preview") as c:          # on another display the dock shows only names, as it is meant to
        c.there(len(screens()) == 2, "two displays"); previews(c)
    with Case("the clock's card on a second display, 4 rests") as c:
        a, b = tile("^Sheets$", 1), tile("^[Tt]rash$", 1); c.there(a and b and len(screens()) == 2, "the clock stands between %s and %s" % (a, b)); at = ((a[0] + b[0]) // 2, a[1]); gone, came = [], []
        for k in range(4): rest(1); gone.append(bool(wait(lambda: not card(), 2.5))); nap(0.6); move(at, 6); w = wait(card, 2.5); came.append(bool(w) and w["x"] >= 1900); k == 0 and nap(0.8); k == 0 and shot("card-second", 2)
        rest(1); c.took(all(gone), "each time none was there before: %s" % marks(gone)); c.right(all(came), "it came %d of 4 times" % sum(came)); c.right(wait(lambda: not card(), 2.5), "and goes")
    unplugged(); nosheets()

# --- an open folder, an open group
def folders():
    section("open folders and groups"); prep(); dock(); bare(); lay(layout(space(app("Calculator"), app("TextEdit"), group("First", *[APPS + "/%s.app" % n for n in ("Dummy", "Acorn", "Birch")]), T("folder", path=S + "/F19"), T("trash")), space(app("Notes")))); sheets(APP)
    for name, pattern, inside_ in (("a folder", "^F19$", ("note 1.txt", "note 2.txt")), ("a group", "^First", ("Dummy", "Acorn", "Birch"))):
        for how in ("Escape", "a press outside", "a press on its tile"):
            with Case("%s, closed by %s" % (name, how)) as c:
                for k in range(2 if how != "a press on its tile" else 1):
                    c.there(shut() or restart(), "nothing is open"); move((1500, 500)); nap(0.5); f0 = snap((0, 0, 1920, 1080), "folder-before"); at = tile(pattern); c.there(at, "the tile at %s" % (at,)); click(at); c.there(wait(pane, 3) and wait(lambda: cell(inside_[0]), 3), "it is open, with %s" % inside_[0]); nap(0.9)
                    tag = "%s-%s-%d" % (name.split()[1], how.split()[-1], k + 1); f1 = shot("open-" + tag); d = differ(f0, f1, SHEETS)
                    for n in range(3):
                        if d > 5: break
                        nap(1); f1 = shot("open-%s-later" % tag); d = differ(f0, f1, SHEETS); note("%s was not on the display about 1 s after the press; in a picture %d s later it is%s" % (name, n + 1, "" if d > 5 else " NOT there either"))
                    on, o = words_in(f1, [w.split(".")[0] for w in inside_]); c.there(d > 5 and on, "on the display too: %.0f %% other, %s is read in: %s" % (d, on, o[:100]))
                    if how == "Escape": puppet("key", "esc")
                    else: click((250, 700) if "outside" in how else at)
                    c.took(True, how); g = wait(lambda: not pane(), 2, 0.05); c.right(g, "it closes"); move((1500, 500)); nap(0.7); f2 = snap((0, 0, 1920, 1080), "folder-after"); d = differ(f0, f2, SHEETS); c.right(0 <= d < 1, "and leaves the display as it was: %.1f %% other" % d); (0 <= d < 1) and drop(f2); drop(f0)
    nosheets()

# --- how soon an open folder is on the display
WAITS = (0.6, 1.0, 1.5, 2.5, 4.0)
def opened(pattern, secs, tag):
    """Opens a folder and takes one picture so many seconds later. Nothing asks for anything in between. Gives: it is open for VoiceOver, it is on the display, the picture."""
    if not shut(): restart()
    move((1500, 500)); nap(0.7); f0 = snap((0, 0, 1920, 1080), "soon-none"); at = tile(pattern); click(at); nap(secs); f1 = snap((0, 0, 1920, 1080), tag); there = bool(pane()); d = differ(f0, f1, SHEETS); drop(f0); return there, d > 5, f1
def soon():
    section("how soon an open folder is on the display"); prep(); dock(size=64); bare(); sheets(APP)
    lay(layout(space(app("Calendar"), app("Notes"), group("Days", "Calendar", "Clock"), group("First", *[APPS + "/%s.app" % n for n in ("Dummy", "Acorn", "Birch")]), T("folder", path=S + "/F19"), T("trash")), space(app("Notes")))); kinds = (("the group Days", "^Days"), ("the group First", "^First"), ("a folder", "^F19$"))
    for name, pattern in kinds:
        with Case(name + " is on the display soon after the press") as c:
            at = tile(pattern); c.there(at and shut(), "its tile at %s, nothing is open" % (at,)); seen = []
            for s in WAITS: there, on, f = opened(pattern, s, "soon-%s-%.1f" % (name.split()[-1], s)); seen.append((s, there, on)); (on and s != 1.0) and drop(f)
            c.took(all(x[1] for x in seen), "each of %d presses opens it for VoiceOver: %s" % (len(seen), marks(x[1] for x in seen))); say_ = ", ".join("%.1f s %s" % (s, "yes" if on else "NO") for s, _, on in seen); c.right(all(on for s, _, on in seen if s >= 1), "on the only picture after the press: %s" % say_)
            # the same press once more, with one picture after the other: from which one on it is there
            shut(); move((1500, 500)); nap(0.7); f0 = snap(SHEETS, "soon-none"); click(at); t = time.time(); row_ = []
            for _ in range(10): f = snap(SHEETS, "soon-row"); e = time.time() - t; d = differ(f0, f); row_.append((e, d)); drop(f)
            drop(f0); print("      one picture after the other: %s" % ", ".join("%.1f s %.0f %%" % x for x in row_)); shut()
    if V26:
        # for whoever looks for the cause: is it the way the folder grows out of its tile?
        sh("defaults", "write", "com.apple.universalaccess", "reduceMotion", "-bool", "true"); nap(1); restart(); print("  ", tk("motion")); l = [(n, opened(p, 1.0, "soon-still-" + n.split()[-1])[:2]) for n, p in (kinds[0], kinds[2]) * 3]
        note("with less motion, 1.0 s after the press: %s" % ", ".join("%s %s" % (n, "yes" if on else "NO" if there else "not open") for n, (there, on) in l)); shut()
        sh("defaults", "write", "com.apple.universalaccess", "reduceMotion", "-bool", "false"); nap(1); restart()
    nosheets()

# --- Calendar beside the real Dock
def day(d=None): d = d or datetime.date.today(); return str(d.day), (d.strftime("%a") if V26 else d.strftime("%b").upper())
def reads(f): o = ocr(f); print("      reads:", o); return o
def today(o): n, w = day(); return bool(re.search(r"(?<!\d)%s(?!\d)" % n, o)) and w.lower() in o.lower()
def calendar():
    section("Calendar's icon beside the real Dock"); dock(size=64); sh("pkill", "-x", "Calendar"); real, large = OUT + "/icons/dock-64.png", OUT + "/icons/dock-256.png"
    lay(layout(space(app("Calendar"), app("Notes"), group("Days", "Calendar", "Clock"), T("trash")), space(app("Calendar"), app("Notes"), T("trash")))); print("   today: %s" % (day(),))
    def icon(at, name): return snap((at[0] - 38, at[1] - 38, 76, 76), "cal-" + name)
    with Case("Calendar shows what the real Dock shows, in the dock and in a group") as c:
        r = reads(large); c.there(os.path.exists(real) and today(r), "the real Dock shows %s: %s" % (" ".join(day()), r)); move((300, 300)); nap(0.4); i = tile("^Calendar$"); c.there(i, "the icon at %s" % (i,)); f = icon(i, "dock"); o = reads(f); c.took(o != "", "it can be read"); c.right(today(o), "it says %s: %s" % (" ".join(day()), o)); print("      %.0f %% of the points are other than on the real Dock's icon of that size" % differ(real, f, [10, 10, 56, 56]))
        g = tile("^Days"); c.there(g, "a group at %s" % (g,)); icon(g, "group-tile"); click(g); k = wait(lambda: cell("Calendar"), 4); nap(1); c.there(k, "the group is open, Calendar at %s" % (k,)); shot("cal-group-open"); part = (k[0] - 40, k[1] - 100, 80, 130); o = reads(snap(part, "cal-group"))
        if not today(o): nap(2); o = reads(snap(part, "cal-group-later")); note("the open group is read only in the second picture: %s" % o)
        c.right(today(o), "in the open group too: %s" % o); shut()
    with Case("Calendar shows today on a second display") as c:
        c.there(plugged("1440x900"), "two displays"); i = tile("^Calendar$", 1); c.there(i, "the icon at %s" % (i,)); move((300, 300)); nap(0.4); o = reads(icon(i, "second")); c.took(o != "", "it can be read"); c.right(today(o), "it says today: %s" % o)
    unplugged(); dock()

# --- tiles added, moved, removed; then quit and open again
NOTCH = [dict(id="n1", kind="date", size="compact"), dict(id="n2", kind="cpu", size="medium"), dict(id="n3", kind="daysLeft", size="medium")]
def notch(): d = read(SUP + "/notch.json"); d = d.get("tiles", d) if isinstance(d, dict) else d; return [(t.get("id"), t.get("kind"), t.get("size")) for t in d or []]
def bar(): return (look() or [[]])[0]
def stood(): d = docks(); return [((r["desc"] or r["help"])[:24], mid(r)[0]) for r in d[0][1]] if d else []     # the bar is centred, so one tile more moves the others
def tiles():
    section("tiles added, moved and removed"); prep(); dock(); quit(); write(NOTCH, SUP + "/notch.json")
    lay(layout(space(*[app(n) for n in "Calculator Notes Chess Maps".split()], group("First", *[APPS + "/%s.app" % n for n in ("Dummy", "Acorn")]), T("dotClock", "medium"), T("trash")), space(app("Notes"), app("Chess"), T("trash")))); sheets(APP)
    def step(name, there, do, right):
        with Case(name) as c:
            was, on = bar(), stood(); ok, what = there(); c.there(ok and was and on, "%s; the bar holds %s" % (what, was)); done, what = do(); c.took(done, what); r = wait(lambda: right(was, bar()), 4); nap(0.5); now, seen = bar(), stood(); c.right(r, "the bar now holds %s" % now); print("      on the display:", seen); c.right(on != seen, "and the tiles on the display stand otherwise")
    at = lambda n: tile("^%s$" % n); a = lambda n: "app(%s.app)" % n; pos = lambda l, x: l.index(x) if x in l else -1
    step("a gap by the bar's menu", lambda: (edge(), "a free place of the bar at %s" % (edge(),)), lambda: (menu(edge(), "Add Spacer"), "Add Spacer was picked"), lambda w, n: n.count("spacer") == w.count("spacer") + 1 and len(n) == len(w) + 1)
    step("an open app by the bar's menu", lambda: (running("Sheets") and a("Sheets") not in bar(), "Sheets runs and is not in the bar"), lambda: (menu(edge(), "Add Open App", "Sheets"), "Sheets was picked"), lambda w, n: a("Sheets") in n and len(n) == len(w) + 1)
    def drag_in(): d = fdrag("F19", edge()); return carried(d, "F19"), "the drag carried %s" % d["files"]
    finder(S); step("a folder from the Finder", lambda: (infinder("F19"), "F19 in the Finder at %s" % (infinder("F19"),)), drag_in, lambda w, n: "folder(F19)" in n and len(n) == len(w) + 1); tell("Finder", "close every window")
    kinds = {"Add Digital Clock, compact": "digitalClock", "Add Date, compact": "date", "Add Battery, compact": "battery", "Add Numerals to the dock": "numeralClock"}; took = []
    def library():
        menu(edge(), "Add Widgets"); nap(1.2); shot("library"); there = {r["desc"] for r in tree() if r["role"] == "AXButton"}; b = next((k for k in kinds if k in there), None); o = puppet("axpress", b, "--exact") if b else ""; b and took.append(kinds[b]); return "-> 0" in o, "the library's button: %s" % (b or sorted(there)[:20])
    step("a widget from the library", lambda: (not set(kinds.values()) & set(bar()), "none of these widgets is in the bar"), library, lambda w, n: took and took[0] in n and len(n) == len(w) + 1); tk("closewin", pid(), "Widget Library"); nap(0.6)
    def across(): p, q = at("Calculator"), at("Chess"); d = drag(p, (q[0] + 30, q[1]), secs=0.8); return True, "Calculator was dragged from %s to %s" % (p, q)
    step("an app dragged to another place", lambda: (at("Calculator") and at("Chess"), "both icons"), across, lambda w, n: sorted(n) == sorted(w) and pos(n, a("Calculator")) >= pos(w, a("Chess")) > pos(w, a("Calculator")))
    step("an app moved by its menu", lambda: (at("Chess"), "Chess at %s" % (at("Chess"),)), lambda: (menu(at("Chess"), "Move Right"), "Move Right was picked"), lambda w, n: sorted(n) == sorted(w) and pos(n, a("Chess")) == pos(w, a("Chess")) + 1)
    step("an app removed by its menu", lambda: (at("Maps"), "Maps at %s" % (at("Maps"),)), lambda: (menu(at("Maps"), "Remove from Dock"), "Remove from Dock was picked"), lambda w, n: a("Maps") not in n and len(n) == len(w) - 1)
    def off(): p = at("Notes"); drag(p, (p[0] + 40, 560), secs=0.8, picture="dragged-off"); return True, "Notes was dragged up from %s" % (p,)
    step("an app dragged off the bar", lambda: (at("Notes"), "Notes at %s" % (at("Notes"),)), off, lambda w, n: a("Notes") not in n and len(n) == len(w) - 1)
    badges = lambda: [r for r in inside(docks()[0][0], tree()) if r["desc"].startswith("Remove ")] if docks() else []
    def edit(): menu(edge(), "Edit Dock"); b = wait(badges, 3); shot("edit"); h = next((r for r in b or [] if r["desc"] == "Remove Dot Clock"), None); h and click(mid(h)); return h, "%d tiles have a button that removes them; the clock's was pressed" % len(b or [])
    step("a widget removed in Edit Dock", lambda: ("dotClock" in bar(), "the clock is in the bar"), edit, lambda w, n: "dotClock" not in n and len(n) == len(w) - 1)
    d = button("Done"); d and click(d); print("   Edit Dock is over:", bool(wait(lambda: not badges(), 2))); move((900, 500)); nap(0.5); shot("tiles-now")

    # --- quit and open again: everything is still there
    whole = lambda: [(s["id"], s["tiles"], s.get("look")) for s in (read() or {}).get("spaces", [])]
    def again(name, leave, before=lambda c: None):
        with Case(name) as c:
            before(c); move((900, 500)); nap(1); was, cur, seen, pan, p = whole(), (read() or {}).get("current"), tiles_seen(), notch(), pid(); f0 = snap((0, 960, 1920, 120), "keep-before"); c.there(was and seen and p, "Space %s with %s, on the display %s" % ((cur or 0) + 1, look()[cur or 0], seen))
            leave(); c.there(wait(lambda: p not in pids(), 12), "Perch has quit"); c.took(start() not in (0, p), "it runs again"); move((900, 500)); nap(1); f1 = snap((0, 960, 1920, 120), "keep-after")
            c.right(whole() == was, "every Space and tile is as it was: %s" % look()); c.right((read() or {}).get("current") == cur, "the same Space is shown"); now = tiles_seen(); c.right(now == seen, "the same tiles on the display: %s" % (now,)); d = differ(f0, f1); c.right(0 <= d < 3, "the bar looks the same: %.1f %% other" % d); c.right(notch() == pan and len(pan) == 3, "the tiles of the panel too: %s" % [n[1] for n in notch()])
    again("quit by the bar's menu, opened again", lambda: menu(edge(), "Quit Perch"))
    def two(c): move(edge()); nap(0.5); b = button("Space 2"); c.there(b, "the number 2 at %s" % (b,)); click(b); c.there(wait(lambda: (read() or {}).get("current") == 1, 3), "Space 2 is shown")
    again("quit on Space 2, opened again", goodbye, two)
    nosheets()
