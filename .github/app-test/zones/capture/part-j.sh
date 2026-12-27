# Temporary: what the last run left open.
section "ready"
apple_keys_off
defaults write $D shots.enabled -bool true; defaults write $D shots.folder "$SH"; defaults write $D shortcuts.enabled -bool true; mkdir -p "$SUP"; defaults write $D clips.grabKey -bool true; defaults write $D screen.qrKey -bool true
echo '[{"id":"latest","combo":{"code":32,"mods":6400},"action":{"kind":"feature","value":"tweak.latestShot"}}]' > "$SUP/shortcuts.json"
start; closewin; sleep 1; closewin; card
# frame: where the picture is, from what the editor itself says
frame() { local l; l=$(puppet find "Screenshot with" 2>/dev/null | head -1); read -r CX CY CW CH <<< "$(echo "$l" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/')"; [ -n "$CH" ] || { CX=960 CY=700 CW=0 CH=0; echo "NO EDITOR"; }; echo "picture at $CX,$CY ${CW}x$CH"; }
at() { echo $(( CX + $1 * CW / PW )) $(( CY + $2 * CH / PH )); }
tool() { puppet axpress "$1" --exact --role AXButton | tail -1; sleep 0.4; }
marks() { puppet find "Screenshot with" 2>/dev/null | head -1 | grep -o "with [0-9]* marks"; }
editors() { puppet windows Perch | grep -c Annotate; }
latest() { EN=$((EN + 1)); cp "$1" "$SH/Screenshot 2030-01-01 at 00.00.1$EN.png"; touch -t 203001010000.1$EN "$SH/Screenshot 2030-01-01 at 00.00.1$EN.png"; puppet key ctrl+opt+cmd+u; sleep 2.5; touch -t 202001010000.1$EN "$SH/Screenshot 2030-01-01 at 00.00.1$EN.png"; frame; }
esave() { local b; b=$(ls "$SH" | wc -l); puppet key cmd+s; for i in $(seq 1 12); do [ "$(ls "$SH" | wc -l)" -gt "$b" ] && break; sleep 0.3; done; [ "$(ls "$SH" | wc -l)" -gt "$b" ] || { echo "nothing saved for $1"; return 1; }; sleep 0.4; cp "$(newest)" "$OUT/$1.png"; echo "$1 saved, editors left $(editors)"; }
EN=0; PW=1000 PH=600; kit tall 1000 600 "$OUT/ed-in.png"
section "the editor: words, opened by the key"
latest "$OUT/ed-in.png"; bin/words focus; tool Text; bin/words focus; puppet click $(at 200 200); sleep 1; bin/words focus; puppet type "Hello there"; sleep 0.6; shot words-typed; echo "$(marks)"; bin/words focus
puppet click $(at 230 208); sleep 0.6; echo "after a click on the words:"; bin/words focus; puppet type "Second try"; sleep 0.6; shot words-typed-2; bin/words focus; puppet key return; sleep 0.5; echo "$(marks)"; bin/words focus; esave words-saved || puppet key cmd+w
section "the editor: words, opened from the thumbnail"
sleep 4; puppet key cmd+shift+4; sleep 1; puppet drag 300 300 1300 900 0.5; sleep 1.2; puppet axpress Annotate --exact --role AXButton | tail -1; sleep 2; frame; bin/words focus; tool Text; puppet click $(at 200 200); sleep 1; bin/words focus; puppet type "Hello there"; sleep 0.6; shot words-thumb; puppet key return; sleep 0.5; echo "$(marks)"; esave words-thumb-saved || puppet key cmd+w
section "the editor: Esc"
latest "$OUT/ed-in.png"; puppet key esc; sleep 0.8; echo "Esc on a new editor: editors $(editors)"; [ "$(editors)" = 0 ] && latest "$OUT/ed-in.png"; tool Box; puppet drag $(at 350 80) $(at 550 200) 0.4; echo "a box: $(marks)"; bin/words focus; puppet key esc; sleep 0.8; echo "Esc with a box: editors $(editors), windows: $(puppet windows Perch | grep "layer [0-9] " | head -3)"; shot esc-with-box; [ "$(editors)" = 0 ] || puppet key cmd+w
section "the editor: is what is covered gone"
cover() { edit_in="$1"; latest "$1"; tool Pixelate; puppet drag $(at 4 4) $(at $((PW - 4)) $((PH - 4))) 0.6; echo "$(marks)"; esave "$2" && kit differs "$OUT/$2.png" "$1" 6 6 $((PW - 12)) $((PH - 12)); }
kit text "4929 1234 5678|hunter2" 110 1000 340 "$OUT/ed-big.png"; PH=340; cover "$OUT/ed-big.png" cover-big
kit text "Card 4929 1234 5678 9012|Password hunter2 ok" 60 1000 260 "$OUT/ed-secret.png"; PH=260; cover "$OUT/ed-secret.png" cover-60
kit text "Card 4929 1234 5678 9012|Password hunter2 ok" 26 1000 120 "$OUT/ed-small.png"; PH=120; cover "$OUT/ed-small.png" cover-26
section "paste after a grab"
kit text "Invoice 4711" 60 700 160 "$HOME/words.png"; qlmanage -p "$HOME/words.png" >/dev/null 2>&1 & sleep 3; Q=$(puppet windows | grep "^qlmanage" | head -1); read -r fx fy fw fh <<< "$(echo "$Q" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\]/\1 \2 \3 \4/')"; echo "$Q"
open -a TextEdit; sleep 2.5; puppet key cmd+n; sleep 1; T=$(puppet windows TextEdit | grep "layer 0" | head -1); read -r tx ty tw th <<< "$(echo "$T" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\]/\1 \2 \3 \4/')"; [ -n "$th" ] && [ -n "$fh" ] || { echo "NO WINDOWS"; tx=600 ty=500 fx=600 fy=500 fw=300 fh=200; }; puppet click $((tx + 60)) $((ty + 140)); puppet type "Before "; sleep 0.4; echo "document: \"$(bin/words com.apple.TextEdit)\", front $(puppet front)"
puppet key ctrl+opt+cmd+t; sleep 1; puppet drag $((fx + fw / 3)) $((fy + fh - 60)) $((fx + fw - 4)) $((fy + fh - 4)) 0.5; sleep 2.5; kit pb; puppet key cmd+v; sleep 0.8; echo "Command-V: \"$(bin/words com.apple.TextEdit)\", front $(puppet front)"; shot paste-after-grab
puppet click $((tx + 60)) $((ty + 140)); sleep 0.5; puppet key cmd+v; sleep 0.8; echo "after a click in the document and Command-V: \"$(bin/words com.apple.TextEdit)\""; pkill -x TextEdit; pkill -x qlmanage; sleep 1
section "Perch's own menu"
card; pick() { # TEXT: right click on the icon, along the Screenshot line into its menu, then down to TEXT
  puppet rclick 1666 14; sleep 1; local m f; m=$(puppet center Screenshot --exact --role AXMenuItem 2>/dev/null); [ -n "$m" ] || { echo "no menu"; return 1; }
  puppet move $m; sleep 1; f=$(puppet center "$1" --exact --role AXMenuItem 2>/dev/null); read -r _ my <<< "$m"; read -r ix iy <<< "$f"; [ -n "$iy" ] && [ "$iy" -lt 1000 ] || { echo "no $1 in the menu"; puppet key esc esc; return 1; }; puppet move $((ix + 20)) $my; sleep 0.3; puppet move $ix $iy; sleep 0.4; [ "$1" = "Full Screen" ] && shot menu-pick; puppet click $ix $iy; sleep 1.2; echo "$1 at $f: covers $(overlays), thumbnail $(hud)"
}
pick "Full Screen"; save menu-full-screen && { screencapture -x "$OUT/ref2.png"; kit cmp "$OUT/menu-full-screen.png" "$OUT/ref2.png"; rm -f "$OUT/ref2.png"; }; sleep 5
pick Area; puppet drag 300 300 700 600 0.5; sleep 1; save menu-area && kit info "$OUT/menu-area.png"; sleep 5; pick Window; puppet key esc; sleep 0.6; pick Scrolling; puppet key esc; sleep 0.6; puppet axpress Cancel --exact --role AXButton 2>/dev/null | tail -1; sleep 0.6; free "after the menu"; quit
section "the phone page in Safari, in order"
sudo safaridriver --enable 2>&1 | head -3; mkdir -p "$HOME/safari-two"; guard 900 python3 -u "$Z/safari2.py" "$P" "$HOME/safari-two"; pkill -x safaridriver; ls "$HOME/safari-two" | head
crashes
