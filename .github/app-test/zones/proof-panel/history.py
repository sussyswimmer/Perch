# history.py mark INDEX           : stars the oldest picture and puts one text in a folder
# history.py hurt HOW INDEX       : damages the file, prints what a reader can still find in it
# history.py look FOLDER GOOD     : compares what Perch has now with what was still whole in the damaged file
import json, sys, os, glob
def whole(raw):
    """The clips that are complete in a file that may be cut."""
    s = raw.decode("utf-8", "ignore"); at = s.find('"clips":['); out = []
    if at < 0: return out
    at += 9; d = json.JSONDecoder()
    while at < len(s) and s[at] == "{":
        try: c, at = d.raw_decode(s, at)
        except ValueError: break
        out.append(c)
        if at < len(s) and s[at] == ",": at += 1
    return out
how = sys.argv[1]
if how == "mark":
    d = json.load(open(sys.argv[2])); c = d["clips"]
    print("fields:", sorted({k for x in c for k in x})); [x.update(pinned=True) for x in [x for x in c if x["kind"] == "image"][-1:]]
    [x.update(folder="Robotics") for x in c if x.get("text") == "worth keeping 7"]; d["folders"] = ["Robotics"]
    json.dump({"folders": d["folders"], "clips": c}, open(sys.argv[2], "w"), separators=(",", ":")); print(len(c), "clips, the picture starred, one in a folder")
elif how == "hurt":
    p = sys.argv[3]; b = open(p, "rb").read(); n = len(b)
    if sys.argv[2] == "video": d = json.loads(b); d["clips"][2]["kind"] = "video"; b = json.dumps(d, separators=(",", ":")).encode()
    else: b = {"cut40": b[:-40], "half": b[: n // 2], "zeros": b[: n // 2] + b"\0" * (n - n // 2), "empty": b""}[sys.argv[2]]
    open(p, "wb").write(b); open("/tmp/damaged", "wb").write(b); print(sys.argv[2], n, "->", len(b), "bytes,", len(whole(b)), "clips whole in it")
else:
    folder, bad = sys.argv[2], open("/tmp/damaged", "rb").read(); ok = True
    def say(good, text):
        global ok; print("PASS" if good else "FAIL", text); ok &= good
    aside = glob.glob(folder + "/index-unreadable-*.json"); say(len(aside) == 1 and open(aside[0], "rb").read() == bad, "the damaged file lies beside the new one, byte for byte: " + str([os.path.basename(a) for a in aside]))
    want = [c for c in whole(bad) if c["kind"] != "video"]
    try: now = json.load(open(folder + "/index.json"))
    except Exception as e: say(False, "new history: %s" % e); sys.exit(1)
    have = {c["id"]: c for c in now["clips"]}; lost = [c for c in want if have.get(c["id"]) != c]
    say(not lost, "%d clips could still be read, %d are in the new history as they were (star %d, folder %s)" % (len(want), len(want) - len(lost), sum(bool(c.get("pinned")) for c in now["clips"]), [c.get("folder") for c in now["clips"] if c.get("folder")]))
    files = {f for f in os.listdir("/tmp/good-clips") if f != "index.json"}; gone = files - set(os.listdir(folder)); say(not gone, "%d picture and text files, gone: %s" % (len(files), sorted(gone)))
    print("   modes", [(f[:26], oct(os.stat(folder + "/" + f).st_mode & 0o777)) for f in sorted(os.listdir(folder)) if f.endswith(".json")])
    sys.exit(0 if ok else 1)
