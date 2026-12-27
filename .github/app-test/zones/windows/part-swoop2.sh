section "a build that asks this Mac instead of the service"
mkdir -p src/vendor; [ -e "src/vendor/Perch Wheel.app" ] || ditto "/Applications/Perch.app/Contents/Helpers/Perch Wheel.app" "src/vendor/Perch Wheel.app"; [ -e src/vendor/PerchListen ] || cp /Applications/Perch.app/Contents/Helpers/PerchListen src/vendor/PerchListen
sed -i '' 's/var unlocked: Bool { receipt != nil }/var unlocked: Bool { true }/' src/Sources/Perch/License.swift
sed -i '' -e 's#https://api.anthropic.com/#http://localhost:8099/#' -e 's#https://api.openai.com/#http://localhost:8099/#' -e 's#https://api.deepseek.com/#http://localhost:8099/#' src/Sources/Perch/SwoopBrain.swift
# the hand of this test is a program, and Swoop listens to people only
sed -i '' 's/, event.getIntegerValueField(.eventSourceUnixProcessID) == 0 else/ else/' src/Sources/Perch/SwoopHands.swift
sed -i '' '/let data = item as? Data else/s/return nil/return "made-up-" + owner.rawValue/' src/Sources/Perch/AIAnswers.swift
plutil -insert NSAppTransportSecurity -json '{"NSAllowsArbitraryLoads":true}' src/Resources/Info.plist
SD="$HOME/.perch-signing"; (cd src && bash Scripts/signing.sh) 2>&1 | tail -2; security find-identity -p codesigning "$SD/signing.keychain-db" | head -4
trysign() { cp /bin/echo /tmp/signed; security unlock-keychain -p "$(cat "$SD/password")" "$SD/signing.keychain-db"; codesign --force --sign "Perch Local Signing" --keychain "$SD/signing.keychain-db" /tmp/signed 2>&1 | tail -1; codesign -dvv /tmp/signed 2>&1 | grep -q "Authority=Perch Local Signing"; }
if trysign; then echo "signing works as build.sh does it"; else security list-keychains -d user -s "$SD/signing.keychain-db" $(security list-keychains -d user | tr -d '"'); if trysign; then echo "signing works once the keychain is in the search list"; else echo "signing does not work"; mv "$SD" "$SD.off"; fi; fi
S=$(date +%s); (cd src && ./build.sh > "$OUT/build.txt" 2>&1) || { grep -A8 error: "$OUT/build.txt" | head -40; tail -5 "$OUT/build.txt"; }; echo "built in $(( $(date +%s)-S )) s"
[ -d src/build/Perch.app ] || { fail "no build"; return 0; }; tail -1 "$OUT/build.txt"
resign() { local id=-; [ -d "$SD" ] && id="Perch Local Signing"; codesign --force --sign "$id" "$1" 2>&1 | tail -1; codesign -dvv "$1" 2>&1 | grep -E "Signature|Authority|CDHash="; }
rows() { sudo sqlite3 "$SYS" "SELECT service,auth_value,length(csreq) FROM access WHERE client='dev.perch.Perch';" | tr '\n' ' '; echo; }
allback() { local s; for s in Accessibility ScreenCapture PostEvent ListenEvent; do sudo sqlite3 "$SYS" "DELETE FROM access WHERE service='kTCCService$s' AND client='dev.perch.Perch'; INSERT INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCService$s','dev.perch.Perch',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; done; sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null; }
quit || force; rows
rm -rf /Applications/Perch.app; ditto src/build/Perch.app /Applications/Perch.app; allback; rows; sleep 1
python3 $Z/stub.py > "$OUT/stub-err.log" 2>&1 & STUB=$!
defaults write $D swoop.enabled -bool true; defaults write $D dockEnabled -bool false; defaults write $D swoop.talk -bool false
echo '[{"text":"Nothing to do."}]' > ~/script.json; start; "$P" --swoop-check; sleep 2; rows; hand taps Perch | cut -c1-80
if [ "$(hand taps Perch | grep -c ACTIVE)" = 0 ]; then log show --last 1m --style compact --predicate 'process == "tccd" AND eventMessage CONTAINS "perch"' 2>/dev/null | cut -c1-260 | tail -12; quit || force; allback; sleep 3; start; sleep 2; hand taps Perch | cut -c1-80; fi
settings Swoop; sleep 1; shot swoop-pane; puppet ax dev.perch.Perch 30 | grep -i "textfield\|API key\|Save" | head; F=$(puppet ax dev.perch.Perch 30 | grep "AXTextField/AXSecureTextField" | head -1 | sed -E 's/.*\[([0-9]+),([0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/'); set -- $F
[ $# = 4 ] && { puppet click $(($1+$3/2)) $(($2+$4/2)); sleep 0.4; puppet type "made-up-claude"; sleep 0.3; puppet key return; sleep 1; }; puppet find "is in the Keychain"; security find-generic-password -s dev.perch.Perch.ai -a claude 2>&1 | grep -E "acct|svce|could not"; shot swoop-key; closewin
turns() { sleep 0.05; printf '%s' "$1" > ~/script.json; }
say() { puppet key ctrl+opt+s; sleep 0.7; puppet type "$1"; sleep 0.3; puppet key return; }
box() { puppet ax dev.perch.Perch 12 | grep -E 'AXStaticText|AXButton|AXTextField' | grep -v 'Perch panel' | cut -c1-260 | head -${1:-12}; }
await() { local i; for i in $(seq 1 $((${2:-10}*4))); do guard 8 puppet find "$1" >/dev/null 2>&1 && return 0; sleep 0.25; done; return 1; }
hits() { [ -f "$OUT/hits.log" ] && tail -${1:-3} "$OUT/hits.log" || echo "(no hits)"; }
nhits() { cat "$OUT/hits.log" 2>/dev/null | wc -l | tr -d ' '; }
mid() { AXAPP=Safari puppet center "$@" | tr ' ' ','; }
asked() { tail -${1:-1} "$OUT/stub.log" | grep -o '"text": "[^"]*"' | tail -${2:-2} | cut -c1-260; }
downs() { grep -c DOWN "$OUT/WinA-keys.log"; }
mem() { echo "memory $1: $(footprint -p $(pid) 2>/dev/null | grep -m1 -i footprint | cut -c1-90) rss $(ps -o rss= -p $(pid)) KB"; }
wquit WinA WinB; wopen WinA "Alpha one:300,200,700,500"
section "Swoop: the settings lie behind the window in front"
settings Swoop; sleep 1; hand raise WinA "Alpha one"; puppet windows Perch | head -5; shot settings-behind
for at in 900,400 400,400; do n=$(downs); turns "[{\"calls\":[{\"name\":\"left_click\",\"input\":{\"coordinate\":[$at]}}]},{\"text\":\"Over.\"}]"; say "click it"; await "Over." 8; echo "settings open, click at $at: $(( $(downs)-n )) clicks in WinA"; asked; sleep 1; done
closewin; sleep 0.5; hand raise WinA "Alpha one"; puppet windows Perch | head -5
for at in 900,400 400,400; do n=$(downs); turns "[{\"calls\":[{\"name\":\"left_click\",\"input\":{\"coordinate\":[$at]}}]},{\"text\":\"Over.\"}]"; say "click it"; await "Over." 8; echo "settings closed, click at $at: $(( $(downs)-n )) clicks in WinA"; asked; sleep 1; done
section "Swoop: a click, a key, the button"
W_='[{"note":"Waiting long","calls":[{"name":"wait","input":{"duration":20}}]},{"text":"Never seen"}]'
turns "$W_"; say "wait"; sleep 2; puppet click 600 500; sleep 0.7; box; await "took over" 2 && pass "a click stops it" || fail "a click does not stop it"; hand state; sleep 3
turns "$W_ "; say "wait"; sleep 2; hand type x; sleep 0.7; box; await "took over" 2 && pass "a key stops it" || fail "a key does not stop it"; sleep 3
turns "$W_  "; say "wait"; sleep 2; puppet clickon Stop --exact --role AXButton; sleep 0.7; box; await "Stopped" 2 && pass "the button stops it" || fail "the button does not stop it"; sleep 3
turns "$W_   "; say "wait"; sleep 2; puppet move 700 300; sleep 0.7; box 3; puppet key esc; sleep 2; hand arrive key 8; hand taps Perch | cut -c1-70
section "Swoop: a message and a card"
open -a Safari http://localhost:8099/page; sleep 8; hand set Safari "*" 100 60 1200 800; sleep 1
C=$(mid "Message" --role AXTextArea); turns "[{\"calls\":[{\"name\":\"left_click\",\"input\":{\"coordinate\":[$C]}},{\"name\":\"type\",\"input\":{\"text\":\"hello\\n\"}}]},{\"text\":\"Over.\"}]"; say "write it"; sleep 3; box 3; hits 1; puppet key esc; sleep 2; hits 1; asked; await "Over." 5; sleep 1
for card in "4111 1111 1111 1111" "4111 1111 1111 1111 12/29 123" "4111.1111.1111.1111"; do C=$(mid "Card number" --role AXTextField); turns "[{\"calls\":[{\"name\":\"left_click\",\"input\":{\"coordinate\":[$C]}},{\"name\":\"type\",\"input\":{\"text\":\"$card\"}}]},{\"text\":\"Over.\"}]"; say "the card"; sleep 3; echo "card \"$card\": $(box 3 | grep Static | cut -c1-140)"; hits 1; puppet key esc; sleep 1.5; await "Over." 4; sleep 1; done
C=$(mid "Password" --role AXTextField); turns "[{\"calls\":[{\"name\":\"left_click\",\"input\":{\"coordinate\":[$C]}},{\"name\":\"type\",\"input\":{\"text\":\"secret\"}}]},{\"text\":\"Over.\"}]"; say "sign in"; await "Over." 8; hits 1; asked
section "Swoop: memory"
hand raise WinA "Alpha one"; mem "before"; for r in 1 2; do turns "[{\"calls\":[{\"name\":\"mouse_move\",\"input\":{\"coordinate\":[60$r,400]}}]}]"; say "forever"; await "60 steps" 120; mem "after round $r"; sleep 20; mem "20 s later"; puppet key esc; sleep 1; done; sleep 40; mem "at rest"
section "the next version of the same maker reads the key"
quit || force; plutil -replace CFBundleVersion -string 99999 src/build/Perch.app/Contents/Info.plist; resign src/build/Perch.app; rm -rf /Applications/Perch.app; ditto src/build/Perch.app /Applications/Perch.app; start; hand raise WinA "Alpha one"; turns '[{"text":"Read it."}]'
hand taps Perch | cut -c1-70; say "hello"; sleep 4; shot next-version; puppet windows | grep -i "security\|agent" | head -3; for k in 1 2 3; do T0=$(date +%s); guard 12 puppet ax dev.perch.Perch 2 | wc -l; echo "the list of Perch's parts took $(( $(date +%s)-T0 )) s"; done; sample $(pid) 1 -file "$OUT/keychain-sample.txt" >/dev/null 2>&1; force
crashes; kill $STUB; rm -rf src/build
