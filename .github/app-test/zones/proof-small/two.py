# writes layout.json with two Spaces: "kind:size[:label],..." for each
import json, os, sys
sup = os.path.expanduser("~/Library/Application Support/Perch"); os.makedirs(sup, exist_ok=True)
look = {"palette": "Dark", "barHex": "#1C1C1C", "barOpacity": 1, "blur": False, "tileHex": "#FFFFFF", "tileOpacity": 0.06, "accentHex": "#FFFFFF", "mono": True, "radius": 24, "border": 0.12}
def tiles(spec, mark):
    out = []
    for i, part in enumerate(spec.split(",")):
        p = part.split(":")
        t = {"id": "%s-%d" % (mark, i), "kind": p[0], "size": {"c": "compact", "m": "medium", "w": "wide"}[p[1]]}
        if len(p) > 2: t["label"] = p[2]
        out.append(t)
    return out
json.dump({"version": 1, "current": 0, "spaces": [{"id": "space-a", "tiles": tiles(sys.argv[1], "a"), "pinned": [], "look": look}, {"id": "space-b", "tiles": tiles(sys.argv[2], "b"), "pinned": [], "look": look}]}, open(sup + "/layout.json", "w"))
