# Temporary: the editor, a second display, the phone page in the real app, the wheel, dictation.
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

locked; section "a second display with twice the pixels"
bin/vdisplay 1440 900 hidpi > "$OUT/vdisplay.txt" 2>&1 & VD=$!; sleep 4; cat "$OUT/vdisplay.txt"; kit mode2 1440 900; sleep 3; puppet screens; card; alive || fail "Perch is gone"
read -r SX SY <<< "$(osascript -l JavaScript -e 'ObjC.import("AppKit"); var s=$.NSScreen.screens; var o="none"; if (s.count>1) { var a=s.objectAtIndex(0).frame, b=s.objectAtIndex(1).frame; o=b.origin.x+" "+(a.size.height-b.origin.y-b.size.height) } o')"; echo "second display starts at $SX $SY"
if [ "$SX" != none ]; then
  puppet move $((SX + 700)) $((SY + 450)); puppet key $K4; sleep 1.2; echo "covers $(overlays)"; screencapture -x "$OUT/two-a.png" "$OUT/two-b.png"; puppet drag $((SX + 200)) $((SY + 300)) $((SX + 500)) $((SY + 500)) 0.5; sleep 1; save second && kit where "$OUT/second.png"
  puppet key $K4; sleep 1; puppet drag $((SX + 200)) $((SY + 300)) $((SX - 300)) $((SY + 500)) 0.5; sleep 1; save across && kit where "$OUT/across.png"
  puppet move $((SX + 700)) $((SY + 450)); puppet key $K3; sleep 1.2; save second-full && kit where "$OUT/second-full.png"; puppet move 600 600; puppet key $K3; sleep 1.2; save first-full && kit info "$OUT/first-full.png"
  A=$(clicks); puppet click $((SX + 700)) $((SY + 600)); sleep 0.3; [ "$(clicks)" -gt "$A" ] && pass "second display: a click reaches the app" || { fail "second display: a click is taken"; kit hit $((SX + 700)) $((SY + 600)); }
  puppet key $K4; sleep 0.9; kill $VD; sleep 3; echo "the display went away while choosing: covers $(overlays)"; puppet windows Perch | head -5; puppet key esc; sleep 0.6; echo "after Esc: covers $(overlays)"
fi
kill $VD 2>/dev/null; sleep 2; card; free "after the second display went"; quit; "$P" --freeze-check "$OUT/freeze" 2>&1 | head -30; for f in "$OUT"/freeze/*.png; do mv "$f" "$OUT/$(basename "$f")"; done

locked; section "the capture service does not answer"
start; closewin; R=$(pgrep -x replayd); echo "replayd $R"; puppet key $K4; sleep 1; puppet key esc; sleep 0.5; R=$(pgrep -x replayd | head -1)
sudo kill -STOP $R; puppet key $K4; sleep 2; echo "covers $(overlays)"; puppet windows Perch | head -4; A=$(clicks); puppet click 700 620; sleep 0.4; echo "clicks that arrived: $(( $(clicks) - A ))"; kit hit 700 620; sleep 6; A=$(clicks); puppet click 700 620; sleep 0.4; echo "8 seconds later, clicks that arrived: $(( $(clicks) - A ))"; puppet key esc; sleep 0.5; A=$(clicks); puppet click 700 620; sleep 0.4; echo "after Esc, clicks that arrived: $(( $(clicks) - A ))"
puppet key $K4; sleep 1; echo "the key again: covers $(overlays)"; puppet key esc; sudo kill -CONT $R; sleep 3; puppet key esc; echo "it answers again: covers $(overlays)"; puppet key $K4; sleep 1.2; echo "the key: covers $(overlays)"; puppet key esc; sleep 0.5; free "after the service came back"

locked; section "pictures from a phone, in the app"
quit; kit tall 900 600 "$HOME/phone.png"; mkdir -p "$HOME/fromphone"; defaults write $D carrier.enabled -bool true; defaults write $D carrier.folder "$HOME/fromphone"; start; closewin; sleep 1; lsof -nP -iTCP:47626 -sTCP:LISTEN | sed 1d; CK=$(defaults read $D carrier.key); echo "key: ${#CK} letters"
flip() { # TEXT: clicks the switch on the line of that text
  local y l; y=$(puppet center "$1" | awk '{print $2}'); l=$(puppet ax | grep AXCheckBox | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk -v y="$y" '{d=$2+$4/2-y; if (d<0) d=-d; if (d<16) {print int($1+$3/2), int($2+$4/2); exit}}'); echo "switch of \"$1\" at $l"; [ -n "$l" ] && puppet click $l
}
ask() { curl -s -m 6 -o /dev/null -w '%{http_code}' "$@"; }
echo "hello $(ask "http://127.0.0.1:47626/hello?k=$CK"), by address $(ask "http://$(ipconfig getifaddr en0):47626/hello?k=$CK"), by name $(ask "http://$(scutil --get LocalHostName).local:47626/hello?k=$CK")"
curl -s -m 8 -H 'Content-Type: image/png' --data-binary "@$HOME/phone.png" "http://127.0.0.1:47626/send?k=$CK&name=My+Photo+1.png&n=1&batch=a1" | cut -c1-200; echo; sleep 0.8; shot arrival-1; sleep 1.2; shot arrival-2; free "while a picture arrives"; sleep 3; shot arrival-3; ls "$HOME/fromphone"; free "after a picture arrived"
rm -rf "$HOME/fromphone"; echo "folder gone: $(curl -s -m 8 --data-binary "@$HOME/phone.png" "http://127.0.0.1:47626/send?k=$CK&name=b.png" | cut -c1-200)"; ls "$HOME/fromphone" 2>&1 | head -3; mkdir -p "$HOME/fromphone"; chmod 555 "$HOME/fromphone"; echo "read only: $(curl -s -m 8 --data-binary "@$HOME/phone.png" "http://127.0.0.1:47626/send?k=$CK&name=c.png" | cut -c1-200)"; chmod 755 "$HOME/fromphone"
settings Carrier; shot carrier-pane; puppet axpress "New Code" --exact --role AXButton | tail -1; sleep 1; echo "the old key: $(ask "http://127.0.0.1:47626/hello?k=$CK")"; CK=$(defaults read $D carrier.key); echo "the new key: $(ask "http://127.0.0.1:47626/hello?k=$CK")"
( head -c 40000000 /dev/zero | curl -s -m 60 --limit-rate 500k -o /dev/null -w 'the upload that was cut: %{http_code} after %{time_total}s\n' --data-binary @- "http://127.0.0.1:47626/send?k=$CK&name=slow.jpg" > "$OUT/cut.txt" 2>&1 ) & sleep 2
flip "Receive pictures from a phone"; sleep 1.5; echo "switched off: enabled $(defaults read $D carrier.enabled), port: $(lsof -nP -iTCP:47626 | sed 1d | wc -l) lines, hello $(ask "http://127.0.0.1:47626/hello?k=$CK")"; sleep 1; cat "$OUT/cut.txt"; ls /tmp "$TMPDIR" | grep perch-carrier; closewin
quit; defaults write $D carrier.enabled -bool true; nc -lk 47626 >/dev/null 2>&1 & NC=$!; sleep 0.5; start; settings Carrier; shot carrier-port-taken; kill $NC; sleep 4; echo "the port is free again: $(ask "http://127.0.0.1:47626/hello?k=$CK")"; closewin
sleep 2; restart; echo "after a restart: $(ask "http://127.0.0.1:47626/hello?k=$CK")"; quit; echo "after quit: $(ask "http://127.0.0.1:47626/hello?k=$CK")"; start; force; echo "after kill -9: $(ask "http://127.0.0.1:47626/hello?k=$CK")"; defaults write $D carrier.enabled -bool false

locked; section "the wheel"
wheels() { ps -axo pid,ppid,comm | grep -i "PerchWheel\|Grape" | grep -v grep; }
defaults write $D wheel.enabled -bool true; start; closewin; sleep 3; echo "switched on: $(wheels)"; settings Wheel; shot wheel-pane; puppet ax | grep AXCheckBox | head; closewin
open -R "$OUT/ed-in.png"; sleep 2.5; F=$(AXAPP=com.apple.finder puppet find ed-in.png | head -3); echo "$F"; read -r fx fy <<< "$(AXAPP=com.apple.finder puppet center ed-in.png 2>/dev/null)"
if [ -n "$fx" ]; then puppet mousedown $fx $fy; for i in $(seq 1 20); do puppet mousedrag $((fx + i * 12)) $((fy + i * 8)); done; puppet down shift; sleep 0.2; puppet up shift; sleep 1.2; for i in 1 2 3; do puppet mousedrag $((fx + 240 + i)) $((fy + 160)); sleep 0.2; done; shot wheel-open; puppet windows | head -6; puppet mouseup $((fx + 240)) $((fy + 160)); sleep 2; shot wheel-after; fi
osascript -e 'tell application "Finder" to close every window' >/dev/null
quit; defaults write $D wheel.enabled -bool false; sleep 2; echo "at the end: $(wheels)"

locked; section "dictation, without a model"
doc() { osascript -e 'with timeout of 10 seconds' -e 'tell application "TextEdit" to get text of document 1' -e 'end timeout' 2>&1; }
both() { screencapture -x "$OUT/$1-main.png" "$OUT/$1-second.png"; echo "pictures $1"; }
defaults write $D dictation.enabled -bool true; start; closewin; open -a TextEdit; sleep 2.5; puppet key cmd+n; sleep 1; kit mod 54 100010 1.5 & HK=$!; sleep 0.9; shot dictation-no-model; wait $HK; sleep 1; shot dictation-no-model-2; closewin
section "dictation, with the model"
quit; guard 300 "$P" --speech-fetch "$HOME/speech" | tail -3
if [ -d "$HOME/speech/parakeet-ultra-1" ]; then
  mkdir -p "$SUP/Speech"; cp -Rc "$HOME/speech/parakeet-ultra-1" "$SUP/Speech/"; bin/vdisplay 1440 900 > "$OUT/vdisplay2.txt" 2>&1 & VD=$!; sleep 4; puppet screens; sound list
  start; closewin; osascript -e 'tell application "TextEdit" to activate'; sleep 1; kit pbset "my clipboard"; helpers() { ps -axo pid,ppid,comm | grep -i "PerchListen" | grep -v grep; }
  kit mod 54 100010 0.12; sleep 1; both dictation-tapped; puppet key esc; sleep 0.6; both dictation-esc; echo "document after a tap and Esc: \"$(doc)\""
  ( sleep 0.5; say "Please move the team meeting to Thursday at three." ) & kit mod 54 100010 4.5; sleep 0.15; both dictation-writing; sleep 3; echo "held: \"$(doc)\""; kit pb
  kit mod 54 100010 0.12; sleep 0.4; say "This one is without hands."; both dictation-handsfree; puppet key return; sleep 3; echo "hands-free, then Return: \"$(doc)\""
  kit mod 54 100010 0.12; sleep 0.4; say "The first sentence is about the garden and the second sentence is about the kitchen. After that we talk about the weather in the north, the price of the train and the size of the new house near the river."; kit mod 54 100010 0.12; sleep 5; echo "long, ended by a tap: \"$(doc)\""; kit pb
  kit mod 54 100010 0.31; sleep 1; both dictation-short; echo "held for a third of a second: \"$(doc | tail -c 60)\""; kit mod 54 100010 2; sleep 2; shot dictation-silence; echo "held in silence: \"$(doc | tail -c 60)\""
  kit mod 54 100010 0.12; sleep 0.4; say "These words go to another window."; card; osascript -e 'tell application "Finder" to activate'; sleep 0.6; both dictation-other-app; puppet key return; sleep 3; echo "the front app changed: document \"$(doc | tail -c 60)\""; kit pb; osascript -e 'tell application "TextEdit" to activate'; sleep 1
  ( sleep 0.3; say "One two three four five." ) & kit mod 54 100010 3; kit mod 54 100010 2; sleep 2.5; echo "the key again while the words are written: \"$(doc | tail -c 60)\""
  quit; sudo sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" "UPDATE access SET auth_value=0 WHERE service='kTCCServiceMicrophone' AND client='dev.perch.Perch'"; killall tccd; sleep 1; start; closewin; osascript -e 'tell application "TextEdit" to activate'; sleep 0.8; kit mod 54 100010 1.5; sleep 1; shot dictation-no-microphone; osascript -e 'tell application "System Settings" to quit'
  sudo sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" "UPDATE access SET auth_value=2 WHERE service='kTCCServiceMicrophone' AND client='dev.perch.Perch'"; killall tccd; echo "helper: $(helpers)"; kill $VD
fi
osascript -e 'tell application "TextEdit" to quit saving no'; quit; defaults write $D dictation.enabled -bool false

locked; section "end"
rm -f "$OUT"/big-*.png; crashes; tail -20 "$OUT/perch-err.log"
