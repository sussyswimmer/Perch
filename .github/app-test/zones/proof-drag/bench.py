# Temporary: every way to start a drag, one after the other, onto four targets. Says for each what arrived.
from pt import *
B = S + "/Bench"; LOGS, LOGT = OUT + "/bench-source.log", OUT + "/bench-target.log"; CACHES = HOME + "/Library/Caches"
SHARED = ["now", "data", "named", "item", "itemdata", "place", "contents", "names", "address", "text", "rewrite", "rewritetext", "swap", "swaptext", "turl", "tproxy", "tdata", "tfile", "own"]
BEST = ["now", "own", "swap", "swaptext", "rewrite", "rewritetext"]
def lines(f):
    out = []
    try:
        for l in open(f, errors="replace"):
            try: out.append(json.loads(l))
            except ValueError: pass
    except OSError: pass
    return out
def copies():
    """The folders macOS made for drags: how many, and how much is in them."""
    d = [CACHES + "/" + n for n in (os.listdir(CACHES) if os.path.isdir(CACHES) else []) if n.startswith("com.apple.SwiftUI.Drag-")]
    return d, sum(os.path.getsize(os.path.join(r, f)) for x in d for r, _, fs in os.walk(x) for f in fs if not os.path.islink(os.path.join(r, f)))
def short(p): return "nothing" if not p else "THE COPY" if "SwiftUI.Drag-" in p else p.replace(HOME, "~")
def free(p="/"): s = os.statvfs(p); return s.f_bavail * s.f_frsize
def launch(cells):
    subprocess.Popen(["bin/bench", "target", LOGT]); subprocess.Popen(["bin/bench", "source", LOGS] + ["%s=%s" % c for c in cells])
    wait(lambda: len([l for l in lines(LOGS) if l["what"] == "place"]) >= 2 * len([c for c in cells if not c[0].startswith("pop")]) and any(l["what"] == "ready" for l in lines(LOGT)), 12); nap(0.8)
def places(): return {l["name"]: (l["x"], l["y"]) for l in lines(LOGS) if l["what"] == "place"}
def stop(): sh("pkill", "-x", "bench"); nap(0.5)
def one(v, path, *to, **k):
    """One drag of a cell along the stops: what both sides wrote down since, and what the pasteboard held."""
    at = places().get(v + "=" + base(path)); t = time.time()
    if not at: return None, []
    d = drag(at, to[-1], *to[:-1], secs=k.pop("secs", 0.25), **k); nap(0.35)
    return d, sorted([l for l in lines(LOGS) + lines(LOGT) if l["t"] >= t - 0.02 and l["what"] != "place"], key=lambda l: l["t"])
def first(ls, what, **k): return next((l for l in ls if l["what"] == what and all(l.get(a) == b for a, b in k.items())), None)
def bench():
    section("the ways to start a drag"); cells = [(v, "%s/%s.txt" % (B, v)) for v in SHARED]
    fresh(B, [v + ".txt" for v in SHARED] + ["popnow.txt", "popswap.txt"]); fresh(S + "/In", []); fresh(S + "/InOpt", [])
    plain = open(B + "/now.txt").read()
    # other things than a plain file
    os.makedirs(B + "/a folder/deep"); open(B + "/a folder/deep/x.txt", "w").write("x"); mk("Bundle", B); os.makedirs(B + "/doc.rtfd"); open(B + "/doc.rtfd/TXT.rtf", "w").write("{\\rtf1 hello}")
    os.symlink(B + "/now.txt", B + "/link.txt"); sh("osascript", "-e", 'tell application "Finder" to make new alias file at POSIX file "%s" to POSIX file "%s" with properties {name:"an alias"}' % (B, B + "/data.txt"), t=20)
    odd = [(v, B + "/" + n) for v in ("now", "swap") for n in ("a folder", "Bundle.app", "doc.rtfd", "link.txt", "an alias") if os.path.lexists(B + "/" + n)]
    img = "%s/Stick.dmg" % S; sh("hdiutil", "create", "-size", "900m", "-fs", "HFS+", "-volname", "Stick", "-ov", img, t=90); sh("hdiutil", "attach", img, t=40); big = []
    if os.path.ismount("/Volumes/Stick"): sh("dd", "if=/dev/urandom", "of=/Volumes/Stick/film.bin", "bs=1m", "count=700", t=90); big += [("now", "/Volumes/Stick/film.bin"), ("swap", "/Volumes/Stick/film.bin"), ("swaptext", "/Volumes/Stick/film.bin"), ("rewrite", "/Volumes/Stick/film.bin")]
    sh("dd", "if=/dev/urandom", "of=" + B + "/large.bin", "bs=1m", "count=1000", t=90); big += [("now", B + "/large.bin"), ("swap", B + "/large.bin")]
    stop(); launch(cells + odd + big + [("popnow", B + "/popnow.txt"), ("popswap", B + "/popswap.txt")]); at = places(); print("   %d cells are there of %d" % (len(at), len(cells + odd + big) + 1)); shot("bench")
    m = first(lines(LOGS), "methods"); print("   NSView can:", (m or {}).get("NSView")); print("   the hosting view has of its own:", (m or {}).get("hosting"))
    probe, same, second, other, away = (1155, 480), (930, 380), (1250, 160), (1355, 480), (700, 850)
    table = {}
    for v in SHARED:
        path = "%s/%s.txt" % (B, v); r = table.setdefault(v, {})
        d, ls = one(v, path, probe, same)
        if d is None: r["probe"] = "NO CELL"; continue
        p, w, l = first(ls, "probe"), first(ls, "begins"), first(ls, "landed", zone="same window")
        r["probe"] = short((p or {}).get("board", {}).get("urls", [None])[0] if (p or {}).get("board", {}).get("urls") else ""); r["mask"] = (p or {}).get("mask"); r["same window"] = short(l["path"]) if l else "no drop"
        print("\n   %s: %s" % (v, r))
        if w: print("      begins: view %s, source %s, writers %s, parts %s, copies %s" % (w["view"], w["source"], w["writers"], w["components"], w["copies"]))
        for x in ls:
            if x["what"] in ("asked", "registered", "filled", "written", "begun", "rewritten", "filled again", "never filled", "probe", "own ended", "gesture ended"):
                y = {k: q for k, q in x.items() if k not in ("t", "who", "what", "board", "by")}; print("      %+.3f %s %s" % (x["t"] - ls[0]["t"], x["what"], str(y)[:300]))
            if x["what"] == "written" and v in ("now", "turl"): [print("            ", q[:150]) for q in x["by"]]
            if x["what"] == "probe": print("      types", x["board"]["types"]); [print("         %s: %s" % (k, str(q)[:170])) for i in x["board"]["items"] for k, q in i.items()]; print("      promises %s, read in %s ms" % (x["board"]["promises"], x["board"]["ms"]))
        d, ls = one(v, path, other); l = first(ls, "landed", zone="other app"); r["other app"] = short(l["path"]) if l else "no drop"
        if v not in BEST: print("      other app: %s" % r["other app"]); continue
        d, ls = one(v, path, second); l = first(ls, "landed", zone="second window"); r["second window"] = short(l["path"]) if l else "no drop"
        click(at[v + "=" + v + ".txt"]); nap(0.25); r["a click after it"] = sum(1 for x in lines(LOGS) if x["what"] == "tap" and x.get("variant") == v)
        print("      other app: %s, second window: %s, clicks that count: %s" % (r["other app"], r["second window"], r["a click after it"]))
    # let go at once, within the same window and in the next one
    for v in BEST:
        for to, z in ((same, "same window"), (second, "second window")):
            a = at.get(v + "=" + v + ".txt"); t = time.time(); tk("flick", 0.12, *a, *to) if a else None; nap(0.3); l = first([x for x in lines(LOGS) if x["t"] >= t], "landed", zone=z); table[v]["quick, " + z] = short(l["path"]) if l else "no drop"
    # Finder
    for opt, box in ((0, "In"), (1, "InOpt")):
        finder(S + "/" + box, 1480, 60, 1900, 700)
        for v in BEST:
            f = "%s/%s.txt" % (B, v); os.path.exists(f) or open(f, "w").write(plain); at_ = at.get(v + "=" + v + ".txt")
            if not at_: continue
            r = drag(at_, (1760, 560), secs=0.3, env=dict(OPT="1") if opt else None); wait(lambda: os.path.exists("%s/%s/%s.txt" % (S, box, v)), 3); there = os.path.exists("%s/%s/%s.txt" % (S, box, v)); left = os.path.exists(f)
            table[v]["Finder" + (", Option" if opt else "")] = "nothing came" if not there else "copied" if left else "moved"
    shot("bench-finder")
    print("\n   other things than a plain file")
    for v, p in odd:
        d, ls = one(v, p, probe, other); q, l = first(ls, "probe"), first(ls, "landed", zone="other app"); print("      %-5s %-11s an AppKit app gets %s, a zone gets %s, types %s" % (v, base(p), [short(u) for u in (q or {}).get("board", {}).get("urls", [])], short(l["path"]) if l else "no drop", (q or {}).get("board", {}).get("types")))
    print("\n   large files")
    for v, p in big:
        was, n0 = free(), len(copies()[0]); d, ls = one(v, p, probe); a, b, q = first(ls, "asked"), first(ls, "filled"), first(ls, "probe"); c = copies()
        print("      %-8s %-32s asked, then filled after %s s, over the other app after %s s, carried %s; %d new copies, %.0f MB less free" % (v, p.replace(HOME, "~"), "%.2f" % (b["t"] - a["t"]) if a and b else "?", "%.2f" % (q["t"] - a["t"]) if a and q else "?", [short(u) for u in (q or {}).get("board", {}).get("urls", [])], len(c[0]) - n0, (was - free()) / 1e6))
    print("\n   out of a popover")
    if at.get("popover"):
        for v in ("popnow", "popswap"):
            click(at["popover"]); a = wait(lambda: places().get(v + "=" + v + ".txt"), 3); nap(1.2); a = places().get(v + "=" + v + ".txt")
            if not a: print("      %s: no popover" % v); shot("no-popover"); continue
            d, ls = one(v, "%s/%s.txt" % (B, v), probe, second); q, w, l = first(ls, "probe"), first(ls, "begins"), first(ls, "landed", zone="second window"); print("      %s: view %s, the AppKit app gets %s, the second window gets %s" % (v, (w or {}).get("view"), [short(u) for u in (q or {}).get("board", {}).get("urls", [])], short(l["path"]) if l else "no drop")); puppet("key", "esc"); nap(0.5)
    print("\n   === the table"); cols = ["probe", "mask", "same window", "second window", "other app", "quick, same window", "quick, second window", "Finder", "Finder, Option", "a click after it"]
    for v in SHARED: print("   TABLE %-12s" % v, " | ".join("%s: %s" % (c, table[v][c]) for c in cols if c in table[v]))
    json.dump(table, open(OUT + "/bench-table.json", "w"), indent=1)
    d, size = copies(); print("   copies while the program runs: %d folders, %.1f MB" % (len(d), size / 1e6)); stop(); nap(1); d, size = copies(); print("   copies once it has quit: %d folders, %.1f MB" % (len(d), size / 1e6)); [print("      ", x.replace(HOME, "~"), os.listdir(x)[:3]) for x in d[:5]]
    os.path.ismount("/Volumes/Stick") and sh("hdiutil", "detach", "/Volumes/Stick", "-force", t=30); os.path.exists(B + "/large.bin") and os.remove(B + "/large.bin"); tell("Finder", "close every window"); return table
if __name__ == "__main__": bench()
