# Temporary: the screenshot tool, and the phone page's server.
section "ready"
apple_keys_off
system_profiler SPAudioDataType 2>/dev/null | head -40
defaults read "$HOME/Library/Group Containers/group.com.apple.replayd/ScreenCaptureApprovals.plist" 2>&1 | head -20
defaults write $D shots.enabled -bool true; defaults write $D shots.folder "$SH"
defaults write $D clips.grabKey -bool true; defaults write $D screen.qrKey -bool true; defaults write $D screen.translateKey -bool true; defaults write $D tools.colorKey -bool true
defaults write $D shortcuts.enabled -bool true; mkdir -p "$SUP"
echo '[{"id":"latest","combo":{"code":32,"mods":6400},"action":{"kind":"feature","value":"tweak.latestShot"}},{"id":"pinlast","combo":{"code":35,"mods":6400},"action":{"kind":"feature","value":"shot.pin"}}]' > "$SUP/shortcuts.json"
start; closewin; card
K3=cmd+shift+3 K4=cmd+shift+4 K5=cmd+shift+5
puppet key $K4; sleep 1.2
if [ "$(overlays)" = 0 ]; then
  note "the Apple keys are not free, other keys are used"; puppet key esc; sleep 0.5; quit
  defaults write $D shots.keys -data "$(data '{"combos":{"full":{"code":20,"mods":6400},"area":{"code":21,"mods":6400},"picker":{"code":23,"mods":6400}},"cleared":[]}')"
  K3=ctrl+opt+cmd+3 K4=ctrl+opt+cmd+4 K5=ctrl+opt+cmd+5; start; closewin; puppet key $K4; sleep 1.2
fi
echo "covers after the area key: $(overlays)"; shot area-cover; puppet windows Perch
puppet key esc; sleep 0.5; echo "covers after Esc: $(overlays)"; free "Esc before a drag"

section "area, against screencapture"
screencapture -x "$OUT/ref.png"; kit info "$OUT/ref.png"; kit where "$OUT/ref.png"
area() { # NAME x1 y1 x2 y2
  local mx=$(( $2 < $4 ? $2 : $4 )) my=$(( $3 < $5 ? $3 : $5 ))
  puppet key $K4; sleep 0.9; puppet drag $2 $3 $4 $5 0.5; sleep 0.8
  save "$1" || { shot "$1-failed"; puppet windows Perch; return 1; }
  echo "   chosen $(( $2 > $4 ? $2 - $4 : $4 - $2 ))x$(( $3 > $5 ? $3 - $5 : $5 - $3 )) at $mx,$my"; echo "   $(kit where "$OUT/$1.png")"; echo "   $(kit cmp "$OUT/$1.png" "$OUT/ref.png" $mx $my)"
}
area a-down-right 600 400 900 600
area a-up-left 900 600 600 400
area a-down-left 900 400 600 600
area a-up-right 600 600 900 400
sleep 3; area a-over-thumbnail 800 60 1100 300
sleep 3; area a-top-left-edge 0 0 200 150
area a-bottom-right-edge 1700 900 1919 1079
puppet key $K4; sleep 0.9; puppet drag 1700 900 1919.9 1079.9 0.5; sleep 0.8; save a-very-edge && { kit where "$OUT/a-very-edge.png"; kit cmp "$OUT/a-very-edge.png" "$OUT/ref.png" 1700 900; }
area a-past-the-edge 1700 850 1925 1085
area a-wide 0 500 1919 520
area a-tiny-8 500 500 508 508
area a-odd 501 503 614 640
puppet key $K4; sleep 0.9; puppet drag 500 500 505 505 0.3; sleep 0.6; echo "5x5: covers $(overlays), thumbnail buttons $(hud)"; free "after 5x5"

section "Esc and clicks"
puppet key $K4; sleep 0.9; puppet click 960 540; sleep 0.5; echo "click without a drag: covers $(overlays), thumbnail $(hud)"; free "after a click without a drag"
puppet key $K4 esc; sleep 0.2; echo "Esc at once: covers $(overlays)"; sleep 1; echo "a second later: $(overlays)"; free "after Esc at once"
puppet key $K4; sleep 0.9; puppet mousedown 600 400; for i in 1 2 3 4 5; do puppet mousedrag $((600 + i * 30)) $((400 + i * 20)); done; shot during-drag; puppet key esc; sleep 0.3; echo "Esc during a drag: covers $(overlays)"; puppet mouseup 750 500; sleep 0.8; echo "after let go: covers $(overlays), thumbnail $(hud)"; free "after Esc during a drag"
puppet key $K4; sleep 0.9; puppet rclick 960 540; sleep 0.4; echo "right click: covers $(overlays)"; free "after a right click"
puppet key $K4 $K4; sleep 1.2; echo "the key twice: covers $(overlays)"; puppet key $K4; sleep 1.2; echo "and once more later: covers $(overlays)"; puppet key esc; sleep 0.5; echo "Esc: $(overlays)"; free "after the key three times"
for i in 1 2 3 4 5 6; do puppet key $K4 esc; done; sleep 1.2; echo "six times key and Esc: covers $(overlays)"; free "after six times key and Esc"
puppet key $K4; sleep 0.9; puppet key $K3; sleep 1.2; echo "full key while choosing: covers $(overlays)"; save full-while-choosing && kit cmp "$OUT/full-while-choosing.png" "$OUT/ref.png"; free "after full while choosing"

section "whole screen, twice in one second, folders"
sleep 3; puppet key $K3; sleep 1; save full && { kit info "$OUT/full.png"; kit cmp "$OUT/full.png" "$OUT/ref.png"; }
for i in 1 2 3 4; do puppet key $K3; sleep 0.35; puppet axpress Save --exact --role AXButton > /dev/null 2>&1; done; sleep 1; ls -T -l "$SH" | tail -6 | cut -c30-
puppet key $K3; sleep 1; puppet axpress Copy --exact --role AXButton | tail -1; sleep 0.6; shot hud-copied; kit pb "$OUT/clip.png"; kit cmp "$OUT/clip.png" "$OUT/ref.png"
chmod 555 "$SH"; puppet key $K3; sleep 1; puppet axpress Save --exact --role AXButton | tail -1; sleep 0.8; shot save-readonly; echo "thumbnail still there: $(hud)"; chmod 755 "$SH"
mv "$SH" "$SH.away"; sleep 2; puppet key $K3; sleep 1; puppet axpress Save --exact --role AXButton | tail -1; sleep 0.8; shot save-missing; ls -l "$HOME/Desktop" | tail -3; mv "$SH.away" "$SH"
rm -f "$HOME/Desktop"/Screenshot*.png

section "the picker"
puppet key $K5; sleep 0.9; shot picker; puppet windows Perch | head -5; puppet key esc; sleep 0.4; echo "after Esc: $(puppet count "Area screenshot")"; free "after the picker, Esc"
puppet key $K5; sleep 0.7; puppet key $K5; sleep 0.5; echo "key twice closes: $(puppet count "Area screenshot")"
puppet key $K5; sleep 0.7; puppet click 300 300; sleep 0.5; echo "a click elsewhere closes: $(puppet count "Area screenshot")"
puppet key $K5; sleep 0.7; puppet key 3; sleep 1; save picker-full && kit cmp "$OUT/picker-full.png" "$OUT/ref.png"

section "a window"
card titled; W=$(grep "titled window" "$OUT/card.txt" | awk '{print $3}'); screencapture -x -o -l$W "$OUT/win-ref.png"
puppet key $K5; sleep 0.7; puppet key 2; sleep 0.9; puppet move 1400 400; sleep 0.4; shot window-choosing; puppet click 1400 400; sleep 1; save win && { kit alpha "$OUT/win.png"; kit alpha "$OUT/win-ref.png"; kit cmp "$OUT/win.png" "$OUT/win-ref.png"; }
puppet key $K5; sleep 0.7; puppet key 2; sleep 0.9; puppet key esc; sleep 0.4; echo "Esc: covers $(overlays)"; free "after window, Esc"
osascript -e 'tell application "Finder" to make new Finder window' >/dev/null 2>&1; sleep 1.5; shot finder
puppet key $K5; sleep 0.7; puppet key 2; sleep 0.9
F=$(puppet windows Finder | grep "layer 0" | head -1); echo "$F"; read -r fx fy fw fh <<< "$(echo "$F" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\]/\1 \2 \3 \4/')"
puppet click $((fx + fw / 2)) $((fy + fh / 2)); sleep 1; save win-finder && kit alpha "$OUT/win-finder.png"

section "with a menu open"
osascript -e 'tell application "Finder" to activate'; sleep 0.8; puppet click 105 14; sleep 0.8; shot menu-open; puppet key $K4; sleep 1; shot menu-frozen; puppet drag 60 0 460 420 0.5; sleep 0.8; save menu-area; puppet key esc; sleep 0.3
osascript -e 'tell application "Finder" to close every window'; free "after the menu"

section "from the menu on the dock"
puppet rclick 960 1040; sleep 1; shot dock-menu; puppet find Screenshot --role AXMenuItem | head -8; puppet axpress Screenshot --exact --role AXMenuItem | tail -1; sleep 0.6; puppet axpress "Full Screen" --exact --role AXMenuItem | tail -1; sleep 1.5; save from-menu && kit cmp "$OUT/from-menu.png" "$OUT/ref.png"; puppet key esc esc; free "after the menu capture"

section "scrolling"
card nocard long; cat "$OUT/card.txt"
puppet key $K5; sleep 0.7; puppet key 4; sleep 0.9; shot scroll-choose; puppet drag 105 200 795 740 0.6; sleep 1; shot scroll-begun; puppet windows Perch | head -4
for i in $(seq 1 24); do puppet scroll 450 500 -80; sleep 0.45; done; shot scroll-later; puppet axpress Done --exact --role AXButton | tail -1; sleep 1.5; save scrolled && { kit info "$OUT/scrolled.png"; kit rows "$OUT/scrolled.png" 20; }
puppet key $K5; sleep 0.7; puppet key 4; sleep 0.9; puppet drag 105 200 795 740 0.6; sleep 1; puppet key esc; sleep 0.5; echo "Esc while it scrolls: Done buttons $(puppet count Done --exact --role AXButton)"; puppet key $K4; sleep 0.8; echo "area key while it scrolls: covers $(overlays)"; puppet axpress Cancel --exact --role AXButton | tail -1; sleep 0.6; puppet windows Perch
card; free "after a cancelled scrolling capture"

section "text, codes, colors"
kit qr "https://example.com/perch?x=1" "$OUT/qr.png"; kit text "Invoice 4711|Total 1234.50 EUR" 40 700 200 "$OUT/words.png"
open -a TextEdit; sleep 3; puppet key cmd+n; sleep 1.2; echo "in front: $(puppet front)"
qlmanage -p "$OUT/words.png" >/dev/null 2>&1 & sleep 2.5; shot words; Q=$(puppet windows | grep -i "qlmanage" | grep -v " 0x0" | head -1); echo "$Q"; read -r fx fy fw fh <<< "$(echo "$Q" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\]/\1 \2 \3 \4/')"
echo "in front: $(puppet front)"; puppet key ctrl+opt+cmd+t; sleep 1; shot grab; puppet drag $((fx + 4)) $((fy + 30)) $((fx + fw - 4)) $((fy + fh - 4)) 0.5; sleep 2; kit pb; shot grabbed; echo "in front after: $(puppet front)"; puppet windows Perch | head -5
puppet key ctrl+opt+cmd+t; sleep 0.8; puppet click 300 600; sleep 0.5; echo "a click without a drag: windows at layer 1000: $(puppet windows Perch | grep -c 'layer 1000')"; puppet key esc; sleep 0.4; echo "Esc: $(puppet windows Perch | grep -c 'layer 1000'), in front: $(puppet front)"
puppet key ctrl+opt+cmd+l; sleep 0.9; puppet drag $((fx + 4)) $((fy + 30)) $((fx + fw - 4)) $((fy + fh - 4)) 0.5; sleep 4; shot translate; puppet find "Invoice" | head -3; closewin; closewin
killall qlmanage; qlmanage -p "$OUT/qr.png" >/dev/null 2>&1 & sleep 2.5; Q=$(puppet windows | grep -i "qlmanage" | head -1); read -r fx fy fw fh <<< "$(echo "$Q" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\]/\1 \2 \3 \4/')"
kit pbset before; puppet key ctrl+opt+cmd+b; sleep 0.9; puppet drag $((fx + 2)) $((fy + 28)) $((fx + fw - 2)) $((fy + fh - 2)) 0.5; sleep 1.5; kit pb; shot scanned; killall qlmanage
osascript -e 'tell application "TextEdit" to quit saving no'; card
kit pbset before; puppet key ctrl+opt+cmd+c; sleep 1; puppet move 700 600; sleep 0.4; shot color; puppet click 700 600; sleep 1; kit pb; echo "the card there: $(printf '#%02X%02X%02X' $((700 & 255)) $((600 & 255)) $(((700 >> 8) << 4 | (600 >> 8))))"; free "after the color picker"
puppet key ctrl+opt+cmd+c; sleep 1; puppet key esc; sleep 0.6; free "after the color picker, Esc"

section "pins"
puppet key $K4; sleep 0.9; puppet drag 400 700 700 900 0.4; sleep 0.8; puppet axpress Pin --exact --role AXButton | tail -1; sleep 1; puppet windows Perch | grep "layer 3 "; shot pinned; screencapture -x -R400,700,300,200 "$OUT/pin-look.png"; kit where "$OUT/pin-look.png"
puppet key ctrl+opt+cmd+p; sleep 0.8; echo "pins: $(puppet windows Perch | grep -c 'layer 3 ')"; puppet rclick 500 800; sleep 0.8; shot pin-menu; puppet axpress "Save" --exact --role AXMenuItem | tail -1; sleep 0.6; puppet rclick 500 800; sleep 0.8; puppet axpress "Save" --exact --role AXMenuItem | tail -1; sleep 0.8; ls -t "$SH" | head -3
puppet click 500 800; sleep 0.3; puppet key esc; sleep 0.5; echo "after Esc: $(puppet windows Perch | grep -c 'layer 3 ')"; puppet click 520 820 2; sleep 0.5; echo "after a double click: $(puppet windows Perch | grep -c 'layer 3 ')"; free "after the pins" 500 800

section "the server for the phone page"
mkdir -p "$HOME/carrier"; "$P" --carrier-serve "$HOME/carrier" --port 47700 > "$OUT/serve.txt" 2>&1 & SV=$!; sleep 3; cat "$OUT/serve.txt" | sed 's/key .*/key (hidden)/'
KEY=$(awk '/^key/{print $2}' "$OUT/serve.txt"); lsof -nP -a -p $SV -iTCP | tail -3
python3 "$Z/door.py" 47700 "$KEY" "$HOME/carrier" 2>&1 | sed "s/$KEY/<key>/g" | tee "$OUT/door.txt"
IP=$(ipconfig getifaddr en0); echo "by the address of en0: $(curl -s -m 5 -o /dev/null -w '%{http_code}' "http://$IP:47700/?k=$KEY")"
curl -s -m 5 "http://127.0.0.1:47700/?k=$KEY" | sed "s/$KEY/0123456789abcdef0123456789abcdef/g" > "$OUT/page.html"
kill $SV; tail -5 "$OUT/serve.txt" | sed "s/$KEY/<key>/g"; sed -i '' "s/$KEY/<key>/g" "$OUT/serve.txt"

section "macOS asks about the screen again"
quit; AP="$HOME/Library/Group Containers/group.com.apple.replayd/ScreenCaptureApprovals.plist"; plutil -p "$AP" | head; mv "$AP" "$AP.away"; killall replayd; sleep 1; start; closewin; card
puppet key $K4; sleep 3; shot asks; puppet windows | head -12; kit hit 960 540; echo "covers $(overlays)"
AXAPP=com.apple.UserNotificationCenter puppet ax com.apple.UserNotificationCenter 6 2>&1 | head -30
C=$(AXAPP=com.apple.UserNotificationCenter puppet center Allow 2>/dev/null); echo "Allow is at: $C"
[ -n "$C" ] && { kit hit $C; puppet click $C; sleep 2; shot asks-clicked; puppet windows | head -8; echo "covers $(overlays)"; }
puppet key esc; sleep 1; echo "after Esc: covers $(overlays)"; shot asks-after-esc; puppet windows | head -6
puppet key $K4; sleep 2; echo "the key again: covers $(overlays)"; shot asks-again; puppet key esc; sleep 1; free "after the question"

section "end"
cpu; crashes; tail -20 "$OUT/perch-err.log"
