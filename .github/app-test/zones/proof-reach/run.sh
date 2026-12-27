# app: ae318af268cb7e86b2968f592e783e079d60a889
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

section "notes: fast typing is kept whole"
texts_full() { python3 -c 'import json,sys;print("\n".join(n["text"] for n in json.load(open(sys.argv[1]))))' "$NO"; }
quit; echo '[]' > "$NO"; start; closewin; go "Floating Notes" 1; bad=0
for i in $(seq 1 24); do t="round $i the quick brown fox jumps over END$i"; puppet key cmd+n; sleep 0.35; puppet type "$t"; sleep 1; w="$(val)"; [ "$w" = "$t" ] || echo "  $i: the window has '$w'"; texts_full | grep -qxF "$t" || { bad=$((bad+1)); echo "  $i: window '$w', file '$(texts_full | head -1)'"; }; done
same "24 notes typed fast, all whole in the file" "$bad" 0
puppet key cmd+z; sleep 0.4; A=$(val); sleep 0.8; same "cmd+z reaches the file" "$(texts_full | head -1)" "$(printf %s "$A" | head -1)"; puppet key cmd+shift+z; sleep 1.2; same "and so does redo" "$(texts_full | head -1)" "$(val | head -1)"; echo "  after undo '$A', after redo '$(val)'"
bad=0; for i in 1 2 3 4 5; do puppet key cmd+n; sleep 0.4; puppet type "last words of quit $i LASTWORDS"; sleep 0.12; w=$(val); quit; texts_full | grep -qxF "last words of quit $i LASTWORDS" || { bad=$((bad+1)); echo "  quit $i: file '$(texts_full | head -1)', window '$w'"; }; start; closewin; go "Floating Notes" 1; done; same "quit at once after typing, five times" "$bad" 0
puppet key cmd+n; sleep 0.4; puppet type "first of two"; puppet key cmd+n; sleep 0.5; puppet type "second of two"; sleep 1; echo "  switched at once: $(texts_full | head -2 | tr '\n' '|')"; puppet key cmd+z; sleep 0.8; puppet key cmd+z; sleep 0.8; echo "  after cmd+z twice: '$(val)', file $(texts_full | head -2 | tr '\n' '|')"
section "notes: a long note"
for n in 3000 28000; do
  quit; python3 - "$NO" $n <<'PY'
import json,sys
json.dump([{"id":"big","text":"a line of an old and very long note\n"*int(sys.argv[2]),"date":820062385.7},{"id":"b","text":"small","date":820062380.7}],open(sys.argv[1],"w"))
PY
  start; closewin; T0=$(python3 -c 'import time;print(time.time())'); go "Floating Notes" 0.5; echo "  $((n * 36)) letters"; sleep 3; cpu
  for w in up down; do puppet key cmd+$w; sleep 0.3; T0=$(python3 -c 'import time;print(time.time())'); puppet type "typed at the $w end "; T1=$(python3 -c 'import time;print(time.time())'); [ $n = 28000 ] && sample "$(pid)" 3 -file "$OUT/sample-$w.txt" >/dev/null 2>&1 &
  for i in $(seq 1 300); do grep -q "typed at the $w end" "$NO" && break; sleep 0.1; done; python3 -c "import time;print('  $w: typed in %.1f s, in the file %.1f s after the last letter'%($T1-$T0,time.time()-$T1))"; sleep 1; done; cpu
done
quit; echo '[]' > "$NO"

section "a hot key on a row: the whole sentence"
rm -f "$SC"; start; closewin
rk() { lclose; q "textedit" 0.4 1 >/dev/null; puppet key cmd+k; sleep 0.4; puppet type "hot key"; sleep 0.3; puppet key return; sleep 0.4; puppet key "$1"; sleep 0.6; puppet find "Hot key" --role AXStaticText | sed -E 's/.*value=/  /'; shot "hotkey-$2" 500 200 920 700; }
rk cmd+shift+p longest; sleep 6.2; shot hotkey-after 500 200 920 700; rk cmd+l browsers; rk cmd+c copy; rk ctrl+opt+t plain; lclose; quit; defaults delete $D launcher.hotkeys

section "recorders of Settings, Shortcuts"
python3 - "$SC" "$W" <<'PY'
import json,sys
m=6144; b=[(18,"app","/System/Applications/TextEdit.app"),(19,"file",sys.argv[2]),(20,"script","echo ran >> %s/ran.txt"%sys.argv[2]),(23,"command","dark")]
json.dump([{"id":"k%d"%i,"combo":{"code":c,"mods":m},"action":{"kind":k,"value":v}} for i,(c,k,v) in enumerate(b)],open(sys.argv[1],"w"))
PY
keys() { python3 -c 'import json,sys;print([(b["combo"]["code"],b["combo"]["mods"],b["action"]["value"][-9:]) for b in json.load(open(sys.argv[1])) if b.get("combo")])' "$SC"; }
waits() { puppet count "Esc cancels" 2>/dev/null; }
start; pane Shortcuts; puppet axpress "Shortcut ⌃⌥1" | cut -c1-70; sleep 0.4; puppet axpress "Shortcut ⌃⌥2" | cut -c1-70; sleep 0.4; echo "  waiting: $(waits)"; puppet key ctrl+opt+l; sleep 0.8; K=$(keys); echo "  $K, waiting: $(waits)"; puppet key cmd+w; sleep 0.8; same "cmd+w after two recorders closes Settings" "$(settingsup)" 0; same "and is no shortcut" "$(keys)" "$K"
pane Shortcuts; puppet axpress "Shortcut ⌃⌥5" | cut -c1-70; sleep 0.4; echo "  waiting: $(waits)"; X=$(win); puppet click $((${X%,*}+22)) $((${X#*,}+26)); sleep 0.8; same "the red button closes Settings" "$(settingsup)" 0; puppet key alt+space; sleep 0.7; eye shown && pass "first press of the launcher key after the red button" || fail "first press of the launcher key after the red button"; lclose; same "no shortcut changed" "$(keys)" "$K"
pane Shortcuts; puppet axpress "Shortcut ⌃⌥5" | cut -c1-70; sleep 0.4; echo "  waiting: $(waits)"; fresh ""; echo x > "$W/ran.txt"; puppet key ctrl+opt+3; sleep 0.8; same "keys work with another app in front" "$(tail -1 "$W/ran.txt")" ran; puppet type "abc"; sleep 0.4; echo "  TextEdit has '$(tt)', waiting: $(waits)"; same "still no shortcut changed" "$(keys)" "$K"
pane Shortcuts; puppet axpress "Shortcut ⌃⌥5" | cut -c1-70; sleep 0.4; puppet key esc; sleep 0.4; echo "  Esc: waiting $(waits), Settings $(settingsup)"; puppet axpress "Shortcut ⌃⌥5" | cut -c1-70; sleep 0.4; puppet key cmd+w; sleep 0.8; echo "  cmd+w given as the new keys: $(keys)"; puppet find "In most apps" | cut -c1-140; closewin; quit; rm -f "$SC"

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

section "feb 29"
start; closewin; q "days until feb 29" 0.6 2; shot feb29 560 230 800 300; q "feb 29" 0.6 2; q "feb 29 2028" 0.6 2; lclose; quit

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
allow 0; for A in Blip Beep; do for k in 1 2; do start; closewin; sleep 0.$((k * 4)); open "$HOME/Applications/$A.app"; echo "  $A, start $k:"; loud 60; pkill -x $A; quit; done; done
section "sound: the note in the mixer, and the permission given with the notice of macOS"
defaults write $D panel.tab -string mixer; start; closewin; open "$T"; sleep 9; X=$(puppet ax | grep "AXMenuBarItem" | grep -v "\[0,1080" | tail -1 | sed -E 's/.*\[([0-9-]+),.*/\1/'); puppet click $((X + 12)) 14; sleep 1.5; puppet axpress "Volume Mixer" | head -1 | cut -c1-120; sleep 1.5; puppet find "hears nothing" | cut -c1-280; shot mixer-note 1420 0 500 640; puppet key esc; sleep 0.5
echo "  before:"; loud 1; allow 2; notifyutil -p com.apple.tcc.access.changed; echo "  allowed, with the notice:"; loud 10; pkill -x Tone; quit; defaults write $D sound.mixer -bool false

section "the phone page: one picture over 300 MB in the middle"
swiftc -swift-version 5 "$ZD/phone.swift" -o bin/phone 2>&1 | grep -A5 error: | head -20; mkdir -p "$HOME/carrier"; "$P" --carrier-serve "$HOME/carrier" --port 47701 > "$RUNNER_TEMP/serve.txt" 2>&1 & SV=$!; sleep 3; KEY2=$(awk '/^key/{print $2}' "$RUNNER_TEMP/serve.txt")
guard 130 bin/phone "http://127.0.0.1:47701/?k=$KEY2" "$OUT/phone-big.png" "m.png" "big:huge.jpeg" "n.png"; ls "$HOME/carrier"; kill $SV
crashes; tail -20 "$OUT/perch-err.log"; echo "FAILS $FAILS"
