# Temporary: five drags out of Perch and into it, taken over from the zone proof-drag-2. New here: the open folder of the other
# display onto a TextEdit window, because an open folder covers its own display; and a longer wait until a group is written down.
# The second time: whether what is typed goes to the document that such a drag has just opened, by the app that was in front before.
import sys, urllib.parse
from attack import *
import attack, pt
def letter3(place, name, doc="Letter.txt", dock=0, display=1):
    with P("%s %s into the text of an open TextEdit document%s" % (place, name, ", from the other display" if dock else "")) as c:
        sh("open", "-a", "TextEdit", S + "/" + doc); w = wait(lambda: [x for x in fwin_("TextEdit") if doc[:-4] in x], 8, 0.4); c.there(w, "TextEdit shows %s" % w); tell("TextEdit", "set bounds of window 1 to {900, 420, 1700, 900}"); nap(0.5); had = tell("TextEdit", "get text of document 1"); c.there(had, "its text: %r" % had[:40]); was = text({"folder": F19, "notch": DESK}[place] + "/" + name)
        o, _ = go2(c, place, name, (1300, 640), dock=dock, picture="letter", display=display); now = wait(lambda: (lambda t: t if t != had else "")(tell("TextEdit", "get text of document 1")), 3) or had; print("      LETTER: %r -> %r" % (had[:60], now[:160])); shot("letter-after"); c.right(now != had, "TextEdit took it"); c.right(o in urllib.parse.unquote(now), "it names the file itself: %s" % short(now[len(had):].strip())); saved(c, o, was); tell("TextEdit", "close every document saving no"); nap(0.5)
def panel3(name, how):
    """An app from Finder, let go on the panel of an open group."""
    with P("%s.app onto the panel of an open group (%s)" % (name, how)) as c:
        o = GUESTS + "/%s.app" % name; c.there(rest(), "at rest"); had = group_("Club"); c.there(had and o not in had, "the group holds %s" % [base(p)[:-4] for p in had]); at = tile("^Club"); c.there(at, "the group in the dock"); click(at); c.there(wait(pane, 3), "it opens"); nap(0.6); q = spots()["free"]; c.there(q, "a free place of its panel at %s" % (q,))
        if how == "opened during the drag": shut(); finder(GUESTS, 1300, 60, 1900, 660); go2(c, "finder", name, q, (900, 420), orig=o, at1='puppet axpress "Club, %d apps"' % len(had), picture="panel")
        else: finder(GUESTS, 2000, 100, 2600, 560); c.there(pane(), "the group is still open"); go2(c, "finder", name, q, (1940, 700), orig=o, still=True, picture="panel")
        c.took(pane(), "the group is open as it is let go"); t = time.time(); seen = wait(lambda: cell(name), 4); print("      CLUB: its panel shows the new app after %.1f s: %s" % (time.time() - t, bool(seen))); wait(lambda: len(group_("Club")) > len(had), 14); now = group_("Club"); print("      CLUB: written down after %.1f s: %s -> %s" % (time.time() - t, [base(p)[:-4] for p in had], [base(p)[:-4] for p in now])); shot("panel-after"); c.right(seen, "its panel shows the app"); c.right(now == had + [o], "the group got it" if o in now else "THE GROUP DID NOT GET IT"); c.right(os.path.exists(o), "and it is still in its folder")
def typed(place, name, first):
    """TextEdit runs without a window. Its tile gets a file while the app FIRST is in front; then the person writes on."""
    with P("%s %s onto TextEdit in the dock while %s is in front, then typed" % (place, name, first)) as c:
        sh("open", "-a", "TextEdit"); nap(1); tell("TextEdit", "close every document saving no"); c.there(rest(), "at rest"); tell(first, "activate"); c.there(wait(lambda: puppet("front") == first, 5), "%s is in front" % first); nap(0.5)
        o = go(c, place, name, lambda: tile("^TextEdit$")); w = wait(lambda: [x for x in fwin_("TextEdit") if name[:-4] in x], 8, 0.3); c.took(w, "TextEdit shows %s" % w); c.took(wait(lambda: puppet("front") == "TextEdit", 4), "TextEdit is in front"); nap(1); shot("typed-before"); up = bool(pane())
        words = lambda: tell("TextEdit", "get text of document 1"); had = words(); puppet("type", "ADDED "); nap(0.5); now = words(); print("      TYPED %s, %s in front: %r -> %r; a folder is open: %s" % (place, first, had[:40], now[:40], up)); c.right("ADDED" in now, "what is typed goes into the document" if "ADDED" in now else "WHAT IS TYPED DOES NOT REACH THE DOCUMENT")
        if "ADDED" not in now: esc(); a = bool(pane()); puppet("type", "AGAIN "); nap(0.5); print("      after one Escape: a folder is open: %s, the document: %r" % (a, words()[:40])); shot("typed-after")
        c.right(text(o) == name + "\n", "the file is as it was, it was not saved"); tell("TextEdit", "close every document saving no"); nap(0.5)
def again():
    world2(); stage("a"); tell("Finder", "activate")
    do((trash2, "folder", "note 1.txt"), (textedit2, "folder", "note 2.txt"), (typed, "folder", "note 4.txt", "Finder"), (typed, "folder", "note 5.txt", "TextEdit"), (typed, "shelf", "park 1.txt", "TextEdit"), (typed, "notch", "park 2.txt", "TextEdit"), (typed, "folder", "note 6.txt", "Finder"), (typed, "folder", "note 7.txt", "TextEdit"), (letter3, "notch", "park 3.txt"))
    section("two displays")
    if second_on(): stage("c", the2); do((letter3, "folder", "note 3.txt", "Letter.txt", 1))
    else: print("VOID no second display")
    second_off(); print("   copies after: %d" % len(copies()[0])); shot("end"); sh("hdiutil", "detach", STICK, "-force", t=30); quit(); return pt.summary(len(RES))
def five():
    world2(); stage("a"); n0 = len(copies()[0]); print("   copies before: %d" % n0)
    do((trash2, "folder", "note 1.txt"), (trash2, "shelf", "park 1.txt"), (trash2, "notch", "park 2.txt"), (panel3, FREE + "1", "opened during the drag"), (letter3, "notch", "park 3.txt"), (textedit2, "folder", "note 2.txt"))
    section("two displays")
    if second_on(): stage("c", the2); do((letter3, "folder", "note 3.txt", "Letter.txt", 1), (panel3, FREE + "2", "Finder on the other display"), (panel3, FREE + "3", "opened during the drag"))
    else: print("VOID no second display")
    second_off(); print("   copies after: %d" % len(copies()[0])); shot("end"); sh("hdiutil", "detach", STICK, "-force", t=30); quit()
    return pt.summary(len(RES))
if __name__ == "__main__": sys.exit(again() if os.environ.get("PART") == "drags" else five())
