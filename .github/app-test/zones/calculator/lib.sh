# helpers of the calculator zone
J="$SUP/tally/sheets.json"
bounds() { puppet windows Perch | grep -F "\"Calculator" | head -1 | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/'; }
wshot() { local b; b=$(bounds); if [ -n "$b" ]; then shot "$1" $b; else echo "no Calculator window for $1"; shot "$1"; fi; }
# opencalc: the calculator in front. Its key closes the window when it is already in front, so press again if it went away.
opencalc() { local i; for i in 1 2 3; do puppet key ctrl+opt+cmd+k; sleep 1; [ -n "$(bounds)" ] && return 0; done; echo "calculator did not open by key"; puppet windows Perch; }
paste() { printf '%s' "$1" | pbcopy; puppet key cmd+v; sleep 0.7; }
newsheet() { puppet key cmd+n; sleep 0.6; paste "$1"; }
answers() { puppet key shift+cmd+c; sleep 0.4; pbpaste | sed 's/^/    | /'; echo; }
sheets() { python3 - "$J" <<'P'
import json,sys
try: d=json.load(open(sys.argv[1]))
except Exception as e: print("    sheets.json:",e); sys.exit()
print("    %d sheets"%len(d))
for s in d: print("    -",s.get("totalMode"),"pinned" if s.get("pinned") else "","defines" if s.get("defines") else "","notation" if s.get("notation") else "full",repr("\n".join(l["text"] for l in s["lines"]))[:400])
P
}
