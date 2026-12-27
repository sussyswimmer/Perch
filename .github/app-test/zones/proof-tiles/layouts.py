# Temporary: layout.json as a link, shared by two copies, damaged, of a later version, and where nothing can be saved.
from pt import *
from groups import one
import threading
SH = S + "/Shared"; T1 = SH + "/layout.json"
spacers = lambda d=None: sum(k == "spacer" for s in look(d) for k in s)
seen_spacers = lambda p=None: sum(x == "Spacer" for x in tiles_seen(p=p))
others = lambda: sorted(n for n in os.listdir(SUP) if n.startswith("layout") and n != "layout.json") if os.path.isdir(SUP) else []
def edit(c, p=None, why="a spacer added from the menu of the bar"):
    """One change of the dock, seen in the bar."""
    n = seen_spacers(p); c.there(edge(p=p), "the bar, with %d spacers" % n)
    ok = menu(edge(p=p), "Add Spacer"); wait(lambda: seen_spacers(p) > n, 3); m = seen_spacers(p); idle(); c.took(ok and m == n + 1, "%s: now %d in the bar" % (why, m)); nap(1.2)
def linked(d, to=T1):
    quit(); shutil.rmtree(SH, ignore_errors=True); os.makedirs(SH); [os.remove(SUP + "/" + n) for n in others()]
    if os.path.lexists(F): os.remove(F)
    write(d, to); os.symlink(to, F)
def is_link(c, to=T1): c.right(os.path.islink(F) and os.readlink(F) == to, "layout.json is still a link to %s" % base(os.path.dirname(to)))

def links():
    section("layout.json is a link into another folder")
    linked(one()); start(); idle()
    with Case("a change through the link") as c:
        c.there(os.path.islink(F) and spacers(read(T1)) == 0, "layout.json is a link and the file behind it has no spacer"); was = data(T1); edit(c)
        is_link(c); c.right(spacers(read(T1)) == 1, "the file behind it has the spacer"); c.right(data(T1) != was and os.path.isfile(T1), "and was written")
        quit(); is_link(c); c.right(spacers(read(T1)) == 1, "also after a quit"); c.right(not others(), "nothing else was made: %s" % others()); start(); c.right(seen_spacers() == 1, "and Perch shows it when it starts again")
    with Case("a change by hand while Perch runs, then a quit") as c:
        idle(); c.there(pid() and seen_spacers() == 1, "Perch runs with one spacer"); d = read(T1); d["spaces"][0]["tiles"].insert(0, T("link", label="By hand", path="https://example.org/hand")); write(d, T1); hand = data(T1)
        nap(2); c.there(b"example.org/hand" in (hand or b""), "the file has a link added by hand"); p = pid(); c.took(quit(p), "Perch (%s) quit" % p)
        c.right(data(T1) == hand, "the file is as it was made by hand, byte for byte"); is_link(c); start(); c.right("By hand" in " ".join(tiles_seen()), "Perch shows the link at the next start")
def two():
    section("two copies of Perch share the file")
    H = S + "/OtherMac"; SUP2 = H + "/Library/Application Support/Perch"; F2 = SUP2 + "/layout.json"
    shutil.rmtree(H, ignore_errors=True); os.makedirs(SUP2)
    d = one(); quit(); write(layout(space(app("Calculator"), T("link", label="Only here", path="https://example.org/other"), T("trash"))), F2)
    top = lambda: next((w["pid"] for w in js("wins") if w["layer"] == 20), 0)
    with Case("two copies change and quit in turn") as c:
        q = start(home=H); nap(3); c.there(q and "Only here" in " ".join(tiles_seen(p=q)), "a copy with a home of its own shows its own layout: %s" % tiles_seen(p=q)); quit(q)
        linked(d); os.remove(F2); os.symlink(T1, F2)
        b = start(home=H); a = start(); idle(); nap(1); c.there(a and b and a != b, "two copies run, %s and %s" % (a, b)); c.there(seen_spacers(a) == 0 and seen_spacers(b) == 0 and tile("^First", p=a) and tile("^First", p=b), "both show the dock of the shared file, without a spacer"); c.there(top() == a, "the first copy is in front"); shot("two-copies")
        edit(c, a, "the first copy adds a spacer"); mine = data(T1); c.right(spacers(read(T1)) == 1, "the shared file has it"); note("the other copy shows %d spacers" % seen_spacers(b))
        c.took(quit(b), "the second copy quit without a change"); c.right(data(T1) == mine, "the shared file still has the change of the first, byte for byte")
        c.took(quit(a), "the first copy quit"); c.right(data(T1) == mine, "and still")
        a = start(); b = start(home=H); idle(); nap(1); c.there(a and b and a != b, "both run again"); c.right(seen_spacers(b) == 1, "the second copy now shows the spacer of the first"); c.there(top() == b, "the second copy is in front")
        edit(c, b, "the second copy adds a spacer"); theirs = data(T1); c.right(spacers(read(T1)) == 2, "the shared file has both"); c.took(quit(a), "the first copy quit without a change"); c.right(data(T1) == theirs, "the shared file still has both"); c.took(quit(b), "the second quit"); c.right(data(T1) == theirs, "and still")
        is_link(c); c.right(os.path.islink(F2), "the other link is a link too")
    for p in pids(): quit(p)
def broken():
    section("a file that cannot be read")
    kept = lambda: [n for n in others() if n.startswith("layout-unreadable-")]
    for name, bad, via in (("a damaged file", b"{broken", False), ("a damaged file behind a link", b'{"version":1,"spaces":[{"tiles":[{"kind":"app","path":"/Applications/Half', True), ("an empty file", b"", False)):
        with Case(name) as c:
            linked(one())
            if not via: os.remove(F)
            target = T1 if via else F; open(target, "wb").write(bad); c.there(data(target) == bad and not kept(), "layout.json holds %r" % bad[:20])
            p, seen = start_seen(8); c.took(p and tiles_seen(), "Perch started, with a dock"); c.right(len(kept()) == 1 and data(SUP + "/" + kept()[0]) == bad, "it is kept, byte for byte, as %s" % kept())
            k = kept()[0][:-5] if kept() else "-"; c.right(len(seen) == 1 and "The dock could not be read" in seen[0][2] and k in seen[0][2], "one notice names it: %s" % [s[2] for s in seen])
            idle(); edit(c); quit(); c.right(kept() and data(SUP + "/" + kept()[0]) == bad, "still so after a change and a quit"); c.right(spacers() == 1, "layout.json is a new one with the change")
            if via: is_link(c)
            seen = start_seen(5)[1]; c.right(len(kept()) == 1 and not seen, "the next start says nothing more")
def newer():
    section("a layout of a later Perch")
    def later(n):
        d = one(); d["version"] = 99; d["cloud"] = {"id": n}; d["spaces"][0]["tiles"][2:2] = [T("hologram", depth=n, colour="#12%02d56" % n), T("digitalClock", future=dict(a=[1, 2, n]))]; d["spaces"][0]["mood"] = "calm"; return d
    copies = lambda: [n for n in others() if "retired" in n]
    linked(one()); os.remove(F)
    with Case("a later layout opened and quit") as c:
        write(later(1)); was = data(F); c.there(b"hologram" in (was or b""), "the file has a tile Perch does not know"); p = start(); c.took(p and tile("^Calculator$"), "Perch shows the rest: %s" % tiles_seen()[:4]); nap(3); c.took(quit(p), "and quit")
        c.right(data(F) == was, "the file is as it was, byte for byte"); c.right(not [n for n in others() if "unreadable" in n], "it was not taken for a damaged one")
    with Case("a later layout, then a change") as c:
        shutil.copy(F, S + "/later1.json"); c.there(b"hologram" in (data(F) or b""), "the file still has it"); start(); idle(); edit(c); quit(); c.right(b"hologram" not in data(F) and spacers() == 1, "the file is written again, with the change")
        c.right(any(data(SUP + "/" + n) == data(S + "/later1.json") for n in copies()), "the whole one is kept beside it: %s" % copies()); one_ = copies()
        write(later(2)); second = data(F); start(); idle(); edit(c); quit(); c.right(len(copies()) == len(one_) + 1 and any(data(SUP + "/" + n) == second for n in copies()), "a second one too, under a name of its own: %s" % copies()); c.right(any(data(SUP + "/" + n) == data(S + "/later1.json") for n in copies()), "and the first is as it was")
def shut():
    section("nothing can be saved")
    linked(one()); os.remove(F); write(one()); start(); idle()
    with Case("a folder that takes no files") as c:
        os.chmod(SUP, 0o555); c.there(not os.access(SUP, os.W_OK), "Perch's folder takes no files"); was = data(F); w = Watch()
        try:
            for i in range(3): edit(c, why="change %d" % (i + 1))
            nap(7); seen = w.end(); c.took(data(F) == was and seen_spacers() == 3, "three changes are in the bar and not in the file")
            c.right(len(seen) == 1 and "The dock cannot be saved" in seen[0][2] and "Perch cannot write layout.json" in seen[0][2], "it is said once: %s" % [s[2] for s in seen])
        finally: os.chmod(SUP, 0o755)
        edit(c, why="a change once it takes files again"); c.right(spacers() == 4, "all four are saved: %d" % spacers()); quit(); c.right(spacers() == 4, "also after a quit")
    with Case("the file is taken away while Perch runs") as c:
        start(); idle(); c.there(os.path.exists(F) and seen_spacers() == 4, "the file is there"); os.remove(F); c.took(quit() and True, "it was removed, and Perch quit"); c.right(spacers() == 4, "it is written again")
def away():
    section("the layout is on a drive that is not connected")
    V = "/Volumes/Depot"; drive("Depot", "Perch")
    with Case("a link to a drive that is away") as c:
        linked(one()); os.remove(F); write(one(), V + "/Perch/layout.json"); os.symlink(V + "/Perch/layout.json", F); was = data(F); c.there(was, "layout.json is a link to the drive")
        c.there(unplug("Depot") and not os.path.exists(F), "the drive is gone"); p, seen = start_seen(8); idle(); edit(c); c.took(quit(p), "Perch ran and quit")
        c.right(len(seen) == 1 and "The dock cannot be saved" in seen[0][2] and "layout.json links to a missing folder" in seen[0][2], "it is said once: %s" % [s[2] for s in seen]); is_link(c, V + "/Perch/layout.json"); c.right(not os.path.exists(V), "nothing was made in its place")
        plug("Depot"); c.right(data(F) == was, "the layout on the drive is as it was"); start(); c.right("First, 3 apps" in " ".join(tiles_seen()) or tile("^First"), "and comes back with the drive"); quit()
    keep, ran = SUP + ".keep", []
    with Case("the whole folder is a link to a drive that is away: two notices") as c:
        os.path.lexists(F) and os.remove(F); write(one(), V + "/All/layout.json"); os.rename(SUP, keep); os.symlink(V + "/All", SUP); was = data(F); c.there(was, "the folder is a link to the drive, with a layout")
        start(); quit(); note("notch.json is %sthere" % ("" if os.path.exists(SUP + "/notch.json") else "not ")); was = data(F); c.there(unplug("Depot") and not os.path.exists(SUP), "the drive is gone")
        p, seen = start_seen(15); c.took(p and pid() == p and tiles_seen(), "Perch runs with a dock")
        c.right(len(seen) == 2 and "The dock cannot be saved" in seen[0][2] + seen[-1][2] and "The notch panel cannot be saved" in seen[0][2] + seen[-1][2], "two notices: %s" % seen)
        c.right(len(seen) == 2 and seen[1][0] >= seen[0][1] and all(s[1] - s[0] > 3.5 for s in seen), "one after the other, each for a while"); quit()
        put("notch.enabled", "-bool", "false"); shutil.rmtree(APPS + "/Late.app", ignore_errors=True); mk("Late"); p = start(settle=0)
        box_ = lambda words: wait(lambda: next((r for r in tree() if r["value"].startswith(words) or r["title"].startswith(words)), None), 9)
        ran.append(p); first = box_("The "); c.took(first, "without the panel a box opens: %s" % (first and says(first))); shot("box-1"); sh("open", "-g", "-a", APPS + "/Late.app", "--args", "--log", "/dev/null", "Late:1500,150,300,200"); late = wait(lambda: "Late" in tiles_seen(), 8)
        c.right(late and box_("The "), "the dock goes on while it is open: the app opened meanwhile has its icon"); a = first["value"] or first["title"]
        n = len(find("^The (dock|notch panel) cannot", role="AXStaticText")); c.right(n == 1, "one box at a time"); nap(5); puppet("axpress", "OK", "--exact"); nap(0.8)
        second = box_("The notch" if "dock" in a else "The dock"); c.right(second, "after OK the other box: %s" % (second and says(second))); shot("box-2"); puppet("axpress", "OK", "--exact"); nap(1); c.right(not box_("The ") , "and then none"); sh("pkill", "-x", "Late")
    sh("defaults", "delete", D, "notch.enabled"); quit(); plug("Depot")
    if os.path.islink(SUP):
        with Case("the folder on the drive after all that") as c: c.there(os.path.exists(SUP + "/layout.json"), "the drive is back"); c.took(ran, "Perch ran without it, with and without the panel"); c.right(data(F) == was, "its layout is as it was")
        os.remove(SUP)
    if os.path.isdir(keep): os.path.isdir(SUP) or os.rename(keep, SUP)
    unplug("Depot")
