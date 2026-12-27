# Temporary: how far the dictation bubble (or the box of Swoop) stands over the icons of the dock, on each display. place.py bubble|box
import re, subprocess, sys
def run(*a): return subprocess.run(["bin/puppet", *a], capture_output=True, text=True, errors="replace").stdout
docks = []
for b in re.split(r"\n(?=AX)", run("ax", "dev.perch.Perch", "9")):
    w = re.match(r"AXWindow/AXSystemDialog \[(-?\d+),(-?\d+) (\d+)x(\d+)\]", b)
    if not w or int(w[4]) > 260: continue
    x, y, wide, high = map(int, w.groups()); tiles = []
    for l in b.split("\n")[1:]:
        m = re.search(r"\[(-?\d+),(-?\d+) (\d+)x(\d+)\]", l)
        if m and int(m[4]) >= 24 and int(m[3]) < wide - 30 and int(m[2]) > y + 20: tiles.append(tuple(map(int, m.groups())))
    if len(tiles) > 1: docks.append((x, y, wide, high, min(t[1] for t in tiles), max(t[1] + t[3] for t in tiles), len(tiles)))
found = []
for l in run("windows", "Perch").splitlines():
    m = re.search(r"layer 25 alpha (\S+) \[(-?\d+),(-?\d+) (\d+)x(\d+)\]", l)
    if not m: continue
    x, y, w, h = map(int, m.groups()[1:])
    if (w, h) == (520, 80): kind, foot = "bubble", y + h - 14
    elif w > 100 and h > 24: kind, foot = "box", y + h
    else: continue
    if kind == sys.argv[1]: found.append((x + w // 2, foot))
for mid, foot in sorted(found):
    near = [d for d in docks if d[0] - 400 < mid < d[0] + d[2] + 400 and abs(d[0] + d[2] // 2 - mid) < 60]
    if near: d = near[0]; print(f"D middle {mid} foot {foot} icons {d[4]} to {d[5]} gap {d[4] - foot} tiles {d[6]}")
    else: print(f"N middle {mid} foot {foot} no dock there")
if not found: print("nothing of that kind on the screen")
if not docks: print("no dock with icons")
