# The notch panel, the cards over the bar, the widgets, the search in Settings, and the calculator that cannot save.
import difflib, math, struct, wave
from world import *

# --- the notch panel
def isopen(rows=None): return bool(saw("Open as a window", rows))
def hover(): move((700, 300), 6); move((960, 14)); return wait(isopen, 2.5)
def leave_(): move((330, 760)); return wait(lambda: not isopen(), 3)
PANEL = (540, 0, 840, 260)
TABS = (("Widgets", r"cpu|(?<!\d)%d(?!\d)" % datetime.date.today().day), ("Now", "claudecode|microphone"), ("Calendar", "%s" % datetime.date.today().strftime("%b").lower()), ("Shelf", "airdrop|archive"), ("Clipboard", "clipboardhistory|recent"), ("Timer", "starttimer"))
def notch():
    section("the notch panel, each of its tabs"); dock(); write([dict(id="n1", kind="date", size="compact"), dict(id="n2", kind="cpu", size="medium"), dict(id="n3", kind="daysLeft", size="medium")], SUP + "/notch.json"); quit(); start(); before = []; print("   another program has the keyboard:", other())
    for k, (name, want) in enumerate(TABS):
        with Case("the panel, " + name) as c:
            c.there(leave_() or restart() and leave_(), "the panel is closed"); f0 = snap(PANEL, "panel-closed"); c.there(hover(), "it opens under the pointer"); key = lambda: tab(name)
            b = key(); c.there(b, "its tab %s" % name); click(mid(b)); w = wait(lambda: (key() or dict(w=0))["w"] > 48, 2); c.took(w, "the tab is the open one, its name stands beside its symbol"); nap(0.7); f1 = snap(PANEL, "panel-" + name); o = ocr(f1); print("      reads:", o[:300])
            c.right(re.search(want, letters(o)), "it shows what belongs there"); d = differ(f0, f1); c.right(d > 10, "the panel is on the display: %.0f %% other" % d); same = [n for n, f in before if differ(f, f1, [10, 50, 820, 130]) < 0.5]; c.right(not same, "and is another one than the ones before: %s" % (same or "yes")); before.append((name, f1))
            if k % 2: puppet("key", "esc"); how = "Escape"
            else: move((330, 760)); how = "the pointer leaves"
            c.right(wait(lambda: not isopen(), 3), "it closes: %s" % how); move((330, 760)); nap(0.8); f2 = snap(PANEL, "panel-closed-again"); d = differ(f0, f2, [0, 40, 840, 220]); c.right(0 <= d < 1, "nothing of it is left: %.1f %% other" % d); drop(f0); (0 <= d < 1) and drop(f2)
    with Case("the panel by its key") as c: c.there(leave_(), "it is closed"); puppet("key", "ctrl+opt+n"); c.took(wait(isopen, 2.5), "ctrl+opt+N opens it"); puppet("key", "esc"); c.right(wait(lambda: not isopen(), 2.5), "Escape closes it"); move((330, 760))
    nosheets()
def tab(name): return next((r for r in tree() if r["role"] == "AXButton" and says(r) == name and r["y"] < 60 and 540 < r["x"] < 1380), None)
def got(n, key=" KEY "): return [l for l in lines()[n:] if key in l]
def other():
    """Another program is in front and has the keyboard, as it does most of the time. A letter shows it."""
    if not running("Sheets"): sheets("Sheets:1300,500,420,300")
    click((1500, 640)); n = len(lines()); tk("type", "x", 0.02); return bool(wait(lambda: got(n), 2))
def own():
    """Settings was open and has just been closed: Perch itself is still in front, without a window."""
    sh("open", "-a", "/Applications/Perch.app"); a = wait(sett, 5); nap(0.8); tk("closewin", pid(), "Perch Settings"); b = wait(lambda: not sett(), 3); nap(0.8); n = len(lines()); tk("type", "x", 0.02); nap(0.5); print("      a letter typed now goes to", "the other program" if got(n) else "nobody, so Perch has the keyboard"); return bool(a and b)
def escape():
    section("Escape in the panel, opened by the pointer"); dock(); quit(); start(); sheets("Sheets:1300,500,420,300")
    for what, front, words, press in (("another program in front", other, "another program has the keyboard", False), ("another program in front, after a press on a tab", other, "another program has the keyboard", True), ("right after Settings was closed, after a press on a tab", own, "Settings was open and is closed", True)):
        with Case("Escape closes the panel: " + what) as c:
            c.there(leave_(), "the panel is closed"); c.there(front(), words); ok = []
            for name in ("Timer", "Shelf", "Now"):
                c.there(hover(), "it opens under the pointer")
                if press: b = tab(name); c.there(b, "its tab " + name); click(mid(b)); c.there(wait(lambda: (tab(name) or dict(w=0))["w"] > 48, 2), "the tab is the open one"); nap(0.4)
                c.there(isopen(), "it is open"); n = len(lines()); puppet("key", "esc"); ok.append(bool(wait(lambda: not isopen(), 2.5))); print("      Escape: %s; the other program got %s" % ("it closes" if ok[-1] else "it STAYS", got(n, " KEY 53") or "nothing")); ok[-1] or shot("escape-stays"); leave_(); nap(0.3)
            c.took(len(ok) == 3, "Escape, 3 times"); c.right(all(ok), "it closes: %s" % marks(ok))
    nosheets()

# --- the cards over the bar
CARDS = ("dotClock:m,date:m,weather:m,timeConverter:m,cpu:m,ram:c,network:c,disk:c,events:m,digitalClock:c,monthGrid:c,daysLeft:c,topCPU:m,activeApps:c")
def row(spec): return [T(k.split(":")[0], dict(c="compact", m="medium", w="wide")[k.split(":")[1]]) for k in spec.split(",")]
def cardwords():
    w = card(); return [(says(r), r) for r in inside(w, tree()) if says(r) and r["role"] not in ("AXGroup", "AXScrollArea")] if w else []
def over(kinds, name):
    """Rests on a tile until its card is there. Gives the place of the tile."""
    x, y, w, h = places(kinds)[[t["kind"] for t in kinds].index(name)]; at = (x + w // 2, y + h // 2); move((960, 420), 4); wait(lambda: not card(), 2.5); nap(0.6); move(at, 6); wait(card, 2.5); return at
def cards():
    section("the cards"); prep(); dock(); put("weatherCity", "-string", "Zürich"); put("world.cities", "-string", "Europe/Oslo|Oslo|59.92|10.75,Europe/London|London|51.50|-0.12,Asia/Tokyo|Tokyo|35.69|139.75")
    t = row(CARDS); lay(layout(space(*t))); sheets("Behind:0,500,1900,560"); behind = lambda n: [l for l in lines()[n:] if " DOWN " in l]
    # what must be read on the card of each
    for kind, want in (("dotClock", "oslo.*london|addcity"), ("date", datetime.date.today().strftime("%b").lower()), ("weather", "z.?rich|weather|humidity"), ("timeConverter", "oslo|london|tokyo"), ("cpu", "memory.*disk|cpu")):
        with Case("the card of " + kind) as c:
            move((960, 420), 4); c.there(wait(lambda: not card(), 2.5) and running("Sheets"), "no card is open, a window of another program lies behind"); nap(0.6); f0 = snap((0, 620, 1920, 460), "card-none"); at = over(t, kind); c.took(True, "the pointer rests at %s" % (at,)); c.right(card(), "the card opens"); nap(1.2); f1 = snap((0, 620, 1920, 460), "card-" + kind); ws = cardwords(); print("      words:", " | ".join(w for w, _ in ws)[:260])
            r = [max(0, at[0] - 190), 90, 380, 260]; d = differ(f0, f1, r); o = ocr(f1, *r); c.right(d > 10, "it is on the display: %.0f %% other" % d); c.right(re.search(want, letters(" ".join(w for w, _ in ws)) + letters(o)), "with what belongs there: %s" % o[:120])
            if kind == "date":
                month = lambda: [w for w, _ in cardwords() if re.fullmatch("JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC", w)]; a = month(); b = next((q for w, q in ws if w == "The month after"), None); n = len(lines()); c.there(a and b, "the month %s and its arrow" % a); click(mid(b)); e = wait(lambda: (month() or a) != a and month(), 2); snap((0, 620, 1920, 460), "card-date-next"); c.right(e, "the arrow goes from %s to %s" % (a, e or month())); c.right(not behind(n), "and the window behind gets nothing of the press")
            move((960, 420), 4); c.right(wait(lambda: not card(), 3), "it goes with the pointer"); nap(0.7); f2 = snap((0, 620, 1920, 460), "card-gone"); d = differ(f0, f2, [0, 0, 1920, 370]); c.right(0 <= d < 1, "and leaves nothing: %.1f %% other" % d); (0 <= d < 1) and drop(f2); drop(f0)
    nosheets()
def music():
    section("the music card"); f = "/tmp/Test Tone.wav"; w = wave.open(f, "w"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(8000); w.writeframes(b"".join(struct.pack("<h", int(3000 * math.sin(i / 6))) for i in range(8000 * 240))); w.close(); dock()
    t = row("music:m,music:w,dotClock:m,date:m,cpu:m,weather:m,activeApps:c"); lay(layout(space(*t))); sh("open", "-a", "Music"); nap(6); puppet("clickon", "Start Listening", env=dict(AXAPP="Music")); nap(3); sh("open", "-a", "Music", f); nap(5)
    with Case("the music card plays and pauses") as c:
        c.there(running("Music"), "Music runs"); at = over(t, "music"); c.there(card(), "the card is open at %s" % (at,)); nap(0.8); state = lambda: next(((w.split()[0], q) for w, q in cardwords() if re.match("(Play|Pause)( |$)", w) and q["role"] == "AXButton"), ("", None)); s, b = state(); c.there(b, "its button says %s" % s); snap((0, 620, 1920, 460), "music-0"); print("      words:", " | ".join(w for w, _ in cardwords())[:200]); went = [s]
        for k in range(4): click(mid(b)); wait(lambda: state()[0] not in ("", went[-1]), 2.5); went.append(state()[0]); nap(0.5)
        c.took(card(), "four presses, the card is still open"); c.right(all(x and x != y for x, y in zip(went[1:], went)), "each press turns it: %s" % ", ".join(went)); snap((0, 620, 1920, 460), "music-4"); move((960, 420), 4); c.right(wait(lambda: not card(), 3), "it goes with the pointer")
    sh("pkill", "-x", "Music")

# --- the numbers of the Spaces, with a clock at that end of the bar
def end(kinds): x, y, w, h = places(kinds)[0]; return x - 8, y + h // 2          # the bar left of its first tile
def numbers():
    section("the numbers of the Spaces beside a clock"); prep(); dock(); t = row("dotClock:m,date:m,activeApps:c") + [app("Notes")]; u = row("dotClock:m,date:m,activeApps:c") + [app("Chess")]; lay(layout(space(*t), space(*u))); sheets(APP); cur = lambda: (read() or {}).get("current")
    for what, way in (("from the end of the bar", lambda n: (move(end(t)), nap(0.7))), ("across the clock", lambda n: (move((places(t)[-1][0] + 26, end(t)[1])), nap(0.5), tk("glide", n[0], n[1], 0.45)))):
        with Case("a press on the number of a Space, " + what) as c:
            move(end(t)); nap(0.8); n = [button("Space %d" % k) for k in (1, 2)]; c.there(all(n) and cur() in (0, 1), "the numbers at %s, Space %s is shown" % (n, (cur() or 0) + 1)); ok = []
            for k in range(6):
                move((960, 420), 6); wait(lambda: not card(), 2.5); nap(0.5); to = 1 - cur(); way(n[to]); click(n[to]); w = wait(lambda: cur() == to, 1.5); ok.append(bool(w)); w or print("   press %d: Space %d is still shown, a card is %s" % (k + 1, cur() + 1, "open" if card() else "not open")); w or shot("number-pressed-%d" % (k + 1))
            c.took(len(ok) == 6, "6 presses"); c.right(all(ok), "the other Space comes each time: %s" % marks(ok))
    nosheets()

# --- the widgets: each kind there is, over three Spaces
def widgets():
    section("the widgets"); prep(); dock(); put("shelf", "-array", S + "/Trip/map.txt")
    bars = [row("dotClock:m,digitalClock:m,numeralClock:c,timeConverter:m,date:m,monthGrid:m,daysLeft:m,daylight:m,events:m,activeApps:c"), row("monitor:w,cpu:m,ram:m,network:m,disk:m,battery:m,topMemory:m,topCPU:m,toggles:m,screenTime:m,activeApps:c"), row("music:w,pomodoro:m,focus:m,sounds:m,tally:m,listening:m,weather:m") + [T("link", path="https://example.com"), T("downloads"), T("shelf"), T("shortcuts"), T("folder", path=S + "/F19"), T("activeApps"), T("trash")]]
    lay(layout(*[space(*b) for b in bars])); sheets(APP); nap(2)
    for k, b in enumerate(bars):
        with Case("the widgets of Space %d" % (k + 1)) as c:
            c.there(shown() and len((read() or {}).get("spaces", [])) == 3, "a dock with three Spaces")
            if k:
                for n in range(3):
                    if (read() or {}).get("current") == k: break
                    move((960, 420), 6); wait(lambda: not card(), 2.5); q = end(bars[(read() or {}).get("current") or 0]); move(q); nap(0.8); no = button("Space %d" % (k + 1)); c.there(no, "its number at %s" % (no,)); n and note("the press on the number %d did nothing, a card was %s; once more" % (k + 1, covered)); click(no); wait(lambda: (read() or {}).get("current") == k, 2); covered = "open" if card() else "not open"
            c.took(wait(lambda: (read() or {}).get("current") == k, 3) and len(look()[k]) == len(b), "it is shown, with %d widgets" % len(b)); move((900, 400)); nap(2.5); f = shot("widgets-%d" % (k + 1)); snap((0, 960, 1920, 120), "widgets-bar-%d" % (k + 1)); at = places(b); d = drawn(f, *[(x + 6, y + 6, w - 12, h - 12) for x, y, w, h in at]); print("      in each: %s" % ", ".join("%s %.0f %%" % (t["kind"], v) for t, v in zip(b, d)))
            c.right(len(d) == len(b) and all(v > 1.5 for v in d), "something is drawn in each: nothing in %s" % ([t["kind"] for t, v in zip(b, d) if v <= 1.5] or "none of them")); out = drawn(f, (at[0][0] - 60, 1040, 40, 30), (at[-1][0] + at[-1][2] + 22, 1040, 40, 30)); c.right(out and max(out) < 1, "and the bar ends where its last widget does: %s" % out); print("      reads:", ocr(f, 200, 990, 1520, 88)[:300])
    nosheets()

# --- the search in Settings
def hits(rows=None):
    rows = sett() if rows is None else rows
    if not rows: return []
    w = rows[0]; return sorted((r for r in rows if r["role"] == "AXButton" and 150 < r["w"] < 240 and r["x"] + r["w"] < w["x"] + 245 and r["y"] > w["y"] + 80 and r["y"] + r["h"] <= w["y"] + w["h"]), key=lambda r: r["y"])
def heading(rows=None):
    rows = sett() if rows is None else rows; h = sorted((r for r in rows if r["role"] == "AXHeading" and r["x"] > rows[0]["x"] + 230), key=lambda r: r["y"]); return says(h[0]) if h else ""
def typed(rows=None): r = [r for r in (sett() if rows is None else rows) if r["role"] == "AXTextField" and "Search settings" in (r["desc"], r["title"], r["help"])]; return r[0]["value"] if r else None
def still():
    """The list once it no longer changes."""
    last = None
    for _ in range(12):
        rows = sett(); now = ([says(r) for r in hits(rows)], typed(rows))
        if now == last: break
        last = now; nap(0.35)
    return last or ([], None)
def search():
    section("the search in Settings"); quit(); start(); nosheets(); sh("open", "-a", "/Applications/Perch.app"); wait(sett, 6); nap(1); shot("settings"); side = [says(r) for r in hits()]
    def ask(word, gap): puppet("key", "cmd+f"); nap(0.25); puppet("key", "cmd+a", "delete"); nap(0.5); tk("type", word, gap); return still()
    with Case("typed fast and typed slowly give the same hits") as c:
        c.there(sett() and len(side) > 8, "Settings is open, %d panes in view" % len(side)); fast, slow, bad = {}, {}, []
        for w in ("window", "screenshot", "dock", "color", "clipboard"): fast[w] = ask(w, 0.02); w == "window" and shot("search-fast"); slow[w] = ask(w, 0.18); print("   %s: %d hits, first %s; slowly %d" % (w, len(fast[w][0]), fast[w][0][:2], len(slow[w][0])))
        c.took(all(v[1] == w for w, v in fast.items()), "the field holds every letter: %s" % [v[1] for v in fast.values()]); c.right(all(v[0] and v[0] != side for v in fast.values()), "each word has hits: %s" % [len(v[0]) for v in fast.values()]); bad = [w for w in fast if fast[w] != slow[w]]; c.right(not bad, "the same ones as when typed slowly: %s" % (bad or "all")); shot("search-slow")
    with Case("a click on a hit opens its pane") as c:
        c.there(sett(), "Settings is open"); ok = []
        for w, k in (("window", 2), ("dock", 1), ("sound", 3), ("calendar", 0), ("keyboard", 2)):
            ask(w, 0.03); rows = sett(); h, was = hits(rows), heading(rows); pick = [r for r in h[k:] + h[:k] if says(r).rpartition(", in ")[2] != was]; c.there(pick, "%d hits for %s, %s is open" % (len(h), w, was)); r = pick[0]; to = says(r).rpartition(", in ")[2]
            click(mid(r)); g = wait(lambda: heading() == to, 3); after = sett(); print("   %s: a click on [%s] opens [%s], the field holds [%s], %d hits" % (w, says(r), heading(after), typed(after), len(hits(after)))); ok.append(bool(g) and typed(after) == w and bool(hits(after))); (not g or w == "window") and shot("search-hit-" + w)
        c.took(len(ok) == 5, "five hits were clicked"); c.right(all(ok), "each opens the pane it names, and the list stays: %s" % marks(ok))
    with Case("Return at once after the last letter") as c:
        puppet("key", "cmd+f"); nap(0.25); puppet("key", "cmd+a", "delete"); nap(0.4); was = heading(); c.there(was and was != "Dictation", "%s is open" % was); tk("type", "dictation", 0.02); puppet("key", "return"); nap(0.4); c.took(typed() == "dictation", "it is typed"); c.right(wait(lambda: heading() == "Dictation", 3), "it opens %s" % heading())
    with Case("a word that is nowhere, and Escape") as c:
        l, t = ask("zzzz", 0.03); c.there(t == "zzzz", "it is typed"); c.right(not l and saw("No results", sett()), "No results is said"); shot("search-none"); puppet("key", "esc"); nap(0.4); c.took(typed() == "", "Escape empties the field"); tk("type", "sound", 0.03); l, t = still(); c.right(t == "sound" and l, "and the next word goes there: %s, %d hits" % (t, len(l)))
    tk("closewin", pid(), "Perch Settings"); nap(0.5)

# --- the calculator that cannot save, in its small form
TEXT = "Not saved. Perch cannot write your sheets to the disk and keeps trying."
def calcwin(): return next(((w["x"], w["y"], w["w"], w["h"]) for w in wins() if w["name"].startswith("Calculator")), None)
def says_all(want, got):
    """The words are whole in the picture. A letter or two may be misread."""
    a, b = letters(want), letters(got); return a in b or sum(m.size for m in difflib.SequenceMatcher(None, b, a, False).get_matching_blocks() if m.size > 3) >= 0.93 * len(a)
def calc():
    section("the calculator that cannot save, small"); d = SUP + "/tally"; quit(); shutil.rmtree(d, ignore_errors=True); put("tools.tallyKey", "-bool", "true"); start(); said = lambda: bool(saw(TEXT)); f = d + "/sheets.json"; has = lambda t: t in (data(f) or b"").decode(errors="replace")
    for _ in range(3):
        if wait(calcwin, 1.5): break
        puppet("key", "ctrl+opt+cmd+k")
    puppet("key", "cmd+n"); nap(0.5); puppet("type", "Rent 100"); wait(lambda: has("Rent 100"), 5); full = calcwin(); print("  ", puppet("axpress", "Open as Scratchpad", "--exact", "--role", "AXButton")[-60:]); wait(lambda: calcwin() and calcwin() != full, 3); nap(0.6)
    try:
        for n, size in enumerate(("as it opens", "as small as it gets")):
            with Case("the small calculator cannot save, %s" % size) as c:
                w = calcwin(); c.there(full and w and w[2] < full[2] and has("Rent 100"), "the small form at %s, the sheet is saved" % (w,))
                if n: puppet("drag", w[0] + w[2] - 2, w[1] + w[3] - 2, w[0] + 90, w[1] + 90, 0.8); nap(0.8); w = calcwin(); c.there(w[2:] == (280, 200), "drawn in to %s" % (w,))
                c.there(not said(), "no line yet"); os.chmod(d, 0o500); line = "%d + 2" % (n + 2); puppet("key", "cmd+down"); puppet("type", "\n" + line); t = time.time(); c.took(wait(said, 14), "it says so, %.0f s after the last letter" % (time.time() - t)); nap(1); c.right(calcwin() == w, "the window keeps its size: %s" % (calcwin(),)); p = snap(w, "calc-%d" % (n + 1)); o = ocr(p); c.right(says_all(TEXT, o), "the words are whole: %s" % o[:200]); c.right(not has(line), "the new line is not on the disk yet")
                os.chmod(d, 0o700); c.right(wait(lambda: not said(), 16), "the words go once it can save"); c.right(wait(lambda: has(line), 6), "and the new line is saved: %s" % line); nap(0.6); c.right(calcwin() == w, "with the same size: %s" % (calcwin(),)); snap(w, "calc-%d-after" % (n + 1))
    finally: os.path.isdir(d) and os.chmod(d, 0o700)
    puppet("key", "cmd+w"); nap(0.5)
