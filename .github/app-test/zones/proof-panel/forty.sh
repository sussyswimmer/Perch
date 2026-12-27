section "2b forty random characters copied by themselves"
closeclips() { closewin; quit; defaults write $D clips.enabled -bool true; start; closewin; }; closeclips; back; python3 - <<'P'
import random, string
a = string.ascii_letters + string.digits + "+/"; out = []; r = random.Random(7)
while len(out) < 12:
    s = "".join(r.choice(a) for _ in range(40))
    if "+" in s or "/" in s: out.append(s)
open("/tmp/forty.txt", "w").write("\n".join(out) + "\n")
P
nt text "forty begins"; sleep 1.2; while IFS= read -r t; do nt text "$t" >/dev/null; sleep 0.9; done < /tmp/forty.txt; nt text "forty ends"; sleep 1.4
python3 - "$IDX" "$SUP/Clips" <<'P'
import json, sys
t = [c.get("text") or "" for c in json.load(open(sys.argv[1]))["clips"]]; f = open("/tmp/forty.txt").read().split(); bad = [i for i, s in enumerate(f) if s in t]
print("PASS" if not bad and "forty begins" in t and "forty ends" in t else "FAIL", len(f), "random ones; kept, by number:", bad, "| before and after kept:", "forty begins" in t, "forty ends" in t)
P
