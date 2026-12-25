import json, sys
# Temporary: the thread that crashed, from a crash report.
head, body = open(sys.argv[1]).read().split("\n", 1)
r = json.loads(body)
print("== crash", r.get("exception"), r.get("asi"))
images = r["usedImages"]
for t in r["threads"]:
    if t.get("triggered"):
        for f in t["frames"][:45]:
            print("  ", images[f["imageIndex"]].get("name"), f.get("symbol", hex(f["imageOffset"])))
