# Temporary: what the first two runs could not judge: the Trash, groups, folders, the keys after a drag, boxes, links.
from pt import *
import displays as ds
DUMMY = APPS + "/Dummy.app"; BIN = "^trash$|^Trash$"
def prepare():
    shutil.rmtree(APPS, ignore_errors=True)
    for n in ("Dummy", "Acorn", "Birch", "Cedar", "Sheets", "Reader", "Late"): mk(n)
    fresh(S + "/F19", ["note %d.txt" % i for i in range(1, 20)]); fresh(S + "/Desk", ["shelf.txt", "plain.txt"])
def full(): return T("appGroup", label="Full", paths=["/System/Applications/%s.app" % n for n in "Mail Maps Music Photos Reminders Stocks Books Podcasts TV".split()])
def one(): return layout(space(app("Calculator"), app("TextEdit"), group("First", *[APPS + "/%s.app" % n for n in ("Dummy", "Acorn", "Birch")]), group("Second", "Chess"), full(), T("folder", path=S + "/F19"), T("activeApps"), T("shelf"), T("trash")))
def names(): return [says(r) for r in cells() if r["w"] > 14 and not r["desc"].startswith("Page ")]
def open_(c, tile_name, wanted, dock=0):
    """Opens a group or a folder and gives the place of one thing in it."""
    c.there(shut(), "no folder is open"); at = tile(tile_name, dock); c.there(at, "the tile %s at %s" % (tile_name, at)); click(at); c.there(wait(pane, 3), "its panel is open"); nap(0.6)
    at = wait(lambda: cell(wanted), 4); c.there(at, "%s in the panel at %s" % (wanted, at)); return at
def alone(c, name="Dummy"): c.there(os.path.exists(APPS + "/%s.app/Contents/Info.plist" % name) and not intrash(name), name + ".app is in its folder and not in the Trash")
def stays(c, name="Dummy"):
    c.right(os.path.exists(APPS + "/%s.app/Contents/Info.plist" % name), name + ".app is still in its folder"); c.right(not intrash(name), name + ".app is not in the Trash")
def loss():
    section("what is let go on the Trash")
    prepare(); lay(one()); idle()
    with Case("an app of a group on the Trash, then the same app from Finder") as c:
        alone(c); a = open_(c, "^First", "Dummy"); b = tile(BIN); c.there(b, "the Trash tile at %s" % (b,)); d = drag(a, b, picture="group-app-over-trash"); c.took(carried(d, "Dummy.app"), "a drag out of the group with %s" % d["files"]); wait(lambda: "Dummy" not in (members("First") or []), 3); nap(1)
        c.right("Dummy" not in (members("First") or ["Dummy"]), "it left the group: %s" % members("First")); stays(c); c.there(shut(), "the group is closed")
        alone(c); finder(APPS); f = infinder("Dummy"); c.there(f and not pane(), "Dummy in a Finder window at %s, nothing over it" % (f,)); d = fdrag("Dummy", b, picture="finder-app-over-trash"); c.took(carried(d, "Dummy.app"), "a drag out of Finder with %s" % d["files"]); wait(lambda: intrash("Dummy"), 5)
        c.right(not os.path.exists(DUMMY) and intrash("Dummy"), "from Finder it went to the Trash: %s" % intrash("Dummy"))
    for n in intrash("Dummy"): shutil.rmtree(TRASH + "/" + n, ignore_errors=True)
    mk("Dummy"); tell("Finder", "close every window"); idle()
    with Case("a file out of an open folder on the Trash") as c:
        a = open_(c, "^F19$", "note 1.txt"); c.there(os.path.exists(S + "/F19/note 1.txt") and not intrash("note 1.txt"), "the file is in its folder, not in the Trash")
        d = drag(a, tile(BIN), picture="file-over-trash"); c.took(carried(d, "note 1.txt"), "a drag with %s" % d["files"]); wait(lambda: intrash("note 1.txt"), 5); c.right(intrash("note 1.txt") and not os.path.exists(S + "/F19/note 1.txt"), "the file is in the Trash and no longer in the folder"); shut()
    quit(); put("shelf", "-array", S + "/Desk/shelf.txt", S + "/Desk/plain.txt"); start(); idle()
    with Case("a file off the shelf on the Trash") as c:
        listed = lambda: sh("defaults", "read", D, "shelf"); t, b = tile("File Shelf|Inbox"), tile(BIN); c.there(t and b, "the shelf tile at %s, the Trash at %s" % (t, b)); click(t); r = wait(lambda: [x for x in find("^shelf.txt$") if x["w"]], 3)
        c.there(r and "shelf.txt" in listed(), "its list is open, with shelf.txt"); nap(0.5); d = drag(mid(r[0]), b, picture="shelf-file-over-trash"); c.took(carried(d, "shelf.txt"), "a drag with %s" % d["files"]); wait(lambda: intrash("shelf.txt"), 5); nap(0.6)
        c.right(intrash("shelf.txt") and not os.path.exists(S + "/Desk/shelf.txt"), "the file is in the Trash"); c.right("shelf.txt" not in listed(), "the shelf no longer lists it"); c.right("plain.txt" in listed(), "and still lists the other"); esc()

def keys():
    section("Escape after a drag")
    fresh(S + "/F19", ["note %d.txt" % i for i in range(1, 20)]); lay(one()); ds.sheets("Sheets:1200,160,420,300"); idle()
    def escape(c):
        c.there(pane(), "it is still open after the drag"); n = len(ds.lines()); puppet("key", "esc"); gone = wait(lambda: not pane(), 1.5); got = [l for l in ds.lines()[n:] if "KEY 53" in l]; c.right(gone, "Escape closes it"); c.right(not got, "and does not reach the app in front: %s" % got)
    with Case("Escape after an app was dragged out of a group") as c:
        open_(c, "^First", "Birch"); puppet("key", "esc"); c.there(wait(lambda: not pane(), 1.5), "without a drag Escape closes the group"); a = open_(c, "^First", "Birch"); d = drag(a, edge()); c.took(carried(d, "Birch.app") and wait(lambda: "Birch" not in members("First"), 3), "Birch went to the bar"); nap(0.7); escape(c)
    shut()
    with Case("Escape and the arrows after a file was dragged out of a folder") as c:
        a = open_(c, "^F19$", "note 3.txt"); w = pane(); d = drag(a, (w["x"] + 300, w["y"] + 300)); c.took(carried(d, "note 3.txt"), "a drag with %s, let go beside the folder" % d["files"]); nap(1.2); shot("after-file-drag"); c.there("note 2.txt" in names() and "note 19.txt" not in names(), "its first page shows"); puppet("key", "right"); c.right(wait(lambda: "note 19.txt" in names(), 2), "the right arrow turns the page: %s" % names()[-2:]); escape(c)
    shut(); sh("pkill", "-x", "Sheets")

def moves():
    section("an app out of a group on a full group, on the desktop")
    lay(one()); idle()
    with Case("on a full group") as c:
        n = members("Full"); c.there(len(n) == 9 and "Dummy" in members("First"), "one group is full, the other lists Dummy"); a = open_(c, "^First", "Dummy"); d = drag(a, tile("^Full"), picture="app-over-full-group"); c.took(carried(d, "Dummy.app"), "a drag with %s" % d["files"]); nap(2)
        c.right("Dummy" in members("First"), "it stays in its group: %s" % members("First")); c.right(members("Full") == n, "the full group is as it was"); shut()
    with Case("on the empty desktop") as c:
        alone(c, "Acorn"); c.there("Acorn" in members("First"), "the group lists it"); a = open_(c, "^First", "Acorn"); d = drag(a, (1700, 250)); c.took(carried(d, "Acorn.app"), "a drag with %s" % d["files"]); wait(lambda: "Acorn" not in members("First"), 3); nap(0.8)
        c.right("Acorn" not in members("First"), "it left the group: %s" % members("First")); c.right("app(Acorn.app)" not in look()[0], "and has no tile"); stays(c, "Acorn"); shut()

def folders():
    section("folder tiles")
    fresh(S + "/F181", ["leaf %03d.txt" % i for i in range(1, 182)]); fresh(S + "/F180", ["card %03d.txt" % i for i in range(1, 181)]); fresh(S + "/Live", ["y.txt"]); drive("Attic", "Papers"); open("/Volumes/Attic/Papers/p.txt", "w").write("p") if not FAKE else None
    fo = lambda n: T("folder", path=n if n[0] == "/" else S + "/" + n); lay(layout(space(app("Calculator"), fo("F181"), fo("F180"), fo("Live"), fo("/Volumes/Attic/Papers"), T("trash")))); idle(); print("  ", tiles_seen())
    def go(c, name): c.there(shut(), "no folder is open"); at = tile("^%s$" % name); c.there(at, "the tile %s" % name); click(at); c.there(wait(pane, 3), "its panel is open"); nap(1.2)
    for name, end, more in (("F181", "leaf 179.txt", "2 more"), ("F180", "card 180.txt", None)):
        with Case("the last page of %s" % name) as c:
            c.there(len(os.listdir(S + "/" + name)) == int(name[1:]), "the folder holds %d files" % len(os.listdir(S + "/" + name))); go(c, name); dots = sorted((r for r in cells() if r["desc"].startswith("Page ")), key=lambda r: r["x"]); c.there(len(dots) == 10, "it has %d pages" % len(dots)); click(mid(dots[-1])); wait(lambda: end in names(), 3); nap(0.5)
            n = names(); shot("last-page-" + name); c.took(end in n, "the last page is shown, up to %s" % end); m = [x for x in n if "more" in x]; c.right(bool(m) == bool(more) and (not more or m[0].startswith(more)), "after it: %s" % (m or "nothing")); c.right("leaf 180.txt" not in n and "leaf 181.txt" not in n, "and none of those it counts")
        shut()
    with Case("an open folder follows its files") as c:
        go(c, "Live"); c.there("y.txt" in names(), "it shows y.txt"); c.there("new.txt" not in names(), "and no new.txt"); open(S + "/Live/new.txt", "w").write("n"); c.took(os.path.exists(S + "/Live/new.txt"), "a file came"); c.right(wait(lambda: "new.txt" in names(), 4), "it is shown"); os.remove(S + "/Live/y.txt"); c.right(wait(lambda: "y.txt" not in names() and "new.txt" in names(), 4), "the deleted one is not: %s" % names()); shut(); idle(); nap(0.5); v = [r["value"] for r in docks()[0][1] if r["desc"] == "Live"]; c.right(v == [""], "no dot for what was seen: %s" % v)
    with Case("a folder on a drive that is not connected") as c:
        go(c, "Papers"); c.there("p.txt" in names(), "with the drive it shows p.txt"); c.there(shut(), "closed"); c.took(unplug("Attic"), "the drive was ejected"); nap(1); go(c, "Papers"); w = "“Attic” is not connected"; wait(lambda: w in names(), 4); n = names(); shot("drive-away"); c.right(w in n, "it says: %s" % n); c.right(not [x for x in n if x.startswith("Remove")], "no button to remove it"); shut(); c.right("folder(Papers)" in look()[0], "the tile stays")
        plug("Attic"); nap(1.5); go(c, "Papers"); c.right(wait(lambda: "p.txt" in names(), 3), "with the drive back it shows p.txt again"); shut()
    unplug("Attic")

def huge():
    section("a folder with 50,000 files")
    fresh(S + "/Huge", [])
    if not FAKE:
        for i in range(1, 50001): os.close(os.open(S + "/Huge/f%05d.txt" % i, os.O_CREAT | os.O_WRONLY))
    lay(layout(space(app("Calculator"), T("folder", path=S + "/Huge"), T("trash")))); idle(); me = pid()
    with Case("a folder with 50,000 files") as c:
        c.there(len(os.listdir(S + "/Huge")) == 50000, "it holds 50,000 files"); at = tile("^Huge$"); c.there(at and not pane(), "its tile at %s" % (at,)); click(at); t0 = time.time(); p = wait(pane, 6, 0.05); c.took(p, "its panel is open, %.1f s after the click" % (time.time() - t0)); first = time.time() - t0; shot("huge-at-once"); f = wait(lambda: "f00001.txt" in names(), 20); print("   the files after %.1f s" % (time.time() - t0)); c.right(first < 1.5, "at once: %.1f s" % first); c.right(f, "its files show")
        dots = sorted((r for r in cells() if r["desc"].startswith("Page ")), key=lambda r: r["x"]); dots and click(mid(dots[-1])); nap(1.2); shot("huge-last"); m = [x for x in names() if "more" in x]; c.right(m and re.match(r"49.?821 more", m[0]), "the last place says %s" % m); c.right(shut() and pid() == me, "it closes, Perch runs on")

def panel():
    section("a deleted folder in the notch panel")
    N = SUP + "/notch.json"; quit(); was = data(N); fresh(S + "/Lost", ["l.txt"]); t = T("folder", path=S + "/Lost"); write([t], N); lay(layout(space(app("Calculator"), T("trash"))))
    with Case("a deleted folder in the notch panel") as c:
        c.there([x["id"] for x in read(N) or []] == [t["id"]], "the panel has the folder alone"); move((700, 300)); move((960, 14)); nap(1.2); print("  ", puppet("clickon", "Widgets", "--role", "AXButton", "--exact")[:120]); nap(1); r = [x for x in find("^Lost$") if x["w"] > 20 and x["y"] < 500]; shot("panel"); c.there(r, "its tile is in the open panel")
        shutil.rmtree(S + "/Lost"); c.took(not os.path.exists(S + "/Lost"), "the folder was deleted"); d = look(); click(mid(r[0])); c.there(wait(pane, 3), "a click opens it"); wait(lambda: "This folder was moved or deleted" in names(), 4); n = names(); shot("panel-lost"); c.right("This folder was moved or deleted" in n, "it says: %s" % n); b = cell("Remove from Panel"); c.right(b and "Remove from Dock" not in n, "the button reads Remove from Panel")
        if b: click(b); nap(1.5); c.right(t["id"] not in [x["id"] for x in read(N) or []], "it takes the tile out of the panel"); c.right(look() == d, "the dock is as it was"); c.right(not pane(), "and closes")
    shut(); quit(); (write(was.decode(), N) if was else os.path.lexists(N) and os.remove(N))

def bin():
    section("the Trash when Perch may not look into it")
    tell("Finder", "set warns before emptying of trash to false"); lay(one()); idle(); fresh(S + "/Bin", ["one.txt", "two.txt"]); at = tile(BIN); r = [at[0] - 28, at[1] - 28, 56, 56] if at else None; pic = {}
    empty = lambda: tell("Finder", "empty trash"); kill = lambda f: tell("Finder", 'delete (POSIX file "%s" as alias)' % f)
    def held():
        try: return [n for n in os.listdir(TRASH) if n != ".DS_Store"]
        except OSError: return []
    def now(name): move((1500, 500)); nap(0.3); return shot(name)
    def full_(name):
        f = now(name); e, g = differ(f, pic["empty"], r), differ(f, pic["full"], r); print("   the tile differs from empty by %.1f %%, from full by %.1f %%" % (e, g)); return True if g < 1 < e else False if e < 1 < g else None
    sh("open", "-g", "-a", APPS + "/Reader.app", "--args", "--log", OUT + "/reader.log", "--list", TRASH); wait(lambda: running("Reader"), 5); nap(1.5); note("an app without any grant reads the Trash: " + " ".join(l for l in (open(OUT + "/reader.log").read() if os.path.exists(OUT + "/reader.log") else "").split("\n") if "LIST" in l)[:200]); sh("pkill", "-x", "Reader")
    with Case("the Trash cannot be looked into") as c:
        held() and empty(); wait(lambda: not held(), 6); c.there(r and not held(), "the Trash is empty and the tile at %s" % (at,)); nap(1.5); pic["empty"] = now("trash-empty"); kill(S + "/Bin/one.txt"); c.there(wait(held, 6), "Finder put %s in it" % held()); nap(1.6); pic["full"] = now("trash-full"); c.there(differ(pic["empty"], pic["full"], r) > 3, "the two pictures of the tile differ")
        drive("Stick"); open("/Volumes/Stick/a.txt", "w").write("a") if not FAKE else None; nap(1); kill("/Volumes/Stick/a.txt"); T_ = "/Volumes/Stick/.Trashes/%d" % os.getuid(); c.there(wait(lambda: os.path.isdir(T_) and os.listdir(T_), 6), "a drive has a full Trash too"); restart(); idle(); nap(1.5); c.there(full_("trash-seen") is True, "after a restart Perch shows it full")
        quit(); os.chmod(TRASH, 0); shut_ = not os.access(TRASH, os.R_OK)
        try: p = start(); idle(); nap(2.5); c.took(shut_ and p and tile(BIN), "Perch started while the Trash is shut"); asks = [(w["owner"], w["name"]) for w in js("wins") if w["owner"] in ("UserNotificationCenter", "universalAccessAuthWarn", "CoreServicesUIAgent", "SecurityAgent")]; c.right(full_("trash-shut") is False, "the tile shows an empty Trash, and does not look at the drive"); c.right(not asks, "no question is on the screen: %s" % asks); c.right(pid() == p, "Perch runs on")
        finally: os.chmod(TRASH, 0o700)
        restart(); idle(); nap(1.5); c.right(full_("trash-open-again") is True, "and once it opens again, a full one")
    unplug("Stick"); empty()

def late():
    section("a box about the layout, and the dock meanwhile")
    V = "/Volumes/Depot"; drive("Depot"); keep = SUP + ".keep"; N = SUP + "/notch.json"; opened = lambda: sh("open", "-g", "-a", APPS + "/Late.app", "--args", "--log", "/dev/null", "Late:1500,150,300,200"); has = lambda: "Late" in tiles_seen()
    put("showRunning", "-bool", "true")
    with Case("the dock goes on while a box is open") as c:
        lay(layout(space(app("Calculator"), T("trash")))); quit(); os.rename(SUP, keep); shutil.copytree(keep, V + "/All") if not FAKE else None; os.symlink(V + "/All", SUP); start(); c.there(not has(), "Late is not in the dock"); opened(); c.there(wait(has, 8), "without a box, an app that opens gets its icon"); sh("pkill", "-x", "Late"); c.there(wait(lambda: not has(), 8), "and loses it when it quits"); quit(); os.path.exists(N) or write([], N)
        c.there(unplug("Depot") and not os.path.exists(SUP), "the drive with both layouts is gone"); put("notch.enabled", "-bool", "false"); start(settle=0); box_ = lambda words="^The (dock|notch panel) cannot": wait(lambda: next(iter(find(words)), None), 9); f = box_(); c.took(f, "a box is open: %s" % (f and says(f))); c.there(not has(), "Late is not in the dock: %s" % tiles_seen()); t0 = time.time(); opened(); ok = wait(has, 9); shot("box-and-late"); c.right(ok, "the app that opened meanwhile has its icon, %.1f s after" % (time.time() - t0)); sh("pkill", "-x", "Late"); c.right(wait(lambda: not has(), 9), "and loses it again"); c.right(find("^The (dock|notch panel) cannot"), "the box is still open")
        for _ in range(2): puppet("axpress", "OK", "--exact"); nap(1.2)
        c.right(not find("^The (dock|notch panel) cannot"), "after two times OK no box is left")
    sh("pkill", "-x", "Late"); sh("defaults", "delete", D, "notch.enabled"); put("showRunning", "-bool", "false"); quit(); os.path.islink(SUP) and os.remove(SUP); os.path.isdir(keep) and (os.path.isdir(SUP) or os.rename(keep, SUP)); unplug("Depot")

def addlink():
    section("Add Link, refused and then given up")
    lay(layout(space(app("Calculator"), T("trash")))); idle(); texts = lambda: [r["value"] for r in tree() if r["role"] == "AXStaticText"]
    with Case("Cancel after a refusal") as c:
        n = look(); c.there(menu(edge(), "Add Link"), "Add Link was picked"); nap(1); c.there("New link" in texts(), "the box is open"); puppet("type", "not a link"); nap(0.5); c.there("not a link" in [r["value"] for r in tree() if r["role"] == "AXTextField"], "typed"); puppet("key", "return"); nap(1); c.took([t for t in texts() if t.startswith("This is not an address")], "it was refused"); puppet("key", "esc"); nap(1); c.right("New link" not in texts(), "the box closes"); c.right(look() == n, "nothing is added")
