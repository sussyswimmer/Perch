section "the library"
put two; start; closewin; m "$(edge)" "Add Widgets"; sleep 1.5; shot library; puppet windows Perch
puppet find "" --role AXButton | grep -v "Remove\|Menu" | sed 's/.*desc=\("[^"]*"\).*/\1/' | sort -u | head -60 | tr "\n" " "; echo
for w in "Add Clock" "Add Battery" "Add Weather" "Add Calendar"; do puppet find "$w" | head -4; done
puppet find "Add " --role AXButton | sed 's/.*desc=\("[^"]*"\).*/\1/' | sort -u | tr '\n' ' '; echo
puppet axpress "Add Battery to the dock"; sleep 0.8; puppet axpress "Add Trash to the dock"; sleep 0.8; lay; shot added
for c in "Clocks" "Apps" "System"; do puppet axpress "$c" --role AXButton >/dev/null && { sleep 1; shot lib-$c; }; done
section "presets and Undo"
snap() { python3 -c "
import json,os,hashlib
s=json.load(open(os.path.expanduser('~/Library/Application Support/Perch/layout.json')))['spaces'][0]
print(hashlib.md5(json.dumps([s['tiles'],s['look']],sort_keys=True).encode()).hexdigest()[:8], len(s['tiles']), s['look'].get('palette'), s['look'].get('barHex'))"; }
closewin; idle; m "$(edge)" "Presets"; sleep 1.2; shot presets; WAS=$(snap); echo "before: $WAS"
LW=$(puppet windows Perch | grep "layer 0 " | head -1 | sed 's/.*\[\([-0-9]*\),\([-0-9]*\) \([0-9]*\)x\([0-9]*\)\].*/\1 \2 \3 \4/'); set -- $LW; LX=$(( ${1:-500} + ${3:-900} - 300 )); LY=$(( ${2:-200} + ${4:-600} / 2 )); echo "library [$LW], scrolls at $LX $LY"
use() { local i; for i in 1 2 3 4 5 6; do puppet axpress "$1" --exact >/dev/null 2>&1 && return 0; puppet scroll $LX $LY -300; sleep 0.7; done; puppet scroll $LX $LY 3000; sleep 0.7; for i in 1 2 3 4 5 6; do puppet axpress "$1" --exact >/dev/null 2>&1 && return 0; puppet scroll $LX $LY -300; sleep 0.7; done; echo "no button: $1"; return 1; }
for p in "Control Room" "Activity" "Deep Work" "Daybreak" "Listening Room" "Millennium" "Thermals" "Countdown" "World Desk" "Garden Party" "Night Swim" "Bare Minimum"; do
  use "Use the preset $p" || { fail "$p cannot be used"; continue; }; sleep 1.6; N1=$(snap); lay | sed -n 2p; shot "preset-${p// /-}" 0 950 1920 130
  use "Undo $p"; sleep 1.2; N2=$(snap); [ "$N2" = "$WAS" ] && [ "$N1" != "$WAS" ] && pass "$p, undone ($N1)" || fail "$p: $WAS became $N1, after Undo $N2"; done
note "two presets, one Undo"; puppet axpress "Use the preset Activity" --exact; sleep 1; puppet axpress "Use the preset Daybreak" --exact; sleep 1; puppet find "Undo"; puppet axpress "Undo Daybreak" --exact; sleep 1; snap; puppet find "Undo" | head
closewin
