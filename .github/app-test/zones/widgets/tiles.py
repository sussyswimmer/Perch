# writes layout.json with the given tiles (kind:size[:label],...) and prints where each one is on the display
import json, os, sys
spec, width, height, icon = sys.argv[1], float(sys.argv[2]), float(sys.argv[3]), float(sys.argv[4]) if len(sys.argv) > 4 else 52
sup = os.path.expanduser("~/Library/Application Support/Perch"); os.makedirs(sup, exist_ok=True)
units = {"compact": 1, "medium": 2.3, "wide": 4.2}
tiles = []
for i, part in enumerate(spec.split(",")):
    p = part.split(":")
    t = {"id": "tile-%d" % i, "kind": p[0], "size": {"c": "compact", "m": "medium", "w": "wide"}[p[1]]}
    if len(p) > 2: t["label"] = p[2]
    tiles.append(t)
look = {"palette": "Dark", "barHex": "#1C1C1C", "barOpacity": 1, "blur": False, "tileHex": "#FFFFFF", "tileOpacity": 0.06, "accentHex": "#FFFFFF", "mono": True, "radius": 24, "border": 0.12}
json.dump({"version": 1, "current": 0, "spaces": [{"id": "space-a", "tiles": tiles, "pinned": [], "look": look}]}, open(sup + "/layout.json", "w"))
total = sum(units[t["size"]] * icon for t in tiles) + 8 * (len(tiles) - 1)
x = width / 2 - total / 2
with open("/tmp/pos.txt", "w") as f:
    for t in tiles:
        w = units[t["size"]] * icon
        f.write("%s:%s %d %d %d\n" % (t["kind"], t["size"][0], x + w / 2, height - 19 - icon / 2, w)); x += w + 8
print("bar content %.0f points of %.0f" % (total, width))
