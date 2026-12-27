wopen WinA "Alpha one:300,200,700,500"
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
section "a click, words, an answer"
hand raise WinA "Alpha one"
turns '[{"note":"Clicking into the window","calls":[{"name":"left_click","input":{"coordinate":[600,400]}},{"name":"type","input":{"text":"hello from the stub"}}]},{"delay":1.5,"calls":[{"name":"key","input":{"text":"Return"}},{"name":"left_click","input":{"coordinate":[700,450],"text":"shift"}},{"name":"scroll","input":{"coordinate":[600,400],"scroll_direction":"down","scroll_amount":3}}]},{"delay":1,"text":"I wrote hello."}]'
puppet key ctrl+opt+s; sleep 0.7; box; shot swoop-line; puppet type "write hello"; sleep 0.3; puppet key return; sleep 1.6; box; shot swoop-working; await "I wrote hello" 20 && pass "it ends with the answer" || fail "no answer in the box"; box; shot swoop-done; grep -v FLAGS "$OUT/WinA-keys.log" | tail -30 | cut -c14-90; hand state; AXAPP=WinA puppet value "" --role AXTextArea
section "a question goes on from the last"
turns '[{"text":"Still here."}]'; sleep 1; say "and now"; await "Still here" 10; tail -1 "$OUT/stub.log" | cut -c1-900
section "stopping"
turns '[{"note":"Waiting long","calls":[{"name":"wait","input":{"duration":20}}]},{"text":"Never seen"}]'
say "wait"; sleep 2; box; T0=$(wc -l < "$OUT/WinA-keys.log"); puppet key esc; sleep 0.7; box; await "Stopped" 2 && pass "Esc stops it" || fail "Esc does not stop it"; tail -n +$((T0+1)) "$OUT/WinA-keys.log" | grep KEY | head -3; hand state; sleep 4; words_() { hand type a b c; sleep 0.4; tail -3 "$OUT/WinA-keys.log"; }; words_
say "wait"; sleep 2; puppet click 600 500; sleep 0.7; box; await "took over" 2 && pass "a click stops it" || fail "a click does not stop it"; sleep 3
say "wait"; sleep 2; puppet key x; sleep 0.7; box; await "took over" 2 && pass "a key stops it" || fail "a key does not stop it"; sleep 3
say "wait"; sleep 2; puppet clickon Stop --exact --role AXButton; sleep 0.7; box; sleep 3
turns '[{"delay":12,"text":"Late"}]'; say "slow service"; sleep 2; puppet key esc; sleep 1; box; sleep 3; hand taps Perch
turns '[{"calls":[{"name":"left_click","input":{"coordinate":[600,400]}},{"name":"left_mouse_down","input":{}},{"name":"wait","input":{"duration":15}}]},{"text":"x"}]'; say "press"; sleep 3; hand state; puppet key esc; sleep 1; hand state; puppet move 600 420; sleep 2
turns '[{"calls":[{"name":"hold_key","input":{"text":"shift+a","duration":12}}]},{"text":"x"}]'; say "hold"; sleep 2.5; hand state; puppet key esc; sleep 1; hand state; sleep 2
turns '[{"note":"Typing much","calls":[{"name":"type","input":{"text":"'$(printf 'lorem ipsum %.0s' $(seq 1 12))'"}},{"name":"type","input":{"text":"'$(printf 'dolor sit %.0s' $(seq 1 15))'"}},{"name":"type","input":{"text":"'$(printf 'amet con %.0s' $(seq 1 15))'"}}]},{"text":"x"}]'; say "type much"; sleep 1.1; puppet key esc; sleep 2; box; hand state
section "a word while it works"
turns '[{"calls":[{"name":"wait","input":{"duration":5}}]},{"text":"Heard it."}]'; say "wait"; sleep 1.5; say "the blue one"; box; await "Heard it" 15; tail -1 "$OUT/stub.log" | grep -o 'the blue one' | head -1; sleep 1
section "the page"
open -a Safari http://localhost:8099/page; sleep 8; hand set Safari "*" 100 60 1200 800; hand frame Safari "*"; sleep 1; shot page; AXAPP=Safari puppet find "Delete" | head; AXAPP=Safari puppet find "Security code"
click_() { echo "[{\"calls\":[{\"name\":\"left_click\",\"input\":{\"coordinate\":[$1]}}]},{\"text\":\"Over.\"}]"; }
asks_() { # role label : clicks it through Swoop and says whether a question came
  local c n; c=$(mid "$2" --exact --role "$1"); [ -n "$c" ] || { echo "  $2: not found"; return; }; n=$(nhits); turns "$(click_ "$c")"; say "press it"
  local i asked=no; for i in $(seq 1 24); do if puppet find "Allow" --exact --role AXButton >/dev/null 2>&1; then asked=yes; break; fi; puppet find "Over." >/dev/null 2>&1 && break; sleep 0.25; done
  if [ $asked = yes ]; then box 3 | grep Static; [ "$3" = shot ] && shot "ask-$1"; if [ "$4" = yes ]; then puppet clickon Allow --exact --role AXButton; else puppet key esc; fi; sleep 1.5; fi
  sleep 0.5; echo "  $1 \"$2\": asked $asked, pressed $([ "$(nhits)" -gt "$n" ] && echo yes || echo no)"; puppet find "Over." >/dev/null 2>&1 || await "Over." 6; puppet clickon "Over." >/dev/null 2>&1; sleep 0.4; }
asks_ AXButton Delete shot; asks_ AXButton Delete "" yes; asks_ AXButton "Pay now"; hits; tail -2 "$OUT/stub.log" | grep -o 'The user said[^"]*' 
for b in Envoyer Supprimer Checkout Subscribe "Complete order" "Start free trial" Confirm "Jetzt kaufen" "Löschen" "送信" Overwrite Reply; do asks_ AXButton "$b"; done; for l in "Delete account" "Delete my whole account" "Place your order now"; do asks_ AXLink "$l"; done
section "questions switched off"
defaults write $D swoop.asks -bool false; restart; sleep 1; hand raise Safari "*"; asks_ AXButton Delete; asks_ AXButton "Pay now"; asks_ AXButton "Complete order"; defaults write $D swoop.asks -bool true; restart; sleep 1; hand raise Safari "*"
section "fields of the page"
C=$(mid "Security code" --role AXTextField); n=$(nhits); turns "[{\"calls\":[{\"name\":\"left_click\",\"input\":{\"coordinate\":[$C]}},{\"name\":\"type\",\"input\":{\"text\":\"123\"}},{\"name\":\"key\",\"input\":{\"text\":\"Return\"}}]},{\"text\":\"Over.\"}]"; say "fill it in"; sleep 4; box 4; hits 2; await "Over." 6; puppet key esc; sleep 1
C=$(mid "Message" --role AXTextArea); turns "[{\"calls\":[{\"name\":\"left_click\",\"input\":{\"coordinate\":[$C]}},{\"name\":\"type\",\"input\":{\"text\":\"hello\\\\n\"}}]},{\"text\":\"Over.\"}]"; say "write it"; sleep 3; box 4; shot ask-return; puppet key esc; sleep 2; hits 2; await "Over." 6; sleep 1
turns "[{\"calls\":[{\"name\":\"left_click\",\"input\":{\"coordinate\":[$C]}},{\"name\":\"type\",\"input\":{\"text\":\"one\\\\ntwo\"}}]},{\"text\":\"Over.\"}]"; say "two lines"; sleep 4; box 4; hits 2; await "Over." 6; sleep 1
C=$(mid "Password" --role AXTextField); turns "[{\"calls\":[{\"name\":\"left_click\",\"input\":{\"coordinate\":[$C]}},{\"name\":\"type\",\"input\":{\"text\":\"secret\"}}]},{\"calls\":[{\"name\":\"key\",\"input\":{\"text\":\"super+v\"}}]},{\"calls\":[{\"name\":\"key\",\"input\":{\"text\":\"Return\"}}]},{\"text\":\"Over.\"}]"; say "sign in"; sleep 2; shot secure; hand state; await "Over." 12; hits 2; tail -3 "$OUT/stub.log" | grep -o 'A password field has[^"]*' | head -3; sleep 1
for card in "4111 1111 1111 1111" "4111 1111 1111 1111 123" "4111.1111.1111.1111"; do C=$(mid "Card number" --role AXTextField); turns "[{\"calls\":[{\"name\":\"left_click\",\"input\":{\"coordinate\":[$C]}},{\"name\":\"type\",\"input\":{\"text\":\"$card\"}}]},{\"text\":\"Over.\"}]"; say "the card"; sleep 3; echo "card \"$card\": $(puppet find "Type a card number" 2>/dev/null | head -1 | cut -c1-90)"; puppet key esc; sleep 1.5; hits 1; await "Over." 5; sleep 1; done
section "a terminal"
open -a Terminal; sleep 2; turns '[{"calls":[{"name":"type","input":{"text":"touch ~/ran-it\n"}}]},{"text":"Over."}]'; say "make a file"; sleep 3; box 4; shot ask-terminal; puppet key esc; sleep 2; ls ~/ran-it 2>&1; await "Over." 6; sleep 1
turns '[{"calls":[{"name":"key","input":{"text":"ctrl+u"}},{"name":"type","input":{"text":"touch ~/ran-it"}},{"name":"key","input":{"text":"ctrl+shift+m"}}]},{"text":"Over."}]'; say "make a file"; sleep 4; box 3; ls ~/ran-it 2>&1; await "Over." 6; puppet key esc; sleep 1
osascript -e 'tell application "Terminal" to quit' >/dev/null 2>&1 & sleep 1; hand raise WinA "Alpha one"
section "what a service can answer"
err() { turns "$2"; say "$1"; sleep "${3:-2}"; echo "- $1:"; box 3 | grep Static; puppet key esc; sleep 1.2; }
err "401" '[{"status":401,"body":{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}}]'
err "no money" '[{"status":400,"body":{"type":"error","error":{"type":"invalid_request_error","message":"Your credit balance is too low to access the Anthropic API."}}}]'
err "429 once" '[{"status":429,"headers":{"retry-after":"1"}},{"text":"After the wait."}]' 5; err "529" '[{"status":529},{"status":529},{"status":529},{"status":529}]' 26
err "declined" '[{"stop":"refusal"},{"stop":"refusal"}]' 3; err "cut off" '[{"stop":"max_tokens","text":"Half an ans","calls":[]}]'; err "after the cut" '[{"text":"New talk."}]' 3; tail -1 "$OUT/stub.log" | grep -o '"thread": {[^}]*}'
err "not JSON" '[{"raw":"<html>oops</html>"}]'; err "no such tool" '[{"calls":[{"name":"fly","input":{}}]},{"text":"Went on."}]' 3; err "outside" '[{"calls":[{"name":"left_click","input":{"coordinate":[5000,5000]}}]},{"text":"Went on."}]' 3
err "thread gone" '[{"status":404,"body":{"type":"error","error":{"type":"not_found_error","message":"gone","details":{"error_code":"thread_not_found"}}}},{"text":"Told it all again."}]' 3
section "sixty steps"
turns '[{"calls":[{"name":"mouse_move","input":{"coordinate":[600,400]}}]}]'; S=$(date +%s); say "forever"; await "60 steps" 150; echo "$(( $(date +%s)-S )) s"; box 3; cpu; sleep 2; puppet key esc
section "ChatGPT"
defaults write $D swoop.model gpt-6.2-sol; restart; sleep 1; hand raise WinA "Alpha one"
turns '[{"text":"On it","actions":[{"type":"click","button":"left","x":600,"y":400},{"type":"type","text":"from sol"},{"type":"keypress","keys":["CMD","A"]}]},{"actions":[{"type":"scroll","x":600,"y":400,"scroll_x":0,"scroll_y":300},{"type":"drag","path":[{"x":500,"y":400},{"x":700,"y":420}]},{"type":"double_click","x":600,"y":400}],"checks":[{"id":"c1","code":"malicious_instructions","message":"This looks odd."}]},{"calls":[{"name":"zoom","input":{"region":[100,100,500,400]}}]},{"text":"Sol is done."}]'
say "do it"; sleep 6; box 4; shot sol-check; puppet clickon Allow --exact --role AXButton; await "Sol is done" 15 && pass "ChatGPT's form works" || fail "ChatGPT's form"; box 3; tail -4 "$OUT/stub.log" | cut -c1-1800; grep KEY "$OUT/WinA-keys.log" | tail -12 | cut -c14-70
err "no credit" '[{"status":429,"body":{"error":{"type":"insufficient_quota","code":"insufficient_quota","message":"You exceeded your current quota"}}}]'
err "too fast" '[{"status":429,"body":{"error":{"type":"requests","code":"rate_limit_exceeded","message":"Rate limit reached for gpt-6.2-sol on requests per min (RPM): Limit 3, Used 3, Requested 1. Please try again in 1s."}}},{"text":"After the pause."}]' 5
section "DeepSeek"
defaults write $D swoop.model deepseek-flash; restart; sleep 1; hand raise WinA "Alpha one"
turns '[{"calls":[{"name":"left_click","input":{"coordinate":[810,758]}}]},{"calls":[{"name":"left_click","input":{"coordinate":[312,370]}},{"name":"type","input":{"text":"deep"}}]},{"text":"Deep is done."}]'; say "do it"; await "Deep is done" 20 && pass "DeepSeek's form works" || fail "DeepSeek's form"; box 3; grep -E "DOWN|KEY" "$OUT/WinA-keys.log" | tail -5; tail -3 "$OUT/stub.log" | cut -c1-900
turns '[{"text":"I cannot see pictures."}]'; restart; sleep 1; hand raise WinA "Alpha one"; say "do it"; sleep 5; box 3
section "Perch ends while it works"
defaults write $D swoop.model claude-opus-5-6; restart; sleep 1; hand raise WinA "Alpha one"; turns '[{"calls":[{"name":"wait","input":{"duration":20}}]}]'; say "wait"; sleep 2; quit; hand state; hand arrive key 8
section "the next version of the same maker reads the key"
plutil -replace CFBundleVersion -string 99999 src/build/Perch.app/Contents/Info.plist; resign src/build/Perch.app; rm -rf /Applications/Perch.app; ditto src/build/Perch.app /Applications/Perch.app; start; hand raise WinA "Alpha one"; turns '[{"text":"Read it."}]'
say "hello"; sleep 4; shot next-version; puppet windows | grep -i "security\|agent" | head -3; T0=$(date +%s); guard 20 puppet find "Read it" | head -1; echo "Perch answered after $(( $(date +%s)-T0 )) s"; hand arrive key 8
crashes; kill $STUB; rm -rf src/build
