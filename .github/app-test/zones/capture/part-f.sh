# Temporary: what the repeats left open.
section "ready"
apple_keys_off
defaults write $D shots.enabled -bool true; defaults write $D shots.folder "$SH"; defaults write $D clips.grabKey -bool true; defaults write $D screen.qrKey -bool true; defaults write $D screen.translateKey -bool true
defaults write $D wheel.enabled -bool false 2>/dev/null
start; closewin; sleep 1; closewin; card
doc() { puppet ax TextEdit 12 2>/dev/null | grep -m1 AXTextArea | sed -E 's/.*value="([^"]*)".*/\1/'; }
section "keys after the grab"
open -a TextEdit; sleep 2.5; puppet key cmd+n; sleep 1; puppet windows TextEdit | grep "layer 0" | head -2
Q=$(puppet windows TextEdit | grep "layer 0" | head -1); read -r fx fy fw fh <<< "$(echo "$Q" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\]/\1 \2 \3 \4/')"
tx=$((fx + 200)); ty=$((fy + 200)); puppet click $tx $ty; puppet type "one "; sleep 0.5; echo "in front: $(puppet front), the document: \"$(doc)\""
for k in t b; do
  puppet click $tx $ty; sleep 0.4; puppet key ctrl+opt+cmd+$k; sleep 0.9; puppet key esc; sleep 1; echo "key $k then Esc, in front: $(puppet front)"; puppet type "esc$k "; sleep 0.6; echo "   typed \"esc$k\", the document: \"$(doc)\""; shot "typed-after-esc-$k"
  puppet click $tx $ty; sleep 0.4; puppet key ctrl+opt+cmd+$k; sleep 0.9; puppet drag 1300 800 1500 900 0.4; sleep 2; echo "key $k then a box, in front: $(puppet front)"; puppet type "box$k "; sleep 0.6; echo "   typed \"box$k\", the document: \"$(doc)\""
  sleep 4; echo "   4 s later, in front: $(puppet front)"
done
puppet click $tx $ty; sleep 0.4; puppet key cmd+shift+4; sleep 0.9; puppet key esc; sleep 0.6; echo "for comparison the area key and Esc, in front: $(puppet front)"; puppet type "shot "; sleep 0.6; echo "   the document: \"$(doc)\""
puppet key cmd+a; puppet key delete; puppet key cmd+w; sleep 0.8; puppet key cmd+q; sleep 1
section "Perch's own menu"
card; screencapture -x "$OUT/bar.png"
I=$(puppet ax $D 2 | grep AXMenuBarItem | tail -3); echo "$I"; bx=$(echo "$I" | grep -E '\[1[0-9]{3},' | tail -1 | sed -E 's/.*\[([0-9]+),([0-9-]+) ([0-9]+)x.*/\1+\3\/2/' | bc); bx=${bx:-1665}; echo "the icon at $bx"
puppet rclick $bx 14; sleep 1; shot perch-menu
M=$(puppet center Screenshot --exact --role AXMenuItem 2>/dev/null); echo "Screenshot entry at ${M:-nowhere}"
if [ -n "$M" ]; then
  puppet move $M; sleep 1; shot perch-menu-open; puppet ax $D 6 2>/dev/null | grep AXMenuItem | head -40
  F=$(puppet center "Full Screen" --exact --role AXMenuItem 2>/dev/null); echo "Full Screen at ${F:-nowhere}"; [ -n "$F" ] && { puppet click $F; sleep 1.8; save from-menu && { screencapture -x "$OUT/ref2.png"; kit cmp "$OUT/from-menu.png" "$OUT/ref2.png"; }; }
  sleep 5; puppet rclick $bx 14; sleep 1; puppet move $M; sleep 1; A=$(puppet center "Area" --exact --role AXMenuItem 2>/dev/null); echo "Area at ${A:-nowhere}"; [ -n "$A" ] && { puppet click $A; sleep 1.2; echo "covers $(overlays)"; puppet drag 300 300 700 600 0.4; sleep 1; save area-from-menu && kit info "$OUT/area-from-menu.png"; }
fi
puppet key esc esc; sleep 0.5; free "after the menu"
quit
section "the phone page in Safari"
sudo safaridriver --enable 2>&1 | head -3
mkdir -p "$HOME/safari-in" "$HOME/send"; "$P" --carrier-serve "$HOME/safari-in" --port 47701 > "$OUT/serve2.txt" 2>&1 & SV=$!; sleep 3; KEY=$(awk '/^key/{print $2}' "$OUT/serve2.txt"); rm -f "$OUT/serve2.txt"; echo "key of ${#KEY} letters"
kit tall 400 300 "$HOME/send/My Photo 1.png"; echo "not a picture" > "$HOME/send/My Photo 2.png"; kit tall 500 300 "$HOME/send/My Photo 3.png"
guard 420 python3 -u "$Z/safari.py" "http://127.0.0.1:47701" "$KEY" "$HOME/send/My Photo 1.png" "$HOME/send/My Photo 2.png" "$HOME/send/My Photo 3.png" 2>&1 | sed "s/$KEY/<key>/g"
shot safari; kill $SV; echo "arrived:"; ls "$HOME/safari-in"
