# Temporary: reads "puppet ax" from /tmp/ax.txt.
# box X0 Y0 X1 Y1 : the words in that part of the screen; month ; hint X0 X1 ; field NAME : where the text field of that row is
import re, sys
rows = []
for line in open("/tmp/ax.txt", encoding="utf-8", errors="replace"):
    m = re.search(r"\[(-?\d+),(-?\d+) (\d+)x(\d+)\]", line)
    if m: rows.append((line.strip(),) + tuple(map(int, m.groups())))
def get(s, k):
    m = re.search(k + r'="([^"]*)"', s); return m[1] if m else ""
def word(s): return get(s, "value") or get(s, "desc")
def inside(x0, y0, x1, y1):
    return [r for r in rows if x0 <= r[1] + r[3] / 2 <= x1 and y0 <= r[2] + r[4] / 2 <= y1]
a = sys.argv[1]
if a == "box":
    print(" | ".join(w for w in (word(r[0]) for r in inside(*map(float, sys.argv[2:6])) if not r[0].startswith(("AXGroup", "AXWindow", "AXScrollArea"))) if w))
elif a == "month":
    print(" ".join(sorted({word(r[0]) for r in inside(300, 660, 1700, 830) if re.fullmatch(r"JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC", word(r[0]))})))
elif a == "hint":
    x0, x1 = float(sys.argv[2]), float(sys.argv[3]); up = float(sys.argv[4]) if len(sys.argv) > 4 else 0
    print(" / ".join(word(r[0]) for r in inside(x0, 940 - up, x1, 985 - up) if "AXStaticText" in r[0]))
elif a == "field":
    at = [r for r in rows if word(r[0]) == sys.argv[2] and "AXStaticText" in r[0]]
    for r in at:
        for f in rows:
            if "AXTextField" in f[0] and abs(f[2] + f[4] / 2 - r[2] - r[4] / 2) < 24 and f[1] > r[1]: print(f[1] + f[3] // 2, f[2] + f[4] // 2); sys.exit()
    sys.exit(1)
elif a == "button":
    for r in inside(0, 600, 2000, 1000):
        if "AXButton" in r[0] and get(r[0], "desc") in sys.argv[2:]: print(get(r[0], "desc"), r[1] + r[3] // 2, r[2] + r[4] // 2); break
elif a == "near":
    y = float(sys.argv[2]); print(" | ".join(w for w in (word(r[0]) for r in rows if abs(r[2] + r[4] / 2 - y) < 30 and 760 < r[1] < 1400) if w))
