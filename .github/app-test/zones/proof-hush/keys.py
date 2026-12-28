# Temporary: what became of the typed words. keys.py FILE... [--log PERCH-ERR] : a table, each word that was not whole, and where its letters stopped
import json, re, sys
a = sys.argv[1:]; log = None
if "--log" in a: i = a.index("--log"); log = a[i + 1]; del a[i:i + 2]
said = []
if log:
    try:
        for l in open(log, errors="replace"):
            m = re.match(r"HU (\d+\.\d+) (.*)", l)
            if m: said.append((float(m[1]), m[2]))
    except OSError: pass
groups, order = {}, []
for f in a:
    try: lines = open(f).read().split("\n")
    except OSError: print("VOID no words in", f); continue
    tag = "fresh start" if "fresh" in f else ""
    for l in lines:
        if not l.strip(): continue
        d = json.loads(l); k = (d["where"], d["hand"], int(float(d["gap"])), d["when"], tag)
        if k not in groups: groups[k] = []; order.append(k)
        groups[k].append(d)
def where(d):
    w = d["word"]
    if not all(d["stages"]): return "not watched"
    if len(d.get("s1", "")) < len(w): return "macOS never handed on “%s” (%d of %d letters reached the session)" % (w[len(d["s1"]):] if w.startswith(d["s1"]) else "?", len(d["s1"]), len(w))
    if len(d.get("s2", "")) < len(w): return "kept on the way by a program that takes keys (%d of %d went on)" % (len(d["s2"]), len(w))
    if d.get("s2pids") not in (["Perch"], ["TextEdit"]): return "went to %s" % d.get("s2pids")
    return "all %d letters were sent to %s, the field lost them" % (len(w), d["s2pids"][0])
lost_alive = typed_alive = 0
print("%-9s %-7s %4s %-6s %-11s | %5s %4s | %6s %6s %6s %5s | latest whole" % ("into", "hand", "ms", "when", "", "typed", "void", "0.2 s", "1 s", "5 s", "never"))
for k in order:
    g = groups[k]; good = [d for d in g if "void" not in d]; w = [d.get("whole") for d in good]
    # A word that was whole at 0.2 s and lost letters after that has "changed" and counts by its later time.
    at = lambda s: sum(1 for x in w if x is not None and x <= s)
    never = sum(1 for x in w if x is None)
    print("%-9s %-7s %4d %-6s %-11s | %5d %4d | %6d %6d %6d %5d | %s" % (*k, len(good), len(g) - len(good), at(0.32), at(1.1), at(5.1), never, max([x for x in w if x is not None] or [0])))
    if k[1] == "alive" and k[0] == "launcher": typed_alive += len(good); lost_alive += never
print()
for k in order:
    for d in groups[k]:
        if "void" in d: print("  VOID %s %s: %s" % ("/".join(map(str, k)), d["word"], d["void"])); continue
        if d.get("whole") is not None and "at1" not in d and "at5" not in d: continue
        print("  %s: “%s” was “%s” after 0.2 s, “%s” after 1 s, “%s” after 5 s%s; %s; seen before the taps “%s” (last %s ms after the hand), behind them “%s” (last %s ms) for %s; taps switched off %s; still open %s" % (
            "/".join(map(str, k)), d["word"], d.get("at02"), d.get("at1"), d.get("at5"), ", whole after %.2f s" % d["whole"] if d.get("whole") else "", where(d) if d.get("whole") is None else "late, not lost",
            d.get("s1"), d.get("s1last"), d.get("s2"), d.get("s2last"), d.get("s2pids"), d.get("off"), d.get("open")))
        near = [(t, s) for t, s in said if d["from"] - 0.3 <= t <= d["end"] + 0.6]
        for t, s in near[:26]: print("        %+.3f %s" % (t - d["from"], s[:170]))
print()
if typed_alive == 0: print("VOID no word was typed by a hand that stays")
else: print(("PASS" if lost_alive == 0 else "FAIL") + " every letter of a word typed fast stands in the launcher: %d of %d words whole, %d with letters missing after 5 s" % (typed_alive - lost_alive, typed_alive, lost_alive))
