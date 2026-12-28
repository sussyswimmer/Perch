# Temporary: five drags out of Perch and into it, taken over from the zone proof-drag-2. New here: the open folder of the other
# display onto a TextEdit window, because an open folder covers its own display; and a longer wait until a group is written down.
import sys
from attack import *
import attack, pt
def letter3(place, name, doc="Letter.txt", dock=0, display=1):
    with P("%s %s into the text of an open TextEdit document%s" % (place, name, ", from the other display" if dock else "")) as c:
        sh("open", "-a", "TextEdit", S + "/" + doc); w = wait(lambda: [x for x in fwin_("TextEdit") if doc[:-4] in x], 8, 0.4); c.there(w, "TextEdit shows %s" % w); tell("TextEdit", "set bounds of window 1 to {900, 420, 1700, 900}"); nap(0.5); had = tell("TextEdit", "get text of document 1"); c.there(had, "its text: %r" % had[:40]); was = text({"folder": F19, "notch": DESK}[place] + "/" + name)
        o, _ = go2(c, place, name, (1300, 640), dock=dock, picture="letter", display=display); now = wait(lambda: (lambda t: t if t != had else "")(tell("TextEdit", "get text of document 1")), 3) or had; print("      LETTER: %r -> %r" % (had[:60], now[:160])); shot("letter-after"); c.right(now != had, "TextEdit took it"); c.right(o in now, "it is the path of the file itself: %s" % short(now[len(had):].strip())); saved(c, o, was); tell("TextEdit", "close every document saving no"); nap(0.5)
def panel3(name, how):
    """An app from Finder, let go on the panel of an open group."""
    with P("%s.app onto the panel of an open group (%s)" % (name, how)) as c:
        o = GUESTS + "/%s.app" % name; c.there(rest(), "at rest"); had = group_("Club"); c.there(had and o not in had, "the group holds %s" % [base(p)[:-4] for p in had]); at = tile("^Club"); c.there(at, "the group in the dock"); click(at); c.there(wait(pane, 3), "it opens"); nap(0.6); q = spots()["free"]; c.there(q, "a free place of its panel at %s" % (q,))
        if how == "opened during the drag": shut(); finder(GUESTS, 1300, 60, 1900, 660); go2(c, "finder", name, q, (900, 420), orig=o, at1='puppet axpress "Club, %d apps"' % len(had), picture="panel")
        else: finder(GUESTS, 2000, 100, 2600, 560); c.there(pane(), "the group is still open"); go2(c, "finder", name, q, (1940, 700), orig=o, still=True, picture="panel")
        c.took(pane(), "the group is open as it is let go"); t = time.time(); seen = wait(lambda: cell(name), 4); print("      CLUB: its panel shows the new app after %.1f s: %s" % (time.time() - t, bool(seen))); wait(lambda: len(group_("Club")) > len(had), 14); now = group_("Club"); print("      CLUB: written down after %.1f s: %s -> %s" % (time.time() - t, [base(p)[:-4] for p in had], [base(p)[:-4] for p in now])); shot("panel-after"); c.right(seen, "its panel shows the app"); c.right(now == had + [o], "the group got it" if o in now else "THE GROUP DID NOT GET IT"); c.right(os.path.exists(o), "and it is still in its folder")
def five():
    world2(); stage("a"); n0 = len(copies()[0]); print("   copies before: %d" % n0)
    do((trash2, "folder", "note 1.txt"), (trash2, "shelf", "park 1.txt"), (trash2, "notch", "park 2.txt"), (panel3, FREE + "1", "opened during the drag"), (letter3, "notch", "park 3.txt"), (textedit2, "folder", "note 2.txt"))
    section("two displays")
    if second_on(): stage("c", the2); do((letter3, "folder", "note 3.txt", "Letter.txt", 1), (panel3, FREE + "2", "Finder on the other display"), (panel3, FREE + "3", "opened during the drag"))
    else: print("VOID no second display")
    second_off(); print("   copies after: %d" % len(copies()[0])); shot("end"); sh("hdiutil", "detach", STICK, "-force", t=30); quit()
    return pt.summary(len(RES))
if __name__ == "__main__": sys.exit(five())
