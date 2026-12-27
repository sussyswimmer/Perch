section "the library"
put two; start; closewin; m "$(edge)" "Add Widgets"; sleep 1.5; shot library; puppet windows Perch
for w in "Add Clock" "Add Battery" "Add Weather" "Add Calendar"; do puppet find "$w" | head -4; done
puppet find "Add " --role AXButton | sed 's/.*desc=\("[^"]*"\).*/\1/' | sort -u | tr '\n' ' '; echo
B=$(python3 $Z/l.py | sed -n 2p); puppet axpress "Add Battery" --n 0; sleep 0.8; puppet axpress "Add CPU" --n 0; sleep 0.8; lay; shot added
for c in "Clocks" "Apps" "System"; do puppet axpress "$c" --role AXButton >/dev/null && { sleep 1; shot lib-$c; }; done
section "presets and Undo"
snap() { python3 -c "
import json,os,hashlib
s=json.load(open(os.path.expanduser('~/Library/Application Support/Perch/layout.json')))['spaces'][0]
print(hashlib.md5(json.dumps([s['tiles'],s['look']],sort_keys=True).encode()).hexdigest()[:8], len(s['tiles']), s['look'].get('palette'), s['look'].get('barHex'))"; }
puppet axpress "Presets" --exact --role AXButton; sleep 1.2; shot presets; WAS=$(snap); echo "before: $WAS"
for p in "Control Room" "Activity" "Deep Work" "Daybreak" "Listening Room" "Millennium" "Thermals" "Countdown" "World Desk" "Garden Party" "Night Swim" "Bare Minimum"; do
  puppet axpress "Use the preset $p" --exact >/dev/null || echo "no button for $p"; sleep 1.6; N1=$(snap); lay | sed -n 2p; shot "preset-${p// /-}" 0 950 1920 130
  puppet axpress "Undo $p" --exact >/dev/null || echo "no Undo for $p"; sleep 1.2; N2=$(snap); [ "$N2" = "$WAS" ] && pass "$p, undone ($N1)" || fail "$p: $WAS became $N2"; done
note "two presets, one Undo"; puppet axpress "Use the preset Activity" --exact; sleep 1; puppet axpress "Use the preset Daybreak" --exact; sleep 1; puppet find "Undo"; puppet axpress "Undo Daybreak" --exact; sleep 1; snap; puppet find "Undo" | head
closewin
