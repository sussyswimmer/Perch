# Prints a layout.json in one line per Space.
import json, os, sys
p = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/Library/Application Support/Perch/layout.json")
try: d = json.load(open(p))
except Exception as e: print("layout: cannot read:", type(e).__name__, e); sys.exit()
print("layout v%s current %s displays %s" % (d.get("version"), d.get("current"), d.get("displays")))
for i, s in enumerate(d["spaces"]):
    def t(x):
        n = x["kind"] + ("" if x["size"] == "compact" else ":" + x["size"])
        if x.get("path"): n += "(" + os.path.basename(x["path"].rstrip("/")) + ")"
        if x.get("paths") is not None: n += "{" + ",".join(os.path.basename(q)[:-4] for q in x["paths"]) + "}"
        if x.get("label"): n += "'" + x["label"] + "'"
        return n
    print("  space %d %s %s %d tiles: %s" % (i + 1, s["id"][:6], s.get("look", {}).get("palette"), len(s["tiles"]), " ".join(map(t, s["tiles"]))))
