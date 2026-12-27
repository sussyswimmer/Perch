# app: 28767228675f8ee68fed59e9cbbdc21929b38d1f
# os: macos-15
# minutes: 25
source .github/app-test/zones/proof-reach/helpers.sh
for k in launcher.enabled launcher.guideShown snippets.enabled shortcuts.enabled clips.enabled; do defaults write $D $k -bool true; done
SN="$SUP/snippets.json"; NO="$SUP/notes.json"; SC="$SUP/shortcuts.json"; mkdir -p "$SUP"
fresh() { pkill -9 TextEdit; sleep 0.4; rm -rf ~/Library/Saved\ Application\ State/com.apple.TextEdit.savedState; te "$1"; }
slow() { python3 - "$1" <<'PY'
import subprocess,sys,time
for c in sys.argv[1]:
    subprocess.run(["bin/puppet","type",c]); time.sleep(.06)
PY
}
val() { puppet value Note --role AXTextArea; }
texts() { python3 -c 'import json,sys;print([n["text"][:80] for n in json.load(open(sys.argv[1]))])' "$NO"; }
noteup() { puppet windows Perch | grep -c "layer 3 .*360x420"; }
one() { fresh ""; slow "$1"; sleep "${2:-0.9}"; tt; }
say_() { echo "  $1: $(printf %s "$2" | python3 -c 'import sys;print(repr(sys.stdin.read()[:400]))')"; }
win() { puppet windows Perch | grep 'Perch Settings' | grep -o '\[[0-9,]* ' | tr -d '[ ' | head -1; }
settingsup() { puppet windows Perch | grep -c 'Perch Settings'; }


section "the phone page: pictures the Mac does not take"
swiftc -swift-version 5 "$ZD/phone.swift" -o bin/phone 2>&1 | grep -A5 error: | head -20
mkdir -p "$RUNNER_TEMP/old"; curl -sL -m 120 -o "$RUNNER_TEMP/old.zip" https://github.com/sussyswimmer/perch/releases/download/v0.18.1/Perch.zip; ditto -x -k "$RUNNER_TEMP/old.zip" "$RUNNER_TEMP/old"; OLD=$(find "$RUNNER_TEMP/old" -path "*Perch.app/Contents/MacOS/Perch" | head -1); OA="${OLD%/Contents/MacOS/Perch}"; defaults read "$OA/Contents/Info" CFBundleShortVersionString; plutil -replace CFBundleIdentifier -string test.before "$OA/Contents/Info.plist"; codesign --force --deep -s - "$OA" 2>&1 | tail -1
PAGES="$(dirname "$P")/../Resources/Carrier"; ls "$PAGES/index.html"; echo "  pages: $PAGES"
serve() { # NAME BINARY ARGS: the server of the page alone, its pictures in carrier-NAME
  LAND="$HOME/carrier-$1"; mkdir -p "$LAND"; "$2" --carrier-serve "$LAND" --port 47701 "${@:3}" > "$RUNNER_TEMP/serve.txt" 2>&1 & SV=$!; local i; for i in $(seq 1 40); do grep -q listening "$RUNNER_TEMP/serve.txt" && break; sleep 0.2; done; KEY2=$(awk '/^key/{print $2}' "$RUNNER_TEMP/serve.txt"); echo "  $1: $(grep listening "$RUNNER_TEMP/serve.txt")"; }
page() { echo "  -- $1"; guard 90 bin/phone "http://127.0.0.1:47701/?k=$KEY2" "$OUT/phone-$1.png" "${@:2}" | tee "$RUNNER_TEMP/page.txt"; echo "     landed: $(ls "$LAND" | tr '\n' ' ')"; }
says() { tail -1 "$RUNNER_TEMP/page.txt" | grep -qF "$2" && pass "$1" || fail "$1"; }
unserve() { kill $SV; wait $SV 2>/dev/null; sleep 0.5; }
export PATIENCE=40; serve new "$P"
page big m.png big:huge.jpeg n.png; says "a picture over 300 MB: the others land and the page says which did not" "2 of 3 landed | huge.jpeg did not. That picture is larger than 300 MB."
page big-alone big:huge.jpeg; says "a picture over 300 MB alone" "That did not go through | That picture is larger than 300 MB."
page old-code-large oldcode noise2700:a.png c.png; says "an old code and a large picture" "This code is old"
page old-code-small oldcode noise1100:b.png; says "an old code and a small picture" "This code is old"
page large noise2700:large.png; says "a large picture lands" "Delivered"
unserve; ls ${TMPDIR:-/tmp} | grep -c perch-carrier
serve before "$OLD" --pages "$PAGES"; echo "  the same with the server of 0.18.1:"
PATIENCE=15; page before-big m.png big:huge.jpeg n.png; page before-old-code-large oldcode noise2700:a.png c.png; page before-old-code-small oldcode noise1100:b.png; PATIENCE=40; unserve
python3 "$ZD/full.py" "$HOME" > "$RUNNER_TEMP/full.txt" 2>&1 & FULL=$!; for i in $(seq 1 60); do [ -s "$RUNNER_TEMP/full.txt" ] && break; sleep 0.5; done; cat "$RUNNER_TEMP/full.txt"
serve full "$P"; page full-disk noise2700:a.png c.png; says "a disk that is almost full" "That did not go through | This Mac is almost out of disk space."; unserve
serve full-before "$OLD" --pages "$PAGES"; PATIENCE=15; page before-full-disk noise2700:a.png c.png; unserve; kill $FULL; sleep 1; df -m "$HOME" | tail -1

section "notes: fast typing is kept whole"
texts_full() { python3 -c 'import json,sys;print("\n".join(n["text"] for n in json.load(open(sys.argv[1]))))' "$NO"; }
quit; echo '[]' > "$NO"; start; closewin; go "Floating Notes" 1; bad=0
most=0; for i in $(seq 1 14); do t="round $i the quick brown fox jumps over END$i"; puppet key cmd+n; sleep 0.35; puppet type "$t"; T1=$(python3 -c "import time;print(time.time())"); w="$(val)"; [ "$w" = "$t" ] || echo "  $i: the window has '$w'"; for j in $(seq 1 60); do texts_full | grep -qxF "$t" && break; sleep 0.05; done; TM="$TM $(python3 -c "import time;print(round(time.time()-$T1,1))")"; texts_full | grep -qxF "$t" || { bad=$((bad+1)); echo "  $i: window '$w', file '$(texts_full | head -1)'"; }; done
echo "  seconds until each was in the file:$TM"
same "14 notes typed fast, all whole in the file" "$bad" 0
puppet key cmd+z; sleep 0.4; A=$(val); sleep 0.8; same "cmd+z reaches the file" "$(texts_full | head -1)" "$(printf %s "$A" | head -1)"; puppet key cmd+shift+z; sleep 1.2; same "and so does redo" "$(texts_full | head -1)" "$(val | head -1)"; echo "  after undo '$A', after redo '$(val)'"
bad=0; for i in 1 2 3; do puppet key cmd+n; sleep 0.4; puppet type "last words of quit $i LASTWORDS"; sleep 0.12; w=$(val); quit; texts_full | grep -qxF "last words of quit $i LASTWORDS" || { bad=$((bad+1)); echo "  quit $i: file '$(texts_full | head -1)', window '$w'"; }; start; closewin; go "Floating Notes" 1; done; same "quit at once after typing, three times" "$bad" 0
puppet key cmd+n; sleep 0.4; puppet type "first of two"; puppet key cmd+n; sleep 0.5; puppet type "second of two"; sleep 1; echo "  switched at once: $(texts_full | head -2 | tr '\n' '|')"; puppet key cmd+z; sleep 0.8; puppet key cmd+z; sleep 0.8; echo "  after cmd+z twice: '$(val)', file $(texts_full | head -2 | tr '\n' '|')"
section "a hot key on a row: the whole sentence"
rm -f "$SC"; start; closewin
rk() { lclose; q "textedit" 0.4 1 >/dev/null; puppet key cmd+k; sleep 0.4; puppet type "hot key"; sleep 0.3; puppet key return; sleep 0.4; puppet key "$1"; sleep 0.6; puppet find "Hot key" --role AXStaticText | sed -E 's/.*value=/  /'; shot "hotkey-$2" 500 200 920 700; }
rk cmd+shift+p longest; sleep 6.2; shot hotkey-after 500 200 920 700; rk cmd+l browsers; lclose; quit; defaults delete $D launcher.hotkeys

section "AI answers: Stop"
bash $ZD/mk.sh "$W"; swiftc -swift-version 5 $ZD/fetch.swift -o bin/fetch 2>&1 | grep error: ; sudo security authorizationdb write com.apple.trust-settings.admin allow 2>&1 | tail -1; guard 20 sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain "$W/ca.pem"; echo "  trust: $?"; security verify-cert -c "$W/s.pem" -p ssl -s api.anthropic.com 2>&1 | tail -2
AIL="$OUT/ai-requests.txt"; : > "$AIL"; sudo "$(which python3)" $ZD/ai.py "$W/s.pem" "$W/s.key" "$AIL" "$W" > "$OUT/ai-server.txt" 2>&1 & sleep 1.5; cat "$AIL"
sudo mkdir -p /etc/resolver; printf 'nameserver 127.0.0.1\nport 5354\n' | sudo tee /etc/resolver/api.anthropic.com >/dev/null; echo "127.0.0.1 api.anthropic.com" | sudo tee -a /etc/hosts >/dev/null; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder; sleep 1; bin/fetch https://api.anthropic.com/v1/messages; tail -3 "$AIL"
if ! grep -q "request 'hello'" "$AIL"; then
  echo "  a second way: the trust list by the settings file"; sudo security trust-settings-export -d "$W/trust.plist" 2>&1 | tail -1; plutil -p "$W/trust.plist" | head -12; sudo sqlite3 /var/db/auth.db "UPDATE rules SET class=4 WHERE name IN ('com.apple.trust-settings.admin','com.apple.trust-settings.user')" 2>&1 | tail -1; sudo killall authd; sleep 1; guard 20 sudo security add-trusted-cert -d -r trustRoot -p ssl -p basic -k /Library/Keychains/System.keychain "$W/ca.pem"; echo "  admin: $?"; guard 20 security add-trusted-cert -r trustRoot -k "$HOME/Library/Keychains/login.keychain-db" "$W/ca.pem"; echo "  own: $?"; sudo killall trustd; sleep 2; bin/fetch https://api.anthropic.com/v1/messages; tail -4 "$AIL"; log show --last 1m --predicate 'process=="fetch"' --style compact 2>/dev/null | grep -i "tls\|trust\|ssl" | tail -12 | cut -c1-240
fi
if grep -q "request 'hello'" "$AIL"; then
defaults write $D launcher.disabled -array ai.asks; start; pane Launcher; X=$(win); puppet click $((${X%,*}+480)) $((${X#*,}+445)); sleep 0.3; puppet type "sk-ant-made-up-0000"; sleep 0.4; puppet axpress "Save" --exact | head -1; sleep 1; puppet find "Saved in the Keychain" || shot ai-key; closewin
bar() { echo "  bar: $(AXAPP=$D puppet ax 2>/dev/null | grep AXButton | grep -E '\[[0-9]+,(6[789]|7[012])[0-9] ' | sed -E 's/^ *AXButton //; s/ *\[.*//' | tr '\n' ';')"; }
ask() { q "?$1" 0.4 1; puppet key return; }
stop() { puppet axpress Stop --exact --role AXButton | cut -c1-60; }
lines() { [ -f "$W/$1.txt" ] && tr '\n' ' ' < "$W/$1.txt" || echo none; }
gone() { local i; for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -x osascript >/dev/null || { echo "  osascript gone after about $((i-1)) tenths of a second"; return 0; }; sleep 0.1; done; fail "osascript still runs a second after Stop"; ps -axo pid,ppid,etime,command | grep "[o]sascript"; }
ask answer; sleep 0.5; shot ai-coming; bar; sleep 3; bar; shot ai-whole; puppet count Stop --exact --role AXButton | grep -qx 0 && puppet find "Paste Answer" >/dev/null && pass "the bar offers the answer when it is whole" || fail "the bar offers the answer when it is whole"; tail -2 "$AIL"; lclose
ask five; sleep 5; echo "  without Stop these ran: $(lines five)"; same "without Stop all five run" "$(lines five)" "1 2 3 4 5 "; bar; shot ai-five; tail -3 "$AIL"; lclose
ask slowfirst; for i in $(seq 1 60); do pgrep -f "delay 30" >/dev/null && break; sleep 0.1; done; sleep 0.5; pgrep -fl "delay 30" | cut -c1-80; bar; stop; gone; L0=$(wc -l < "$AIL"); sleep 5; same "nothing further ran after Stop" "$(lines slowfirst)" "1 "; same "nothing further was asked" "$(wc -l < "$AIL")" "$L0"; bar; shot ai-stopped; lclose
for n in 1 2 3; do ask begin$n; for i in $(seq 1 100); do grep -q "answered begin$n" "$AIL" && break; sleep 0.03; done; sleep 0.$((n * 2)); stop; A=$(lines begin$n); sleep 3; echo "  Stop $((n * 2)) tenths after the answer: ran $A, three seconds later $(lines begin$n)"; grep -q "answered begin$n" "$AIL" && [ "$A" = "$(lines begin$n)" ] && [ "$A" != "1 2 3 4 5 " ] && pass "Stop just as a script begins, $n" || fail "Stop just as a script begins, $n"; lclose; done
ask stream; sleep 2; bar; stop; sleep 0.5; bar; shot ai-stream-stopped; sleep 1; tail -1 "$AIL"; lclose; ask answer; sleep 3; bar; tail -1 "$AIL"; lclose
quit; defaults delete $D launcher.disabled; start; closewin; ask asks; sleep 2; shot ai-asks; puppet find "Run this AppleScript" | head -1; echo "  before an answer to the question: $(lines asks)"; puppet key esc; sleep 0.8; for i in 1 2 3 4; do puppet key esc; sleep 0.5; done; sleep 1; echo "  after five times no: $(lines asks)"; tail -2 "$AIL"; lclose
else fail "the stand-in for the AI service cannot be reached, nothing of this was tested"; fi
sudo sed -i '' '/api.anthropic.com/d' /etc/hosts; sudo pkill -f ai.py; quit

section "sound: the devices"
swiftc -O -swift-version 5 "$ZD/sound.swift" -o bin/sound 2>&1 | grep -A5 error: | head -30
( cd "$RUNNER_TEMP" && git clone -q --depth 1 https://github.com/ExistentialAudio/BlackHole.git && cd BlackHole && xcodebuild -quiet -project BlackHole.xcodeproj -configuration Release -target BlackHole CONFIGURATION_BUILD_DIR="$RUNNER_TEMP/bh" PRODUCT_BUNDLE_IDENTIFIER=test.loop CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= GCC_PREPROCESSOR_DEFINITIONS='$GCC_PREPROCESSOR_DEFINITIONS kNumber_Of_Channels=2 kPlugIn_BundleID=\"test.loop\" kDriver_Name=\"Loop\" kHas_Driver_Name_Format=false kDevice_Name=\"LoopOut\" kDevice2_Name=\"LoopIn\" kDevice_HasInput=false kDevice2_HasOutput=false kDevice2_IsHidden=false' 2>&1 | grep -E "error|BUILD" | head -20 )
[ -d "$RUNNER_TEMP/bh/BlackHole.driver" ] && { sudo cp -R "$RUNNER_TEMP/bh/BlackHole.driver" "/Library/Audio/Plug-Ins/HAL/Loop.driver"; sudo chown -R root:wheel "/Library/Audio/Plug-Ins/HAL/Loop.driver"; sudo killall coreaudiod; sleep 5; }
{ guard 10 bin/sound default LoopOut; guard 10 bin/sound default LoopIn input; } 2>&1 | sort | uniq -c | head -6; bin/sound list
make() { # NAME LEAD EVERY LONG
  local a="$HOME/Applications/$1.app"; mkdir -p "$a/Contents/MacOS"; cp bin/sound "$a/Contents/MacOS/$1"
  printf '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.%s</string><key>CFBundleName</key><string>%s</string><key>CFBundleExecutable</key><string>%s</string><key>CFBundlePackageType</key><string>APPL</string><key>Lead</key><string>%s</string><key>Every</key><string>%s</string><key>Long</key><string>%s</string></dict></plist>' "$1" "$1" "$1" "$2" "$3" "$4" > "$a/Contents/Info.plist"; codesign -fs - "$a" 2>/dev/null
}
make Tone 0 0 1; make Late 9 0 1; make Blip 0 6 1; make Beep 0 2 0.3; T="$HOME/Applications/Tone.app" L="$HOME/Applications/Late.app" B="$HOME/Applications/Blip.app" E="$HOME/Applications/Beep.app"
levels() { defaults write $D sound.levels -data "$(printf '%s' "$1" | xxd -p | tr -d '\n')"; }
loud() { bin/sound rms LoopIn "$1" | sed 's/.*second: //' | tr ' ' '\n' | awk 'NF{n++; printf "%s ",$1; if(n%20==0) printf "| %d s\n    ",n/2} END{print ""}'; }
USR="$HOME/Library/Application Support/com.apple.TCC/TCC.db"; defaults write $D sound.mixer -bool true
allow() { sudo sqlite3 "$USR" "UPDATE access SET auth_value=$1 WHERE service='kTCCServiceAudioCapture' AND client='dev.perch.Perch'"; killall tccd 2>/dev/null; sleep 1; }
levels "{\"$L\":0.2,\"$B\":0.2,\"$T\":0.2,\"$E\":0.2}"
section "sound: another app was heard first, then one that is silent for 9 s"
allow 2; start; closewin; open "$T"; sleep 4; loud 1; pkill -x Tone; sleep 1; open "$L"; loud 14; pkill -x Late; quit
section "sound: without the permission, steady short sounds"
allow 0; for A in Blip Beep; do for k in 1; do start; closewin; sleep 0.$((k * 4)); open "$HOME/Applications/$A.app"; echo "  $A, start $k:"; loud 45; pkill -x $A; quit; done; done
quit; defaults write $D sound.mixer -bool false; allow 2; crashes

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
kit pbset before; puppet key ctrl+opt+cmd+t; sleep 0.9; grabbox; sleep 2; echo "copied: $(kit pb | grep -A3 string | tr '\n' '/')"; shot grabbed; puppet type "grabbed "; sleep 0.4; has "a grab, then typing" "grabbed"; puppet key cmd+v; sleep 0.6; has "a grab, then Command-V" "50 EUR"
card nocard titled regular; echo "another app: $(puppet front)"; puppet click $tx $ty; sleep 0.6; echo "back in $(puppet front)"; puppet key ctrl+opt+cmd+t; sleep 0.9; puppet hold cmd -- tab; sleep 0.8; echo "after cmd+tab with the box up: $(puppet front)"; puppet click 1500 850; sleep 0.8; echo "after one click: $(puppet front), layer 1000 windows $(puppet windows Perch | grep -c 'layer 1000')"; puppet type "q"; sleep 0.4; grep key "$OUT/card.txt" | tail -2; has "nothing typed there went to TextEdit" "Total 1234"
section "text grab: translate"
puppet click $tx $ty; sleep 0.6; puppet key ctrl+opt+cmd+l; sleep 0.9; grabbox; sleep 4; shot translate; echo "in front: $(puppet front)"; puppet windows Perch | grep -v "layer 2[07]" | head -4; puppet ax $D 12 | grep -v MenuItem | grep -i "translat\|Total\|Copy\|language\|download" | cut -c1-160 | head -12
puppet key esc; sleep 1; shot translate-esc; puppet windows Perch | grep -v "layer 2[07]" | head -3; puppet clickon Copy --exact --role AXButton | tail -1; sleep 0.5; echo "copied: $(kit pb | grep -A2 string | tr '\n' '/')"; puppet key cmd+w; sleep 0.8; echo "windows after cmd+w: $(puppet windows Perch | grep -vc "layer 2[07]"), in front $(puppet front)"; puppet type "translated "; sleep 0.5; has "typing after the translation window" "translated"
puppet key ctrl+opt+cmd+l; sleep 0.9; puppet key esc; sleep 0.6; puppet type "none "; sleep 0.4; has "translate, Esc, then typing" "none"
killall qlmanage; pkill -x TextEdit; sleep 0.5; qlmanage -p "$HOME/qr.png" >/dev/null 2>&1 & sleep 2.5; box "$(puppet windows | grep "^qlmanage" | head -1)"; kit pbset before; puppet key ctrl+opt+cmd+b; sleep 0.9; puppet drag $((fx + 2)) $((fy + 28)) $((fx + fw - 2)) $((fy + fh - 2)) 0.6; sleep 1.8; echo "code: $(kit pb | grep string)"; killall qlmanage; card; free "after all grabs"

section "a save that fails"
chmod 555 "$SH"; puppet key $K3; sleep 1.2; puppet axpress Save --exact --role AXButton | tail -1; sleep 0.6; shot save-failed; puppet find "Could not save" | head -2; puppet find "cannot be written to" | head -2; free "while it says so"; sleep 4.2; echo "buttons back: $(hud)"; puppet axpress Save --exact --role AXButton | tail -1; sleep 1; echo "a second time: $(puppet count "Could not save")"; sleep 4; chmod 755 "$SH"; save after-failed && { screencapture -x "$OUT/ref.png"; kit cmp "$OUT/after-failed.png" "$OUT/ref.png"; }; sleep 2

mixer() { local x; x=$(puppet ax | grep "AXMenuBarItem" | grep -v "\[0,1080" | tail -1 | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\].*/\1/'); [ -n "$x" ] && puppet click $((x + 12)) 14; sleep 1.2; }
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

crashes; tail -20 "$OUT/perch-err.log"; echo "FAILS $FAILS"
# run 1798389945
# run 1798393176
