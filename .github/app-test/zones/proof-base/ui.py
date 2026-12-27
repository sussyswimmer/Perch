# Reads the accessibility tree of Perch and finds the switch, slider or button in the row of a text.
import re, subprocess, sys
def tree(app="dev.perch.Perch"):
    out = subprocess.run(["puppet", "ax", app, "40"], capture_output=True, text=True, errors="replace").stdout
    rows = []
    for line in out.split("\n"):
        m = re.search(r"\[(-?\d+),(-?\d+) (\d+)x(\d+)\]", line)
        if not m: continue
        x, y, w, h = map(int, m.groups())
        role = line.strip().split(" ")[0]
        v = re.search(r'value="([^"]*)"', line)
        rows.append(dict(role=role, x=x + w // 2, y=y + h // 2, w=w, h=h, line=line.strip(), value=v[1] if v else ""))
    return rows
cmd, text = sys.argv[1], sys.argv[2]
rows = tree()
if cmd in ("switch", "slider"):
    want = "AXCheckBox" if cmd == "switch" else "AXSlider"
    labels = [r for r in rows if r["role"].startswith("AXStaticText") and ('"%s"' % text) in r["line"]]
    boxes = [r for r in rows if r["role"].startswith(want)]
    best = min(((abs(b["y"] - l["y"]), b) for l in labels for b in boxes if b["x"] > l["x"]), key=lambda p: p[0], default=None)
    if not best or best[0] > 30: sys.exit("no %s beside %r" % (cmd, text))
    b = best[1]
    print(b["x"], b["y"], b["value"], b["w"])
elif cmd == "grep":
    for r in rows:
        if text.lower() in r["line"].lower(): print(r["line"])
elif cmd == "dock":  # the tiles of the dock window(s), left to right
    n = 0
    for l in subprocess.run(["puppet", "ax", "dev.perch.Perch", "6"], capture_output=True, text=True, errors="replace").stdout.split("\n"):
        print(l)
