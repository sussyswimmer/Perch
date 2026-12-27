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

# --- rests
def edge_():
    """From the edge to an icon, and to the edge to stay there, with a dock that hides."""
    section("rests from the edge"); prep(); lay(pair()); sheets(APP)
    for old, n in ((True, 12), (False, 20)) if traced() else ((False, 20),):
        put("proofOld", "-bool", str(old).lower())
        with Case("%d rests from the edge%s" % (n, " with the guard as it was" if old else "")) as c:
            up(c); i = tile("^Sheets$"); c.there(i and running("Sheets"), "the icon at %s and the app runs" % (i,)); hid, ups, came, lag = [], [], [], []
            for k in range(n):
                rest(); hid.append(bool(wait(lambda: not shown() and not preview(), 4))); nap(0.3); stay = 0.15 + 0.07 * (k % 5); t = time.time()
                move((i[0], 700)); move((i[0], 1079), 6); nap(stay); move(i, 2 + k % 3); t1 = time.time(); p = wait(preview, 1.8, 0.05); lag.append(time.time() - t1); came.append(bool(p)); ups.append(bool(shown()))
                if not p: print("   rest %d: none, stayed %.2f s at the edge, the dock is %s" % (k, stay, "up" if ups[-1] else "NOT up")); told(t, 40)
            c.took(all(hid), "each time the dock had hidden: %s" % marks(hid)); c.took(sum(ups) >= n * 0.7, "the dock came %d of %d times: %s" % (sum(ups), n, marks(ups)))
            r = [a for a, u in zip(came, ups) if u]; c.right(all(r), "with the dock up it came %d of %d times: %s, after %.1f s at most" % (sum(r), len(r), marks(came), max([l for l, a in zip(lag, came) if a] or [0])))
            c.right(all(ups), "the dock came at every touch of the edge")
    put("proofOld", "-bool", "false")
    with Case("the pointer reaches the edge and stays, 20 times") as c:
        s = scr(); w = docks()[0][0]; hid, came, held, lag = [], [], [], []
        c.there(w["w"] > 200, "a dock %d wide at %d" % (w["w"], w["x"]))
        for k in range(20):
            rest(); hid.append(bool(wait(lambda: not shown(), 4))); nap(0.2); x = w["x"] + int(w["w"] * (0.1, 0.5, 0.9, 0.3)[k % 4]); y = s["h"] - 1 - k % 2; t = time.time()
            move((x, (300, 900)[k % 2]), 4); move((x, y), (2, 6, 14, 40)[k // 4 % 4]); t1 = time.time(); u = wait(shown, 1.5, 0.05); lag.append(time.time() - t1); came.append(bool(u))
            held.append(bool(u) and all([nap(0.25), shown()][1] for _ in range(4)))
            if not u or not held[-1]: print("   time %d at %d,%d: came %s, stayed %s" % (k, x, y, bool(u), held[-1])); told(t, 30)
        c.took(all(hid), "each time it had hidden: %s" % marks(hid)); c.right(all(came), "it came %d of 20 times: %s, after %.2f s at most" % (sum(came), marks(came), max(lag))); c.right(all(held), "and stayed as long as the pointer: %s" % marks(held))
def stand():
    section("rests on a standing dock"); put("autohide", "-bool", "false"); put("magnify", "-bool", "false"); lay(pair()); sheets(APP)
    with Case("20 rests, the preview") as c:
        i = tile("^Sheets$"); c.there(i and running("Sheets"), "the icon at %s and the app runs" % (i,)); gone, came = [], []
        for k in range(20):
            gone.append(away() and not preview()); t = time.time(); move((i[0] + (k % 5 - 2) * 8, i[1] + (k % 3 - 1) * 10), 2 + 3 * (k % 6)); came.append(bool(wait(preview, 1.6, 0.05)))
            if not came[-1]: print("   rest %d: none" % k); told(t, 30)
        c.took(all(gone), "each time none was there before: %s" % marks(gone)); c.right(all(came), "it came %d of 20 times: %s" % (sum(came), marks(came))); c.right(away(), "and goes when the pointer leaves")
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
    put("autohide", "-bool", "false")

# --- Escape after the Trash
def under(*pts): return tk("under", *[c for p in pts for c in p]).split()
def grid_():
    """Whose window a press goes to, over the open folder and beside it: o is Perch, x another one."""
    w = pane(); xs, ys = range(700, 1350, 60), (300, 590, 640, 700, 760, 820, 880, 940); u = under(*[(x, y) for y in ys for x in xs]); k = len(xs)
    rows = ["".join("o" if q.startswith("Perch") else "x" for q in u[i * k:i * k + k]) for i in range(len(ys))]; print("   a press goes to:", " ".join(rows)); return "".join(rows)
TRIES = [("Finder", 0, 0, 0), ("Finder", 1, 0, 0), ("Finder", 1, 1, 1), ("Finder", 0, 0, 1), ("Finder", 1, 2, 0), ("Finder", 1, 3, 1), ("Sheets", 1, 0, 0), ("Sheets", 0, 0, 0), ("Sheets", 1, 1, 1), ("Sheets", 0, 0, 1), ("Sheets", 1, 2, 1), ("Sheets", 0, 3, 0)]
def trash():
    section("Escape after a file went onto the Trash tile"); prep(); put("autohide", "-bool", "false"); lay(one()); idle()
    for n, (front, whole_, way, board) in enumerate(TRIES, 1):
        if not traced(): whole_ = way = board = 0
        put("proofKeys", "-int", str(way)); put("proofWhole", "-bool", str(bool(whole_)).lower()); put("proofBoard", "-bool", str(bool(board)).lower())
        with Case("a file to the Trash, then Escape, %s in front%s" % (front, ", whole %d keys %d board %d" % (whole_, way, board) if traced() else ", %d" % n)) as c:
            if front == "Finder": sh("pkill", "-x", "Sheets"); tell("Finder", "close every window", "activate"); nap(0.8)
            else:
                if not running("Sheets"): sheets("Sheets:1200,160,420,300")
                click((1400, 300)); nap(0.4)
            f = puppet("front"); c.there(f == front, "%s is in front" % f); c.there(shut(), "no folder is open"); at = tile("^F19$"); c.there(at, "the folder at %s" % (at,)); click(at); c.there(wait(pane, 3), "it is open"); nap(0.6)
            left = [says(r) for r in cells() if says(r).startswith("note ")]; name = next((x for x in ("note %d.txt" % i for i in range(1 + (n * 5) % 7, 19)) if os.path.exists(S + "/F19/" + x)), "none"); a = cell(name); c.there(a and name in left, "%s in it at %s, with %d others" % (name, a, len(left) - 1))
            g = grid_(); c.right("x" not in g, "every press there goes to Perch"); had = under(a); t = time.time(); d = drag(a, tile(BIN), secs=(0.6, 0.25)[n % 2]); t1 = time.time(); print("   under the pointer: %s, the drag carried %s" % (had, d["files"]))
            c.right(carried(d, name), "the press takes hold of the file"); gone = wait(lambda: intrash(name), 4); nap((0.2, 0.7, 1.5, 0.4)[n % 4]); shot("trash-%d" % n); told(t, 30)
            c.took(carried(d, name) and gone, "it was dropped on the Trash, and is in it"); c.right(not os.path.exists(S + "/F19/" + name), "it is no longer in its folder"); c.there(pane(), "the folder is still open")
            m = len(lines()); t2 = time.time(); print("   the key goes down %.1f s after the button came up" % (t2 - t1 + 0.4)); puppet("key", "esc"); gone = wait(lambda: not pane(), 1.5, 0.1); c.right(gone, "Escape closes the folder"); got = [l for l in lines()[m:] if "KEY 53" in l]; c.right(not got, "and does not reach the app in front: %s" % got)
            if not gone: told(t2, 30)
        shut()
    for k in ("proofKeys", "proofWhole", "proofBoard"): sh("defaults", "delete", D, k)
    sh("pkill", "-x", "Sheets")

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
        click(g); k = wait(lambda: cell("Calendar"), 4); nap(0.8); c.there(k, "the group is open, Calendar at %s" % (k,)); shot("cal-group-open"); o = reads(snap((k[0] - 40, k[1] - 60, 80, 110), "cal-group")); c.right(shows(o), "in the open group too: %s" % o); shut()
    with Case("today on it, on a second display") as c:
        c.there(plugged("1440x900"), "two displays"); i = tile("^Calendar$", 1); c.there(i, "the icon at %s" % (i,)); o = reads(icon(i, "second")); c.took(o != "", "it can be read"); c.right(shows(o), "it says today: %s" % o)
    unplugged()
    with Case("today on it, in the launcher and the switcher") as c:
        puppet("key", "alt+space"); nap(0.9); puppet("type", "calendar"); nap(1.2); f = shot("launcher-calendar"); o = il("ocr", f, 400, 100, 1120, 760); print("   the launcher reads:", o[:400]); c.there("calendar" in o.lower() and find("^calendar$"), "it is typed and listed"); c.took(True, "the launcher answers"); c.right(day()[0] in re.findall(r"\d+", o), "one of its icons says %s" % day()[0]); esc(); esc()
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
    quit(); sh("defaults", "delete", D, "AppleLanguages"); os.makedirs(SUP + "/Icons", exist_ok=True); shutil.copy(Z + "/blue.png", SUP + "/Icons/proof.png"); put("customIcons", "-dict", CAL, "proof.png"); start()
    with Case("an icon chosen in Perch stays") as c:
        i = tile("^Calendar$"); c.there(i and "proof.png" in sh("defaults", "read", D, "customIcons"), "one is chosen"); f = icon(i, "custom", 14); m = il("mean", f).split(); c.took(len(m) == 3, "its color is %s" % m); c.right(len(m) == 3 and float(m[2]) > 0.7 and float(m[0]) < 0.3, "it is the blue one")
    quit(); sh("defaults", "delete", D, "customIcons"); sh("defaults", "delete", D, "iconSize"); start()

# --- the launcher's dates
def dates():
    section("the launcher's dates"); f = lambda d: "%d day%s" % (d, "" if d == 1 else "s"); t = datetime.date.today(); y = next(y for y in range(t.year, t.year + 9) if y % 4 == 0 and (y % 100 or y % 400 == 0) and datetime.date(y, 2, 29) >= t); x = datetime.date(t.year, 12, 25); x = x if x >= t else x.replace(year=t.year + 1)
    from zoneinfo import ZoneInfo
    five = datetime.datetime.now().astimezone().replace(hour=17, minute=0); there = five.astimezone(ZoneInfo("Asia/Tokyo")).strftime("%-I:%M %p")
    for q, want in (("days until feb 29", f((datetime.date(y, 2, 29) - t).days)), ("days until dec 25", f((x - t).days) if x != t else "Today"), ("5pm in tokyo", there)):
        with Case("the launcher: " + q) as c:
            puppet("key", "alt+space"); nap(0.8); puppet("type", q); nap(1); r = [says(k) for k in tree()]; c.there(q in r, "it is typed"); c.took(True, "the launcher answers"); r = [k.replace("\u202f", " ") for k in r]; c.right(want in r, "%s: %s" % (want, [k for k in r if re.search(r"^\d+ days?$|\d (AM|PM)|here is|Until", k)][:6])); shot("launcher-" + q.replace(" ", "-")); esc(); esc(); nap(0.4)
    o = sh("/Applications/Perch.app/Contents/MacOS/Perch", "--calc-check", t=90); print("  ", "\n   ".join(o.split("\n")[-6:] + [l for l in o.split("\n") if "FAIL" in l][:10])); 
    with Case("the calculator's own check") as c: c.there(o, "it ran"); c.took("checks" in o, "to its end"); c.right("All " in o.split("\n")[-1] and "passed" in o.split("\n")[-1], o.split("\n")[-1])
