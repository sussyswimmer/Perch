# Reads what Perch wrote after each key: when it was taken, when the next one could be, and when the results stood.
# keys.py LOG FROM NAME : only what came after the line FROM. Times in ms after the key was sent.
import re, sys
log, start, name = sys.argv[1], int(sys.argv[2]), sys.argv[3]
keys, busy, words, first = [], [], [], None
for l in open(log, errors="replace").read().split("\n")[start:]:
    if m := re.match(r"PP key (\d+) posted ([\d.]+) taken ([\d.]+)", l): keys.append((float(m[2]), float(m[3]), int(m[1])))
    elif m := re.match(r"PP busy ([\d.]+) ([\d.]+)", l): busy.append((float(m[1]), float(m[2])))
    elif m := re.match(r"PP query ([\d.]+) \[(.*)\]", l): words.append((float(m[1]), m[2]))
def after(taken, end):
    """When the main thread was free again after this key, and the end of the last work of more than 15 ms with no pause over 0.6 s before it."""
    free = next((b for a, b in busy if b >= taken and a <= taken + 0.002), taken)
    stand = free
    for a, b in busy:
        if a < free - 0.0001 or b - a < 0.015: continue
        if a > end or a - stand > 0.6: break
        stand = b
    return free, stand
typed = [k for k in keys if any(abs(t - k[1]) < 9 and t >= k[1] - 0.001 for t, _ in words)]
groups, last = [], None
for w in words:
    if last and w[1] and last[1] and w[1].startswith(last[1]): groups[-1].append(w)
    elif w[1]: groups.append([w])
    last = w
rows = []
for g in groups:
    word = g[-1][1]
    mine = []
    for t, text in g:
        k = max((k for k in keys if k[1] <= t + 0.001), key=lambda k: k[1], default=None)
        if k and k not in mine: mine.append(k)
    if not mine: continue
    late = [k for k in keys if k[0] > mine[-1][1] and k not in mine]
    end = min((k[0] for k in late), default=1e12)
    free, stand = after(mine[-1][1], end)
    waits = [round((k[1] - k[0]) * 1000) for k in mine]
    longest = max((min(b, end) - a for a, b in busy if a >= mine[0][1] - 0.5 and a < end), default=0)
    rows.append((word, len(mine), max(waits), (free - mine[-1][0]) * 1000, (stand - mine[0][0]) * 1000, longest * 1000))
    print("  %-10s %-12s keys taken after at most %5d ms, next key %5d ms, stands %5d ms after the first key, longest work %5d ms" % (name, word, max(waits), rows[-1][3], rows[-1][4], rows[-1][5]))
if not rows: print("VOID %s: no letter reached the field" % name); sys.exit(1)
one = [r for r in rows if len(r[0]) == 1]; more = [r for r in rows if len(r[0]) > 1]
mid = lambda l: sorted(l)[len(l) // 2] if l else -1
for what, part in (("one letter", one), ("a word", more)):
    if part: print("SUM %s | %s | %d times | taken %d | next %d | stands %d | worst %d" % (name, what, len(part), mid([r[2] for r in part]), mid([r[3] for r in part]), mid([r[4] for r in part]), max(r[4] for r in part)))
