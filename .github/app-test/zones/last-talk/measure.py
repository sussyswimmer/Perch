# Temporary: what a long answer cost. measure.py EVENTS STALLS WORD CPU FREE-AT
# Prints: longest standstill, all standstills over 0.1 s, how long after its last piece Perch was free, all in hundredths of a second; then a line to read.
import json, sys
ev = [json.loads(l) for l in open(sys.argv[1])]; word = sys.argv[3]; cpu = float(sys.argv[4]); free = float(sys.argv[5])
begun = [e for e in ev if e["kind"] == "stream" and e["said"] == word]
if not begun: print("- - -"); print("the service was not asked"); sys.exit()
n, t0 = begun[-1]["n"], begun[-1]["t"]; over = [e for e in ev if e["kind"] in ("stream over", "hung up") and e.get("n") == n]
if not over: print("- - -"); print("the answer has no end"); sys.exit()
t1 = over[-1]["t"]; stalls = [tuple(map(float, l.split())) for l in open(sys.argv[2]) if len(l.split()) == 2]
here = [(a, d) for a, d in stalls if a + d >= t0 and a <= max(t1 + 1.5, free)]
if free > 9e9: here.append((t1, 99))
longest = max([d for a, d in here] or [0]); all_ = sum(d for a, d in here if d > .1); late = max([a + d - t1 for a, d in here if d > .1] or [0]); late = max(late, 0)
print("%d %d %d" % (longest * 100, all_ * 100, late * 100))
print("%s: %d pieces in %.1f s (%s). Longest standstill %.2f s, %d over 0.1 s, together %.1f s, the last over %.2f s after the last piece. Processor time %.1f s, %d %% of one core%s"
      % (word, over[-1]["pieces"], t1 - t0, over[-1]["kind"], longest, sum(d > .1 for a, d in here), all_, late, cpu, 100 * cpu / max(t1 - t0 + late, .1), ". IT DID NOT COME BACK in time" if free > 9e9 else ""))
