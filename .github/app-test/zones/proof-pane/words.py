# Every notice as the app measured it. The room is 320 points. A longer title is cut in its middle, a longer line at its end:
# Perch's own words may not be in the part that goes.
import sys
rows = [l.rstrip("\n").split("\t") for l in open(sys.argv[1]) if l.strip()]
bad = cut = 0
for r in rows:
    whole, symbol, title, detail, before, after, first = map(float, r[:7]); name, line = r[8], r[9]
    room = 320 - (whole - max(title, detail)); half = (room - 14) / 2
    lost = 0.0
    if title > room + 0.5: lost += max(0, before - half) + max(0, after - half) if before + after < title - 1 else title - room
    if detail > room + 0.5: lost += max(0, first - (room - 14)) if first < detail - 1 else detail - room
    if title <= room + 0.5 and detail <= room + 0.5: continue
    cut += 1; bad += lost > 0
    print("  %s room %3d  title %3d (%3d + %3d own)  line %3d (%3d own)  %s / %s" % ("ok      " if lost <= 0 else "CUT %3d " % lost, room, title, before, after, detail, first, name, line))
print("%s %d notices measured in the app, %d wider than the room, Perch's own words cut in %d" % ("PASS" if rows and not bad else "FAIL", len(rows), cut, bad))
