# Temporary: the second look at what a drag out of Perch carries: what other apps may do with it, and the ways it could take another file than the one dragged.
import sys
from drags import *
import drags, pt, bench, proof
from proof import *
OTHER, BOX, IN2, SELF, GUESTS = S + "/Other", S + "/In", S + "/In2", S + "/Self", S + "/Apps"
LOGT = OUT + "/bench-target.log"; PROBE = (1155, 480); FREE = "Newcomer"
STAGES = dict(a=[DESK + "/park %d.txt" % i for i in range(1, 7)] + [STICK + "/disk.txt", SELF],
              b=[DESK + "/same.txt", OTHER + "/same.txt"] + [DESK + "/" + n for n in ("gone.txt", "moves.txt", "swap.txt", "park 7.txt", "park 8.txt")],
              c=[DESK + "/park 9.txt", DESK + "/park 10.txt", DESK + "/locked.txt", DESK + "/park 12.txt", GUESTS + "/" + FREE + "3.app"])
def the1(): return layout(space(app("Calculator"), app("TextEdit"), group("First", *[APPS + "/%s.app" % n for n in ("Acorn", "Birch", "Cedar", "Elm", "Fir", "Gorse", "Hazel")]), group("Club", APPS + "/Daisy.app", APPS + "/Dummy.app"), group("Guests", GUESTS + "/Guest.app", GUESTS + "/Stay.app"), T("folder", path=F19), T("shelf"), T("trash")))
def the2(): d = the1(); d["spaces"].append(space(app("Calculator"), T("folder", path=F19), T("shelf"), T("trash"))); return d
def world2():
    shutil.rmtree(APPS, ignore_errors=True); [mk(n) for n in APPS9 + ["Aardvark"]]
    fresh(GUESTS, []); [mk(n, GUESTS) for n in ("Guest", "Stay", FREE + "1", FREE + "2", FREE + "3")]
    fresh(F19, names_("note", *range(1, 13))); [os.makedirs(F19 + x) for x in ("/00 folder/deep", "/00 folder 1/deep")]
    fresh(DESK, names_("park", *range(1, 15)) + names_("paste", *range(1, 11)) + ["same.txt", "gone.txt", "moves.txt", "swap.txt", "locked.txt"]); fresh(OTHER, []); open(OTHER + "/same.txt", "w").write("the other one\n")
    fresh(OUTF, names_("f", *range(1, 9))); [fresh(x, []) for x in (BOX, S + "/InOpt", IN2)]; fresh(SELF, ["top.txt"]); os.makedirs(SELF + "/box"); open(SELF + "/box/inside.txt", "w").write("inside\n")
    img = S + "/Stick.sparseimage"; sh("hdiutil", "create", "-size", "60m", "-type", "SPARSE", "-fs", "HFS+", "-volname", "Stick", "-ov", img, t=60); sh("hdiutil", "attach", img, t=40); print("   the other disk:", os.path.ismount(STICK))
    if not FAKE: open(STICK + "/disk.txt", "w").write("disk.txt\n")
    open(S + "/page.html", "w").write(PAGE); open(S + "/Letter.txt", "w").write("Dear reader\n"); open(S + "/Rich.rtf", "w").write("{\\rtf1\\ansi Dear reader\\par}\n")
    [sh("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister", "-f", APPS + "/%s.app" % n) for n in APPS9]
    for k in ("launcher.guideShown", "launcher.enabled", "clips.enabled"): put(k, "-bool", "true")
    looks(); put("autohide", "-bool", "false"); put("magnify", "-bool", "false")
PAGE = """<!DOCTYPE html><meta charset=utf-8><title>EMPTY</title><style>body{margin:0}input,div{position:fixed;left:0;width:100%;height:50%;background:#cfc}input{top:0}div{bottom:0;background:#ccf}</style>
<input type=file id=f><div id=z>drop here</div><script>
function read(how,f,more){const r=new FileReader();r.onload=()=>{document.title="GOT "+how+" "+f.name+" ["+r.result.trim()+"] "+more};r.onerror=()=>{document.title="GOT "+how+" "+f.name+" UNREADABLE"};r.readAsText(f)}
f.onchange=()=>read("FIELD",f.files[0],"");z.ondragover=e=>e.preventDefault();z.ondrop=e=>{e.preventDefault();const t=e.dataTransfer;t.files.length?read("ZONE",t.files[0],"allowed "+t.effectAllowed):document.title="GOT ZONE nothing"}
</script>"""
def stage(which, make=None):
    quit(); put("shelf", "-array", *STAGES[which]); lay((make or the1)()); tell("Finder", "close every window", "activate"); idle(); shot("stage-" + which); print("   the shelf holds %s" % [short(p) for p in shelf()])
def bin_(): return sorted(x for x in os.listdir(TRASH) if x != ".DS_Store") if os.path.isdir(TRASH) else []
def newin(had): return [x for x in bin_() if x not in had]
def goes(c, o, had, what="it"):
    n = base(o); wait(lambda: not os.path.lexists(o) and newin(had), 3.5); c.right(not os.path.lexists(o), "%s is gone from its folder" % what); new = newin(had); c.right(len(new) == 1 and new[0].startswith(n.rsplit(".", 1)[0]), "the Trash got %s" % new)

# --- one drag
def copyin(*what):
    """Puts it into the clipboard while Finder is in front: Perch passes over what is copied while it is in front itself."""
    tell("Finder", "activate"); wait(lambda: puppet("front") == "Finder", 4); nap(0.6); ok = tk(*what).startswith("copied true"); nap(2); return ok
def spot_of(c, place, name, nth=0, dock=0):
    """Where it is to be taken hold of."""
    if place == "notch":
        notch(c, "Shelf", name); at = []
        for p in sorted(mid(r) for r in find("^" + re.escape(name) + "$") if r["y"] < 330 and r["w"] > 14):
            if not at or abs(p[0] - at[-1][0]) + abs(p[1] - at[-1][1]) > 20: at.append(p)
        c.there(len(at) > nth, "%d of that name on the shelf, at %s" % (len(at), at)); return at[nth]
    if place in ("clip", "words"):
        for k in range(2):
            try: return notch(c, "Clipboard", base(name))
            except Void:
                if k: raise
                print("   (it is not among the clips yet, copied again)"); rest(); copyin("copyfiles" if place == "clip" else "copytext", name)
    if place in ("folder", "group") and dock:
        c.there(shut(), "no folder is open"); at = tile({"folder": "^F19$"}[place], dock); c.there(at, "the tile on the other display at %s" % (at,)); click(at); c.there(wait(pane, 3), "it is open"); nap(0.6); p = wait(lambda: cell(name), 3); c.there(p, "%s in it at %s" % (name, p)); return p
    return {"folder": lambda: opened(c, "^F19$", name), "group": lambda: opened(c, "^First", name), "club": lambda: opened(c, "^Club", name), "guests": lambda: opened(c, "^Guests", name), "shelf": lambda: from_shelf(c, name)[0], "finder": lambda: from_finder(c, name)[0] if infinder(name) else (infinder(name + ".app"))}[place]()
def go2(c, place, name, to, *via, orig=None, nth=0, dock=0, opt=False, cancel=False, at1=None, late=False, picture=None, display=1, still=False, blind=False, carries_=True):
    """At rest, the source with the file on the disk, the target, the drag, what it carried. Gives the file and the drag."""
    if not still: c.there(rest(), "nothing of Perch is open, the dock is there")
    orig = orig or {"folder": F19, "shelf": DESK, "notch": DESK, "clip": DESK, "finder": OUTF, "group": APPS, "club": APPS, "guests": GUESTS}.get(place, "") + "/" + name + (".app" if place in ("group", "club", "guests") else "")
    if place == "clip": c.there(copyin("copyfiles", orig), "it was copied")
    q = None if late else to() if callable(to) else to; late or c.there(q, "the target at %s" % (q,))
    p = spot_of(c, place, orig if place == "clip" else name, nth, dock); c.there(p, "%s at %s" % (name, p))
    if late: q = to(); c.there(q, "the target at %s" % (q,))
    c.there(os.path.lexists(orig), "the file at %s" % orig.replace(HOME, "~")); env = {}
    if opt: env["OPT"] = "1"
    if cancel: env["CANCEL"] = "1"
    if at1: env["AT1"] = at1
    if blind: env["BLIND"] = "1"
    d = drag(p, q, *via, secs=0.35, picture=picture, display=display, env=env or None); c.took(d["held"] > d["before"], "a drag: the pasteboard was filled"); got = [os.path.normpath(f) for f in d["files"]]
    if carries_ and not blind: ok = [os.path.realpath(f) for f in got] == [os.path.realpath(orig)] or (at1 and got == [orig]); c.right(ok, "it carries the file itself" if ok else "it carries %s" % ([short(f) for f in got] or "no file"))
    return orig, d

# --- what another app may do with it
def there_(owner): return any(w["owner"] == owner for w in js("wins"))
def probe_on():
    if there_("bench"): return
    subprocess.Popen(["bin/bench", "target", LOGT]) if not FAKE else None; wait(lambda: any(l["what"] == "ready" for l in bench.lines(LOGT)), 8); nap(0.6)
def probe_off(): sh("pkill", "-x", "bench"); nap(0.4)
def mask(place, name, opt=False):
    with P("%s over another app%s: what that app may do with it" % (place + " " + name, ", with Option" if opt else "")) as c:
        c.there(there_("bench"), "the window of the other app"); t = time.time(); o, _ = go2(c, place, name, PROBE, opt=opt); ls = [l for l in bench.lines(LOGT) if l["t"] >= t]; e = bench.first(ls, "probe"); c.took(e, "the other app saw the drag"); ms = [l["mask"] for l in ls if l["what"] in ("probe", "mask")]
        print("      MASK %s: %s; types %s" % (place, ms, e["board"]["types"][:8])); c.right([os.path.normpath(u) for u in e["board"]["urls"]] == [o], "that app reads %s" % [short(u) for u in e["board"]["urls"]]); c.right(bench.first(ls, "probe dropped"), "and it takes it"); m = ms[-1]
        if opt: c.right(m & 1 and not m & 16, "with Option a copy only: %s" % ms)
        else: c.right(m & 17 == 17 and not (V26 and m & 40), "it may copy and move%s: %d" % (", and not delete" if V26 else "", m))
        nap(0.3); c.right(os.path.lexists(o), "the file is where it was")
def zone(place, name):
    with P("%s onto a SwiftUI zone of another app" % (place + " " + name)) as c:
        c.there(there_("bench"), "the window of the other app"); t = time.time(); o, _ = go2(c, place, name, (1355, 480)); l = wait(lambda: bench.first([l for l in bench.lines(LOGT) if l["t"] >= t], "landed"), 3); c.took(l, "it landed there"); print("      ZONE %s: %s" % (place, short(l["path"]))); c.right(os.path.normpath(l["path"]) == o, "that app gets %s" % short(l["path"])); c.right(os.path.exists(o), "the file is where it was")
def textclip():
    with P("words out of the clipboard, right after a file drag that was cancelled") as c:
        words = "these words of mine"; copyin("copytext", words); o, d = go2(c, "notch", "park 6.txt", lambda: tile(TRASHTILE), cancel=True); c.there(os.path.exists(o), "the cancelled drag took nothing"); t = time.time(); c.there(rest(), "at rest"); p = spot_of(c, "words", words); d = drag(p, PROBE, secs=0.35); c.took(d["held"] > d["before"], "a drag: the pasteboard was filled")
        e = bench.first([l for l in bench.lines(LOGT) if l["t"] >= t], "probe"); c.took(e, "the other app saw it"); b = json.dumps(e["board"]["items"]); print("      types", e["board"]["types"]); c.right(words in b, "it carries the words"); c.right("park 6" not in b and "file:" not in b, "and no file")
def moves(place, name, want, opt=False, orig=None, box=None, dock=0, bounds=(1300, 60, 1900, 660), to=(1760, 560), display=1):
    with P("%s into a Finder window%s%s" % (place + " " + name, ", with Option" if opt else "", " (on the other display)" if bounds[0] > 1900 else "")) as c:
        box = box or (S + "/InOpt" if opt else BOX); n = name + (".app" if place in ("group", "club", "guests") else ""); finder(box, *bounds); c.there(base(box) in fwin(), "Finder shows %s" % fwin()); c.there(not os.path.lexists(box + "/" + n), "nothing of that name in it"); had = bin_()
        o, _ = go2(c, place, name, to, opt=opt, orig=orig, dock=dock, picture="into-finder" if place != "shelf" else None, display=display); was = None if n.endswith(".app") else text(o); wait(lambda: os.path.lexists(box + "/" + n), 7 if n.endswith(".app") else 4); nap(0.5); got, still = os.path.lexists(box + "/" + n), os.path.lexists(o); r = "nothing came" if not got else "copied" if still else "moved"; WHAT[(place, name, opt)] = r
        print("      FINDER %s: %s" % (place, r)); c.right(got, "it came"); c.right(want in (None, r), "it was %s" % r + ("" if want in (None, r) else ", not %s" % want)); c.right(newin(had) == [], "the Trash is as it was"); got and not n.endswith(".app") and c.right((text(box + "/" + n) or "") == base(o) + "\n", "with its content")
        if n.endswith(".app"): print("      the folder now: %s; the groups: %s, %s" % (sorted(os.listdir(box)), [base(p)[:-4] for p in group_("First")], [base(p)[:-4] for p in group_("Guests")])); shot("app-in-finder", display)
def control(name="f 8.txt", src=None):
    src = src or OUTF
    with P("CONTROL: %s from one Finder window into another" % name) as c:
        sh("osascript", "-e", 'tell application "Finder"\nactivate\nclose every window\nopen POSIX file "%s"\nset bounds of front window to {60, 420, 660, 860}\nset current view of front window to icon view\nopen POSIX file "%s"\nset bounds of front window to {1300, 60, 1900, 660}\nset current view of front window to icon view\nend tell' % (src, BOX), t=25); nap(1.2)
        c.there(base(src) in fwin() and "In" in fwin(), "Finder shows %s" % fwin()); had = sorted(os.listdir(BOX)); o, _ = go2(c, "finder", name if name.endswith(".txt") else name[:-4], (1760, 560), orig=src + "/" + name); wait(lambda: os.path.lexists(BOX + "/" + name), 5); nap(0.4); got, still = os.path.lexists(BOX + "/" + name), os.path.lexists(o); r = "nothing came" if not got else "copied" if still else "moved"; new = [x for x in os.listdir(BOX) if x not in had]; print("      FINDER itself: %s: %s, new there %s" % (name, r, new)); c.right(r == "moved" if name.endswith(".txt") else os.path.lexists(o) or got, "it was " + r)

# --- the attacks
def burst():
    with P("two drags off the notch shelf, the second as soon as the first is let go") as c:
        c.there(rest(), "at rest"); t = tile(TRASHTILE); c.there(t, "the Trash tile at %s" % (t,)); a = spot_of(c, "notch", "park 4.txt"); b = next((mid(r) for r in find("^park 5.txt$") if r["y"] < 330 and r["w"] > 14), None); c.there(b, "the second at %s" % (b,)); A, B = DESK + "/park 4.txt", DESK + "/park 5.txt"; c.there(os.path.exists(A) and os.path.exists(B), "both files"); had = bin_()
        d = js("burst", *a, 1240, 130, *b, *t); c.took(isinstance(d, dict) and len(d["counts"]) == 3 and d["counts"][0] < d["counts"][1] < d["counts"][2], "two drags: %s" % (d["counts"] if isinstance(d, dict) else d)); print("      the first carried %s, the second %s" % ([short(x) for x in d["first"]], [short(x) for x in d["files"]])); c.right(d["files"] == [B], "the second carries its own file"); goes(c, B, had, "the second"); c.right(os.path.exists(A), "the first is where it was")
def cancel():
    with P("a drag off the notch shelf ended with Escape over the Trash tile, then one from Finder") as c:
        had = bin_(); o, _ = go2(c, "notch", "park 7.txt", lambda: tile(TRASHTILE), cancel=True); nap(0.8); c.right(os.path.exists(o) and not newin(had), "Escape: the file is where it was"); rest(); finder(OUTF, 1300, 60, 1900, 660); f, _ = go2(c, "finder", "f 1.txt", lambda: tile(TRASHTILE)); goes(c, f, had, "the one from Finder"); c.right(os.path.exists(o), "the one of Perch is still there")
def cancelapp():
    with P("an app of a group, ended with Escape over the Trash tile, then the same app from Finder") as c:
        had = bin_(); o, _ = go2(c, "guests", "Guest", lambda: tile(TRASHTILE), cancel=True); nap(0.8); c.right(o in group_("Guests") and os.path.exists(o) and not newin(had), "Escape: it is in its group and on the Mac"); rest(); finder(GUESTS, 1300, 60, 1900, 660); f, _ = go2(c, "finder", "Guest", lambda: tile(TRASHTILE), orig=o); goes(c, f, had, "the app from Finder")
def renamed():
    with P("a file that gets another name while it is dragged, onto the Trash tile") as c:
        had = bin_(); o, _ = go2(c, "notch", "moves.txt", lambda: tile(TRASHTILE), (700, 640), at1='mv "%s/moves.txt" "%s/moved away.txt"' % (DESK, DESK)); w = DESK + "/moved away.txt"; c.took(os.path.exists(w) and not os.path.exists(o), "it got its new name before it was let go"); nap(0.7); s = shot("renamed"); t = il("ocr", s, 400, 0, 1120, 220); print("      it reads:", t[:200]); c.right(text(w) == "moves.txt\n", "the file is there under its new name"); c.right(not newin(had), "nothing went to the Trash"); c.right("not there" in t.lower() and "deleted" in t.lower(), "a notice says so")
def swapped():
    with P("a file that is replaced while it is dragged, onto the Trash tile") as c:
        had = bin_(); o, _ = go2(c, "notch", "swap.txt", lambda: tile(TRASHTILE), (700, 640), at1='mv "%s/swap.txt" "%s/kept.txt"; echo later > "%s/swap.txt"' % (DESK, DESK, DESK)); w = DESK + "/kept.txt"; c.took(os.path.exists(w), "it was replaced before it was let go"); nap(1.5); new = newin(had); print("      SWAP: at its place now %r, in the Trash %s" % (text(o), [(x, text(TRASH + "/" + x)) for x in new])); c.right(text(w) == "swap.txt\n", "the one it was before is untouched"); c.right([text(TRASH + "/" + x) for x in new] == ["later\n"], "the one with that name went")
def gone():
    with P("a file of the shelf that was deleted meanwhile, onto the Trash tile") as c:
        had = bin_(); c.there(os.path.exists(DESK + "/gone.txt"), "it was there"); os.remove(DESK + "/gone.txt"); c.there(rest(), "at rest"); q = tile(TRASHTILE); p = spot_of(c, "notch", "gone.txt"); d = drag(p, q, secs=0.35); c.took(d["held"] > d["before"], "a drag: the pasteboard was filled"); nap(0.7); s = shot("gone"); t = il("ocr", s, 400, 0, 1120, 220); print("      it reads:", t[:200]); c.right(not newin(had), "nothing went to the Trash"); c.right("moved or deleted" in t.lower(), "the notice says so in full")
def locked():
    with P("a locked file, onto the Trash tile") as c:
        o = DESK + "/locked.txt"; sh("chflags", "uchg", o); had = bin_(); go2(c, "notch", "locked.txt", lambda: tile(TRASHTILE)); nap(0.9); s = shot("locked"); t = il("ocr", s, 400, 0, 1120, 220); print("      it reads:", t[:200]); print("      LOCKED: %s, new in the Trash %s, windows %s" % ("still there" if os.path.exists(o) else "gone", newin(had), sorted({w["owner"] for w in js("wins") if w["layer"] == 0})))
        c.right(bool(newin(had)) != os.path.exists(o), "it is either there or in the Trash"); c.right(newin(had) or "not moved" in t.lower(), "a notice says when it stays"); sh("chflags", "nouchg", o); [sh("chflags", "nouchg", TRASH + "/" + x) for x in newin(had)]; esc()
def same(nth):
    with P("the %s of two files with one name on the notch shelf, onto the Trash tile" % ("first", "second")[nth]) as c:
        had = bin_(); mine = [p for p in shelf() if base(p) == "same.txt"]; c.there(len(mine) > nth, "on the shelf: %s" % [short(p) for p in mine]); o = mine[nth]; was = text(o); rest_ = [p for p in (DESK + "/same.txt", OTHER + "/same.txt") if p != o and os.path.exists(p)]
        go2(c, "notch", "same.txt", lambda: tile(TRASHTILE), orig=o, nth=nth); goes(c, o, had); c.right([text(TRASH + "/" + x) for x in newin(had)] == [was], "with its own content"); c.right(all(os.path.exists(p) for p in rest_), "the other one stays: %s" % [short(p) for p in rest_])
def itself():
    with P("a folder off the notch shelf, into the Finder window of a folder inside it") as c:
        finder(SELF + "/box", 1300, 60, 1900, 660); c.there("box" in fwin(), "Finder shows %s" % fwin()); go2(c, "notch", "Self", (1760, 560), orig=SELF); nap(1.5); shot("itself"); puppet("key", "return"); nap(0.5); puppet("key", "esc"); nap(0.4); ls = sorted(os.path.relpath(os.path.join(r, f), SELF) for r, _, fs in os.walk(SELF) for f in fs if f != ".DS_Store"); c.right(ls == ["box/inside.txt", "top.txt"], "it is as it was: %s" % ls)
def trash2(place, name):
    with P("%s onto the Trash tile" % (place + " " + name)) as c: had = bin_(); o, _ = go2(c, place, name, lambda: tile(TRASHTILE)); goes(c, o, had)
def shelf3(place, name, which):
    with P("%s onto the shelf in the %s" % (place + " " + name, which)) as c:
        if place == "finder": finder(OUTF, 1300, 60, 1900, 660)
        had = shelf(); o, _ = go2(c, place, name, tray) if which == "dock" else go2(c, place, name, (1240, 130), (960, 14)); new = wait(lambda: [p for p in shelf() if p not in had], 2.5) or []; c.right(new == [o], "the shelf got %s" % [short(p) for p in new]); c.right(os.path.exists(o), "the file is where it was")
def onfolder(name):
    with P("finder %s onto a folder tile" % name) as c:
        finder(OUTF, 1300, 60, 1900, 660); had, ls = shelf(), sorted(os.listdir(F19)); o, _ = go2(c, "finder", name, lambda: tile("^F19$")); new = wait(lambda: [p for p in shelf() if p not in had], 2.5) or []; c.right(new == [o], "the shelf got %s" % [short(p) for p in new]); c.right(os.path.exists(o) and sorted(os.listdir(F19)) == ls, "nothing moved on the disk")
def owntile():
    with P("a folder out of the clipboard, onto its own tile") as c:
        had, hads, ls = [t.get("path") for t in tiles_()], shelf(), sorted(os.listdir(F19)); go2(c, "clip", "F19", lambda: tile("^F19$"), orig=F19); nap(1); c.right([t.get("path") for t in tiles_()] == had and shelf() == hads, "the dock is as it was"); c.right(sorted(os.listdir(F19)) == ls, "and so is the folder")
def clipbar():
    with P("a folder out of the clipboard, onto the bar") as c:
        f = F19 + "/00 folder"; had = [t.get("path") for t in tiles_()]; go2(c, "clip", "00 folder", lambda: edge(), orig=f); new = wait(lambda: [t.get("path") for t in tiles_() if t.get("path") not in had], 2.5) or []; c.right(new == [f], "the dock got %s" % [short(p) for p in new])
def picture():
    with P("a picture out of the clipboard, onto the shelf in the dock") as c:
        copyin("copypicture"); c.there(rest(), "at rest"); had = shelf(); q = tray(); p = notch(c, "Clipboard", "Picture"); d = drag(p, q, secs=0.35); c.took(d["held"] > d["before"], "a drag: the pasteboard was filled"); new = wait(lambda: [x for x in shelf() if x not in had], 3) or []; print("      PICTURE: it carried %s, the shelf got %s" % ([short(x) for x in d["files"]], [x.replace(HOME, "~") for x in new])); c.right(new and all(os.path.exists(x) for x in new), "the shelf got it")

# --- the other apps
WEB = [None]; ADDRESS = "http://127.0.0.1:8123/page.html"
def saved(c, o, was): c.right(os.path.exists(o) and text(o) == was, "the original is where it was, unchanged")
def title_(a): return next((w["name"] for w in js("wins") if w["owner"] == a and w["layer"] == 0 and w["name"]), "") if a != "Safari" else tell("Safari", "get name of window 1")
def browser(a, half, name):
    with P("notch %s onto the upload %s of a page in %s" % (name, dict(FIELD="field", ZONE="zone")[half], a)) as c:
        if not WEB[0] and not FAKE: WEB[0] = subprocess.Popen([sys.executable, "-m", "http.server", "8123", "--bind", "127.0.0.1", "--directory", S], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); nap(1.5)
        if a == "Safari": sh("open", "-a", "Safari", ADDRESS); nap(3); tell("Safari", "set bounds of window 1 to {900, 380, 1700, 900}")
        else: sh("open", "-a", a, "--args", "--no-first-run", "--no-default-browser-check", "--window-position=900,380", "--window-size=800,520", ADDRESS); nap(5)
        w = wait(lambda: "EMPTY" in title_(a), 20, 0.5); c.there(w, "%s shows the page: %r" % (a, title_(a))); nap(1.0); r = next((w for w in js("wins") if w["owner"] == a and w["layer"] == 0 and w["w"] > 300), None); c.there(r, "its window"); at = (r["x"] + r["w"] // 2, r["y"] + 90 + int((r["h"] - 90) * (0.3 if half == "FIELD" else 0.75))); was = text(DESK + "/" + name)
        o, _ = go2(c, "notch", name, at, picture="browser"); t = wait(lambda: title_(a) if "GOT" in title_(a) else "", 5) or title_(a); print("      WEB %s: %s" % (a, t)); c.right("GOT %s %s [%s]" % (half, name, name) in t, "the page got it, with its content: %s" % t[:80]); saved(c, o, was)
        if a == "Safari": tell("Safari", "close every window")
def letter(name, doc):
    with P("notch %s into the text of an open TextEdit document (%s)" % (name, doc)) as c:
        sh("open", "-a", "TextEdit", S + "/" + doc); w = wait(lambda: [x for x in fwin_("TextEdit") if doc[:-4] in x], 8, 0.4); c.there(w, "TextEdit shows %s" % w); tell("TextEdit", "set bounds of window 1 to {900, 420, 1700, 900}"); nap(0.5); had = tell("TextEdit", "get text of document 1"); was = text(DESK + "/" + name)
        o, _ = go2(c, "notch", name, (1300, 640)); nap(0.8); now = tell("TextEdit", "get text of document 1"); print("      LETTER %s: %r -> %r" % (doc, had[:60], now[:120])); shot("letter"); c.right(now != had or tell("TextEdit", "get modified of document 1") == "true" or len(fwin_("TextEdit")) > len(w), "TextEdit took it"); saved(c, o, was); tell("TextEdit", "close every document saving no")
def terminal2(name):
    with P("notch %s onto a Terminal window" % name) as c:
        sh("osascript", "-e", 'tell application "Terminal"\nactivate\ndo script ""\ndelay 1\nset bounds of front window to {60, 420, 760, 760}\nend tell', t=20); nap(1); had = tell("Terminal", "get contents of selected tab of front window"); was = text(DESK + "/" + name); o, _ = go2(c, "notch", name, (400, 640)); nap(0.8); now = tell("Terminal", "get contents of selected tab of front window"); flat = "".join(now.replace("\\ ", " ").split("\n")); c.took(now != had, "Terminal got a text"); c.right(o in flat, "it is the path of the file"); saved(c, o, was); tell("Terminal", "close every window saving no")

# --- groups
def panel(name, how):
    """An app from Finder, let go on the panel of an open group."""
    with P("%s.app onto the panel of an open group (%s)" % (name, how)) as c:
        o = GUESTS + "/%s.app" % name; c.there(rest(), "at rest"); had = group_("Club"); at = tile("^Club"); c.there(at, "the group in the dock"); click(at); c.there(wait(pane, 3), "it opens"); nap(0.6); q = spots()["free"]; c.there(q, "a free place of its panel at %s" % (q,))
        if how == "off the notch shelf": shut(); at1 = None; o = GUESTS + "/%s.app" % name; at2 = tile("^Club"); c.there(rest(), "at rest"); click(at2); c.there(wait(pane, 3), "it is open again"); nap(0.5); go2(c, "notch", name + ".app", q, orig=o, still=True, picture="panel")
        elif how == "opened during the drag": shut(); finder(GUESTS, 1300, 60, 1900, 660); go2(c, "finder", name, q, (900, 420), orig=o, at1='puppet axpress "Club, %d apps"' % len(had), picture="panel")
        else: finder(GUESTS, 2000, 100, 2600, 560); c.there(pane(), "the group is still open"); go2(c, "finder", name, q, (1940, 700), orig=o, still=True, picture="panel")
        c.took(pane(), "the group is open as it is let go"); wait(lambda: len(group_("Club")) > len(had), 4); now = group_("Club"); print("      CLUB: %s -> %s" % ([base(p)[:-4] for p in had], [base(p)[:-4] for p in now])); c.right(now == had + [o], "the group got it" if o in now else "THE GROUP DID NOT GET IT"); c.right(os.path.exists(o), "and it is still in its folder")
def own2(name, spot):
    with P("an app of a group let go in its own open group, %s" % dict(above="above the first row", free="on a free place")[spot]) as c:
        had = group_("First"); go2(c, "group", name, lambda: spots()[spot], late=True); nap(0.8); now = group_("First"); c.right(now == had, "the group is as it was" if now == had else "it is now %s" % [short(p) for p in now])
def beside2(name):
    with P("an app of a group let go beside the open group") as c: o, _ = go2(c, "group", name, VEIL); nap(0.8); c.right(o not in group_("First"), "it left the group"); c.right(os.path.exists(o), "the app stays on the Mac")
def lands(name, to, at, dock=0):
    with P("an app of a group onto %s" % to) as c:
        n = lambda: [[t.get("path") for t in s["tiles"]] for s in read()["spaces"]]; had = n(); o, _ = go2(c, "group", name, at); nap(1); now = n(); c.right([sum(o in s for s in x) for x in (had, now)] == [0, 1] and o in now[dock], "it has a tile there: %s" % [[base(p) for p in s if p] for s in now]); c.right(o not in group_("First"), "it left its group"); c.right(os.path.exists(o), "the app stays on the Mac"); c.right(puppet("front") != "Calculator", "the app it was let go on did not open")
def cleaner():
    with P("an app out of the clipboard onto the window of Perch Cleaner") as c:
        o = APPS + "/Elm.app"; sh("open", "-a", "/Applications/Perch.app"); nap(1.4); puppet("axpress", "Cleaner", "--exact", "--role", "AXButton"); nap(0.9); puppet("axpress", "Open Perch Cleaner"); nap(1.6); w = wait(lambda: next((w for w in wins() if w["layer"] == 0 and w["name"] == "Perch Cleaner"), None), 4); tk("closewin", pid(), "Perch Settings"); nap(0.5); c.there(w, "its window: %s" % w); had = bin_()
        go2(c, "clip", "Elm.app", (w["x"] + w["w"] // 2, w["y"] + w["h"] - 90), orig=o); nap(2.5); move((700, 420)); s = shot("cleaner"); rows = [says(r) for r in inside(w, tree()) if says(r)]; hits = [x for x in rows if "Elm" in x]; print("      CLEANER:", hits[:8], [x for x in rows if "SwiftUI" in x][:3]); c.right(hits, "it shows that app"); c.right(os.path.exists(o) and not newin(had), "nothing was removed"); puppet("key", "cmd+w"); tk("closewin", pid(), "Perch Cleaner")

# --- two displays
SECOND = [None]
def second_on():
    if not FAKE: SECOND[0] = subprocess.Popen(["bin/vdisplay", "1440", "900"], stdout=open(OUT + "/vdisplay.txt", "w"), stderr=subprocess.STDOUT)
    wait(lambda: len(screens()) == 2, 10); nap(1); print("  ", tk("place", "base")); nap(1.5); print("   displays", screens()); return len(screens()) == 2
def second_off(): SECOND[0] and SECOND[0].terminate(); wait(lambda: len(screens()) == 1, 8); nap(1)
def far_trash():
    with P("notch park 9.txt onto the Trash tile of the other display's dock") as c:
        c.there(len(docks()) == 2, "two docks"); had = bin_(); o, _ = go2(c, "notch", "park 9.txt", lambda: tile(TRASHTILE, 1), picture="far-trash", display=2); goes(c, o, had)
def far_bar(name):
    c0 = len(docks()); c0 == 2 and lands(name, "the bar of the other display", lambda: edge(1), 1)
def displays_():
    section("two displays")
    if not second_on(): print("VOID no second display"); second_off(); return
    stage("c", the2); shot("second", 2); print("   the docks: %s" % [tiles_seen(i) for i in range(len(docks()))]); R = (2000, 100, 2600, 560); at = (2470, 470)
    do((panel, FREE + "2", "Finder on the other display"), (moves, "group", "Gorse", None, False, None, IN2, 0, R, at, 2))
    if NEW: do((far_trash,), (moves, "guests", "Stay", None, False, GUESTS + "/Stay.app", IN2, 0, R, at, 2), (panel, FREE + "3", "off the notch shelf"), (moves, "notch", "park 10.txt", "moved", False, None, IN2, 0, R, at, 2), (moves, "folder", "note 9.txt", "moved", False, None, None, 1), (moves, "folder", "note 8.txt", "copied", True, None, None, 1), (far_bar, "Hazel"))
    second_off()

def short_bench():
    """The other ways SwiftUI and AppKit have to start a drag, each onto the other app, a zone and Finder."""
    section("the ways to start a drag"); B = S + "/Bench"; V = ["now", "swap", "cfg", "turl", "own", "own1", "own7", "own17"]; fresh(B, [v + ".txt" for v in V]); probe_off(); quit(); finder(BOX, 1480, 60, 1900, 660); bench.launch([(v, "%s/%s.txt" % (B, v)) for v in V] + [(v, f) for f in (APPS + "/Fir.app", GUESTS + "/Guest.app", GUESTS + "/Stay.app") for v in ("own1", "own")]); print("   cells:", sorted(bench.places())); shot("bench"); n0 = len(copies()[0])
    for v in V:
        f = "%s/%s.txt" % (B, v); d, ls = bench.one(v, f, PROBE)
        if d is None: print("   TABLE %-7s NO CELL" % v); continue
        e = bench.first(ls, "probe"); d2, l2 = bench.one(v, f, (1355, 480)); l = bench.first(l2, "landed", zone="other app"); d3, _ = bench.one(v, f, (1700, 560)); wait(lambda: os.path.exists(BOX + "/%s.txt" % v), 3); got, left_ = os.path.exists(BOX + "/%s.txt" % v), os.path.exists(f)
        print("   TABLE %-7s another app: %s, may %s | a zone: %s | Finder: %s | filled %s" % (v, short(((e or {}).get("board", {}).get("urls") or [""])[0]), (e or {}).get("mask"), short(l["path"]) if l else "no drop", "nothing came" if not got else "copied" if left_ else "moved", d["held"] > d["before"]))
    for f in (APPS + "/Fir.app", GUESTS + "/Guest.app", GUESTS + "/Stay.app"):
        for v in ("own1", "own"):
            if not os.path.exists(f): continue
            had = sorted(os.listdir(BOX)); d, _ = bench.one(v, f, (1700, 560)); d is not None and wait(lambda: sorted(os.listdir(BOX)) != had, 5); nap(0.5); print("   TABLE an app, %-5s %s -> Finder: new there %s, the app %s" % (v, f.replace(HOME, "~"), [x for x in os.listdir(BOX) if x not in had] if d else "NO CELL", "is where it was" if os.path.exists(f) else "is gone from there")); [shutil.rmtree(BOX + "/" + x) for x in os.listdir(BOX) if x not in had and x.endswith(".app") and os.path.exists(f)]
    print("   %d copies more in Library/Caches" % (len(copies()[0]) - n0)); shot("bench-end"); bench.stop()

def main():
    world2(); stage("a"); n0 = len(copies()[0]); print("   copies before: %d" % n0); probe_on()
    if NEW:
        do((mask, "notch", "park 1.txt"), (mask, "clip", "paste 1.txt", True), (mask, "shelf", "park 1.txt"), (zone, "notch", "park 2.txt"), (textclip,)); probe_off()
        do((moves, "shelf", "park 1.txt", "moved"), (moves, "notch", "park 2.txt", "moved"), (moves, "clip", "paste 2.txt", "moved"), (control,), (control, "Aardvark.app", APPS), (moves, "notch", "park 6.txt", "copied", True), (moves, "notch", "disk.txt", "copied", False, STICK + "/disk.txt"), (itself,))
        do((burst,), (panel, FREE + "1", "opened during the drag"), (own2, "Cedar", "free"), (own2, "Cedar", "above"), (beside2, "Birch"), (lands, "Acorn", "an app tile", lambda: tile("^Calculator$")))
        do((browser, "Safari", "FIELD", "park 3.txt"), (browser, "Safari", "ZONE", "park 3.txt")); tell("Safari", "quit"); do((letter, "park 3.txt", "Letter.txt"), (letter, "park 3.txt", "Rich.rtf"), (terminal2, "park 3.txt"))
        stage("b"); do((cancel,), (cancelapp,), (same, 1), (same, 0), (renamed,), (swapped,), (gone,))
        do((trash2, "clip", "paste 3.txt"), (shelf3, "clip", "paste 4.txt", "dock"), (shelf3, "finder", "f 2.txt", "notch"), (onfolder, "f 7.txt"), (owntile,), (clipbar,), (picture,))
        displays_(); stage("c"); do((locked,), (cleaner,), (browser, "Google Chrome", "FIELD", "park 12.txt"))
        if V26 and enough(170, "the ways to start a drag"): do((short_bench,))
    else:
        do((mask, "notch", "park 1.txt"), (mask, "clip", "paste 1.txt")); probe_off(); do((moves, "shelf", "park 1.txt", "moved"), (moves, "folder", "note 2.txt", "moved"), (control,), (panel, FREE + "1", "opened during the drag"), (cancelapp,))
        do((trash2, "shelf", "park 5.txt"), (trash2, "notch", "park 4.txt"), (picture,), (browser, "Safari", "FIELD", "park 3.txt"), (letter, "park 3.txt", "Letter.txt"), (letter, "park 3.txt", "Rich.rtf")); tell("Safari", "quit"); displays_()
        if V26 and enough(170, "the ways to start a drag"): do((short_bench,))
    d, size = copies(); print("\n   COPIES: %d before, %d after, %.1f MB" % (n0, len(d), size / 1e6)); [print("      ", x.replace(HOME, "~"), os.listdir(x)[:3]) for x in d[:6]]; print("   %d s left" % left()); print("   FINDER:", {"%s %s%s" % (k[0], k[1], ", Option" if k[2] else ""): v for k, v in WHAT.items()}); shot("end"); probe_off(); WEB[0] and WEB[0].terminate(); sh("hdiutil", "detach", STICK, "-force", t=30)
    return pt.summary(len(RES))
if __name__ == "__main__": sys.exit(main())
