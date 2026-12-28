# Temporary: report.py OUT [WORD [reading]] : what each answer cost, from asked.txt, the times of the service and the standstills.
import json, sys
O = sys.argv[1]; only = sys.argv[2] if len(sys.argv) > 2 else None; reading = sys.argv[3:] == ["reading"]; figures = sys.argv[3:] == ["figures"]
def rows(name):
    try: return [l.split() for l in open(O + "/" + name) if l.strip()]
    except OSError: return []
stalls = [(float(r[0]), float(r[1])) for r in rows("stalls.txt") if len(r) == 2]
within = lambda a, b: [(t, d) for t, d in stalls if t + d >= a and t <= b]
if reading:
    r = [r for r in rows("readings.txt") if r[0] == only][-1]; s = within(float(r[1]), float(r[2]))
    print("  reading the text of %s took %.2f s, longest standstill meanwhile %.2f s" % (only, float(r[2]) - float(r[1]) - .3, max([d for _, d in s] or [0]))); sys.exit()
ev = [json.loads(l) for l in open(O + "/events.jsonl.txt")]
def when(kind, word): return next((e["t"] for e in ev if e["kind"] == kind and e.get("said") == word), None)
if figures: # the longest standstill before and after the last words, in hundredths of a second, and how long all of them were before
    r = next((r for r in rows("asked.txt") if r[0] == only), None); a, b = when("first words", only), when("last words", only)
    if r is None or a is None or b is None or r[2:5] + r[6:7] != ["1"] * 4: # it was not ready, not asked, did not end, or it is another Perch
        print("-1 -1 -1"); sys.exit()
    s = within(float(r[8]), float(r[9]) + 1); early, late = [d for t, d in s if a - .01 <= t < b - .02], [d for t, d in s if t >= b - .02]
    if r[5] != "1": late.append(70) # it never came to rest, and a standstill is only written down when it is over
    print("%d %d %d" % (max(early or [0]) * 100, max(late or [0]) * 100, sum(d for d in early if d > .1) * 100)); sys.exit()
if not only: print("%-8s %5s %7s %8s %9s %9s  %s" % ("answer", "start", "writes", "longest", "over 0.1", "processor", "standstills over 0.1 s: after the first words (before the last words)"))
for r in rows("asked.txt"):
    w, start, ready, asked, over, rest, same, sees = r[0], *map(int, r[1:8]); t0, tr, c1, c0, f1, f0 = map(float, r[8:14])
    if only and w != only: continue
    a, b = when("first words", w), when("last words", w)
    if not (ready and asked and over and same and sees) or a is None or b is None:
        print("VOID %s: ready %d, asked %d, came to its end %d, the same Perch %d, standstills are seen %d" % (w, ready, asked, over, same, sees)); continue
    s = within(t0, tr + 1); big = [(t, d) for t, d in s if d > .1]
    print("%-8s %5d %5.1f s %6.2f s %3d %4.1f s %7.2f s  %s%s; rests %.1f s after the last words%s, fonts of macOS %.2f s, load %s" % (w, start, b - a, max([d for _, d in s] or [0]), len(big), sum(d for _, d in big), (c1 - c0) / 100,
        ", ".join("%.2f s at %+.2f (%+.2f)" % (d, t - a, t - b) for t, d in big[:9]) or "none", " and %d more" % (len(big) - 9) if len(big) > 9 else "", tr - b, "" if rest else " AND NOT YET", (f1 - f0) / 100, r[14]))
