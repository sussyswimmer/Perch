# Temporary: a second display, the phone page in the real app, the wheel, dictation.
section "ready"
apple_keys_off
defaults write $D shots.enabled -bool true; defaults write $D shots.folder "$SH"; defaults write $D shortcuts.enabled -bool true; mkdir -p "$SUP"
echo '[{"id":"latest","combo":{"code":32,"mods":6400},"action":{"kind":"feature","value":"tweak.latestShot"}},{"id":"pinlast","combo":{"code":35,"mods":6400},"action":{"kind":"feature","value":"shot.pin"}}]' > "$SUP/shortcuts.json"
defaults write $D shots.keys -data "$(data '{"combos":{"full":{"code":20,"mods":6400},"area":{"code":21,"mods":6400},"picker":{"code":23,"mods":6400}},"cleared":[]}')"
K3=ctrl+opt+cmd+3 K4=ctrl+opt+cmd+4 K5=ctrl+opt+cmd+5
start; closewin; card

locked() { kit hit 700 620 | grep -q "Shield\|loginwindow" && { echo "THE SCREEN IS LOCKED, what follows says nothing"; shot locked; }; }
kit tall 1000 600 "$OUT/ed-in.png"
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
puppet key cmd+w
quit; defaults write $D wheel.enabled -bool false; sleep 2; echo "at the end: $(wheels)"

locked; section "dictation, without a model"
doc() { bin/words com.apple.TextEdit; }
both() { screencapture -x "$OUT/$1-main.png" "$OUT/$1-second.png"; echo "pictures $1"; }
defaults write $D dictation.enabled -bool true; start; closewin; open -a TextEdit; sleep 2.5; puppet key cmd+n; sleep 1; kit mod 54 100010 1.5 & HK=$!; sleep 0.9; shot dictation-no-model; wait $HK; sleep 1; shot dictation-no-model-2; closewin
section "dictation, with the model"
quit; guard 300 "$P" --speech-fetch "$HOME/speech" | tail -3
if [ -d "$HOME/speech/parakeet-ultra-1" ]; then
  mkdir -p "$SUP/Speech"; cp -Rc "$HOME/speech/parakeet-ultra-1" "$SUP/Speech/"; bin/vdisplay 1440 900 > "$OUT/vdisplay2.txt" 2>&1 & VD=$!; sleep 4; puppet screens; sound list
  start; closewin; open -a TextEdit; sleep 1; puppet key cmd+n; sleep 1; echo "in front: $(puppet front), \"$(doc)\""; kit pbset "my clipboard"; helpers() { ps -axo pid,ppid,comm | grep -i "PerchListen" | grep -v grep; }
  kit mod 54 100010 0.12; sleep 1; both dictation-tapped; puppet key esc; sleep 0.6; both dictation-esc; echo "document after a tap and Esc: \"$(doc)\""
  ( sleep 0.5; say "Please move the team meeting to Thursday at three." ) & kit mod 54 100010 4.5; sleep 0.15; both dictation-writing; sleep 3; echo "held: \"$(doc)\""; kit pb
  kit mod 54 100010 0.12; sleep 0.4; say "This one is without hands."; both dictation-handsfree; puppet key return; sleep 3; echo "hands-free, then Return: \"$(doc)\""
  kit mod 54 100010 0.12; sleep 0.4; say "The first sentence is about the garden and the second sentence is about the kitchen. After that we talk about the weather in the north, the price of the train and the size of the new house near the river."; kit mod 54 100010 0.12; sleep 5; echo "long, ended by a tap: \"$(doc)\""; kit pb
  kit mod 54 100010 0.31; sleep 1; both dictation-short; echo "held for a third of a second: \"$(doc | tail -c 60)\""; kit mod 54 100010 2; sleep 2; shot dictation-silence; echo "held in silence: \"$(doc | tail -c 60)\""
  kit mod 54 100010 0.12; sleep 0.4; say "These words go to another window."; card; open -a Finder; sleep 0.6; both dictation-other-app; puppet key return; sleep 3; echo "the front app changed: document \"$(doc | tail -c 60)\""; kit pb; open -a TextEdit; sleep 1
  ( sleep 0.3; say "One two three four five." ) & kit mod 54 100010 3; kit mod 54 100010 2; sleep 2.5; echo "the key again while the words are written: \"$(doc | tail -c 60)\""
  quit; sudo sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" "UPDATE access SET auth_value=0 WHERE service='kTCCServiceMicrophone' AND client='dev.perch.Perch'"; killall tccd; sleep 1; start; closewin; open -a TextEdit; sleep 0.8; kit mod 54 100010 1.5; sleep 1; shot dictation-no-microphone; pkill -x 'System Settings'
  sudo sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" "UPDATE access SET auth_value=2 WHERE service='kTCCServiceMicrophone' AND client='dev.perch.Perch'"; killall tccd; echo "helper: $(helpers)"; kill $VD
fi
pkill -x TextEdit; quit; defaults write $D dictation.enabled -bool false

locked; section "end"
rm -f "$OUT"/big-*.png; crashes; tail -20 "$OUT/perch-err.log"
