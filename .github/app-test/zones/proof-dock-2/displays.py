# Temporary: displays pulled out, made the main one, resized; full docks; previews; the Space numbers; a display below.
from pt import *
VD, SHEET = [None], APPS + "/Sheets.app"
LOG = OUT + "/sheets.log"
def plugged(*sizes, where="right"):
    """A second display with these sizes, the first of them now."""
    unplugged()
    if not FAKE: VD[0] = subprocess.Popen(["bin/vd", *sizes], stdout=open(OUT + "/vd.log", "a"), stderr=subprocess.STDOUT)
    ok = wait(lambda: len(screens()) == 2, 10); nap(0.8); print("  ", tk("place", "base")); nap(0.8)
    if where != "right": tk("place", where)
    nap(1.2); m = scr(0); print("   displays", [(x["w"], x["h"], x["x"], x["y"]) for x in screens()]); return ok and m and m["w"] == 1920
def pull():
    """Pulls it out at once, without a wait."""
    if VD[0]: VD[0].terminate(); VD[0].wait(); VD[0] = None
def unplugged(): pull(); wait(lambda: len(screens()) == 1, 8)
def resize(): VD[0] and VD[0].send_signal(signal.SIGUSR1); nap(2.5)
def main_is(w, h): puppet("mode", w, h); nap(2.5)
def sheets(*spec):
    """The app whose windows are looked at, with a log of the keys and clicks it gets."""
    sh("pkill", "-x", "Sheets"); wait(lambda: not running("Sheets"), 4); sh("open", "-a", SHEET, "--args", "--log", LOG, *spec); wait(lambda: running("Sheets"), 8); nap(1.2)
def grid(n): return ["Sheet %02d:%d,%d,260,180" % (i + 1, 40 + i % 20 * 14, 60 + i * 5) for i in range(n)]
def lines(): return (open(LOG).read().split("\n")[:-1] if os.path.exists(LOG) else [])
def scr(i=0): s = screens(); return s[i] if i < len(s) else None
def shown(i=0):
    """The dock of a display stands there, seen."""
    s = scr(i); return s and next((w for w in wins(layer=20) if w["alpha"] > 0.9 and s["x"] <= w["x"] + w["w"] / 2 < s["x"] + s["w"] and s["y"] < w["y"] and w["y"] + w["h"] <= s["y"] + s["h"] + 1), None)
def foot(i=0): s = scr(i); return (s["x"] + s["w"] // 2, s["y"] + s["h"] - 1)
def up(c, i=0):
    """Brings a hidden dock up with the pointer."""
    f = foot(i); move((f[0], f[1] - 300)); move(f); w = wait(lambda: shown(i), 3); c.there(w, "the dock of display %d is up" % (i + 1)); nap(0.35); return w
def rest(i=0): s = scr(i); move((s["x"] + s["w"] // 2, s["y"] + s["h"] // 3))
def hides(c, i=0):
    """The dock comes when it is called, and goes again. That it goes is what a thing left open prevents."""
    up(c, i); rest(i); c.right(wait(lambda: not shown(i), 4), "the dock of display %d hides again" % (i + 1))
def card(p=None): s = screens(); return next((w for w in wins(layer=21) if w["alpha"] > 0.5 and any(w["w"] == d["w"] for d in s)), None)
def preview(): s = screens(); return next((w for w in wins(layer=21) if w["alpha"] > 0.5 and not any(w["w"] == d["w"] for d in s)), None)
def off(): return [(w["layer"], w["x"], w["y"], w["w"], w["h"]) for w in wins() if w["alpha"] > 0.1 and w["layer"] != 20 and not any(s["x"] < w["x"] + w["w"] and w["x"] < s["x"] + s["w"] and s["y"] < w["y"] + w["h"] and w["y"] < s["y"] + s["h"] for s in screens())]
def seen(text): return [r for r in tree() if text in (r["value"], r["desc"], r["title"])]
def button(text, i=0): d = docks(); w = d[i][0] if i < len(d) else None; r = [r for r in (inside(w, tree()) if w else []) if r["desc"] == text and r["w"]]; return mid(r[0]) if r else None
def between(a, b, i=0):
    """The place between two tiles, for a tile that has no name of its own."""
    p, q = tile(a, i), tile(b, i); return ((p[0] + q[0]) // 2, p[1]) if p and q else None
def clock(i=0): return between("^Notes$" if i else "^Sheets$", "^F19$", i)
def summon(at, seen_, tries=5):
    """Rests the pointer on a tile until its preview or card is there. Not every rest brings it: that is judged in hover()."""
    s = next((s for s in screens() if s["x"] <= at[0] < s["x"] + s["w"] and s["y"] <= at[1] < s["y"] + s["h"]), None)
    for k in range(tries if s else 0):
        if k: move((s["x"] + s["w"] // 2, s["y"] + s["h"] // 3)); wait(lambda: not seen_(), 2); nap(0.5); move((at[0], s["y"] + s["h"] - 1)); nap(0.45)     # by the edge, for a dock that hides
        move(at, 8)
        if wait(seen_, 1.6): print("   (it came at try %d)" % (k + 1)); return True
    return False
def prep():
    shutil.rmtree(APPS, ignore_errors=True); [mk(n) for n in ("Sheets", "Dummy", "Acorn")]; fresh(S + "/F19", ["note %d.txt" % i for i in range(1, 20)]); fresh(S + "/Desk", ["shelf.txt"])
    put("autohide", "-bool", "true"); put("magnify", "-bool", "false"); put("shelf", "-array", S + "/Desk/shelf.txt")
folder = lambda: T("folder", path=S + "/F19")
def pair(): return layout(space(app("Calculator"), app(SHEET), T("digitalClock"), folder(), T("pomodoro", "medium"), T("trash")), space(app("Notes"), T("digitalClock"), folder(), T("pomodoro", "medium"), T("shelf"), T("trash")))
APP = "Sheets:1200,160,420,300"

def pulls():
    section("a display pulled out with something open over its dock")
    prep(); lay(pair()); sheets(APP); me = pid(); os.environ["SERIAL"] = "4711"     # the same display each time, so it keeps its Space
    def menus(): return [w for w in js("wins") if w["layer"] == 101]
    def folder_(c): click(tile("^F19$", 1)); return lambda: pane()
    def card_(c): k = clock(1); c.there(k, "the clock tile at %s" % (k,)); summon(k, card, 3); return lambda: card()
    def pomo(c): b = button("Pomodoro settings", 1); c.there(b, "the button of the Pomodoro tile"); click(b); return lambda: seen("Start focus automatically")
    def shelf(c): click(tile("File Shelf|Inbox", 1)); return lambda: seen("shelf.txt")
    def menu_(c): rclick(tile("^Notes$", 1)); return menus
    for name, how in (("a folder", folder_), ("a card", card_), ("the Pomodoro settings", pomo), ("the shelf list", shelf), ("a menu", menu_)):
        with Case(name + " open, display pulled out") as c:
            c.there(plugged("1440x900") and len(screens()) == 2, "two displays"); click((1400, 300)); nap(0.4); f = lines(); c.there(f and running("Sheets"), "another app is in front"); up(c, 1)
            is_open = how(c); c.there(wait(is_open, 3), name + " is open"); nap(0.4); s = scr(1); there = [w for w in wins() if w["layer"] != 20 and w["alpha"] > 0.1 and w["x"] >= s["x"]] + menus(); c.there(there, "on the second display: %s" % [(w["layer"], w["x"], w["y"], w["w"], w["h"]) for w in there]); shot("pull-" + name.split()[-1], 2)
            pull(); t0 = time.time(); c.took(wait(lambda: len(screens()) == 1, 8, 0.05), "the display is gone"); g = wait(lambda: not is_open(), 3, 0.05); c.right(g, "%s is gone, %.1f s after" % (name, time.time() - t0)); nap(0.6); c.right(not off(), "nothing of Perch lies outside the display: %s" % off())
            n = len(lines()); puppet("key", "esc"); nap(0.6); got = [l for l in lines()[n:] if "KEY 53" in l]
            if name == "a menu" and not got: print("   (one more Escape: the first can close the menu itself)"); puppet("key", "esc"); nap(0.6); got = [l for l in lines()[n:] if "KEY 53" in l]
            c.right(got, "Escape reaches the app in front"); hides(c); c.right(pid() == me, "and Perch runs on")
    os.environ.pop("SERIAL", None)
def swaps():
    section("another display becomes the main one")
    lay(pair()); sheets(APP); plugged("1440x900"); me = pid()
    def edit(c): up(c, 0); c.there(menu(edge(), "Edit Dock"), "Edit Dock was picked"); return lambda: button("Done")
    def prev(c): up(c, 0); move(tile("^Sheets$")); return preview
    def fold(c): up(c, 0); click(tile("^F19$")); return pane
    for name, how in (("Edit Dock", edit), ("a preview", prev), ("a folder", fold)):
        with Case(name + ", then another main display") as c:
            m = scr(0); c.there(len(screens()) == 2 and m, "two displays, the main one %d wide" % m["w"]); is_open = how(c); c.there(wait(is_open, 3), name + " is open"); nap(0.5); shot("swap-" + name.split()[-1])
            print("  ", tk("place", "main")); c.took(wait(lambda: (scr(0) or m)["w"] != m["w"], 6), "the main display is now %d wide" % (scr(0) or m)["w"]); nap(1.5); c.right(not is_open(), name + " has ended"); c.right(not off(), "nothing lies outside: %s" % off()); hides(c); c.right(pid() == me, "Perch runs on")
def stay():
    section("a display that only changes its size or place")
    prep(); lay(pair()); sheets(APP); plugged("1440x900", "1024x768", "900x1440")
    over = lambda w, s: w and (w["x"], w["y"], w["w"], w["h"]) == (s["x"], s["y"], s["w"], s["h"])
    with Case("a folder open on it stays and goes along") as c:
        up(c, 1); click(tile("^F19$", 1)); c.there(wait(pane, 3) and over(pane(), scr(1)), "a folder is open over the second display"); nap(0.5); resize(); s = scr(1); c.took(s["w"] == 1024, "the display is now %dx%d" % (s["w"], s["h"])); c.right(over(pane(), s), "the folder is open, over all of it: %s" % pane()); r = [x for x in cells() if says(x).endswith(".txt")]; c.right(r and all(s["x"] <= x["x"] and x["x"] + x["w"] <= s["x"] + s["w"] and s["y"] <= x["y"] and x["y"] + x["h"] <= s["y"] + s["h"] for x in r), "its %d files are on the display" % len(r)); shot("stay-1024", 2)
        resize(); s = scr(1); c.took(s["w"] == 900, "upright: %dx%d" % (s["w"], s["h"])); c.right(over(pane(), s), "the folder is still over it"); shot("stay-upright", 2); tk("place", "far"); nap(2); s2 = scr(1); c.took(s2["y"] != s["y"], "the display moved to %d,%d" % (s2["x"], s2["y"])); c.right(over(pane(), s2), "and the folder with it"); esc(); c.right(wait(lambda: not pane(), 2), "Escape closes it"); hides(c, 1)
    for name, how, is_open in (("a preview", lambda: tile("^Sheets$"), preview), ("a card", clock, card)):
        with Case(name + " on the main dock while the other display moves") as c:
            up(c, 0); at = how(); c.there(at, "its tile at %s" % (at,)); c.there(summon(at, is_open), name + " is open"); nap(0.6); was = is_open(); y = scr(1)["y"]; tk("place", "right" if y else "far"); nap(1.5); c.took(scr(1)["y"] != y, "the other display moved"); now = is_open(); c.right(now and (now["x"], now["y"]) == (was["x"], was["y"]), "%s is still open, at its place: %s" % (name, now)); hides(c)
    unplugged()

def wide(only=("36 apps",)):
    section("a full dock on a second display")
    names = sorted(n for n in os.listdir("/System/Applications") if n.endswith(".app")) if not FAKE else ["A%d.app" % i for i in range(40)]; put("magnify", "-bool", "true"); put("autohide", "-bool", "false")
    apps = lambda n: [T("app", path="/System/Applications/" + x) for x in names[:n]]
    # Below 24 points a tile does not go: 36 apps cannot fit on 1024 points, nor nine wide widgets on 900. Those are only looked at.
    fulls = (("36 apps", apps(36), ("1440x900",)), ("24 apps", apps(24), ("1440x900", "1024x768", "900x1440")), ("nine wide widgets", [T(k, "wide") for k in "dotClock timeConverter daysLeft daylight events weather dotClock daysLeft daylight".split()], ("1440x900", "1024x768")))
    def ends():
        """The dock of the second display, and where its things begin and end."""
        d = docks(); w = d[1][0]; t = [r for r in inside(w, tree()) if r["h"] >= 24 and 20 <= r["w"] < w["w"] - 40 and r["y"] > w["y"]]; return w, sorted(t, key=lambda r: r["x"])
    for name, tiles, sizes in fulls:
        if name not in only: continue
        lay(layout(space(app("Calculator"), T("trash")), space(*tiles))); plugged("1440x900", "1024x768", "900x1440"); nap(1)
        for i, size in enumerate(("1440x900", "1024x768", "900x1440")):
            if i: resize()
            if size not in sizes:
                s = scr(1); w, t = ends() if s and len(docks()) > 1 else (0, []); note("%s on %s: from %s to %s of %d, %s high" % (name, size, t and t[0]["x"] - s["x"], t and max(r["x"] + r["w"] for r in t) - s["x"], s["w"] if s else 0, t and t[0]["h"])); rest(1); shot("only-looked-at-" + size, 2); continue
            with Case("%s on %s" % (name, size)) as c:
                s = scr(1); c.there(s and "%dx%d" % (s["w"], s["h"]) == size and len(tiles) in (36, 24, 9), "the display is %s and %d tiles are laid" % (size, len(tiles))); c.there(len(docks()) == 2, "it has a dock"); rest(1); nap(0.3); w, t = ends()
                c.took(len(t) >= (len(tiles) if "apps" in name else 6), "the dock shows %d things" % len(t)); a, b = t[0]["x"], max(r["x"] + r["w"] for r in t); print("   dock %d..%d, tiles %d..%d, %d high" % (w["x"], w["x"] + w["w"], a, b, t[0]["h"]))
                c.right(s["x"] + 4 <= a and b <= s["x"] + s["w"] - 4, "the first tile starts %d inside the display and the last ends %d inside" % (a - s["x"], s["x"] + s["w"] - b)); c.right(min(r["h"] for r in t) >= 24, "the tiles are %d high" % min(r["h"] for r in t))
                if "apps" in name and size != "900x1440": move(mid(t[0])); nap(0.6); shot("wide-first-" + size, 2); move(mid(t[-1])); nap(0.6); shot("wide-last-" + size, 2)
                else: shot("wide-%s-%s" % (name.split()[-1], size), 2)
        unplugged()
    put("magnify", "-bool", "false")

def many():
    section("previews of many windows")
    put("autohide", "-bool", "false"); rowof = lambda: [app(n) for n in "Calculator TextEdit Notes Chess Mail Maps Music Photos".split()]
    def at(pos): r = rowof(); r.insert({"left": 0, "middle": 4, "right": 8}[pos], app(SHEET)); return layout(space(*r))
    def one(n, pos, wd):
        with Case("%d windows, icon at the %s, %d wide" % (n, pos, wd)) as c:
            s = scr(0); c.there(s["w"] == wd, "the main display is %dx%d" % (s["w"], s["h"])); lay(at(pos)); sheets(*grid(n)); fronts = lambda: [l.split('"')[1] for l in lines() if " FRONT " in l]; c.there(len([w for w in js("wins") if w["owner"] == "Sheets" and w["layer"] == 0]) == n, "%d windows are open" % n)
            click((47, 110)); nap(0.6); c.there(fronts()[-1:] == ["Sheet 01"], "Sheet 01 is in front: %s" % fronts()[-2:]); move((s["w"] - 60, 200)); nap(0.8); i = tile("^Sheets$"); c.there(i, "the icon at %s" % (i,))
            def names():
                """The titles in the preview, from the first to the last, with their places."""
                p = preview(); return sorted((r for r in inside(p, tree()) if re.match(r"Sheet \d+$", r["value"])), key=lambda r: (r["y"], r["x"])) if p else []
            def come(): move((s["w"] - 60, 200)); wait(lambda: not preview(), 2); nap(0.6); ok = summon(i, preview); wait(lambda: len(names()) == n, 6); nap(1.2); return ok
            c.took(come(), "a preview came"); p, r = preview(), names(); shot("many-%d-%s-%d" % (n, pos, wd)); all_ = {x["value"] for x in r}; low = max([x["y"] + x["h"] for x in r] or [0]); scrolls = bool(p) and low > p["y"] + p["h"]
            c.right(p and p["x"] >= 0 and p["x"] + p["w"] <= s["w"] and p["y"] >= 0, "it is on the display: %s" % (p and (p["x"], p["y"], p["w"], p["h"]),)); c.right(p and p["y"] + p["h"] <= i[1] - 26, "and over the icon"); c.right(len(all_) == n, "it holds all %d windows, %s" % (len(all_), "scrolled" if scrolls else "all in view"))
            def spot(x): return (x["x"] + x["w"] // 2, x["y"] + (x["h"] - 20) // 2 if x["h"] > 40 else x["y"] - 40)     # the picture over the name
            def lit(f):
                """The windows whose picture has the white edge of the one under the pointer."""
                p = preview(); return [x["value"] for x in names() if x["h"] > 40 and p["y"] + 40 < x["y"] and x["y"] + x["h"] <= p["y"] + p["h"] and float(tk("bright", f, x["x"] + 20, x["y"] - 3, 1, 7)) > 0.75]
            def enter(): p = preview(); move((i[0], p["y"] + p["h"] - 12), 6); move((p["x"] + p["w"] // 2, p["y"] + p["h"] - 70)); nap(0.4)
            def pick(which, how):
                p = preview(); r = [x for x in names() if p["y"] < spot(x)[1] - 25 and spot(x)[1] + 25 <= p["y"] + p["h"]] if p else []; r = [x for x in r if x["value"] != (fronts() or [""])[-1]]
                if not r: c.right(False, "a picture to click %s" % how); return
                x = r[which]; q = spot(x); was = len(fronts()); print("   %s: %d,%d %dx%d, a click at %s" % (x["value"], x["x"], x["y"], x["w"], x["h"], q)); move(q); nap(0.4); shot("pick-%s" % x["value"].replace(" ", "")); click(q); wait(lambda: len(fronts()) > was, 3); nap(0.4); c.right(fronts()[was:][-1:] == [x["value"]], "a click on %s%s brings it: %s" % (x["value"], how, fronts()[was:])); c.right(not preview(), "and closes the preview")
            enter()
            if scrolls:
                m = (p["x"] + p["w"] // 2, p["y"] + p["h"] - 70); [puppet("scroll", m[0], m[1], -900) for _ in range(5)]; nap(0.8); r = names(); p = preview(); f = shot("scrolled-%d-%d" % (n, wd)); l = lit(f); c.right(len(l) == 1, "one window is marked, the one under the pointer: %s" % l); c.right(p and r and r[-1]["y"] + r[-1]["h"] <= p["y"] + p["h"], "a scroll reaches the last one"); pick(-1, " after the scroll")
            else: pick(2, ""); come(); preview() and enter(); pick(-1, ", one of the last,")
    main_is(1024, 768); one(8, "left", 1024); one(30, "right", 1024); one(60, "middle", 1024); main_is(1920, 1080)
    plugged("1440x900"); tk("place", "main"); nap(2); one(14, "left", 1440); one(60, "right", 1440); unplugged(); nap(2); sh("pkill", "-x", "Sheets")

def numbers():
    section("the Space numbers, names and previews")
    three = lambda: layout(space(app(SHEET), app("Calculator"), T("trash")), space(app("Notes"), app("Chess"), T("trash")), space(app("Maps"), T("trash")))
    for hide in (False, True):
        put("autohide", "-bool", str(hide).lower()); lay(three()); sheets(APP); w = ", the dock hides" if hide else ""
        with Case("names and previews over the numbers" + w) as c:
            up(c); move(tile("^Calculator$")); nap(1); two = button("Space 2"); n = [r for r in inside(docks()[0][0], tree()) if r["value"] == "Calculator" and r["role"] == "AXStaticText"]; shot("name"); c.there(two and not running("Calculator"), "the numbers are up, 2 at %s, and Calculator does not run" % (two,)); print("   the name: %s" % [(r["x"], r["y"], r["w"], r["h"]) for r in n])
            if n: c.right(n[0]["y"] + n[0]["h"] <= two[1] - 10, "the name stands above the numbers")
            else: note("the name is not in the tree; see the picture")
            i = tile("^Sheets$"); c.took(summon(i, preview), "the preview of the first app came"); nap(1); p = preview(); shot("numbers-preview"); c.right(p["y"] + p["h"] <= two[1] - 10, "it begins above the numbers: ends at %d, the numbers begin at %d" % (p["y"] + p["h"], two[1] - 11))
            move((i[0], p["y"] + p["h"] - 20), 20); nap(1.5); c.right(preview(), "the way up to it does not close it"); c.right(shown(), "the dock is still there")
            rest(); wait(lambda: not preview(), 3)
            if hide: up(c)
            c.there(summon(i, preview) and (read() or {}).get("current") == 0, "a preview is up, Space 1 is shown"); nap(0.4); two = button("Space 2"); c.there(two, "the 2 is there"); click(two); nap(1.4); c.right(read()["current"] == 1, "a click on 2 shows Space 2: %d" % (read()["current"] + 1)); c.right("Notes" in tiles_seen(), "with its tiles"); move((900, 400))
    put("autohide", "-bool", "false")

def below():
    section("a display below, with the dock of the main one hidden")
    put("autohide", "-bool", "true"); lay(layout(space(*[app(n) for n in "Calculator TextEdit Notes Chess Mail Maps Music Photos".split()]))); plugged("1440x900", where="below"); s = scr(1); sheets("Low:%d,%d,%d,%d" % (s["x"] + 60, s["y"], 1300, 600)); m = scr(0)
    with Case("clicks at the top of the lower display") as c:
        w = next((w for w in js("wins") if w["owner"] == "Sheets"), None); c.there(s["y"] == m["h"] and w and w["y"] < s["y"] + 40, "a window reaches its top: %s" % (w and (w["x"], w["y"], w["w"], w["h"]),)); move((200, 500)); nap(1.5); c.there(not shown(0), "the main dock is hidden"); print("  ", [(x["x"], x["y"], x["w"], x["h"], x["alpha"]) for x in wins(layer=20)])
        move((s["x"] + 20, m["h"] - 200)); move((s["x"] + 20, s["y"] + 300)); move((960, s["y"] + 300)); nap(0.5); c.there(not shown(0), "it is still hidden with the pointer below"); hit = 0
        for y in (40, 60, 85, 110, 128): n = len(lines()); at = (960, s["y"] + y); click(at); nap(0.5); g = [l for l in lines()[n:] if " DOWN in \"Low\"" in l]; print("   %d below the top: %s" % (y, bool(g))); hit += bool(g)
        n = len(lines()); click((960, s["y"] + 400)); nap(0.5); c.took(len(lines()) > n, "a click further down reaches the window"); c.right(hit == 5, "%d of 5 clicks where the hidden dock is reach it" % hit); c.right(not shown(0), "the dock stayed hidden")
    unplugged()

def second_card():
    section("a card on the second display while the main dock hides")
    put("autohide", "-bool", "true"); lay(pair()); sheets(APP)
    with Case("a card on the second display while the main dock hides") as c:
        c.there(plugged("1440x900"), "two displays"); res, hid = [], []; up(c, 1); k = clock(1); c.there(k, "the clock of the second dock at %s" % (k,))
        for j in range(5):
            rest(1); wait(lambda: not shown(1), 4); up(c, 0); e = foot(1); move((e[0] - 700, 1079 if e[1] > 1000 else e[1]), 8); move((k[0], e[1]), 8); wait(lambda: shown(1), 2, 0.05); nap(0.1); move(k, 4); res.append(bool(wait(card, 2.5))); hid.append(not shown(0))
        c.took(all(hid), "the main dock had hidden each time"); shot("second-card", 2); print("   came: %s" % res); c.right(sum(res) >= 3, "the card came %d of 5 times" % sum(res)); hides(c, 1)
    unplugged(); put("autohide", "-bool", "false")

def away(s=None):
    """The pointer goes to the middle of the display, and the preview with it."""
    s = s or scr(); move((s["x"] + s["w"] // 2, s["y"] + s["h"] // 3)); g = wait(lambda: not preview(), 2.5); nap(0.7); return bool(g)
def marks(rs): return "".join("+" if x else "-" for x in rs)
def wayup():
    """From the icon up to the pictures: the preview stays, and goes once the pointer leaves it."""
    section("the way up to a preview")
    for hide in (False, True):
        put("autohide", "-bool", str(hide).lower()); put("magnify", "-bool", "false"); lay(pair()); sheets(APP)
        with Case("ten ways up to the preview" + (", the dock hides" if hide else "")) as c:
            up(c); i = tile("^Sheets$"); c.there(i and running("Sheets"), "the icon at %s" % (i,)); on, stay, went = [], [], []
            for k in range(10):
                away(); up(c) if hide else None; on.append(summon(i, preview)); p = preview()
                if not p: stay.append(False); went.append(True); continue
                nap(0.5); p = preview() or p; move((i[0], p["y"] + p["h"] - (20, 60, 100)[k % 3]), (3, 8, 20, 40)[k % 4]); stay.append(all([preview(), nap(0.2)][0] for _ in range(8))); went.append(away())
            c.took(all(on), "the preview was there each time: %s" % marks(on)); c.right(all(stay), "it stays while the pointer is on it: %s" % marks(stay)); c.right(all(went), "and goes after it: %s" % marks(went))
    put("autohide", "-bool", "false")
def resting():
    """The preview and the name come every time the pointer comes to rest on an icon, and go when it leaves."""
    section("a rest on an icon, every time"); print("  ", tk("motion"))
    put("autohide", "-bool", "false"); put("magnify", "-bool", "false"); lay(pair()); sheets(APP)
    with Case("the preview, the dock stands, 12 rests") as c:
        i = tile("^Sheets$"); c.there(i and running("Sheets"), "the icon at %s and the app runs" % (i,)); gone, came = [], []
        for k in range(12): gone.append(away() and not preview()); move(i, 3 + 3 * (k % 6)); came.append(bool(wait(preview, 1.6)))
        c.took(all(gone), "each time none was there before: %s" % marks(gone)); c.right(all(came), "it came %d of 12 times: %s" % (sum(came), marks(came))); c.right(away(), "and goes when the pointer leaves")
    with Case("the preview, a tile dragged over the icon brings none") as c:
        i, a = tile("^Sheets$"), tile("^Calculator$"); c.there(i and a and summon(i, preview), "both icons, and a rest brings the preview"); p = preview(); r = [p["x"] + 10, p["y"] + 10, p["w"] - 20, p["h"] - 20]; nap(1); one = shot("with-preview"); c.there(away(), "it is gone"); none = shot("without"); c.there(differ(none, one, r) > 5, "the two pictures differ there by %.1f %%" % differ(none, one, r))
        d = drag(a, i, secs=1.2, picture="tile-dragged-over"); f = "%s/%03d-tile-dragged-over.png" % (OUT, SHOTS[0]); c.took(os.path.exists(f) and tile("^Calculator$") != a, "the tile that was dragged stands in another place"); x = differ(none, f, r); c.right(0 <= x < 0.5, "with the tile held over the icon there is no preview: %.1f %% other" % x); c.right(tile("^Sheets$") and tile("^Calculator$"), "both icons are still there")
    put("autohide", "-bool", "true"); lay(pair()); sheets(APP)
    with Case("the preview, from the edge with a dock that hides, 10 rests") as c:
        up(c); i = tile("^Sheets$"); c.there(i and running("Sheets"), "the icon at %s" % (i,)); hid, came, low = [], [], []
        for k in range(10):
            rest(); hid.append(bool(wait(lambda: not shown(), 4)) and not preview()); nap(0.3); move((i[0], 700)); move((i[0], 1079), 6); nap(0.15 + 0.05 * (k % 4)); move(i, 2 + k % 3); p = wait(preview, 1.8); came.append(bool(p)); nap(0.3); p = preview(); p and low.append(i[1] - 26 - p["y"] - p["h"])
        c.took(all(hid), "each time the dock had hidden: %s" % marks(hid)); c.right(all(came), "it came %d of 10 times: %s" % (sum(came), marks(came))); c.right(low and min(low) >= 30, "it stands over the icon each time: %s" % low); hides(c)
    put("autohide", "-bool", "false"); put("magnify", "-bool", "true"); lay(pair()); sheets(APP)
    with Case("the preview stays while the pointer rests on a grown icon") as c:
        i = tile("^Sheets$"); c.there(i and running("Sheets") and away(), "the icon at %s, no preview" % (i,)); came, held = [], []
        for dx, dy in ((0, 0), (-23, 0), (23, 0), (0, -23), (0, 23)):
            away(); move((i[0] + dx, i[1] + dy), 8); came.append(bool(wait(preview, 1.6))); held.append(all([preview(), nap(0.3)][0] for _ in range(8)))
            if not dx and not dy: shot("grown")
        c.took(any(came), "it came: %s" % marks(came)); c.right(all(came), "at every part of the icon"); c.right(all(held), "and stays: %s" % marks(held)); c.right(away(), "until the pointer leaves")
    put("magnify", "-bool", "false"); lay(layout(space(*[app(n) for n in "Calculator TextEdit Notes Chess Mail Maps Music Photos".split()]), space(*[app(n) for n in "Notes Chess Maps Photos".split()]))); sh("pkill", "-x", "Sheets")
    def names_(c, d, tiles):
        s = scr(d); rest(d); nap(0.8); none = shot("no-name", d + 1); came, went = [], []
        for n in tiles:
            t = tile("^%s$" % n, d); c.there(t, "%s at %s" % (n, t)); r = [t[0] - 45 - s["x"], t[1] - 92 - s["y"], 90, 54]; move(t, 5); nap(0.9); a = shot("name-" + n, d + 1); rest(d); nap(0.9); b = shot("name-gone-" + n, d + 1); x, y = differ(none, a, r), differ(none, b, r); came.append(x > 3); went.append(0 <= y < 0.5); print("   %s: %.1f %% other with the pointer on it, %.1f %% after" % (n, x, y))
        c.took(len(came) == len(tiles), "%d rests" % len(came)); c.right(all(came), "the name came %s" % marks(came)); c.right(all(went), "and went %s" % marks(went))
    with Case("the names on the main display") as c: names_(c, 0, ("Chess", "Photos", "Mail", "Music", "Maps", "Photos"))
    with Case("the names on a second display") as c: c.there(plugged("1440x900"), "two displays"); names_(c, 1, ("Notes", "Photos", "Chess", "Maps", "Photos", "Notes"))
    unplugged()
    def used(s): p = pid(); f = lambda: sum(float(x) * 60 ** k for k, x in enumerate(reversed((sh("ps", "-o", "time=", "-p", p).strip() or "0").split(":")))); a = f(); nap(s); return (f() - a) * 100 / s
    t = tile("^Chess$"); rest(); nap(2); a = used(12); t and move(t); nap(2); note("Perch uses %.1f %% of a processor with the pointer away, %.1f %% with it on the dock" % (a, used(12)))
