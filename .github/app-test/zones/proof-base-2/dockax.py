# The tiles in the dock windows. dockax.py edge [N] | tile REGEX [N] | list | at TEXT (anywhere, the largest match)
import re, subprocess, sys
def blocks():
    o = subprocess.run(["puppet", "ax", "dev.perch.Perch", "9"], capture_output=True, text=True, errors="replace").stdout
    for b in re.split(r"\n(?=AX)", o):
        w = re.match(r"AXWindow/AXSystemDialog \[(-?\d+),(-?\d+) (\d+)x(\d+)\]", b)
        if not w or int(w[4]) > 260 or int(w[2]) == 0 and int(w[4]) > 200: continue
        rows = []
        for l in b.split("\n")[1:]:
            m = re.search(r"\[(-?\d+),(-?\d+) (\d+)x(\d+)\]", l); d = re.search(r'desc="([^"]*)"', l)
            h = re.search(r'help="([^"]*)"', l)
            if m: rows.append(((d[1] if d else "") + ("/" + h[1] if h and (not d or h[1] != d[1]) else ""), *map(int, m.groups()), l.strip()))
        if any(r[4] > 30 and r[3] < int(w[3]) - 30 for r in rows): yield tuple(map(int, w.groups())), rows
if "-i" in sys.argv: sys.argv.remove("-i"); sys.argv[2] = "(?i)" + sys.argv[2]
cmd = sys.argv[1]; docks = sorted(blocks(), key=lambda b: abs(b[0][0] + b[0][2] / 2 - 960) + abs(b[0][1] - 949))
n = int(sys.argv[3]) if len(sys.argv) > 3 else 0
if cmd == "edge":
    n = int(sys.argv[2]) if len(sys.argv) > 2 else 0
    if n >= len(docks): sys.exit("no dock %d" % n)
    w, rows = docks[n]; t = [r for r in rows if r[4] > 30 and r[3] < w[2] - 30]; b = min(t, key=lambda r: r[1]); print(b[1] - 6, b[2] + b[4] // 2)
elif cmd == "tile":
    hits = [r for w, rows in docks for r in rows if r[4] >= 24 and re.search(sys.argv[2], r[0]) and r[2] > w[1] + 20]
    if n >= len(hits): sys.exit("no tile " + sys.argv[2])
    r = hits[n]; print(r[1] + r[3] // 2, r[2] + r[4] // 2)
elif cmd == "list":
    for w, rows in docks: print("dock", w, "|", ", ".join("%s@%d" % (r[0] or r[5].split(" ")[0], r[1]) for r in rows if r[4] > 20 and r[3] < w[2] - 30))
elif cmd == "panel":  # a named icon in an open folder or group, above the dock
    o = subprocess.run(["puppet", "ax", "dev.perch.Perch", "12"], capture_output=True, text=True, errors="replace").stdout
    f = []
    for l in o.split("\n"):
        q = re.search(r"\[(-?\d+),(-?\d+) (\d+)x(\d+)\]", l)
        if q and '"%s"' % sys.argv[2] in l and "AXMenu" not in l and int(q[3]) > 20 and 20 < int(q[2]) and int(q[2]) + int(q[4]) / 2 < max([b[0][1] for b in docks] + [949]) + 20: f.append(tuple(map(int, q.groups())))
    if not f: sys.exit("not in the panel: " + sys.argv[2])
    r = max(f, key=lambda r: r[3]); print(r[0] + r[2] // 2, r[1] + r[3] // 2)
elif cmd == "at":
    o = subprocess.run(["puppet", "find", sys.argv[2], "--exact"], capture_output=True, text=True, errors="replace").stdout
    f = [tuple(map(int, m)) for m in re.findall(r"\[(-?\d+),(-?\d+) (\d+)x(\d+)\]", o)]; f = [r for r in f if r[2] and r[3]]
    if not f: sys.exit("nothing called " + sys.argv[2])
    f.sort(key=lambda r: -r[3]); r = f[min(n, len(f) - 1)]; print(r[0] + r[2] // 2, r[1] + r[3] // 2)
