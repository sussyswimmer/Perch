# hooks.py list FILE : Perch's hooks in Claude Code's settings.  hooks.py old FILE SCRIPT : adds the three of 0.19.0
import json, sys, collections
f = sys.argv[2]; d = json.load(open(f))
if sys.argv[1] == "list":
    out = [(e, h["command"].split('" ')[-1]) for e, l in (d.get("hooks") or {}).items() for g in l for h in g["hooks"] if "claude-hook.sh" in h["command"]]
    twice = [k for k, n in collections.Counter(out).items() if n > 1]; print(len(out), " ".join(sorted(e + "/" + s for e, s in out)), "TWICE %s" % twice if twice else "")
else:
    for e, s in (("UserPromptSubmit", "working"), ("Notification", "notify"), ("Stop", "done")): d.setdefault("hooks", {}).setdefault(e, []).append({"hooks": [{"type": "command", "command": '"%s" %s' % (sys.argv[3], s)}]})
    json.dump(d, open(f, "w"), indent=2, sort_keys=True)
