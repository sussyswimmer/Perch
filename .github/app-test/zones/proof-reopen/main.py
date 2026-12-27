# Temporary: closes Finder's windows in every way and looks whether ⇧⌘T brings back the right ones.
# A try counts only when the window was there and did close; anything else is VOID.
import os, re, shutil, sys, time, traceback
if os.environ.get("FAKE"): from fake import M
else: from mac import Mac; M = Mac()
T = os.path.realpath(os.path.expanduser("~")) + "/ReopenTest"
RES, DEADLINE = [], time.time() + float(os.environ.get("BUDGET", "1300"))
class Void(Exception): pass
def short(p): return p.replace(T, "~T")
def shown(ws): return ", ".join("#%s %s%s" % (w["id"], short(w["path"]) if w["path"] != "?" else "“" + w["name"] + "”", " (Dock)" if w["dock"] else "") for w in ws) or "none"
def note(s): print("NOTE " + s)
def step(s): print("   %s %s" % (time.strftime("%T"), s))
def folders():
    shutil.rmtree(T, ignore_errors=True)
    for n in ("one", "two", "three", "four", "five", 'odd "q" \n name'): os.makedirs(T + "/" + n + "/deep"); open(T + "/" + n + "/file.txt", "w").write(n)
def case(name):
    def wrap(f):
        def run():
            if time.time() > DEADLINE: RES.append(("VOID", name, "no time left")); return
            print("\n-- %s (%s)" % (name, time.strftime("%T"))); J = Judge()
            try: f(J)
            except Void as e: J.void = str(e)
            except Exception as e: J.void = "the test itself broke: %r at %s" % (e, traceback.extract_tb(e.__traceback__)[-1].lineno); traceback.print_exc(file=sys.stdout)
            bad = [w for ok, w in J.said if not ok]
            v = "FAIL" if bad else "VOID" if J.void or not J.said else "PASS"
            why = "; ".join(bad) if bad else J.void or "; ".join(w for _, w in J.said) or "nothing was judged"
            RES.append((v, name, why)); print("%s %s: %s" % (v, name, why))
            if v != "PASS": M.shot("at-" + re.sub(r"\W+", "-", name)[:40])
        run.name = name; CASES.append(run); return run
    return wrap
CASES = []
class Judge:
    def __init__(self): self.said, self.void = [], None
    def right(self, ok, what): self.said.append((bool(ok), what)); step(("right: " if ok else "WRONG: ") + what)
def fresh(*names, on=True):
    """Perch new, with no window of Finder's behind it, so its list is empty; then these folders in windows of their own."""
    M.stop(); M.closeall()
    if M.windows(): raise Void("Finder keeps windows: " + shown(M.windows()))
    M.put("finder.reopenTab", on)
    if not M.start(): raise Void("Perch did not start")
    place(*names)
def place(*names):
    for i, n in enumerate(names): M.open(T + "/" + n, 300 + 120 * i, 120 + 90 * i)
    there(*names)
def there(*names):
    got = [w["path"] for w in M.windows()]
    if sorted(got) != sorted(T + "/" + n for n in names): raise Void("not the windows that were meant: " + shown(M.windows()))
    step("open: " + shown(M.windows()))
def closes(what, act, *names, count=None):
    """Does it, and makes sure that just these windows are gone. The names are what the windows showed."""
    before = M.windows(); act()
    want = len(names) if count is None else count
    for _ in range(12):
        after = M.windows(); ids = {w["id"] for w in after}; gone = [w for w in before if w["id"] not in ids]
        if len(gone) >= want: break
        M.nap(0.25)
    if names and sorted(w["path"] for w in gone) != sorted(T + "/" + n for n in names) or len(gone) != want: raise Void("%s closed %s" % (what, shown(gone)))
    step("%s closed %s" % (what, shown(gone))); return gone
def back(J, what, want, wait=5.0, settle=1.2, name=None):
    """⇧⌘T, with Finder in front, has to open one window that shows this folder (or has this name), in front."""
    if settle: M.nap(settle)
    if M.front() != "Finder": raise Void("Finder is not in front, but " + M.front())
    before = {w["id"] for w in M.windows()}; M.key("cmd+shift+t"); end = time.time() + (0 if M.fake else wait); new = []
    while True:
        ws = M.windows(); new = [w for w in ws if w["id"] not in before]
        if new and (new[0]["name"] == name if name else new[0]["path"] != "?") or time.time() > end: break
        M.nap(0.25)
    said = M.notice() if not new else []
    M.nap(0.4); ws = M.windows(); new = [w for w in ws if w["id"] not in before]
    ok = len(new) == 1 and ws[0]["id"] == new[0]["id"] and (new[0]["name"] == name if name else new[0]["path"] == want)
    J.right(ok, "%s: ⇧⌘T opened %s%s" % (what, shown(new), "" if ok else ", wanted %s; the notch said %s" % (name or short(want), said))); return ok
def nothing(J, what, says="No closed window to reopen"):
    """⇧⌘T has to open nothing and to say so."""
    M.nap(1.2)
    if M.front() != "Finder": raise Void("Finder is not in front, but " + M.front())
    before = {w["id"] for w in M.windows()}; M.key("cmd+shift+t"); said = []
    for _ in range(8):
        said = M.notice()
        if said: break
        M.nap(0.25)
    M.shot("nothing-" + re.sub(r"\W+", "-", what)[:30]); M.nap(1.5)
    new = [w for w in M.windows() if w["id"] not in before]
    J.right(not new and says in said, "%s: ⇧⌘T opened %s and said %s" % (what, shown(new), said)); M.nap(2.5)
key = lambda *k: lambda: M.key(*k)

@case("control: with the option off ⇧⌘T opens no window")
def _(J):
    fresh("one", "two", on=False); closes("⌘W", key("cmd+w"), "two"); M.nap(1.2); n = len(M.windows()); M.key("cmd+shift+t"); M.nap(3)
    J.right(len(M.windows()) == n and not M.notice(), "windows before and after: %d, %d, notice %s" % (n, len(M.windows()), M.notice())); M.key("cmd+shift+t")
@case("⌘W, one of two windows, then the last one")
def _(J):
    fresh("one", "two"); closes("⌘W", key("cmd+w"), "two"); back(J, "one of two", T + "/two")
    M.closeall(); place("three"); closes("⌘W", key("cmd+w"), "three"); back(J, "the last one", T + "/three"); M.shot("last-one-back")
@case("the red button, of the window in front and of one behind")
def _(J):
    fresh("one", "two"); closes("the red button", lambda: M.red(420, 210), "two"); back(J, "in front", T + "/two")
    M.closeall(); M.open(T + "/one", 200, 120); M.open(T + "/four", 1000, 500); there("one", "four"); closes("the red button behind", lambda: M.red(200, 120), "one"); back(J, "behind", T + "/one")
@case("⇧⌘T right after ⌘W")
def _(J):
    fresh("one", "two"); M.nap(1); n = len(M.windows()); before = {w["id"]: w for w in M.windows()}; M.key("cmd+w"); M.nap(0.2); M.key("cmd+shift+t"); M.nap(3); ws = M.windows(); new = [w for w in ws if w["id"] not in before]; gone = [w for i, w in before.items() if i not in {x["id"] for x in ws}]
    if [w["path"] for w in gone] != [T + "/two"]: raise Void("⌘W closed " + shown(gone))
    J.right([w["path"] for w in new] == [T + "/two"], "both keys at once: closed %s, opened %s" % (shown(gone), shown(new)))
@case("three in a row, each after the other")
def _(J):
    fresh("one", "two", "three"); closes("⌘W", key("cmd+w"), "three"); M.nap(1); closes("the red button", lambda: M.red(300, 120), "one"); M.nap(1); closes("⌘W", key("cmd+w"), "two")
    for n in ("two", "one", "three"): back(J, "next", T + "/" + n)
    M.shot("three-back"); nothing(J, "the list is empty")
@case("closed behind another one, then the one in front, and the other way round")
def _(J):
    fresh("one", "two"); closes("the red button behind", lambda: M.red(300, 120), "one"); M.nap(1); closes("⌘W", key("cmd+w"), "two"); back(J, "the last one", T + "/two"); back(J, "the one before", T + "/one")
    M.closeall(); place("three", "four", "five"); closes("a script", lambda: M.shut(T + "/three"), "three"); M.nap(1); closes("a script", lambda: M.shut(T + "/four"), "four"); M.nap(1); closes("⌘W", key("cmd+w"), "five")
    for n in ("five", "four", "three"): back(J, "next", T + "/" + n)
@case("three at once: ⌘W ⌘W ⌘W, and close all")
def _(J):
    fresh("one", "two", "three"); closes("⌘W ⌘W ⌘W", key("cmd+w", "cmd+w", "cmd+w"), "one", "two", "three")
    for n in ("one", "two", "three"): back(J, "next", T + "/" + n)
    there("one", "two", "three"); closes("⌥⌘W", key("cmd+opt+w"), "one", "two", "three"); got = []
    for _ in range(3):
        old = {w["id"] for w in M.windows()}; M.nap(1); M.key("cmd+shift+t"); M.nap(2.2); got += [short(w["path"]) for w in M.windows() if w["id"] not in old]
    J.right(sorted(got) == ["~T/one", "~T/three", "~T/two"], "after ⌥⌘W: " + ", ".join(got))
@case("a window that went to another folder")
def _(J):
    fresh("one"); M.go(T + "/two"); there("two"); closes("⌘W", key("cmd+w"), "two"); back(J, "where it was last", T + "/two"); nothing(J, "and only once")
@case("a folder with quotes and a line break in its name")
def _(J):
    n = 'odd "q" \n name'; fresh("one", n); closes("⌘W", key("cmd+w"), n); back(J, "it", T + "/" + n)
@case("a folder with another name, a moved one, a deleted one")
def _(J):
    fresh("one", "five"); closes("⌘W", key("cmd+w"), "five"); M.nap(1); M.rename(T + "/five", T + "/fifth"); back(J, "with another name", T + "/fifth")
    closes("⌘W", key("cmd+w"), "fifth"); M.nap(1); M.rename(T + "/fifth", T + "/one/deep/fifth"); back(J, "in another folder", T + "/one/deep/fifth")
    M.closeall(); place("two", "four"); closes("⌘W", key("cmd+w"), "four"); M.nap(1); closes("⌘W", key("cmd+w"), "two"); M.nap(1); M.rename(T + "/two", os.path.expanduser("~/.Trash/two")); back(J, "the last one is in the Trash, the one before", T + "/four")
    shutil.rmtree(os.path.expanduser("~/.Trash/two"))
@case("only a deleted folder")
def _(J):
    fresh("three"); closes("⌘W", key("cmd+w"), "three"); M.nap(1); shutil.rmtree(T + "/three"); nothing(J, "the folder is gone")
def own(J, name, keys):
    M.closeall(); M.key(keys); M.nap(3); w = M.windows()
    if len(w) != 1 or w[0]["path"] != "?": raise Void("%s: not a window without a folder: %s" % (keys, shown(w)))
    n = w[0]["name"]; step("open: " + shown(w)); closes("⌘W", key("cmd+w"), count=1); back(J, name, None, name=n, wait=7); M.shot("own-" + name)
@case("Recents")
def _(J): fresh(); M.finder(); own(J, "Recents", "cmd+shift+f")
@case("AirDrop")
def _(J): fresh(); M.finder(); own(J, "AirDrop", "cmd+shift+r")
@case("iCloud Drive")
def _(J): fresh(); M.finder(); own(J, "iCloud-Drive", "cmd+shift+i")
@case("Computer")
def _(J): fresh(); M.finder(); own(J, "Computer", "cmd+shift+c")
@case("Network")
def _(J): fresh(); M.finder(); own(J, "Network", "cmd+shift+k")
@case("a folder window that then shows Recents")
def _(J): fresh("one"); M.key("cmd+shift+f"); M.nap(3); w = M.windows(); step("open: " + shown(w)); n = w[0]["name"]; closes("⌘W", key("cmd+w"), count=1); back(J, "Recents again", None, name=n, wait=7)
@case("a search in a window")
def _(J):
    fresh("one"); M.key("cmd+f"); M.nap(1.5); M.type("file"); M.nap(2.5); w = M.windows()
    if len(w) != 1 or w[0]["path"] != "?": raise Void("no search: " + shown(w))
    step("open: " + shown(w)); M.key("tab"); M.nap(0.5); closes("⌘W", key("cmd+w"), count=1); back(J, "the folder the search began in", T + "/one"); nothing(J, "and nothing more")
@case("closed while another app is in front")
def _(J):
    fresh("one", "two"); M.bring("Calculator")
    if M.front() != "Calculator": raise Void("in front: " + M.front())
    closes("⌘ and the red button", lambda: M.red(300, 120, "cmd"), "one"); f = M.front(); M.nap(1); M.finder()
    if f != "Calculator": raise Void("the click brought %s forward" % f)
    back(J, "with Calculator in front", T + "/one"); M.end("Calculator")
@case("tabs")
def _(J):
    fresh("one"); M.key("cmd+t"); M.nap(1.5); M.go(T + "/two"); M.key("cmd+t"); M.nap(1.5); M.go(T + "/three"); there("one", "two", "three"); M.shot("tabs"); M.key("ctrl+shift+tab"); M.nap(1.5); there("one", "two", "three"); f = M.windows()[0]["path"]
    if f != T + "/two": raise Void("the tab in front is " + short(f))
    nothing(J, "another tab in front is no closed window"); closes("⌘W on a tab", key("cmd+w"), "two"); back(J, "a tab", T + "/two"); M.shot("tab-back")
    closes("⌘W", key("cmd+w"), "two"); M.nap(1); closes("⇧⌘W on the tabs", key("cmd+shift+w"), "one", "three"); got = []
    for _ in range(3):
        old = {w["id"] for w in M.windows()}; M.nap(1); M.key("cmd+shift+t"); M.nap(2.2); got += [short(w["path"]) for w in M.windows() if w["id"] not in old]
    J.right(sorted(got) == ["~T/one", "~T/three", "~T/two"] and got[2] == "~T/two", "the tabs and the one before: " + ", ".join(got))
@case("a window in the Dock is not a closed one")
def _(J):
    fresh("one", "two"); M.key("cmd+m"); M.nap(2); w = M.windows()
    if len(w) != 2 or not M.docked(): raise Void("nothing in the Dock: " + shown(w))
    step("open: " + shown(w)); nothing(J, "one is in the Dock"); M.closeall()
@case("Finder starts again in between")
def _(J):
    fresh("one", "two", "three"); closes("⌘W", key("cmd+w"), "three"); M.nap(1); old = M.pids(); ids = {w["id"] for w in M.windows()}; M.again(); new = M.pids(); w = M.windows(); M.finder()
    if not new or new == old: raise Void("Finder %s, then %s" % (old, new))
    step("Finder %s, then %s, open: %s" % (old, new, shown(w)))
    if ids & {x["id"] for x in w}: note("the windows kept their numbers")
    back(J, "closed before", T + "/three"); nothing(J, "the windows of the old Finder were not closed")
    M.closeall(); place("four", "five"); closes("⌘W", key("cmd+w"), "five"); back(J, "closed after", T + "/five")
@case("Perch opens while windows are open")
def _(J):
    M.stop(); M.closeall(); place("one", "two"); M.put("finder.reopenTab", True)
    if not M.start(): raise Void("Perch did not start")
    M.finder(); there("one", "two"); closes("⌘W", key("cmd+w"), "two"); back(J, "open before Perch", T + "/two"); closes("a script", lambda: M.shut(T + "/one"), "one"); back(J, "the other one", T + "/one")
@case("the option switched on in Settings while windows are open")
def _(J):
    fresh("one", "two", on=False); closes("⌘W", key("cmd+w"), "two")
    if not M.switch(): raise Void("the option did not go on")
    M.finder(); there("one"); nothing(J, "closed before the option was on"); M.open(T + "/three", 420, 210); closes("⌘W", key("cmd+w"), "three"); back(J, "opened after", T + "/three"); M.closeall(); M.nap(1); back(J, "the last closed of all", T + "/one")
@case("together with the option that fits columns")
def _(J):
    M.put("finder.fitColumns", True); M.put("finder.fitAuto", True); fresh("one", "two"); closes("⌘W", key("cmd+w"), "two"); back(J, "with it", T + "/two"); M.put("finder.fitColumns", False); M.put("finder.fitAuto", False)
@case("Finder may not be asked")
def _(J):
    M.stop()
    if M.allow(False) != "0": raise Void("the permission is still there")
    fresh("one", "two"); closes("⌘W", key("cmd+w"), "two"); nothing(J, "without Automation", "Could not ask Finder"); M.stop(); step("permission: " + M.allow(True))
want = sys.argv[1:]
for c in CASES:
    if want and not any(w in c.name for w in want): continue
    folders(); c()
def facts():
    """Not judged: the other windows without a folder, and what Perch's own script says about them."""
    print("\n-- facts (%s)" % time.strftime("%T")); src = open("src/Sources/Perch/FinderTweaks.swift").read(); at = src.index('static let script = """') + 23; script = src[at:src.index('"""', at)]
    apps = "/System/Library/CoreServices/Finder.app/Contents/Applications"; step("inside Finder: " + ", ".join(sorted(os.listdir(apps)) if os.path.isdir(apps) else ["no such folder"])); fresh(); M.finder()
    for name, keys in (("the Trash", None), ("two folders", "")):
        M.closeall(); M.nap(1)
        if keys: M.key(keys)
        elif keys is None: M.tell("open trash")
        else: M.open(T + "/one"); M.open(T + "/two")
        M.nap(3); step("%s: %s" % (name, shown(M.windows()))); step("  Perch's script says %r" % M.sh("osascript", "-e", script)); M.key("cmd+w"); M.nap(1.5); old = {w["id"] for w in M.windows()}
        M.key("cmd+shift+t"); M.nap(3); step("  ⇧⌘T opened " + shown([w for w in M.windows() if w["id"] not in old]))
if not M.fake and not want:
    folders()
    try: facts()
    except Exception as e: print("NOTE the facts broke: %r" % e)
M.stop(); M.closeall()
n = {k: sum(r[0] == k for r in RES) for k in ("PASS", "FAIL", "VOID")}
print("\n=== %d tries: %d PASS, %d FAIL, %d VOID" % (len(RES), n["PASS"], n["FAIL"], n["VOID"]))
for r in RES: print("  %s  %s%s" % (r[0], r[1], "" if r[0] == "PASS" else ": " + r[2][:400]))
sys.exit(1 if n["FAIL"] or n["VOID"] > 3 else 0)
