# Temporary: the bar of a second display, the Trash tile and what Finder does, folder tiles, links.
from pt import *
from groups import one, open_, shut, stays, full, APPS, DUMMY
VD = [None]
def display(*sizes):
    """Plugs a second display in, or with no size pulls it out."""
    if VD[0]: VD[0].terminate(); VD[0].wait(); VD[0] = None; wait(lambda: len(screens()) == 1, 8); nap(1.5)
    if sizes and not FAKE: VD[0] = subprocess.Popen(["bin/vd", *sizes], stdout=open(OUT + "/vd.log", "a"), stderr=subprocess.STDOUT)
    if sizes: ok = wait(lambda: len(screens()) == 2, 10); nap(1); return ok

def second():
    section("apps out of a group on the bar of a second display")
    d = one(space(app("Notes"), app("Chess"), group("Third", APPS + "/Cedar.app"), T("digitalClock"), T("trash"))); lay(d); display("1440x900"); tk("place", "right"); nap(2.5); idle(); print("  ", screens(), tiles_seen(1))
    def go(c, name, to, where, via=(), src="First", dock=0):
        c.there(len(docks()) == 2 and name in (members(src) or []), "two docks, and the group lists it: %s" % members(src)); a = open_(c, "^" + src, name, dock); c.there(to, "%s at %s" % (where, to))
        r = drag(a, to, *via, secs=0.9, picture="app-held-over-second-bar", display=2); c.took(carried(r, name + ".app"), "a drag with %s" % r["files"]); wait(lambda: name not in (members(src) or []), 3); nap(0.8)
    with Case("onto a free part of the second bar") as c:
        go(c, "Dummy", edge(1), "a free part of the second bar"); c.right("Dummy" not in members("First"), "it left the group"); c.right("app(Dummy.app)" in look()[1], "it has a tile there: %s" % look()[1]); c.right("app(Dummy.app)" not in look()[0] and "Dummy" in tiles_seen(1), "there alone, and the bar shows it"); shut()
    with Case("onto the icon of an app of the second bar") as c:
        c.there(not running("Chess"), "Chess does not run"); go(c, "Acorn", tile("^Chess$", 1), "Chess"); c.right("Acorn" not in members("First"), "it left the group"); c.right("app(Acorn.app)" in look()[1], "it has a tile there: %s" % look()[1]); nap(1.2); c.right(not running("Chess"), "Chess was not opened"); shut()
    with Case("onto a group of the second bar") as c:
        go(c, "Birch", tile("^Third", 1), "the group"); c.right(members("Third") == ["Cedar", "Birch"] and "Birch" not in members("First"), "it moved to that group: %s" % members("Third")); shut()
    with Case("onto the Trash of the second bar") as c:
        c.there(os.path.exists(APPS + "/Birch.app") and not intrash("Birch"), "Birch.app is in its folder"); go(c, "Birch", tile("^trash$|^Trash$", 1), "the Trash tile", src="Third", dock=1); c.right("Birch" not in members("Third"), "it left the group"); stays(c, "Birch"); shut()
    with Case("from Finder onto the second bar") as c:
        finder(APPS); a = infinder("Cedar"); c.there(a and edge(1), "Cedar in Finder at %s" % (a,)); was = look(); r = fdrag("Cedar", edge(1), secs=0.9, picture="finder-app-over-second-bar", display=2); c.took(carried(r, "Cedar.app"), "a drag with %s" % r["files"]); nap(1.5)
        c.right(look() == was, "nothing is added there, as before"); c.right(os.path.exists(APPS + "/Cedar.app"), "and the app is where it was")
    display()

def bin():
    section("the Trash tile follows Finder")
    tell("Finder", "set warns before emptying of trash to false"); lay(one()); idle(); fresh(S + "/Bin", ["one.txt", "two.txt", "three.txt"])
    at = tile("^trash$|^Trash$"); r = [at[0] - 28, at[1] - 28, 56, 56] if at else None
    empty = lambda: tell("Finder", "empty trash"); kill = lambda f: tell("Finder", 'delete (POSIX file "%s" as alias)' % f)
    held = lambda: [n for n in os.listdir(TRASH) if n != ".DS_Store"] if os.path.isdir(TRASH) else []
    def now(name): move((1500, 500)); nap(0.3); return shot(name)
    pic = {}
    def full(c, name):
        """True for a full Trash, False for an empty one, by the two pictures of the first try."""
        f = now(name); e, g = differ(f, pic["empty"], r), differ(f, pic["full"], r); print("   the tile differs from empty by %.1f %%, from full by %.1f %%" % (e, g)); return True if g < 1 < e else False if e < 1 < g else None
    with Case("a file deleted in Finder, then the Trash emptied") as c:
        empty(); wait(lambda: not held(), 6); c.there(r and not held(), "the Trash is empty and the tile at %s" % (at,)); nap(1.5); pic["empty"] = now("trash-empty")
        kill(S + "/Bin/one.txt"); wait(held, 6); c.took(held(), "Finder put %s in the Trash" % held()); nap(1.6); pic["full"] = now("trash-full")
        x = differ(pic["empty"], pic["full"], r); c.right(x > 3, "the tile changed within two seconds, by %.1f %%" % x); empty(); wait(lambda: not held(), 6); c.took(not held(), "the Trash was emptied"); nap(1.6); c.right(full(c, "trash-empty-again") is False, "the tile is as it was when empty")
    with Case("a drive with things in its Trash") as c:
        c.there("full" in pic and differ(pic["empty"], pic["full"], r) > 3, "pictures of both states"); drive("Stick"); [open("/Volumes/Stick/%s.txt" % n, "w").write(n) for n in ("a", "b")] if not FAKE else None; nap(1); T_ = "/Volumes/Stick/.Trashes/%d" % os.getuid(); inside_ = lambda: os.listdir(T_) if os.path.isdir(T_) else []
        kill("/Volumes/Stick/a.txt"); wait(inside_, 6); c.there(inside_() and not held(), "the drive has a Trash of its own with %s, the Mac's is empty" % inside_()); nap(1.6); note("the first thing ever deleted on a new drive: the tile shows a full Trash: %s" % full(c, "stick-first"))
        unplug("Stick"); nap(1.6); c.right(full(c, "stick-away") is False, "without the drive the tile is empty"); plug("Stick"); nap(2); c.there(inside_(), "the drive is back, with %s in its Trash" % inside_()); c.right(full(c, "stick-back") is True, "the tile is full"); empty(); wait(lambda: not inside_(), 6); c.took(not inside_(), "emptied in Finder"); nap(1.6); c.right(full(c, "stick-emptied") is False, "the tile is empty")
        kill("/Volumes/Stick/b.txt"); wait(inside_, 6); c.took(inside_() and not held(), "a second file deleted on the drive"); nap(1.6); c.right(full(c, "stick-again") is True, "the tile is full"); unplug("Stick"); nap(1.6); c.right(full(c, "stick-ejected") is False, "and empty once the drive is ejected")
    with Case("without Full Disk Access") as c:
        c.there("full" in pic, "pictures of both states"); db = "/Library/Application Support/com.apple.TCC/TCC.db"; q = lambda s: sh("sudo", "sqlite3", db, s); quit(); kill(S + "/Bin/two.txt"); wait(held, 6); plug("Stick"); c.there(held(), "the Trash holds %s and a drive is there" % held())
        q("DELETE FROM access WHERE service='kTCCServiceSystemPolicyAllFiles' AND client='dev.perch.Perch';"); c.there(not q("SELECT client FROM access WHERE service='kTCCServiceSystemPolicyAllFiles' AND client='dev.perch.Perch';"), "Perch has no Full Disk Access"); sh("sudo", "killall", "tccd"); sh("killall", "tccd"); nap(1.5); t0 = time.strftime("%Y-%m-%d %H:%M:%S")
        asks = lambda: [(w["owner"], w["name"], w["w"], w["h"]) for w in js("wins") if w["owner"] in ("UserNotificationCenter", "universalAccessAuthWarn", "CoreServicesUIAgent", "SecurityAgent", "tccd")]; a0 = asks(); p = start(); nap(4); c.took(p and tile("^trash$|^Trash$"), "Perch runs with a Trash tile")
        c.right(asks() == a0, "no question on the screen: %s" % asks()); log = sh("log", "show", "--style", "compact", "--start", t0, "--predicate", 'subsystem == "com.apple.TCC" AND eventMessage CONTAINS "PROMPT"', t=60); mine = [l for l in log.split("\n") if "perch" in l.lower() and "PROMPTING" in l]; c.right(not mine, "and none was asked for: %s" % mine[:2])
        c.right(full(c, "no-access") is False, "the tile shows an empty Trash"); c.right(pid() == p, "Perch runs on"); quit()
    now_ = int(time.time()); sh("sudo", "sqlite3", "/Library/Application Support/com.apple.TCC/TCC.db", "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCServiceSystemPolicyAllFiles','dev.perch.Perch',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,%d);" % now_)
    sh("sudo", "killall", "tccd"); sh("killall", "tccd"); nap(1); unplug("Stick"); empty()

def folders():
    section("folder tiles")
    DL = HOME + "/Downloads"; os.makedirs(DL, exist_ok=True); [os.remove(DL + "/" + n) for n in os.listdir(DL) if n.startswith("dl-")]; [open(DL + "/dl-%d.txt" % i, "w").write("x") for i in (1, 2, 3)]
    fresh(S + "/F340", ["page %03d.txt" % i for i in range(1, 341)]); fresh(S + "/F181", ["leaf %03d.txt" % i for i in range(1, 182)]); fresh(S + "/F180", ["card %03d.txt" % i for i in range(1, 181)]); fresh(S + "/Gone", ["x.txt"]); fresh(S + "/Moved", ["y.txt"]); fresh(S + "/Shut", ["z.txt"]); drive("Attic", "Papers"); open("/Volumes/Attic/Papers/p.txt", "w").write("p") if not FAKE else None
    fo = lambda n: T("folder", path=n if n[0] == "/" else S + "/" + n)
    lay(layout(space(app("Calculator"), fo("F340"), fo("F181"), fo("F180"), fo("Gone"), fo("Moved"), fo("Shut"), fo("/Volumes/Attic/Papers"), T("downloads"), T("trash")))); idle(); print("  ", tiles_seen())
    def go(c, name): at = tile("^%s$" % name); c.there(at, "the tile %s" % name); click(at); wait(pane, 3); nap(1.2); c.there(pane(), "its panel is open")
    def last(c): dots = sorted((r for r in cells() if r["desc"].startswith("Page ")), key=lambda r: r["x"]); c.there(len(dots) == 10, "it has %d pages" % len(dots)); click(mid(dots[-1])); nap(1.2)
    names = lambda: [r["desc"] or r["value"] for r in cells() if r["w"] > 60]
    for name, end, more in (("F340", "page 179.txt", "161 more"), ("F181", "leaf 179.txt", "2 more"), ("F180", "card 180.txt", None)):
        with Case("the last page of %s" % name) as c:
            c.there(len(os.listdir(S + "/" + name)) == int(name[1:]), "the folder holds %d files" % len(os.listdir(S + "/" + name))); go(c, name); last(c); n = names(); c.took(end in n, "the last page is shown, up to %s" % end); shot("last-page-" + name)
            m = [x for x in n if "more" in x]; c.right(bool(m) == bool(more) and (not more or m[0].startswith(more)), "after it: %s" % (m or "nothing")); c.right(not more or "page 180.txt" not in n, "and no file of the rest")
            if more:
                tell("Finder", "close every window"); c.there(name not in fwin(), "Finder has no window of it"); at = cell(m[0]) if m else None; at and click(at); w = wait(lambda: name in fwin(), 5); c.right(w, "a click opens the folder in Finder"); c.right(not pane(), "and closes the panel"); tell("Finder", "close every window")
            esc()
    new = lambda n: next((r["value"] for r in (docks() or [(0, [])])[0][1] if r["desc"] == n), "no tile")
    with Case("the dot of Downloads") as c:
        idle(); c.there(new("Downloads") == "", "no dot"); go(c, "Downloads"); esc(); os.remove(DL + "/dl-1.txt"); nap(2.2); c.took(not os.path.exists(DL + "/dl-1.txt"), "a file was deleted"); c.right(new("Downloads") == "", "no dot after it"); os.rename(DL + "/dl-2.txt", DL + "/dl-2b.txt"); nap(2.2); c.right(new("Downloads") == "", "no dot after a new name")
        open(DL + "/dl-big.zip.crdownload", "w").write("part"); nap(2.2); c.right(new("Downloads") == "", "no dot while a download runs"); os.rename(DL + "/dl-big.zip.crdownload", DL + "/dl-big.zip"); wait(lambda: new("Downloads") == "New files", 3); c.right(new("Downloads") == "New files", "a dot once it is complete"); shot("dot")
        go(c, "Downloads"); esc(); nap(0.5); c.right(new("Downloads") == "", "gone once Downloads was opened")
        open(DL + "/dl-plain.txt", "w").write("n"); wait(lambda: new("Downloads") == "New files", 3); c.right(new("Downloads") == "New files", "a plain new file gives one too"); go(c, "Downloads"); esc()
    with Case("an open folder follows its files") as c:
        go(c, "Moved"); c.there("y.txt" in names(), "it shows y.txt"); open(S + "/Moved/new.txt", "w").write("n"); wait(lambda: "new.txt" in names(), 4); c.took(os.path.exists(S + "/Moved/new.txt"), "a file came"); c.right("new.txt" in names(), "it is shown"); os.remove(S + "/Moved/y.txt"); wait(lambda: "y.txt" not in names(), 4); c.right("y.txt" not in names() and "new.txt" in names(), "and the deleted one is not"); esc(); idle(); c.right(new("Moved") == "", "no dot for what was seen")
    def trouble(name, words, button):
        go(c, name); wait(lambda: words in names(), 3); n = [says(r) for r in cells()]; shot("trouble-" + name); c.right(words in n, "it says: %s" % [x for x in n if x != name][:6]); b = [x for x in n if x.startswith("Remove from")]; c.right(b == button, "button: %s" % b)
    with Case("a deleted folder") as c:
        shutil.rmtree(S + "/Gone"); c.took(not os.path.exists(S + "/Gone"), "the folder was deleted"); trouble("Gone", "This folder was moved or deleted", ["Remove from Dock"]); b = cell("Remove from Dock"); b and click(b); nap(1.5); c.right(tile("^Gone$") is None and "folder(Gone)" not in look()[0], "the button removes the tile"); c.right("folder(Moved)" in look()[0] and "folder(F340)" in look()[0], "and only that"); esc()
    with Case("a moved folder") as c: os.rename(S + "/Moved", S + "/Elsewhere"); c.took(not os.path.exists(S + "/Moved"), "the folder was moved"); trouble("Moved", "This folder was moved or deleted", ["Remove from Dock"]); esc()
    with Case("a folder nobody may read") as c:
        os.chmod(S + "/Shut", 0); c.took(not os.access(S + "/Shut", os.R_OK), "the folder is shut"); trouble("Shut", "No access to this folder", []); esc(); os.chmod(S + "/Shut", 0o755)
    with Case("a folder on a drive that is not connected") as c:
        go(c, "Papers"); c.there("p.txt" in names(), "with the drive it shows p.txt"); esc(); c.took(unplug("Attic"), "the drive was ejected"); nap(1); trouble("Papers", "“Attic” is not connected", []); esc(); c.right("folder(Papers)" in look()[0], "the tile stays"); plug("Attic"); nap(1.5); go(c, "Papers"); c.right("p.txt" in names(), "with the drive back it shows p.txt again"); esc()
    unplug("Attic")

def addlink():
    section("Add Link")
    lay(layout(space(app("Calculator"), T("trash")))); idle(); WEB = "This is not an address Perch can open. Type a web address, such as example.com/page, or one that opens an app, with :// in it."; FILE = "A link does not open file: addresses. Type a web address, such as example.com/page."
    fields = lambda: [r["value"] for r in tree() if r["role"] == "AXTextField"]; texts = lambda: [r["value"] for r in tree() if r["role"] == "AXStaticText"]
    def typed(s):
        puppet("key", "cmd+a"); nap(0.2); puppet("type", s); nap(0.5)
        f = [r for r in tree() if r["role"] == "AXTextField"]
        if s not in [r["value"] for r in f] and f: click(mid(min(f, key=lambda r: r["y"])), 3); puppet("type", s); nap(0.5)
    with Case("addresses that are none, then one that is") as c:
        c.there(menu(edge(), "Add Link"), "Add Link was picked"); nap(1); c.there("New link" in texts() and "" in fields(), "the box is open and empty")
        for bad, why in (("not a link", WEB), ("file:///etc/hosts", FILE)):
            typed(bad); c.took(bad in fields(), "typed: %s" % fields()); puppet("key", "return"); nap(1); shot("link-refused"); c.right(why in texts(), "the reason stands there: %s" % [t for t in texts() if len(t) > 30]); c.right(bad in fields(), "what was typed is still there"); c.right(not [t for t in look()[0] if t.startswith("link")], "no tile was made")
        typed("example.com"); c.took("example.com" in fields(), "typed example.com"); puppet("key", "return"); nap(1.5); c.right("New link" not in texts(), "the box is closed"); c.right("link(https://example.com)" in look()[0] or "link(example.com)" in look()[0], "a tile was made: %s" % look()[0]); c.right([r for r in docks()[0][1] if r["help"].startswith("https://example.com")], "it opens https://example.com"); shot("link-made")
    with Case("Cancel after a refusal") as c:
        n = look(); c.there(menu(edge(), "Add Link"), "Add Link was picked"); nap(1); typed("nope"); puppet("key", "return"); nap(1); c.took(WEB in texts(), "it was refused"); puppet("key", "esc"); nap(1); c.right("New link" not in texts() and look() == n, "the box closes and nothing is added")
