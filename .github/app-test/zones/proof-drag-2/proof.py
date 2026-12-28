# Temporary: run 3, the proof. The new build with every place and target, the old build beside it with a short list.
import sys, time
from drags import *
import drags, pt
from bench import copies, short
NEW = os.environ.get("ROLE", "new") == "new"; W[0] = 9 if NEW else 0; TAG = "new" if NEW else "OLD"
STICK = "/Volumes/Stick"; OUTF = S + "/Out"; VEIL = (300, 300)
def names_(p, *n): return ["%s %s.txt" % (p, i) for i in n]
SHELVED = [DESK + "/" + n for n in names_("park", 1, 2, 3, 4, 5) + ["twice.txt", "gone.txt"]] + [STICK + "/disk.txt"]

def world_():
    shutil.rmtree(APPS, ignore_errors=True); [mk(n) for n in APPS9 + ACTIVE[:4]]
    fresh(F19, names_("note", *range(1, 9)) + ["twice.txt"]); fresh(DESK, names_("park", *range(1, 7)) + names_("paste", *range(1, 13)) + ["twice.txt", "gone.txt", "linked.txt", "aliased.txt"])
    [os.makedirs(F19 + x) for x in ("/00 folder/deep", "/00 folder 1/deep", "/pack.rtfd")]; open(F19 + "/pack.rtfd/TXT.rtf", "w").write("{\\rtf1 a}\n"); os.symlink(DESK + "/linked.txt", F19 + "/link.txt")
    tell("Finder", 'set a to make new alias file at (POSIX file "%s" as alias) to (POSIX file "%s" as alias)' % (F19, DESK + "/aliased.txt"), 'set name of a to "alias.txt"')
    fresh(OUTF, names_("f", *range(1, 9))); os.makedirs(OUTF + "/a folder"); [fresh(S + x, []) for x in ("/In", "/InOpt")]
    img = S + "/Stick.sparseimage"; sh("hdiutil", "create", "-size", "900m", "-type", "SPARSE", "-fs", "HFS+", "-volname", "Stick", "-ov", img, t=60); sh("hdiutil", "attach", img, t=40); print("   the other disk:", os.path.ismount(STICK))
    if not FAKE: open(STICK + "/disk.txt", "w").write("disk.txt\n"); sh("dd", "if=/dev/zero", "of=" + STICK + "/film.bin", "bs=1m", "count=500", t=90)
    [sh("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister", "-f", APPS + "/%s.app" % n) for n in APPS9]
    for k in ("launcher.guideShown", "launcher.enabled", "clips.enabled"): put(k, "-bool", "true")
    looks(); put("autohide", "-bool", "false"); put("magnify", "-bool", "false"); put("shelf", "-array", *SHELVED, STICK + "/film.bin")
def tray(): return tile(SHELF)
def rest():
    """Nothing of Perch is open: no folder, no list of the shelf, no notch panel. And the dock can be read."""
    def list_(): return any(r["y"] > 330 for r in find("^Shelf$", role="AXStaticText"))
    for k in range(3):
        move((700, 300)); shut()
        if list_(): esc()
        if list_(): click((60, 1040)); nap(0.4)
        if wait(lambda: not pane() and not list_() and not find("Open as a window") and tile(TRASHTILE), 2.5, 0.3): return True
    return False
def go(c, place, name, to, *via, opt=False, blind=False, quick=False, late=False, picture=None, app=None):
    """One drag: all at rest, the target, the source with the file on the disk, the drag, what it carried."""
    c.there(rest(), "nothing of Perch is open, the dock is there"); q = None if late else to() if callable(to) else to; late or c.there(q, "the target at %s" % (q,))
    if place == "finder": finder(OUTF, 1300, 60, 1900, 660)
    if place in ("clip",): tell("Finder", "activate"); nap(0.4)
    p, orig = FROM[place](c, name); orig = STICK + "/" + name if name in ("disk.txt", "film.bin") else orig
    if late: q = to(); c.there(q, "the target at %s" % (q,))
    if name != "gone.txt": c.there(os.path.lexists(orig), "the file at %s" % orig.replace(HOME, "~"))
    t = time.time()
    if quick: d = js("flick", 0.09, *p, *q)
    else: d = drag(p, q, *via, secs=0.35, picture=picture, env=dict(OPT="1") if opt else dict(BLIND="1") if blind else None)
    if not isinstance(d, dict): d = dict(before=0, held=0, files=[])
    c.took(d["held"] > d["before"], "a drag: the pasteboard was filled"); c.secs = time.time() - t
    if not blind: got = [os.path.normpath(f) for f in d["files"]]; print("      types", d.get("types", [])[:1]); c.right(got == [orig], "it carries the file itself" if got == [orig] else "it carries %s" % ([short(f) for f in d["files"]] or "no file"))
    return orig
class P(Case):
    def __init__(self, name): super().__init__("[%s] %s" % (TAG, name))
def same_(o, was): return text(o) == was

def trash(place, name, stays=False, quick=False):
    with P("%s onto the Trash tile%s" % (place + " " + name, ", a quick pull" if quick else "")) as c:
        n = base(name); had = intrash(n); o = go(c, place, name, lambda: tile(TRASHTILE), quick=quick); apps = place in ("group", "active")
        if apps: nap(0.8); c.right(os.path.exists(o), "the app stays on the Mac"); c.right(not intrash(name), "nothing of it in the Trash"); place == "group" and c.right(o not in group_("First"), "it left its group"); return
        bin_ = STICK + "/.Trashes/%d" % os.getuid() if o.startswith(STICK) else TRASH; there = lambda: any(x.startswith(n) for x in (os.listdir(bin_) if os.path.isdir(bin_) else []))
        wait(lambda: not os.path.lexists(o) and there(), 3); c.right(not os.path.lexists(o), "it is gone from its folder"); c.right(there(), "it lies in the Trash"); return o
def textedit2(place, name):
    with P("%s onto TextEdit in the dock, changed and saved" % (place + " " + name)) as c:
        added = lambda: [f for x in copies()[0] for f in glob.glob(x + "/*") if os.path.isfile(f) and (text(f) or "").startswith("ADDED")]; old = added(); was = text(FROM_PATH(place, name)); o = go(c, place, name, lambda: tile("^TextEdit$"))
        w = wait(lambda: [x for x in fwin_("TextEdit") if name[:-4] in x], 8, 0.3); c.took(w, "TextEdit shows %s" % w); wait(lambda: puppet("front") == "TextEdit", 3); nap(0.4)
        puppet("key", "cmd+up"); puppet("type", "ADDED "); nap(0.2); puppet("key", "cmd+s"); nap(1); now = text(o); c.right(now == "ADDED " + (was or ""), "the original has the change" if now != was else "THE ORIGINAL IS AS IT WAS"); new = [f for f in added() if f not in old]; c.right(not new, "no copy took it" if not new else "the change went into a copy")
        puppet("key", "cmd+w"); nap(0.4); tell("TextEdit", "close every document saving no")
def FROM_PATH(place, name): return {"folder": F19, "shelf": DESK, "notch": DESK, "clip": DESK, "finder": OUTF}[place] + "/" + name
def finder_(place, name, opt=False, disk=False):
    with P("%s into a Finder window%s" % (place + " " + name, ", with Option" if opt else "")) as c:
        box = S + ("/InOpt" if opt else "/In"); finder(box, 1300, 60, 1900, 660); c.there(base(box) in fwin(), "Finder shows %s" % fwin()); c.there(not os.path.lexists(box + "/" + name), "nothing of that name in it")
        o = go(c, place, name, (1760, 560), opt=opt); wait(lambda: os.path.lexists(box + "/" + name), 4); got, still = os.path.lexists(box + "/" + name), os.path.lexists(o); r = "nothing came" if not got else "copied" if still else "moved"; WHAT[(place, name, opt)] = r; print("      FINDER %s: %s" % (place, r)); c.right(got, "it came, " + r); got and c.right(text(box + "/" + name) == name + "\n", "with its content" if text(box + "/" + name) == name + "\n" else "its content: %r" % text(box + "/" + name))
def shelf2(place, name, which):
    with P("%s onto the shelf in the %s" % (place + " " + name, which)) as c:
        had = shelf(); o = go(c, place, name, tray, picture="over-dock-shelf") if which == "dock" else go(c, place, name, (1240, 130), (960, 14), picture="over-notch-shelf"); new = wait(lambda: [p for p in shelf() if p not in had], 2.5) or []; c.right(new == [o], "the shelf got %s" % [short(p) for p in new])
def bar2(place, name, to):
    with P("%s onto the %s" % (place + " " + name, to)) as c:
        had, hads = [t.get("path") for t in tiles_()], shelf(); o = go(c, place, name, (lambda: edge()) if to == "bar" else (lambda: tile("^F19$"))); new = wait(lambda: [t.get("path") for t in tiles_() if t.get("path") not in had] + [p for p in shelf() if p not in hads], 2.5) or []; c.right(new == [o], "the dock got %s" % [short(p) for p in new])
        if place == "group": c.right(o not in group_("First"), "it left its group")
def group2(place, name, label):
    with P("%s onto another group" % (place + " " + name)) as c:
        o = go(c, place, name, lambda: tile("^" + label)); wait(lambda: any(base(p) == name + ".app" for p in group_(label)), 2.5); g = [p for p in group_(label) if base(p) == name + ".app"]; c.right(g == [o], "the group holds %s" % [short(p) for p in g]); place == "group" and c.right(o not in group_("First"), "the first group no longer")
def spots():
    r = [r for r in cells() if says(r) in APPS9 and r["w"] > 14]; xs, ys = sorted({mid(q)[0] for q in r}), sorted({mid(q)[1] for q in r}); top = min(q["y"] for q in r)
    return dict(above=(xs[-1] - 40, top - 14), free=(xs[-1], ys[-1]) if not any(mid(q)[0] > xs[-1] - 30 and mid(q)[1] == ys[-1] for q in r) else (xs[-1] + 40, ys[-1]), app=next((mid(q) for q in r if says(q) != "Cedar"), None))
def own(name, spot):
    with P("group %s let go in its own open group, %s" % (name, dict(above="above the first row", free="on a free place", app="on another app")[spot])) as c:
        had = group_("First"); go(c, "group", name, lambda: spots()[spot], late=True, picture="own-" + spot); nap(0.8); now = group_("First"); c.right(now == had, "the group is as it was" if now == had else "new in it %s, gone from it %s" % ([short(p) for p in now if p not in had], [short(p) for p in had if p not in now]))
def beside(name):
    with P("group %s let go beside the open group" % name) as c:
        o = go(c, "group", name, VEIL); nap(0.8); c.right(o not in group_("First"), "it left the group"); c.right(os.path.exists(o), "the app stays on the Mac")
def nowhere(name):
    with P("folder %s let go beside the open folder" % name) as c:
        t0, s0 = intrash(name), shelf(); o = go(c, "folder", name, VEIL); nap(0.8); c.right(os.path.exists(o) and intrash(name) == t0 and shelf() == s0, "the file is where it was, and nowhere else")
def twice():
    o = trash("notch", "twice.txt")
    if o and RES[-1][0] == "PASS": print("      the other one of that name:", os.path.exists(F19 + "/twice.txt")); os.path.exists(F19 + "/twice.txt") or RES.append(("FAIL", "[%s] the other file of that name" % TAG, "it went too"))
def linked(name, target):
    trash("folder", name); print("      what it leads to:", os.path.exists(DESK + "/" + target)); os.path.exists(DESK + "/" + target) or RES.append(("FAIL", "[%s] what %s leads to" % (TAG, name), "it went too"))
def lost():
    with P("a file of the shelf that was deleted meanwhile, onto the Trash tile") as c:
        os.path.exists(DESK + "/gone.txt") and os.remove(DESK + "/gone.txt"); had = sorted(os.listdir(TRASH)) if os.path.isdir(TRASH) else []; go(c, "notch", "gone.txt", lambda: tile(TRASHTILE)); nap(0.7); s = shot("gone"); t = il("ocr", s, 400, 0, 1120, 220); nap(0.5); print("      it reads:", t[:200])
        c.right(had == (sorted(os.listdir(TRASH)) if os.path.isdir(TRASH) else []), "nothing else went to the Trash"); c.right("moved or deleted" in t.lower(), "a notice says so")
def film():
    with P("a film of 500 MB on another disk, off the notch shelf onto the shelf in the dock") as c:
        d0, s0 = copies(); had = shelf(); free = shutil.disk_usage(HOME).free; o = go(c, "notch", "film.bin", tray, blind=True); t = time.time(); wait(lambda: len(shelf()) != len(had), 12, 0.2); d1, s1 = copies(); new = [p for p in shelf() if p not in had]
        print("      FILM: the pull took %.1f s, then %.1f s; %d copies more, %.0f MB; the disk has %.0f MB less; new on the shelf: %s" % (c.secs, time.time() - t, len(d1) - len(d0), (s1 - s0) / 1e6, (free - shutil.disk_usage(HOME).free) / 1e6, [short(p) for p in new])); c.right(len(d1) == len(d0), "no copy was made" if len(d1) == len(d0) else "a copy of %.0f MB was made" % ((s1 - s0) / 1e6)); c.right(not new, "the shelf holds it once")
def term():
    with P("notch twice.txt onto a Terminal window") as c:
        sh("osascript", "-e", 'tell application "Terminal"\nactivate\ndo script ""\ndelay 1\nset bounds of front window to {60, 420, 760, 760}\nend tell', t=20); nap(1); had = tell("Terminal", "get contents of selected tab of front window"); o = go(c, "notch", "twice.txt", (400, 640)); nap(0.8); now = tell("Terminal", "get contents of selected tab of front window"); flat = "".join(now.replace("\\ ", " ").split("\n")); c.took(now != had, "Terminal got a text"); c.right(o in flat, "it is the path of the file" if o in flat else "another path: " + flat[-160:]); tell("Terminal", "close every window saving no")
def heal():
    section("what an older Perch left behind"); f = CACHES + "/com.apple.SwiftUI.Drag-0PROOF"; shutil.rmtree(f, ignore_errors=True); os.makedirs(f); [shutil.copytree(APPS + "/Fir.app", f + "/Fir.app"), mk("Lost", f)]; open(f + "/old.txt", "w").write("old\n"); quit(); put("shelf", "-array", f + "/old.txt", DESK + "/park 5.txt")
    lay(layout(space(app("Calculator"), group("Kept", f + "/Fir.app", APPS + "/Gorse.app"), group("Double", f + "/Fir.app", APPS + "/Fir.app"), group("Unknown", f + "/Lost.app"), T("shelf"), T("trash"))))
    with P("an app group that holds a copy, after the start") as c:
        c.there(tile("^Kept"), "the groups are in the dock"); c.took(running("Perch") or FAKE, "Perch started with them"); nap(1.5); a, b, u = group_("Kept"), group_("Double"), group_("Unknown"); c.right(a == [APPS + "/Fir.app", APPS + "/Gorse.app"], "the group holds %s" % [short(x) for x in a]); c.right(b == [APPS + "/Fir.app"], "one that had both holds %s" % [short(x) for x in b]); c.right(u == [f + "/Lost.app"], "one whose app is not known stays: %s" % [short(x) for x in u]); c.right(os.path.exists(f + "/Fir.app"), "the copy itself is not touched")
    with P("a shelf row that leads to a copy") as c:
        c.there(rest(), "all at rest"); click(tray()); p = wait(lambda: next((mid(r) for r in find("^old.txt$") if r["y"] > 330), None), 3); c.there(p, "the row at %s" % (p,)); c.took(True, "the list is open"); t = il("ocr", shot("shelf-copy"), 700, 500, 700, 500); print("      it reads:", t[:200]); c.right("not the original" in t.lower(), "it says that it is a copy"); esc()

def do(*steps):
    for f, *a in steps:
        if left() < 25: print("NOTE no time left for", f.__name__, a); continue
        try: f(*a)
        except Exception as e: print("   the step broke: %s %s: %r" % (f.__name__, a, e)); traceback.print_exc(file=sys.stdout)
def main():
    world_(); lay(the()); tell("Finder", "close every window", "activate"); idle(); shot("dock"); n0 = len(copies()[0]); print("   copies before: %d" % n0)
    if NEW and not V26: do((dates,))
    if NEW:
        do((trash, "folder", "note 1.txt"), (trash, "shelf", "park 1.txt"), (trash, "notch", "park 2.txt"), (trash, "clip", "paste 1.txt"), (trash, "finder", "f 1.txt"), (trash, "group", "Acorn", True), (trash, "active", next_app(), True))
        do((textedit2, "folder", "note 2.txt"), (textedit2, "shelf", "park 4.txt"), (textedit2, "notch", "park 3.txt"), (textedit2, "clip", "paste 2.txt"), (textedit2, "finder", "f 2.txt"), (term,))
        do((finder_, "clip", "paste 3.txt"), (finder_, "clip", "paste 4.txt", True), (finder_, "notch", "twice.txt", True), (finder_, "shelf", "park 5.txt"), (finder_, "notch", "disk.txt"))
        do((own, "Cedar", "above"), (own, "Cedar", "free"), (own, "Cedar", "app"), (beside, "Daisy"), (group2, "group", "Birch", "Second"), (group2, "active", next_app(), "Third"))
        do((shelf2, "folder", "note 3.txt", "dock"), (shelf2, "folder", "note 4.txt", "notch"), (shelf2, "clip", "paste 5.txt", "dock"), (shelf2, "finder", "f 3.txt", "dock"), (shelf2, "finder", "f 4.txt", "notch"))
        do((bar2, "folder", "00 folder", "bar"), (bar2, "folder", "note 5.txt", "folder tile"), (bar2, "finder", "a folder", "bar"), (bar2, "group", "Hazel", "bar"))
        do((twice,), (linked, "link.txt", "linked.txt"), (linked, "alias.txt", "aliased.txt"), (trash, "folder", "pack.rtfd"), (trash, "folder", "00 folder 1"), (film,), (lost,), (trash, "notch", "disk.txt"), (nowhere, "note 6.txt"), (trash, "folder", "note 7.txt", False, True))
    else:
        do((trash, "shelf", "park 1.txt"), (trash, "notch", "park 2.txt"), (trash, "folder", "note 1.txt"), (trash, "clip", "paste 1.txt"), (trash, "group", "Acorn", True), (textedit2, "notch", "park 3.txt"), (term,))
        do((finder_, "clip", "paste 3.txt"), (finder_, "clip", "paste 4.txt", True), (finder_, "notch", "twice.txt", True), (finder_, "shelf", "park 5.txt"), (finder_, "notch", "disk.txt"))
        do((own, "Cedar", "above"), (own, "Cedar", "free"), (own, "Cedar", "app"), (beside, "Daisy"), (film,), (lost,), (trash, "notch", "disk.txt"), (nowhere, "note 6.txt"))
    d, size = copies(); print("\n   COPIES: %d before, %d after, %.1f MB" % (n0, len(d), size / 1e6)); do((heal,)) if NEW else None; print("   %d s left" % left()); print("   FINDER:", {"%s %s%s" % (k[0], k[1], ", Option" if k[2] else ""): v for k, v in WHAT.items()}); rest(); shot("end"); sh("hdiutil", "detach", STICK, "-force", t=30)
    return pt.summary(len(RES))
if __name__ == "__main__": sys.exit(main())
