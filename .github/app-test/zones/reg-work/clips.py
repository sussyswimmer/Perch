# clips.py INDEX [MOST] : the history as it is on the disk, the newest first
# clips.py INDEX kinds   : only what each clip is, in order
import json, sys
try: c = json.load(open(sys.argv[1]))["clips"]
except Exception as e: print("history unreadable:", e); sys.exit(1)
def name(x): return (x.get("text") or ",".join(p.split("/")[-1] for p in x.get("paths") or []) or "picture").replace("\n", " ")[:60]
if len(sys.argv) > 2 and sys.argv[2] == "kinds": print("|".join(name(x) for x in c)); sys.exit()
print(len(c), "clips")
for x in c[:int(sys.argv[2]) if len(sys.argv) > 2 else 12]: print("   ", x["kind"], repr(name(x)), "starred" if x.get("pinned") else "", (x.get("app") or "").split("/")[-1])
