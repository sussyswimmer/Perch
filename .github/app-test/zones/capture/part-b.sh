# Temporary: the editor.
section "ready"
apple_keys_off
defaults write $D shots.enabled -bool true; defaults write $D shots.folder "$SH"; defaults write $D shortcuts.enabled -bool true; mkdir -p "$SUP"
echo '[{"id":"latest","combo":{"code":32,"mods":6400},"action":{"kind":"feature","value":"tweak.latestShot"}},{"id":"pinlast","combo":{"code":35,"mods":6400},"action":{"kind":"feature","value":"shot.pin"}}]' > "$SUP/shortcuts.json"
defaults write $D shots.keys -data "$(data '{"combos":{"full":{"code":20,"mods":6400},"area":{"code":21,"mods":6400},"picker":{"code":23,"mods":6400}},"cleared":[]}')"
K3=ctrl+opt+cmd+3 K4=ctrl+opt+cmd+4 K5=ctrl+opt+cmd+5
start; closewin; card

# edit FILE: the file becomes the newest screenshot and opens in the editor. Sets CX CY CW CH, the picture on the screen.
edit() {
  EN=$((EN + 1)); local n; n=$(printf %02d $EN); CW=0; CX=960; CY=700; CH=0
  for i in 1 2 3; do [ "$(puppet windows Perch | grep -c Annotate)" = 0 ] && break; puppet key cmd+w; sleep 0.5; done
  cp "$1" "$SH/Screenshot 2030-01-01 at 00.00.$n.png"; touch -t 203001010000.$n "$SH/Screenshot 2030-01-01 at 00.00.$n.png"
  puppet key ctrl+opt+cmd+u; sleep 2.2; touch -t 202001010000.$n "$SH/Screenshot 2030-01-01 at 00.00.$n.png"; where_canvas
}
where_canvas() {
  local l; l=$(puppet windows Perch | grep Annotate | head -1); [ -n "$l" ] || { echo "no editor"; shot no-editor; return 1; }
  read -r WX WY WW WH <<< "$(echo "$l" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/')"
  read -r CX CY CW CH <<< "$(awk -v x=$WX -v y=$WY -v w=$WW -v h=$WH -v pw=$PW -v ph=$PH 'BEGIN{aw=w-44; ah=h-59-44; k=aw/pw; if (ah/ph<k) k=ah/ph; printf "%d %d %d %d", x+22+(aw-pw*k)/2, y+59+22+(ah-ph*k)/2, pw*k, ph*k}')"
  echo "editor ${WW}x$WH, picture at $CX,$CY ${CW}x$CH, says: $(puppet find "Screenshot with" 2>/dev/null | head -1 | cut -c1-120)"
}
locked() { kit hit 700 620 | grep -q "Shield\|loginwindow" && { echo "THE SCREEN IS LOCKED, what follows says nothing"; shot locked; }; }
at() { echo $(( CX + $1 * CW / PW )) $(( CY + $2 * CH / PH )); }
tool() { puppet axpress "$1" --exact --role AXButton >/dev/null 2>&1 || puppet clickon "$1" --exact >/dev/null 2>&1; sleep 0.3; }
esave() { # NAME
  local b; b=$(ls "$SH" | wc -l); puppet key cmd+s; for i in 1 2 3 4 5 6 7 8 9 10 11 12; do [ "$(ls "$SH" | wc -l)" -gt "$b" ] && break; sleep 0.3; done
  [ "$(ls "$SH" | wc -l)" -gt "$b" ] || { echo "nothing saved for $1"; shot "$1-nosave"; return 1; }
  sleep 0.4; cp "$(newest)" "$OUT/$1.png"; echo "$1: $(basename "$(newest)"), $(kit info "$OUT/$1.png"), editors left $(puppet windows Perch | grep -c Annotate)"
}
EN=0; PW=1000 PH=600
locked; section "the editor: nothing drawn"
kit tall 1000 600 "$OUT/ed-in.png"; edit "$OUT/ed-in.png"; shot editor; puppet ax | grep -E "AXButton|AXWindow" | head -40; esave ed-none && { kit where "$OUT/ed-none.png"; kit cmp "$OUT/ed-none.png" "$OUT/ed-in.png"; }
locked; section "the editor: every tool"
edit "$OUT/ed-in.png"
tool Arrow; puppet drag $(at 100 100) $(at 300 200) 0.4; tool Box; puppet drag $(at 350 80) $(at 550 200) 0.4; tool Highlight; puppet drag $(at 100 300) $(at 400 310) 0.5
tool Pixelate; puppet drag $(at 600 80) $(at 900 200) 0.4; tool Steps; puppet click $(at 150 450); sleep 0.4; puppet click $(at 250 450); sleep 0.4
tool Text; puppet click $(at 500 400); sleep 0.6; puppet type "Hello there"; sleep 0.4; shot editor-typing; puppet key return; sleep 0.4
puppet find "Screenshot with"; shot editor-marks; esave ed-marks
locked; section "the editor: undo, and undo after a crop"
edit "$OUT/ed-in.png"; tool Arrow; puppet drag $(at 100 100) $(at 300 200) 0.4; tool Box; puppet drag $(at 350 80) $(at 550 200) 0.4; tool Crop; puppet drag $(at 50 50) $(at 650 450) 0.5; sleep 0.4; echo "arrow, box, crop: $(puppet find "Screenshot with")"
puppet key cmd+z; sleep 0.4; echo "after one undo: $(puppet find "Screenshot with")"; shot undo-after-crop
puppet key cmd+shift+z; sleep 0.4; echo "after a redo key: $(puppet find "Screenshot with")"; esave ed-undo
locked; section "the editor: crop"
edit "$OUT/ed-in.png"; tool Crop; puppet drag $(at 100 100) $(at 400 300) 0.6; esave ed-crop && kit where "$OUT/ed-crop.png"
edit "$OUT/ed-in.png"; tool Crop; puppet drag $(at 400 300) $(at 100 100) 0.6; esave ed-crop-back && kit where "$OUT/ed-crop-back.png"
locked; section "the editor: is what is covered gone"
kit text "Card 4929 1234 5678 9012|Password hunter2 ok" 60 1000 260 "$OUT/ed-secret.png"; PH=260; edit "$OUT/ed-secret.png"; tool Pixelate; puppet drag $(at 5 5) $(at 990 250) 0.5; esave ed-secret-done; kit differs "$OUT/ed-secret-done.png" "$OUT/ed-secret.png" 0 0 1000 260
kit text "4929 1234 5678|hunter2" 110 1000 340 "$OUT/ed-big.png"; PH=340; edit "$OUT/ed-big.png"; tool Pixelate; puppet drag $(at 2 2) $(at 995 335) 0.5; esave ed-big-done
strings -n 6 "$OUT/ed-secret-done.png" | head -8; sips -g all "$OUT/ed-secret-done.png" | head -20
locked; section "the editor: words not finished, Esc, copy, pin, done"
PH=600; edit "$OUT/ed-in.png"; tool Text; puppet click $(at 300 300); sleep 0.6; puppet type "Not finished"; sleep 0.3; esave ed-words
edit "$OUT/ed-in.png"; tool Box; puppet drag $(at 350 80) $(at 550 200) 0.4; tool Text; puppet click $(at 300 300); sleep 0.5; puppet type "abc"; puppet key esc; sleep 0.4; echo "Esc while typing: $(puppet find "Screenshot with")"; puppet key esc; sleep 0.6; echo "Esc again: editors $(puppet windows Perch | grep -c Annotate), questions $(puppet count "Discard")"
edit "$OUT/ed-in.png"; tool Box; puppet drag $(at 350 80) $(at 550 200) 0.4; puppet axpress Copy --exact --role AXButton | tail -1; sleep 0.8; kit pb "$OUT/ed-clip.png"; puppet axpress Pin --exact --role AXButton | tail -1; sleep 1; puppet windows Perch | grep "layer 3 "; puppet key esc; sleep 0.4
for i in 1 2 3; do P3=$(puppet windows Perch | grep "layer 3 " | head -1); [ -n "$P3" ] || break; read -r fx fy fw fh <<< "$(echo "$P3" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\]/\1 \2 \3 \4/')"; puppet click $((fx + fw / 2)) $((fy + fh / 2)) 2; sleep 0.5; done; echo "pins left $(puppet windows Perch | grep -c "layer 3 ")"
locked; section "the editor: very tall and very large"
for s in "1000 12000" "1000 16000" "1000 20000" "7680 4320"; do set -- $s; kit tall $1 $2 "$HOME/big.png"; PW=$1 PH=$2; edit "$HOME/big.png"; esave "big-$1x$2" && kit where "$OUT/big-$1x$2.png"; rm -f "$OUT/big-$1x$2.png"; done
locked; section "a window with round corners, through the editor"
card titled; puppet key $K5; sleep 0.7; puppet key 2; sleep 0.9; puppet click 1400 400; sleep 1.2; save round-direct && kit alpha "$OUT/round-direct.png"; puppet key $K5; sleep 0.7; puppet key 2; sleep 0.9; puppet click 1400 400; sleep 1.2; puppet axpress Annotate --exact --role AXButton | tail -1; sleep 1.5; shot round-editor; esave round-edited && kit alpha "$OUT/round-edited.png"
free "after the editor"

rm -f "$OUT"/big-*.png; quit; card
