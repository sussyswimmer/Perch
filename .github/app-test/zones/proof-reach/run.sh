# app: 63ba95f44e8dc1eb24821de6bbba0d441d6f9b75
# os: macos-15
# minutes: 25
source .github/app-test/zones/proof-reach/common.sh
section "ready"
apple_keys_off
defaults write -g NSAutomaticSpellingCorrectionEnabled -bool false; defaults write -g NSAutomaticCapitalizationEnabled -bool false
defaults write $D shots.enabled -bool true; defaults write $D shots.folder "$SH"; defaults write $D shots.freeze -bool true
defaults write $D clips.grabKey -bool true; defaults write $D screen.qrKey -bool true; defaults write $D screen.translateKey -bool true; defaults write $D wheel.enabled -bool false
K3=cmd+shift+3 K4=cmd+shift+4 K5=cmd+shift+5
box() { read -r fx fy fw fh <<< "$(echo "$1" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\]/\1 \2 \3 \4/')"; }
doc() { bin/words com.apple.TextEdit; }
has() { if doc | grep -qF "$2"; then pass "$1"; else fail "$1: the document holds \"$(doc)\", in front $(puppet front)"; fi; }
start; closewin; sleep 1; closewin; card; puppet key $K4; sleep 1.2; echo "covers after the area key: $(overlays)"; puppet key esc; sleep 0.5

section "text grab: the keyboard goes back"
kit text "Invoice 4711|Total 1234.50 EUR" 40 700 200 "$HOME/words.png"; kit qr "https://example.com/perch?x=1" "$HOME/qr.png"
qlmanage -p "$HOME/words.png" >/dev/null 2>&1 & sleep 2.5; Q=$(puppet windows | grep "^qlmanage" | head -1); box "$Q"; qx=$fx qy=$fy qw=$fw qh=$fh; echo "$Q"
open -a TextEdit; sleep 2.5; puppet key cmd+n; sleep 1; box "$(puppet windows TextEdit | grep "layer 0" | head -1)"; tx=$((fx + 60)) ty=$((fy + 140)); echo "TextEdit at $fx,$fy ${fw}x$fh"; puppet click $tx $ty; puppet type "one "; sleep 0.5; has "typing works before" "one "
grabbox() { puppet drag $((qx + 6)) $((qy + qh / 2 - 10)) $((qx + qw - 6)) $((qy + qh - 6)) 0.6; }
for k in t b; do
  kit pbset "before"; puppet key ctrl+opt+cmd+$k; sleep 0.9; [ $k = t ] && shot grab-up; echo "in front while the box is up: $(puppet front), layer 1000 windows $(puppet windows Perch | grep -c 'layer 1000')"; puppet key esc; sleep 0.7; puppet type "esc$k "; sleep 0.5; has "key $k, Esc, then typing" "esc$k"
  puppet key ctrl+opt+cmd+$k; sleep 0.9; puppet click 1500 800; sleep 0.7; echo "a click without a drag: layer 1000 windows $(puppet windows Perch | grep -c 'layer 1000')"; puppet type "click$k "; sleep 0.5; has "key $k, a click, then typing" "click$k"
done
kit pbset before; puppet key ctrl+opt+cmd+t; sleep 0.9; grabbox; sleep 2; echo "copied: $(kit pb | grep -A3 string | tr '\n' '/')"; shot grabbed; puppet type "grabbed "; sleep 0.4; has "a grab, then typing" "grabbed"; puppet key cmd+v; sleep 0.6; has "a grab, then Command-V" "Total 1234"
card nocard titled regular; echo "another app: $(puppet front)"; puppet click $tx $ty; sleep 0.6; echo "back in $(puppet front)"; puppet key ctrl+opt+cmd+t; sleep 0.9; puppet hold cmd -- tab; sleep 0.8; echo "after cmd+tab with the box up: $(puppet front)"; puppet click 1500 850; sleep 0.8; echo "after one click: $(puppet front), layer 1000 windows $(puppet windows Perch | grep -c 'layer 1000')"; puppet type "q"; sleep 0.4; grep key "$OUT/card.txt" | tail -2; has "nothing typed there went to TextEdit" "Total 1234"
section "text grab: translate"
puppet click $tx $ty; sleep 0.6; puppet key ctrl+opt+cmd+l; sleep 0.9; grabbox; sleep 4; shot translate; echo "in front: $(puppet front)"; puppet windows Perch | grep -v "layer 2[07]" | head -4; puppet ax $D 12 | grep -v MenuItem | grep -i "translat\|Total\|Copy\|language\|download" | cut -c1-160 | head -12
puppet key esc; sleep 1; shot translate-esc; puppet windows Perch | grep -v "layer 2[07]" | head -3; puppet clickon Copy --exact --role AXButton | tail -1; sleep 0.5; echo "copied: $(kit pb | grep -A2 string | tr '\n' '/')"; puppet key cmd+w; sleep 0.8; echo "windows after cmd+w: $(puppet windows Perch | grep -vc "layer 2[07]"), in front $(puppet front)"; puppet type "translated "; sleep 0.5; has "typing after the translation window" "translated"
puppet key ctrl+opt+cmd+l; sleep 0.9; puppet key esc; sleep 0.6; puppet type "none "; sleep 0.4; has "translate, Esc, then typing" "none"
killall qlmanage; pkill -x TextEdit; sleep 0.5; qlmanage -p "$HOME/qr.png" >/dev/null 2>&1 & sleep 2.5; box "$(puppet windows | grep "^qlmanage" | head -1)"; kit pbset before; puppet key ctrl+opt+cmd+b; sleep 0.9; puppet drag $((fx + 2)) $((fy + 28)) $((fx + fw - 2)) $((fy + fh - 2)) 0.6; sleep 1.8; echo "code: $(kit pb | grep string)"; killall qlmanage; card; free "after all grabs"

section "a save that fails"
chmod 555 "$SH"; puppet key $K3; sleep 1.2; puppet axpress Save --exact --role AXButton | tail -1; sleep 0.6; shot save-failed; puppet find "Could not save" | head -2; puppet find "cannot be written to" | head -2; free "while it says so"; sleep 4.2; echo "buttons back: $(hud)"; puppet axpress Save --exact --role AXButton | tail -1; sleep 1; echo "a second time: $(puppet count "Could not save")"; sleep 4; chmod 755 "$SH"; save after-failed && { screencapture -x "$OUT/ref.png"; kit cmp "$OUT/after-failed.png" "$OUT/ref.png"; }; sleep 2

section "sound: the devices"
swiftc -O -swift-version 5 "$Z/sound.swift" -o bin/sound 2>&1 | grep -A5 error: | head -30
( cd "$RUNNER_TEMP" && git clone -q --depth 1 https://github.com/ExistentialAudio/BlackHole.git && cd BlackHole && xcodebuild -quiet -project BlackHole.xcodeproj -configuration Release -target BlackHole CONFIGURATION_BUILD_DIR="$RUNNER_TEMP/bh" PRODUCT_BUNDLE_IDENTIFIER=test.loop CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= GCC_PREPROCESSOR_DEFINITIONS='$GCC_PREPROCESSOR_DEFINITIONS kNumber_Of_Channels=2 kPlugIn_BundleID=\"test.loop\" kDriver_Name=\"Loop\" kHas_Driver_Name_Format=false kDevice_Name=\"LoopOut\" kDevice2_Name=\"LoopIn\" kDevice_HasInput=false kDevice2_HasOutput=false kDevice2_IsHidden=false' 2>&1 | grep -E "error|BUILD" | head -20 )
if [ -d "$RUNNER_TEMP/bh/BlackHole.driver" ]; then sudo cp -R "$RUNNER_TEMP/bh/BlackHole.driver" "/Library/Audio/Plug-Ins/HAL/Loop.driver"; sudo chown -R root:wheel "/Library/Audio/Plug-Ins/HAL/Loop.driver"; sudo killall coreaudiod; sleep 5; fi
sound default LoopOut; sound default LoopIn input; sound list
make() { # NAME LEAD EVERY
  local a="$HOME/Applications/$1.app"; mkdir -p "$a/Contents/MacOS"; cp bin/sound "$a/Contents/MacOS/$1"
  printf '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.%s</string><key>CFBundleName</key><string>%s</string><key>CFBundleExecutable</key><string>%s</string><key>CFBundlePackageType</key><string>APPL</string><key>Lead</key><string>%s</string><key>Every</key><string>%s</string></dict></plist>' "$1" "$1" "$1" "$2" "$3" > "$a/Contents/Info.plist"; codesign -fs - "$a" 2>/dev/null
}
make Tone 0 0; make Late 9 0; make Blip 0 6; T="$HOME/Applications/Tone.app" L="$HOME/Applications/Late.app" B="$HOME/Applications/Blip.app"
levels() { defaults write $D sound.levels -data "$(data "$1")"; }
mixer() { local x; x=$(puppet ax | grep "AXMenuBarItem" | grep -v "\[0,1080" | tail -1 | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\].*/\1/'); [ -n "$x" ] && puppet click $((x + 12)) 14; sleep 1.2; }
USR="$HOME/Library/Application Support/com.apple.TCC/TCC.db"; defaults write $D sound.mixer -bool true
allow() { sudo sqlite3 "$USR" "UPDATE access SET auth_value=$1 WHERE service='kTCCServiceAudioCapture' AND client='dev.perch.Perch'"; killall tccd 2>/dev/null; sleep 1; }
quit; open "$T"; sleep 2; echo "the tone alone:"; sound rms LoopIn 2; pkill -x Tone
section "sound: with the permission"
levels "{\"$L\":0.2,\"$B\":0.2,\"$T\":0.2}"; start; closewin; sleep 1; open "$L"; echo "silent for 9 s, then a tone, 20 %:"; sound rms LoopIn 22; pkill -x Late; restart; closewin; open "$B"; echo "one second of sound every 6 s, 20 %:"; sound rms LoopIn 26; pmset -g assertions | grep -i "audio" | cut -c1-170 | head -5; pkill -x Blip; quit
section "sound: without the permission"
allow 0; sudo sqlite3 "$USR" "SELECT auth_value FROM access WHERE service='kTCCServiceAudioCapture'"; start; closewin; open "$T"; echo "a tone at 20 %, no permission:"; sound rms LoopIn 26; mixer; shot mixer-no-permission; puppet find "hears nothing" | cut -c1-260 | head -2; puppet key esc; sleep 0.5; pkill -x Tone
restart; closewin; open "$B"; echo "short sounds at 20 %, no permission:"; sound rms LoopIn 50; echo "awake because of:"; pmset -g assertions | grep -i "audio" | cut -c1-170 | head -5; pkill -x Blip; sleep 3; echo "and with nothing playing:"; pmset -g assertions | grep -i "audio" | cut -c1-170 | head -5
section "sound: the permission changes while Perch runs"
open "$T"; sleep 9; echo "before:"; sound rms LoopIn 1; allow 2; echo "allowed now:"; sound rms LoopIn 66; if [ "$(sound rms LoopIn 1 | awk '{print ($NF < 0.05 && $NF > 0.001) ? "low" : "own"}')" != low ]; then notifyutil -p com.apple.tcc.access.changed; echo "with the notice of macOS:"; sound rms LoopIn 10; fi
restart; closewin; sleep 4; echo "opened again with the permission:"; sound rms LoopIn 2; tccutil reset AudioCapture $D; echo "taken away through macOS:"; sound rms LoopIn 20; shot permission-away; echo "Perch after that: $(alive && echo runs || echo gone)"; pkill -x Tone; quit; defaults write $D sound.mixer -bool false; allow 2; crashes

section "a menu that is open"
start; closewin; sleep 1; closewin; card; screencapture -x "$OUT/plain.png"
menu() { osascript -e 'tell application "Finder" to activate'; sleep 0.8; puppet click 105 14; sleep 0.9; puppet windows | grep -c "layer 101 "; }
menushot() { # NAME x1 y1 x2 y2: the area with what is open now, against what screencapture sees
  screencapture -x "$OUT/$1-ref.png"; puppet key $K4; for i in 1 2 3; do sleep 0.12; printf 'menus %s covers %s, ' "$(puppet windows | grep -c 'layer 101 ')" "$(overlays)"; done; sleep 0.6; echo; puppet drag $2 $3 $4 $5 0.5; sleep 0.8; save "$1" && { echo "   against the screen with it: $(kit cmp "$OUT/$1.png" "$OUT/$1-ref.png" $2 $3)"; echo "   against the screen without: $(kit cmp "$OUT/$1.png" "$OUT/plain.png" $2 $3)"; }; puppet key esc; sleep 0.5
}
echo "menus open: $(menu)"; menushot menu-finder 40 30 460 420
open -a TextEdit; sleep 2; puppet key cmd+n; sleep 0.8; box "$(puppet windows TextEdit | grep "layer 0" | head -1)"; puppet rclick $((fx + 200)) $((fy + 200)); sleep 1; echo "menus open: $(puppet windows | grep -c 'layer 101 ')"; menushot menu-context $((fx + 150)) $((fy + 150)) $((fx + 500)) $((fy + 480)); puppet key esc; pkill -x TextEdit; sleep 0.5
mixer; echo "Perch's panel: $(puppet windows Perch | grep -v 'layer 2[07]' | head -2)"; menushot menu-panel 1300 30 1900 600; puppet key esc; sleep 0.4
echo "menus open: $(menu)"; puppet key $K4 esc; sleep 0.8; echo "Esc at once with a menu open: covers $(overlays), menus $(puppet windows | grep -c 'layer 101 ')"; puppet key esc; sleep 0.4; free "after the menus"
quit; defaults write $D shots.freeze -bool false; start; closewin; sleep 1; closewin; echo "without the freeze, menus open: $(menu)"; screencapture -x "$OUT/mf-ref.png"; puppet key $K3; sleep 1.2; save menu-full && kit cmp "$OUT/menu-full.png" "$OUT/mf-ref.png"; puppet key esc; sleep 0.5; quit; defaults write $D shots.freeze -bool true

section "Esc and clicks right after the key"
start; closewin; sleep 1; card titled regular; puppet click 1400 400; sleep 0.4; puppet key x; sleep 0.2; esc() { grep -c "key 53" "$OUT/card.txt"; }; echo "keys arrive: $(grep key "$OUT/card.txt" | tail -1)"
for w in 0 0.03 0.06 0.1 0.15 0.25 0.4; do puppet key $K4; sleep $w; puppet key esc; sleep 0.7; echo "Esc $w s after the key: covers $(overlays), Esc in the app: $(esc)"; done
for i in 1 2 3 4; do puppet key $K4 esc; sleep 0.6; done; echo "four times key and Esc: covers $(overlays), Esc in the app: $(esc)"; A=$(esc); puppet key esc; sleep 0.3; [ "$(esc)" -gt "$A" ] && pass "Esc works in the app afterwards" || fail "Esc works in the app afterwards"
for i in 1 2 3; do A=$(clicks); puppet key $K4; puppet click 700 620; sleep 0.8; echo "a click right after the key: $(( $(clicks) - A )) reached the app, covers $(overlays)"; puppet key esc; sleep 0.5; done; free "after that"

section "the notice of the last picture"
card; for f in true false; do
  [ $f = false ] && { quit; defaults write $D shots.freeze -bool false; start; closewin; sleep 1; card; }; sleep 4; screencapture -x "$OUT/plain.png"; echo "freeze $f, plain pixel $(kit px "$OUT/plain.png" 960 58)"
  for g in 0.2 1 2; do
    puppet key $K3; sleep 1; save first >/dev/null; sleep $g; [ $f$g = true0.2 ] && shot notice-up 600 0 720 200; puppet key $K3; sleep 1; save "full-$f-$g" >/dev/null; echo "   full, $g s after a Save: $(kit cmp "$OUT/full-$f-$g.png" "$OUT/plain.png")"; sleep 4.5
    puppet key $K3; sleep 1; save first >/dev/null; sleep $g; puppet key $K4; sleep 0.9; puppet drag 700 0 1240 150 0.4; sleep 0.8; save "area-$f-$g" >/dev/null; echo "   area, $g s after a Save: $(kit cmp "$OUT/area-$f-$g.png" "$OUT/plain.png" 700 0)"; sleep 4.5
  done
done
sleep 2; puppet key $K3; sleep 1; save "full-later" >/dev/null; screencapture -x "$OUT/plain2.png"; echo "   seconds later: $(kit cmp "$OUT/full-later.png" "$OUT/plain2.png")"; quit; defaults write $D shots.freeze -bool true; start; closewin; sleep 5

section "scrolling capture"
puppet key $K3; sleep 1; save first >/dev/null; sleep 0.2; puppet key $K5; sleep 0.5; puppet key 4; sleep 0.6; puppet drag 700 0 1240 400 0.4; sleep 0.8; shot scroll-notch; puppet axpress Done --exact --role AXButton | tail -1; sleep 1.2; save scroll-first && kit cmp "$OUT/scroll-first.png" "$OUT/plain.png" 700 0; sleep 3
card nocard long; puppet key $K5; sleep 0.7; puppet key 4; sleep 0.9; puppet drag 105 200 795 740 0.6; sleep 1; puppet key $K4; sleep 0.6; echo "area key: covers $(overlays)"; shot scroll-remind 240 700 420 140; for i in $(seq 1 14); do puppet scroll 450 500 -80; sleep 0.4; done; shot scroll-on 240 700 420 140; puppet axpress Done --exact --role AXButton | tail -1; sleep 1.5; save scrolled && kit rows "$OUT/scrolled.png" 20
B1=$(ls "$SH" | wc -l); puppet key $K5; sleep 0.7; puppet key 4; sleep 0.9; puppet drag 105 200 795 740 0.6; sleep 1; puppet key esc; sleep 0.6; echo "Esc: Done buttons $(puppet count Done --exact --role AXButton), thumbnail $(hud), files more $(( $(ls "$SH" | wc -l) - B1 )), bars $(puppet windows Perch | grep -c 'layer 25')"
card titled regular; puppet click 1400 400; sleep 0.3; A=$(grep -c "key 53" "$OUT/card.txt"); puppet key esc; sleep 0.3; [ "$(grep -c "key 53" "$OUT/card.txt")" -gt "$A" ] && pass "Esc works in the app after a scrolling capture" || fail "Esc works in the app after a scrolling capture"; card; free "after the scrolling captures"
quit; guard 60 "$P" --freeze-check "$RUNNER_TEMP/freeze" 2>&1 | head -30

section "the phone page"
swiftc -swift-version 5 "$Z/phone.swift" -o bin/phone 2>&1 | grep -A5 error: | head -20; mkdir -p "$HOME/carrier"; "$P" --carrier-serve "$HOME/carrier" --port 47701 > "$RUNNER_TEMP/serve.txt" 2>&1 & SV=$!; sleep 3; KEY=$(awk '/^key/{print $2}' "$RUNNER_TEMP/serve.txt"); echo "key of ${#KEY} letters"
PAGE="http://127.0.0.1:47701/?k=$KEY"
echo "eight, the third is no picture:"; guard 90 bin/phone "$PAGE" "$OUT/phone-8.png" "My Photo 1.png" "My Photo 2.png" "bad:My Holiday Photo 2026 number 3.jpeg" "Pic 4.png" "Pic 5.png" "Pic 6.png" "Pic 7.png" "Zürich 8.png"; ls "$HOME/carrier"
echo "the first and another are none:"; guard 90 bin/phone "$PAGE" "$OUT/phone-first.png" "bad:a.jpeg" "b.png" "bad:c.jpeg"; echo "only one, no picture:"; guard 90 bin/phone "$PAGE" "$OUT/phone-none.png" "bad:a.jpeg"; echo "all good:"; guard 90 bin/phone "$PAGE" "$OUT/phone-good.png" "x.png" "y.png"; echo "one over 300 MB in the middle:"; guard 90 bin/phone "$PAGE" "$OUT/phone-big.png" "m.png" "big:huge.jpeg" "n.png"; ls "$HOME/carrier"; kill $SV
crashes; tail -20 "$OUT/perch-err.log"; echo "FAILS $FAILS"
