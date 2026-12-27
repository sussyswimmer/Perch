import json, sys
# Temporary: the thread that crashed or hung, from a report.
head, body = open(sys.argv[1]).read().split("\n", 1)
r = json.loads(body)
print("== CRASH", sys.argv[1].split("/")[-1], r.get("exception"), r.get("termination"), r.get("asi"))
images = r.get("usedImages", [])
for t in r.get("threads", []):
    if t.get("triggered"):
        for f in t["frames"][:40]:
            i = f.get("imageIndex", -1)
            print("  ", images[i].get("name") if 0 <= i < len(images) else "?", f.get("symbol", hex(f.get("imageOffset", 0))), f.get("sourceFile", ""), f.get("sourceLine", ""))
