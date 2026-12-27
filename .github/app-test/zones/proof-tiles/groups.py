# Temporary: an app out of a group on the Trash, on the bar, on other tiles and groups; files on the Trash.
from pt import *
DUMMY = APPS + "/Dummy.app"
def prepare():
    shutil.rmtree(APPS, ignore_errors=True)
    for n in ("Dummy", "Acorn", "Birch", "Cedar"): mk(n)
    fresh(S + "/F19", ["note %d.txt" % i for i in range(1, 20)]); fresh(S + "/Desk", ["shelf.txt", "plain.txt"])
def full(): return T("appGroup", label="Full", paths=["/System/Applications/%s.app" % n for n in "Mail Maps Music Photos Reminders Stocks Books Podcasts TV".split()])
def one(*more): return layout(space(app("Calculator"), app("TextEdit"), group("First", *[APPS + "/%s.app" % n for n in ("Dummy", "Acorn", "Birch")]), group("Second", "Chess"), full(), T("folder", path=S + "/F19"), T("activeApps"), T("shelf"), T("trash")), *more)
def open_(c, tile_name, wanted, dock=0):
    """Opens a group or a folder and gives the place of one thing in it."""
    at = tile(tile_name, dock); c.there(at, "the tile %s at %s" % (tile_name, at))
    if not pane(): click(at); nap(0.9)
    c.there(pane(), "its panel is open"); at = wait(lambda: cell(wanted), 3); c.there(at, "%s in the panel at %s" % (wanted, at)); return at
def alone(c, name="Dummy"):
    """Before a loss can be seen: the app is on the disk and not in the Trash."""
    c.there(os.path.exists(APPS + "/%s.app/Contents/Info.plist" % name) and not intrash(name), name + ".app is in its folder and not in the Trash")
def stays(c, name="Dummy"):
    c.right(os.path.exists(APPS + "/%s.app/Contents/Info.plist" % name), name + ".app is still in its folder")
    c.right(not intrash(name), name + ".app is not in the Trash, which holds %s" % (os.listdir(TRASH) if os.path.isdir(TRASH) else "nothing"))
def shut():
    for _ in range(3):
        if not pane(): return
        esc()

def trash_from_group(why, *via):
    with Case(why) as c:
        alone(c); c.there("Dummy" in (members("First") or []), "the group lists Dummy: %s" % members("First"))
        a = open_(c, "^First", "Dummy"); b = tile("^trash$|^Trash$"); c.there(b, "the Trash tile at %s" % (b,))
        d = drag(a, b, *via, picture="app-held-over-trash"); c.took(carried(d, "Dummy.app"), "a drag with %s" % d["files"])
        wait(lambda: "Dummy" not in (members("First") or []), 3); nap(1.5)
        c.right("Dummy" not in (members("First") or ["Dummy"]), "it left the group: %s" % members("First")); stays(c)
        c.right("app(Dummy.app)" not in look()[0], "and has no tile"); shut()
def trash_from_finder(why):
    with Case(why) as c:
        alone(c); finder(APPS); a = infinder("Dummy"); c.there(a, "Dummy in a Finder window at %s" % (a,))
        b = tile("^trash$|^Trash$"); c.there(b, "the Trash tile at %s" % (b,))
        d = fdrag("Dummy", b, picture="finder-app-held-over-trash"); c.took(carried(d, "Dummy.app"), "a drag with %s" % d["files"])
        wait(lambda: intrash("Dummy"), 5)
        c.right(not os.path.exists(DUMMY), "Dummy.app left its folder"); c.right(intrash("Dummy"), "and is in the Trash: %s" % intrash("Dummy"))
    for n in intrash("Dummy"): shutil.rmtree(TRASH + "/" + n, ignore_errors=True)
    mk("Dummy")

def loss():
    section("what is let go on the Trash")
    prepare(); lay(one()); idle(); print("  ", tiles_seen()); shot("the-dock")
    trash_from_group("an app of a group on the Trash")
    trash_from_finder("right after it, the same app from Finder on the Trash")
    lay(one()); idle()
    trash_from_group("an app of a group on the Trash, by way of the desktop", (1700, 300), (900, 200))
    with Case("a second app of the group, one after the other") as c:
        alone(c, "Acorn"); a = open_(c, "^First", "Acorn"); b = tile("^trash$|^Trash$"); d = drag(a, b); c.took(carried(d, "Acorn.app"), "a drag with %s" % d["files"])
        wait(lambda: "Acorn" not in (members("First") or []), 3); nap(1); c.right(members("First") == ["Birch"], "the group holds %s" % members("First")); stays(c, "Acorn"); shut()
    with Case("an app out of Active Apps on the Trash") as c:
        sh("open", "-a", DUMMY, "--args", "--log", OUT + "/dummy.log", "Small:1500,150,300,200"); wait(lambda: running("Dummy"), 6); nap(1.5); idle()
        alone(c); before = look(); a = open_(c, "^Active apps", "Dummy"); b = tile("^trash$|^Trash$")
        d = drag(a, b, picture="active-app-held-over-trash"); c.took(carried(d, "Dummy.app"), "a drag with %s" % d["files"]); nap(2.5)
        c.right(look() == before, "the dock is as it was"); stays(c); c.right(running("Dummy"), "Dummy still runs"); shut()
    sh("pkill", "-x", "Dummy")
    with Case("a file out of an open folder on the Trash") as c:
        a = open_(c, "^F19$", "note 1.txt"); c.there(os.path.exists(S + "/F19/note 1.txt") and not intrash("note 1.txt"), "the file is in its folder, not in the Trash")
        d = drag(a, tile("^trash$|^Trash$")); c.took(carried(d, "note 1.txt"), "a drag with %s" % d["files"]); wait(lambda: intrash("note 1.txt"), 5)
        c.right(intrash("note 1.txt") and not os.path.exists(S + "/F19/note 1.txt"), "the file is in the Trash and no longer in the folder"); shut()
    quit(); put("shelf", "-array", S + "/Desk/shelf.txt", S + "/Desk/plain.txt"); start(); idle()
    with Case("a file off the shelf on the Trash") as c:
        listed = lambda: sh("defaults", "read", D, "shelf"); t = tile("File Shelf|Inbox"); c.there(t, "the shelf tile at %s" % (t,)); n0 = len(wins()); click(t); nap(1)
        c.there(len(wins()) > n0, "its list is open"); r = [x for x in find("^shelf.txt$") if x["w"]]; c.there(r and "shelf.txt" in listed(), "shelf.txt is in it"); shot("shelf-list")
        d = drag(mid(r[0]), tile("^trash$|^Trash$"), picture="shelf-file-held"); c.took(carried(d, "shelf.txt"), "a drag with %s" % d["files"]); wait(lambda: intrash("shelf.txt"), 5); nap(0.6)
        c.right(intrash("shelf.txt") and not os.path.exists(S + "/Desk/shelf.txt"), "the file is in the Trash"); c.right("shelf.txt" not in listed(), "the shelf no longer lists it"); c.right("plain.txt" in listed(), "and still lists the other"); esc()

def moves():
    section("an app out of a group on the bar and on other tiles")
    lay(one()); idle()
    def out(c, name, to, where, **k):
        c.there(name in (members("First") or []), "the group lists it: %s" % members("First")); a = open_(c, "^First", name); c.there(to, "%s at %s" % (where, to))
        d = drag(a, to, **k); c.took(carried(d, name + ".app"), "a drag with %s" % d["files"]); wait(lambda: name not in (members("First") or []), 2.5); nap(0.8)
    with Case("on a free part of the bar") as c:
        out(c, "Dummy", edge(), "a free part of the bar", picture="app-held-over-bar")
        c.right("Dummy" not in members("First"), "it left the group"); t = look()[0]; c.right(t[:3] == ["app(Calculator.app)", "app(TextEdit.app)", "app(Dummy.app)"], "its tile stands after the apps: %s" % t[:4]); shut()
    with Case("on the icon of an app") as c:
        c.there(not running("Calculator"), "Calculator does not run"); out(c, "Acorn", tile("^Calculator$"), "Calculator")
        t = look()[0]; c.right("Acorn" not in members("First"), "it left the group"); c.right(t[:2] == ["app(Calculator.app)", "app(Acorn.app)"], "its tile stands beside that app: %s" % t[:4]); nap(1.5)
        c.right(not running("Calculator"), "Calculator was not opened"); shut()
    with Case("on another group") as c:
        out(c, "Birch", tile("^Second"), "the second group", picture="app-held-over-group"); c.right("Birch" not in members("First"), "it left the first group"); c.right(members("Second") == ["Chess", "Birch"], "it is in the second: %s" % members("Second")); shut()
    shot("after-moves")
    with Case("from Finder onto the bar, while a group has it") as c:
        lay(one()); idle(); finder(APPS); a = infinder("Cedar"); c.there(a, "Cedar in Finder at %s" % (a,)); g = tile("^Second"); d = fdrag("Cedar", g); c.there(carried(d, "Cedar.app"), "it was dragged onto the second group")
        wait(lambda: "Cedar" in members("Second"), 3); c.there("Cedar" in members("Second"), "the group has it"); c.there("app(Cedar.app)" not in look()[0], "it has no tile")
        d = fdrag("Cedar", edge()); c.took(carried(d, "Cedar.app"), "a drag with %s" % d["files"]); wait(lambda: "app(Cedar.app)" in look()[0], 3)
        c.right("app(Cedar.app)" in look()[0], "it has a tile: %s" % look()[0][:5]); c.right("Cedar" in members("Second"), "the group keeps it")
    with Case("an app that has a tile too: no second one") as c:
        c.there("app(Cedar.app)" in look()[0], "Cedar has a tile and is in the second group"); a = open_(c, "^Second", "Cedar"); d = drag(a, edge()); c.took(carried(d, "Cedar.app"), "a drag with %s" % d["files"])
        wait(lambda: "Cedar" not in members("Second"), 3); nap(0.6); c.right("Cedar" not in members("Second"), "it left the group"); c.right(look()[0].count("app(Cedar.app)") == 1, "it has one tile"); shut()
    with Case("on a full group") as c:
        n = members("Full"); c.there(len(n) == 9, "the group is full"); a = open_(c, "^First", "Dummy"); d = drag(a, tile("^Full"), picture="app-held-over-full-group"); c.took(carried(d, "Dummy.app"), "a drag with %s" % d["files"]); nap(2)
        c.right("Dummy" in members("First"), "it stays in its group: %s" % members("First")); c.right(members("Full") == n, "the full group is as it was"); shut()
    with Case("on the empty desktop") as c:
        out(c, "Acorn", (1700, 250), "the desktop"); c.right("Acorn" not in members("First"), "it left the group"); c.right("app(Acorn.app)" not in look()[0], "and has no tile"); stays(c, "Acorn"); shut()
    with Case("the dock after a quit") as c:
        was = look(); c.there(was and "app(Cedar.app)" in was[0], "the dock has Cedar"); c.took(quit(), "Perch quit"); start(); c.right(look() == was, "the same tiles"); c.right("Cedar" in tiles_seen(), "and they are in the bar")
