# Temporary: things seen once, looked at again, and the parts the first script covered with its own windows.
section "ready"
apple_keys_off
defaults write $D shots.enabled -bool true; defaults write $D shots.folder "$SH"; defaults write $D shots.freeze -bool true
defaults write $D clips.grabKey -bool true; defaults write $D screen.qrKey -bool true; defaults write $D screen.translateKey -bool true; defaults delete $D shots.keys 2>/dev/null
K3=cmd+shift+3 K4=cmd+shift+4 K5=cmd+shift+5
start; closewin; sleep 1; closewin; card
menu() { osascript -e 'tell application "Finder" to activate'; sleep 0.8; puppet click 105 14; sleep 0.9; puppet windows | grep -c "layer 101 "; }
section "a menu that is open"
puppet windows | awk '{print $1,$2}' > /dev/null
echo "menus before: $(menu)"; puppet windows | grep -v "Perch\|kit\|Control\|Window Server" | head -4; screencapture -x "$OUT/menu-apple.png"; puppet key $K3; sleep 0.3; echo "menus after the full key: $(puppet windows | grep -c 'layer 101 ')"; sleep 1; save menu-full; puppet key esc; sleep 0.4
echo "menus before: $(menu)"; puppet key $K4; for i in 1 2 3 4; do sleep 0.15; echo "after the area key: menus $(puppet windows | grep -c 'layer 101 '), covers $(overlays)"; done; sleep 0.6; shot menu-frozen-again; puppet drag 40 5 460 420 0.5; sleep 0.8; save menu-area-again; puppet key esc; sleep 0.4
quit; defaults write $D shots.freeze -bool false; start; closewin; sleep 1; closewin
echo "not frozen, menus before: $(menu)"; puppet key $K4; sleep 1; echo "menus $(puppet windows | grep -c 'layer 101 '), covers $(overlays)"; shot menu-live; puppet drag 40 5 460 420 0.5; sleep 0.8; save menu-area-live; puppet key esc; sleep 0.4; quit; defaults write $D shots.freeze -bool true
section "two pictures one after the other"
start; closewin; sleep 1; closewin; sleep 3
for g in 0.6 1.5 2.5 3.5; do puppet key $K3; sleep 1; save first >/dev/null; sleep $g; puppet key $K3; sleep 1; save "after-$g"; echo "   $g s after a Save, the pixel under the notch is $(kit px "$OUT/after-$g.png" 960 58)"; sleep 5; done
rm -f "$OUT/first.png"
echo "without a notice the pixel is: $(screencapture -x "$OUT/plain.png"; kit px "$OUT/plain.png" 960 58)"
section "text and codes, nothing in the way"
kit text "Invoice 4711|Total 1234.50 EUR" 40 700 200 "$HOME/words.png"; kit qr "https://example.com/perch?x=1" "$HOME/qr.png"
open -a TextEdit; sleep 2.5; puppet key cmd+n; sleep 1; osascript -e 'tell application "System Events" to tell process "TextEdit" to set position of window 1 to {60, 60}' >/dev/null 2>&1
qlmanage -p "$HOME/words.png" >/dev/null 2>&1 & sleep 2.5; Q=$(puppet windows | grep "^qlmanage" | head -1); read -r fx fy fw fh <<< "$(echo "$Q" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\]/\1 \2 \3 \4/')"; puppet click $((fx + fw / 2)) $((fy + 12)); sleep 0.5
osascript -e 'tell application "TextEdit" to activate'; sleep 0.3; puppet click $((fx + fw - 90)) $((fy + fh - 20)); sleep 0.5; echo "words at $Q, in front: $(puppet front)"
puppet key ctrl+opt+cmd+t; sleep 1; puppet drag $((fx + 6)) $((fy + 34)) $((fx + fw - 40)) $((fy + fh - 6)) 0.6; sleep 2; kit pb; shot words-grabbed
killall qlmanage; osascript -e 'tell application "TextEdit" to activate'; sleep 1; puppet click 200 300; sleep 0.3; echo "in front before: $(puppet front)"; puppet key ctrl+opt+cmd+t; sleep 0.8; puppet drag 1300 800 1500 900 0.4; sleep 1.5; echo "in front after a grab: $(puppet front)"; kit pbset "pasted words"; puppet key cmd+v; sleep 0.6; echo "⌘V after a grab, the document holds: \"$(osascript -e 'tell application "TextEdit" to get text of document 1')\""
osascript -e 'tell application "TextEdit" to activate'; sleep 0.8; puppet click 200 300; echo "in front before: $(puppet front)"; puppet key ctrl+opt+cmd+t; sleep 0.8; puppet key esc; sleep 0.8; echo "in front after Esc: $(puppet front)"; puppet type "xyz"; sleep 0.5; echo "typed after Esc, the document holds: \"$(osascript -e 'tell application "TextEdit" to get text of document 1')\""
osascript -e 'tell application "TextEdit" to activate'; sleep 0.8; puppet click 200 300; echo "for comparison, the screenshot key and Esc, before: $(puppet front)"; puppet key $K4; sleep 0.9; puppet key esc; sleep 0.6; echo "after: $(puppet front)"
osascript -e 'tell application "TextEdit" to quit saving no'; sleep 1
qlmanage -p "$HOME/qr.png" >/dev/null 2>&1 & sleep 2.5; Q=$(puppet windows | grep "^qlmanage" | head -1); read -r fx fy fw fh <<< "$(echo "$Q" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\]/\1 \2 \3 \4/')"
kit pbset before; puppet key ctrl+opt+cmd+b; sleep 1; puppet drag $((fx + 2)) $((fy + 28)) $((fx + fw - 2)) $((fy + fh - 2)) 0.6; sleep 1.8; kit pb; shot code-scanned; killall qlmanage
section "a window of another app, and the menu"
open -a TextEdit; sleep 2.5; puppet key cmd+n; sleep 1; Q=$(puppet windows TextEdit | grep "layer 0" | head -1); echo "$Q"; N=$(echo "$Q" | sed -E 's/.*#([0-9]+).*/\1/'); read -r fx fy fw fh <<< "$(echo "$Q" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\]/\1 \2 \3 \4/')"
puppet key $K5; sleep 0.8; puppet key 2; sleep 0.9; puppet click $((fx + fw / 2)) $((fy + fh / 2)); sleep 1.2; save win-textedit; screencapture -x -o -l$N "$OUT/win-textedit-ref.png"; kit info "$OUT/win-textedit.png"; kit info "$OUT/win-textedit-ref.png"; osascript -e 'tell application "TextEdit" to quit saving no'
B=$(puppet find "" --role AXMenuBarItem 2>/dev/null | tail -3); echo "$B"; read -r mx my <<< "$(echo "$B" | tail -1 | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\].*/\1 \2/')"; puppet rclick $((mx + 12)) 14; sleep 1; shot perch-menu
M=$(puppet center Screenshot --exact --role AXMenuItem 2>/dev/null); echo "Screenshot entry at $M"; [ -n "$M" ] && { puppet move $M; sleep 0.8; shot perch-menu-open; puppet clickon "Full Screen" --exact --role AXMenuItem | tail -1; sleep 1.6; save from-menu && { kit info "$OUT/from-menu.png"; screencapture -x "$OUT/ref2.png"; kit cmp "$OUT/from-menu.png" "$OUT/ref2.png"; }; }; puppet key esc esc
free "after the menu"
