# Temporary: where the keyboard is after a drag out of an open folder, after a folder was closed, and after what else of Perch comes to the front.
# "Writer" is the app a person writes in: it writes down every key it gets. The keys pressed are counted by macOS itself.
import sys, urllib.parse
from attack import *
import attack, pt
LOG, FRONT = OUT + "/writer.log", S + "/Front"; NEAR, FAR = "Near:1330,430,520,360", "Far:2050,110,720,420"; WHERE = [(1590, 640)]
FIRST = ("Acorn", "Birch", "Cedar", "Elm", "Fir", "Gorse", "Hazel")
def one_(): return space(app("Calculator"), app("TextEdit"), group("First", *[APPS + "/%s.app" % n for n in FIRST]), group("Club", APPS + "/Daisy.app", APPS + "/Dummy.app"), T("folder", path=F19), T("activeApps"), T("shelf"), T("trash"))
def lay1(): return layout(one_())
def lay2(): return layout(one_(), space(app("Calculator"), app("TextEdit"), T("folder", path=F19), T("shelf"), T("trash")))
def world3():
    for n in ("Acorn", "Birch", "Cedar", "Elm", "Fir", "Gorse", "Hazel", "Daisy", "Dummy", "Aardvark"): mk(n)
    os.makedirs(FRONT, exist_ok=True); mk("Writer", FRONT); mk("Stage", FRONT)
    fresh(F19, names_("note", *range(1, 17))); fresh(DESK, names_("park", *range(1, 5))); fresh(OUTF, names_("f", *range(1, 5))); fresh(BOX, ["in.txt"]); open(S + "/Letter.txt", "w").write("Dear reader\n")
    for k in ("launcher.guideShown", "launcher.enabled", "clips.enabled", "finder.reopenTab"): put(k, "-bool", "true")
    looks(); put("autohide", "-bool", "false"); put("magnify", "-bool", "false"); put("shelf", "-array", DESK + "/park 1.txt")

# --- the app a person writes in
def writer(spec, at):
    """Opens it anew with a window at a place."""
    sh("pkill", "-x", "Writer"); wait(lambda: not running("Writer"), 4); sh("open", "-n", "-a", FRONT + "/Writer.app", "--args", "--log", LOG, spec); ok = wait(lambda: wins("Writer", 0), 8); nap(0.8); WHERE[0] = at; print("   Writer:", [(w["x"], w["y"], w["w"], w["h"]) for w in ok or []])
def mark():
    try: return os.path.getsize(LOG)
    except OSError: return 0
def told(m):
    try: return open(LOG, "rb").read()[m:].decode("utf-8", "replace").split("\n")
    except OSError: return []
def got(m): return "".join(k.group(2) for k in (re.search(r' KEY (\d+) "(.*?)" flags', x, re.S) for x in told(m)) if k and k.group(1) != "53").replace("\r", "\n")
def escapes(m): return sum(" KEY 53 " in x for x in told(m))
def downs(): return int(tk("downs") or 0)
def write_(word): d = downs(); puppet("type", word); nap(0.25); return downs() - d
def front(): return puppet("front")
def back(word):
    """A click into Writer. When what is typed then does not arrive: to Finder and back to it. Says which of the two it took, or nothing."""
    for how in ("a click", "Finder and then a click"):
        if how != "a click": tell("Finder", "activate"); wait(lambda: front() == "Finder", 3); nap(0.4)
        click(WHERE[0]); wait(lambda: front() == "Writer", 4); nap(0.3); m = mark(); write_(word)
        if wait(lambda: got(m) == word, 1.5, 0.15): return how
        print("      after %s: %r of %r arrives, in front: %s" % (how, got(m), word, front()))
    return ""
def fronted(c):
    """What is typed arrives in it: the app is in front and its list of keys works."""
    c.there(rest(), "nothing of Perch is open, the dock is there"); how = back("ab"); c.there(how and front() == "Writer", "Writer is in front and what is typed arrives in it, after %s" % (how or "nothing")); move((700, 300))
def reaches(c, word, when):
    m = mark(); n = write_(word); wait(lambda: got(m) == word, 1.2, 0.15); g = got(m); c.took(n >= len(word), "%d keys were pressed %s" % (n, when)); c.right(g == word, "what is typed %s reaches the app in front" % when if g == word else "OF WHAT IS TYPED %s ONLY %r REACHES THE APP IN FRONT (%s is in front)" % (when.upper(), g, front())); return g == word
def proves(c, ok):
    """After a case that went wrong: with Perch out of the way the same keys do arrive. Otherwise the case says nothing."""
    if ok: return
    shut(); how = back("ok"); print("      the keys arrive again after: %s" % (how or "NOTHING"))
    if not how: c.verdicts.clear(); raise Void("Writer gets no keys at all")
def haul(c, place, name, to, *via, esc=None, dock=0, display=1, picture=None):
    """The folder is opened, what is in it is taken hold of and let go there. Gives the file and the end of Writer's list before that."""
    if place == "active": p = opened(c, "^Active apps", name); orig = APPS + "/%s.app" % name
    else: p = spot_of(c, place, name, 0, dock); orig = {"folder": F19, "group": APPS}[place] + "/" + name + (".app" if place == "group" else "")
    c.there(os.path.lexists(orig), "the file at %s" % orig.replace(HOME, "~")); q = to() if callable(to) else to; c.there(q, "the target at %s" % (q,)); c.there(pane(), "the folder is open as the drag begins")
    m = mark(); d = drag(p, q, *via, secs=0.35, picture=picture, display=display, esc=esc); c.took(d["held"] > d["before"], "a drag: the pasteboard was filled"); got_ = [os.path.realpath(f) for f in d["files"]]; print("      it carried %s" % [short(f) for f in d["files"]]); c.took(os.path.realpath(orig) in got_, "it carried that file"); return orig, m

# --- the fault: onto the tile of an app that runs already
def bare(): sh("open", "-a", "TextEdit"); wait(lambda: running("TextEdit"), 6); nap(1); tell("TextEdit", "close every document saving no"); nap(0.3)
def saved_(c, o, name):
    """What is typed goes into the document that has just opened, and is saved with Command-S: read from the disk."""
    was = text(o); w = wait(lambda: [x for x in fwin_("TextEdit") if name[:-4] in x], 9, 0.3); c.took(w, "TextEdit shows %s" % w); c.took(wait(lambda: front() == "TextEdit", 4), "TextEdit is in front"); nap(1); up = bool(pane()); shot("opened"); d = downs(); puppet("type", "ADDED "); nap(0.3); puppet("key", "cmd+s"); nap(1.2)
    c.took(downs() - d >= 7, "%d keys were pressed" % (downs() - d)); now = text(o); ok = now != was and (now or "").replace("ADDED ", "") == was; c.right(ok, "the words and Command-S reach the document: the file on the disk has them" if ok else "THE FILE ON THE DISK IS AS IT WAS: %r" % now); c.right(not up, "the folder is closed" if not up else "THE FOLDER IS STILL OPEN over the document")
    if not ok:
        shut(); tell("TextEdit", "activate"); w = next(iter(wins("TextEdit", 0)), None); w and click((w["x"] + w["w"] // 2, w["y"] + w["h"] // 2)); nap(0.5); puppet("type", "LATER "); nap(0.3); puppet("key", "cmd+s"); nap(1.2); l = text(o); print("      after a click into the document: %r" % l)
        if "LATER" not in (l or ""): c.verdicts.clear(); raise Void("TextEdit saves nothing even with Perch out of the way")
    tell("TextEdit", "close every document saving no"); nap(0.3)
def onto_app(name, first):
    with P("the folder's %s onto the tile of TextEdit, which runs; %s is in front" % (name, first)) as c:
        bare()
        if first == "Writer": fronted(c)
        else: c.there(rest(), "nothing of Perch is open, the dock is there")
        if first == "another document": sh("open", "-a", "TextEdit", S + "/Letter.txt"); c.there(wait(lambda: [x for x in fwin_("TextEdit") if "Letter" in x], 8), "it shows another document")
        if first != "Writer": tell("TextEdit", "activate"); c.there(wait(lambda: front() == "TextEdit", 4), "TextEdit is in front")
        nap(0.4); o, _ = haul(c, "folder", name, lambda: tile("^TextEdit$"), picture="onto-tile"); saved_(c, o, name)
def click_file(name):
    with P("a click on %s in the open folder, TextEdit is in front" % name) as c:
        bare(); c.there(rest(), "nothing of Perch is open"); tell("TextEdit", "activate"); c.there(wait(lambda: front() == "TextEdit", 4), "TextEdit is in front"); at = opened(c, "^F19$", name); click(at); saved_(c, F19 + "/" + name, name)
def app_onto_app(place, name):
    with P("%s out of %s onto the tile of TextEdit, Escape, then typed" % (name, place)) as c:
        fronted(c); had = [t.get("path") for t in tiles_()]; o, m = haul(c, place, name, lambda: tile("^TextEdit$"), esc=0.15); c.right(wait(lambda: not pane(), 1.5), "Escape closes it" if not pane() else "ESCAPE DOES NOT CLOSE IT"); c.right(not escapes(m), "Escape went to it alone"); new = wait(lambda: [t.get("path") for t in tiles_() if t.get("path") not in had], 3) or []; c.took(new == [o], "it got a tile of its own: %s" % [short(x) for x in new]); nap(0.3); proves(c, reaches(c, "after", "after that"))

# --- let go on something of Perch, or nowhere: Escape closes the folder, and typing goes on in the app in front
def stays(place, name, where, secs, dock=0):
    with P("%s %s let go %s, Escape %.2f s later, then typed" % (place, name, where, secs)) as c:
        fronted(c); hads, hadt, hadg = shelf(), bin_(), group_("First")
        to = {"beside the folder": VEIL, "on the Trash": lambda: tile(TRASHTILE, dock), "on the shelf": tray, "on the shelf in the notch": (1200, 130), "on the folder itself": lambda: (lambda r: (max(x["x"] + x["w"] for x in r) - 20, min(x["y"] for x in r) - 12))([r for r in cells() if r["w"] > 14 and r["y"] < 900])}[where]
        o, m = haul(c, place, name, to, *([(960, 14)] if "notch" in where else []), esc=secs, display=dock + 1, picture="let-go"); print("      the pointer is at %s, the notch panel is open: %s" % (to, bool(find("Open as a window")))) if "notch" in where else None; closed = wait(lambda: not pane(), 1.5); c.right(closed, "Escape closes the folder" if closed else "ESCAPE DOES NOT CLOSE THE FOLDER"); c.right(not escapes(m), "Escape went to it alone" if not escapes(m) else "ESCAPE WENT TO THE APP IN FRONT")
        if where == "on the Trash": c.took(wait(lambda: not os.path.lexists(o) and newin(hadt), 3.5), "the Trash got %s" % newin(hadt))
        elif where.startswith("on the shelf"): c.took(wait(lambda: o in shelf() and o not in hads, 3), "the shelf got it")
        else: c.took(os.path.lexists(o) and shelf() == hads and bin_() == hadt, "the file is where it was")
        nap(0.3); proves(c, reaches(c, "after", "after that"))
def closes(how):
    with P("the folder opened and closed %s, then typed" % how) as c:
        fronted(c); at = tile("^F19$"); click(at); c.there(wait(pane, 3), "it is open"); nap(0.7); m = mark()
        if how == "with Escape": esc()
        elif how == "with a click beside it": click(VEIL)
        else: click(at)
        c.took(wait(lambda: not pane(), 2.5), "it is closed"); c.right(not escapes(m), "Escape went to it alone"); nap(0.4); proves(c, reaches(c, "after", "after that"))

# --- another app's window on another display
def into_far(place, name):
    with P("%s %s into a window of the app in front on another display, then typed" % (place, name)) as c:
        fronted(c); o, m = haul(c, place, name, (2400, 330), display=2, picture="into-far"); c.took(wait(lambda: any(" TEXT " in x and name in urllib.parse.unquote(x) for x in told(m)), 3), "Writer took it: %s" % [x[13:140] for x in told(m) if " TEXT " in x][-1:]); print("      the folder is still open: %s" % bool(pane())); a = reaches(c, "soon", "at once"); nap(1.4); b = reaches(c, "later", "1.5 s later")
        if place == "group": now = group_("First"); c.right(bool(now), "the group has its name" if now else "THE GROUP HAS ANOTHER NAME: %s" % look()); print("      in the group: %s" % [base(x)[:-4] for x in now])
        if pane(): click(VEIL); e = wait(lambda: not pane(), 2); c.right(e, "a click on the veil closes the folder"); nap(0.4); b = reaches(c, "end", "after the folder was closed") and b
        proves(c, a and b)
def onto_desktop(name):
    with P("folder %s onto the desktop of another display, then typed" % name) as c:
        fronted(c); at = HOME + "/Desktop/" + name; c.there(not os.path.lexists(at), "nothing of that name lies there"); o, m = haul(c, "folder", name, (3050, 620), display=2); c.took(wait(lambda: os.path.lexists(at), 6), "it lies on the desktop"); print("      in front: %s" % front()); a = reaches(c, "soon", "at once"); nap(1.4); proves(c, reaches(c, "later", "1.5 s later") and a)
def finder_far(name):
    with P("Finder's %s onto the tile of TextEdit on another display, while a folder is open here" % name) as c:
        bare(); c.there(rest(), "nothing of Perch is open"); finder(OUTF, 2000, 60, 2700, 480); p = infinder(name); c.there(p, "%s in the Finder window at %s" % (name, p)); q = tile("^TextEdit$", 1); c.there(q, "the tile on the other display at %s" % (q,)); click(tile("^F19$")); c.there(wait(pane, 3), "a folder is open on the first display"); nap(0.6)
        d = drag(p, q, secs=0.35, display=2, picture="finder-far"); c.took(carried(d, name), "Finder's file was dragged")
        try: saved_(c, OUTF + "/" + name, name)
        finally: tell("TextEdit", "close every document saving no"); tell("Finder", "close every window")

# --- what else of Perch comes to the front
def box():
    with P("the box about a dock that cannot be saved comes while a person types") as c:
        try:
            quit(); put("notch.enabled", "-bool", "false"); start(); fronted(c); c.there(os.access(SUP, os.W_OK), "the layout can be saved so far"); os.chmod(SUP, 0o555); haul(c, "group", "Birch", VEIL, esc=0.4); click(WHERE[0]); c.there(wait(lambda: front() == "Writer", 3), "Writer is in front again"); m, sent, seen, t = mark(), "", 0, time.time()
            while time.time() - t < 9:
                k = chr(97 + len(sent) % 26)
                if seen and "\n" not in sent[seen:]: puppet("key", "return"); sent += "\n"
                else: puppet("type", k); sent += k
                if not seen and wins(layer=8): seen = len(sent); print("      the box is there after %.1f s and %d keys" % (time.time() - t, seen))
                nap(0.12)
            nap(0.4); g = got(m); still = bool(wins(layer=8)); shot("box"); c.took(seen, "the box came while the person typed, after %d of %d keys" % (seen, len(sent))); c.right(g == sent, "every key reached Writer" if g == sent else "ONLY %d OF %d KEYS REACHED WRITER" % (len(g), len(sent))); c.right(still, "the box is still there" if still else "A KEY MEANT FOR WRITER CLOSED THE BOX"); w = find("is not saved"); print("      it reads:", [says(r) for r in w][:2])
            if still:
                ok = next(iter(find("^OK$", role="AXButton")), None); c.there(ok, "its button"); click(mid(ok)); nap(0.6)
                if wins(layer=8): print("      the first click only brought it forward"); click(mid(ok)); nap(0.6)
                c.took(not wins(layer=8), "it was answered"); nap(0.4); c.right(front() == "Writer", "%s is in front afterwards" % front()); proves(c, reaches(c, "after", "after it was answered"))
        finally: os.chmod(SUP, 0o755); put("notch.enabled", "-bool", "true"); quit(); start()
def notes_():
    with P("a note deleted, the window of the notes closed, then typed") as c:
        fronted(c); puppet("key", "alt+space"); nap(1); puppet("type", "Floating Notes"); nap(1); puppet("key", "return"); up = lambda: [w for w in wins(layer=3)]; c.there(wait(up, 3), "the notes are open"); nap(0.6); puppet("type", "a few words"); nap(0.6); b = next(iter(find("Delete This Note")), None); c.there(b, "the button that deletes a note"); click(mid(b)); x = wait(lambda: find("^Delete$", role="AXButton"), 3); c.took(x, "it asks first"); print("      in front while it asks: %s" % front()); click(mid(x[0])); nap(0.8); c.took(not find("^Delete$", role="AXButton"), "it was answered"); shot("notes"); puppet("key", "cmd+w"); c.took(wait(lambda: not up(), 2), "the notes are closed"); nap(0.5); print("      in front: %s" % front()); proves(c, reaches(c, "after", "after that"))
def reopen_():
    with P("a Finder window comes back late, the person types in another app by then") as c:
        c.there(rest(), "nothing of Perch is open"); finder(BOX, 900, 80, 1300, 380); c.there("In" in fwin(), "Finder shows it"); nap(2); puppet("key", "cmd+w"); c.there(wait(lambda: "In" not in fwin(), 3), "it was closed"); nap(1.5); tell("Finder", "activate"); c.there(wait(lambda: front() == "Finder", 3), "Finder is in front")
        puppet("key", "alt+space"); nap(1); puppet("type", "Reopen Closed"); nap(1.2); c.there(find("Reopen Closed Finder Window"), "the launcher offers to open it again"); print("      in front: %s" % front())
        try: sh("pkill", "-STOP", "-x", "Finder"); nap(0.2); puppet("key", "return"); nap(0.6); click(WHERE[0]); c.took(wait(lambda: front() == "Writer", 4), "a click into Writer, while Finder does not answer"); c.took("In" not in [w["name"] for w in js("wins") if w["owner"] == "Finder"], "the window is not back yet"); nap(0.3); a = reaches(c, "soon", "while Finder is busy")
        finally: sh("pkill", "-CONT", "-x", "Finder")
        t = time.time(); back = wait(lambda: any(w["owner"] == "Finder" and w["layer"] == 0 and w["name"] == "In" for w in js("wins")), 20, 0.2); c.took(back, "the window is back after %.1f s" % (time.time() - t)); nap(1); f = front(); c.right(f == "Writer", "Writer is still in front" if f == "Writer" else "%s CAME IN FRONT OF IT" % f.upper()); proves(c, reaches(c, "later", "after it came back") and a)
def chosen(k):
    with P("a window on another desktop is chosen, the person clicks into another app as it comes, try %d" % k) as c:
        if wins("Stage", 0): homeward()
        fronted(c); c.there(not [w for w in wins("Stage", 0)], "the window is on another desktop"); i = STAGE[0]; c.there(i, "its number is %s" % i); g = subprocess.Popen(["/Applications/Perch.app/Contents/MacOS/Perch", "--switcher-go", i], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True); r = tk("race", "Stage", WHERE[0][0], WHERE[0][1], 8, 0.35); m = mark(); c.took(r.startswith("clicked"), "a click into Writer: " + r); nap(0.25); a = reaches(c, "soon", "right after the click"); nap(1.6); f = front(); c.right(f == "Writer", "Writer is still in front" if f == "Writer" else "%s CAME IN FRONT OF IT AGAIN" % f.upper()); b = reaches(c, "later", "2 s later"); print("      " + " | ".join((g.communicate(timeout=12)[0] or "").split("\n"))); proves(c, a and b)
STAGE = [""]
def homeward(): move((900, 500)); tk("arrow", "left", "ctrl"); nap(1.6); wins("Stage", 0) and (tk("arrow", "left", "ctrl"), nap(1.6))
def staged():
    """An app whose window fills the first display on a desktop of its own."""
    sh("open", "-n", "-a", FRONT + "/Stage.app", "--args", "--log", OUT + "/stage.log", "Stage:300,150,700,500"); p = wait(lambda: int((sh("pgrep", "-x", "Stage") or "0").split()[0]), 6); wait(lambda: wins("Stage", 0), 6); nap(0.8); print("  ", tk("full", p, "true")); nap(3); w = wins("Stage", 0); w = sorted(w, key=lambda x: -x["w"] * x["h"]); print("   it fills %s" % [(x["w"], x["h"]) for x in w]); STAGE[0] = str(w[0]["num"]) if w else ""; homeward(); print("   back on the first desktop: %s" % (not wins("Stage", 0)))
def late_key():
    with P("the key of the AI answers comes late, the person types in another app by then") as c:
        LIB = os.path.abspath("libhook.dylib"); quit(); [os.path.exists(f) and os.remove(f) for f in ("/tmp/slowkey.txt", "/tmp/hook.txt")]; sh("open", "-a", "/Applications/Perch.app", "--env", "DYLD_INSERT_LIBRARIES=" + LIB, "--stdout", OUT + "/perch-out.log", "--stderr", OUT + "/perch-err.log"); p = wait(pid, 12); nap(3); wait(lambda: tk("closewin", p, "Perch Settings").startswith("closed"), 5, 0.4); c.there("loaded %d" % p in (text("/tmp/hook.txt") or ""), "the keychain of this Perch can be made slow")
        fronted(c); tell("Finder", "activate"); c.there(wait(lambda: front() == "Finder", 4), "Finder is in front"); nap(0.4); open("/tmp/slowkey", "w").close(); said = lambda: (text("/tmp/slowkey.txt") or "").split(); puppet("key", "alt+space"); nap(1); puppet("type", "?short7"); nap(0.6); puppet("key", "return"); c.took(wait(lambda: "asked" in said(), 3, 0.1), "the key is being read"); nap(0.8); click(WHERE[0]); nap(0.3); a = reaches(c, "soon", "while the key is read"); c.took("answered" not in said(), "the key was not there yet"); c.took(wait(lambda: "answered" in said(), 9, 0.1), "then it was there"); nap(0.9); f = front(); b = reaches(c, "later", "after the key was read"); print("      in front %s, the launcher is open: %s" % (f, any(w["w"] > 700 and w["h"] > 500 and w["layer"] > 0 for w in wins()))); shot("late-key"); os.remove("/tmp/slowkey"); esc(); proves(c, a and b)
def note_lies():
    """No verdict: where the words go when a folder is closed while the window of the notes lies open."""
    rest(); back("ab"); puppet("key", "alt+space"); nap(1); puppet("type", "Floating Notes"); nap(1); puppet("key", "return"); nap(1.2); there = bool(wins(layer=3)); how = back("cd"); click(tile("^F19$")); up = bool(wait(pane, 3)); nap(0.7); esc(); wait(lambda: not pane(), 2); nap(0.4); m = mark(); n = write_("lies"); nap(0.5); g = got(m); noted = any("lies" in says(r) for r in find("lies"))
    print("NOTES the notes were open %s, the folder too %s, %d keys: the app in front got %r, the note has them %s" % (there, up, n, g, noted)); shot("note-lies");
    w = next(iter(wins(layer=3)), None)
    if w: click((w["x"] + w["w"] // 2, w["y"] + w["h"] // 2)); nap(0.4); puppet("key", "cmd+w"); nap(0.6)
    print("NOTES closed again: %s" % (not wins(layer=3)))
def lab():
    """Not Perch: which way of putting a panel away gives the keys to the app in front."""
    section("laboratory: a small app of its own")
    for how in ("plain", "refuse", "refuse-all-top", "refuse-second", "refuse-second-back", "refuse-second-back-late", "refuse-thrice", "front", "rest"):
        f = OUT + "/lab-%s.log" % how; click(WHERE[0]); nap(0.4); g = subprocess.Popen(["bin/lab", how, f]); ready = wait(lambda: "READY" in (text(f) or ""), 6, 0.1); m = mark(); n = write_("xyz"); nap(0.3); there = got(m); mine = sum(x.startswith("KEY ") for x in (text(f) or "").split("\n")); g.wait(); print("LAB %-15s of %d keys the app in front got %r, the panels %d. %s" % (how, n, there, mine, " / ".join(x for x in (text(f) or "").split("\n") if x and not x.startswith("KEY ")))) if ready else print("LAB %s did not get ready: %s" % (how, text(f)))

def main3():
    world3(); quit(); lay(lay1()); tell("Finder", "close every window", "activate"); idle(); writer(NEAR, (1590, 640)); shot("dock"); print("   tiles: %s" % tiles_seen())
    section("onto the tile of an app"); do((onto_app, "note 1.txt", "Writer"), (onto_app, "note 2.txt", "TextEdit"), (onto_app, "note 3.txt", "another document"), (click_file, "note 4.txt"), (app_onto_app, "group", "Acorn"))
    section("let go on something of Perch, or nowhere"); do((closes, "with Escape"), (closes, "with a click beside it"), (closes, "with a second click on the tile"), (stays, "folder", "note 5.txt", "beside the folder", 0.3), (stays, "folder", "note 6.txt", "on the Trash", 0.12), (stays, "folder", "note 7.txt", "on the shelf", 0.3), (stays, "folder", "note 8.txt", "on the folder itself", 0.3), (stays, "folder", "note 12.txt", "on the shelf in the notch", 0.3), (note_lies,))
    sh("open", "-g", "-a", APPS + "/Aardvark.app", "--args", "Aardvark:60,700,300,160"); nap(1.5); do((app_onto_app, "active", "Aardvark"))
    section("what else comes to the front"); do((notes_,), (reopen_,), (box,), (late_key,)); quit(); start(); do((lab,))
    section("two displays")
    if second_on():
        quit(); sh("pkill", "-x", "Aardvark"); lay(lay2()); writer(FAR, (2400, 330)); shot("second", 2); print("   the docks: %s" % [tiles_seen(i) for i in range(len(docks()))]); do((into_far, "folder", "note 9.txt"), (onto_desktop, "note 10.txt"), (into_far, "group", "Cedar"), (finder_far, "f 1.txt"), (stays, "folder", "note 11.txt", "on the Trash", 0.3, 1))
        sh("open", "-g", "-a", APPS + "/Aardvark.app", "--args", "Aardvark:60,700,300,160"); nap(1.5); do((into_far, "active", "Aardvark")); staged(); do(*[(chosen, k) for k in range(1, 7)]); sh("pkill", "-x", "Stage")
    else: RES.append(("VOID", "two displays", "no second display"))
    second_off(); sh("pkill", "-x", "Writer"); shot("end"); quit(); return pt.summary(len(RES))
if __name__ == "__main__": sys.exit(main3())
