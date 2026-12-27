# Temporary: Swoop with the made-up service. What asks first, what does not, what stops it.
swoopset() { defaults write $D swoop.enabled -bool true; defaults write $D swoop.talk -bool false; defaults write $D swoop.asks -bool true; defaults write $D swoop.model claude-opus-5-6; }
browser() { # Safari or Chrome, with the blank page
  curl -s "$U/setnav?p=blank" >/dev/null
  if [ "$1" = Safari ]; then BAPP=Safari; open -a Safari "$U/page?p=blank"; sleep 7
  else BAPP="Google Chrome"; [ -d "/Applications/Google Chrome.app" ] || { echo "no Chrome on this Mac"; return 1; }; chrome || return 1; fi
  guard 25 bin/hand frame "$BAPP" 200 60 1300 860; sleep 0.8; echo "in front: $(puppet front)"
}
# the first start of Chrome, looked at while it takes place: what stands in its way is in the log and in the pictures
# first_ : the question of macOS at the first start of an app from the web. It is answered as a person would, with Open
first_() {
  local x y w h; read -r x y w h <<< "$(puppet windows CoreServicesUIAgent 2>/dev/null | sed -n 's/.*\[\(-*[0-9]*\),\(-*[0-9]*\) \([0-9]*\)x\([0-9]*\)\].*/\1 \2 \3 \4/p' | head -1)"; [ -n "$h" ] && [ "$h" -gt 180 ] || return 1
  shot chrome-asked; AXAPP=com.apple.coreservices.uiagent guard 8 bin/puppet clickon Open --exact --role AXButton | cut -c1-80 | grep Open || puppet click $((x + w*72/100)) $((y + h*89/100)); sleep 1.5
}
chrome() {
  local t0=$SECONDS i op; CHROMES=$((CHROMES+1)); echo "Chrome: $(defaults read "/Applications/Google Chrome.app/Contents/Info.plist" CFBundleShortVersionString), marks on it: $(xattr "/Applications/Google Chrome.app" | tr '\n' ' ')"
  guard 90 open -na "Google Chrome" --args --use-mock-keychain --no-first-run --no-default-browser-check --disable-features=Translate --user-data-dir=/tmp/chrome-test$CHROMES "$U/page?p=blank" > /tmp/chrome-open.txt 2>&1 & op=$!
  for i in $(seq 1 60); do sleep 1; [ $i = 12 ] && shot chrome-12s; [ $CHROMES = 1 ] && first_ && echo "  macOS asks after $((SECONDS-t0)) s if Chrome may be opened, and is told yes"; puppet windows "Google Chrome" 2>/dev/null | grep -q "layer 0 " && break; done
  kill -0 $op 2>/dev/null && echo "  open itself has not come back"; cat /tmp/chrome-open.txt; echo "  a window of Chrome after $((SECONDS-t0)) s, processes $(pgrep -f "Google Chrome" | wc -l | tr -d ' ')"; sleep 3; [ $CHROMES = 1 ] && shot chrome-open; puppet windows "Google Chrome" | grep -q "layer 0 "
}
page() { # page NAME : one page, all its steps in one request
  local p=$1 i r="" line
  curl -s "$U/setnav?p=$p" >/dev/null
  for i in $(seq 1 45); do r=$(curl -s "$U/ready?p=$p"); [ "$r" = yes ] && break; sleep 0.2; done
  [ "$r" = yes ] || { v VOID "$BAPP, $p: the page did not open"; shot "page-$p"; return; }
  [ "$(puppet front)" = "$BAPP" ] || { guard 15 open -a "$BAPP"; sleep 0.8; }; sleep 0.7
  curl -s "$U/run?p=$p&b=${BAPP// /-}" >/dev/null
  say "do the steps of $p" || { v VOID "$BAPP, $p: Swoop did not open"; shot "page-$p"; return; }
  finish 14 || { echo "  it stands still at step $(state): $(hand box)"; shot "stuck-$p"; esc; sleep 1; esc; }
  sleep 0.9
  while IFS= read -r line; do echo "$line" >> "$OUT/steps.txt"; v "${line%% *}" "${line#* }"; done < <(python3 "$Z/judge.py" "$EV" "$BOX" "$p" "${BAPP// /-}")
}
part_asks() {
  need part_asks || return
  section "Swoop: which steps ask first, $1"; [ "$1" = Safari ] && nosafari; browser "$1" || { v VOID "$1 did not open"; return; }
  local p; for p in ${2:-acts numbers card checkout total contact news profile plain search flight signin}; do room 45 "$p" && page $p; [ $p = acts ] && shot "after-acts"; [ $p = over ] && { shot "over-$1"; echo "  LOOKS in $1: $(guard 10 bin/hand looks 850 490 $(curl -s "$U/where?p=over&k=Place%20your%20order"))"; }; done
}
# fresh : a Safari that was just opened, with the blank page. Nobody has asked about what is in its pages
fresh() { nosafari; browser Safari; }
nosafari() {
  osascript -e 'tell application "Safari" to quit' >/dev/null 2>&1; local i; for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -x Safari >/dev/null || break; sleep 0.3; done; pkill -x Safari; sleep 0.8
  rm -rf "$HOME/Library/Saved Application State/com.apple.Safari.savedState" "$HOME/Library/Containers/com.apple.Safari/Data/Library/Saved Application State/com.apple.Safari.savedState" 2>/dev/null
}
# snapq NAME : a picture of the first question that comes up in the next seconds
snapq() { local i; for i in $(seq 1 60); do hand box 2>/dev/null | grep -qF "Allow" && { /usr/sbin/screencapture -x "$OUT/question-$1.png"; return; }; command sleep 0.05; done; }
# opened PAGE : waits until the page is there
opened() { local i; curl -s "$U/setnav?p=$1" >/dev/null; for i in $(seq 1 45); do [ "$(curl -s "$U/ready?p=$1")" = yes ] && return 0; sleep 0.2; done; echo "  the page $1 did not open"; return 1; }
part_first() {
  need part_first || return
  section "Swoop: the first step in a page that was just opened"; local k p w
  for p in ${FIRSTPAGES:-first firstkey first firstkey first heavy}; do room 40 "the first step, $p" || return; fresh; k=$((k+1)); snapq "$k-$p" & w=$!; page $p; wait $w; done
  [ $SHORT = 0 ] || { nosafari; return; }
  # another site in the same tab has a page of its own behind it
  room 30 "the first step on another site" || return; fresh; opened first; sleep 0.5; curl -s "$U/setnav?p=blank" >/dev/null; puppet key cmd+l; sleep 0.5; puppet type "http://127.0.0.1:8099/page?p=blank"; puppet key return; sleep 3; echo "another site:"; page first; shot first-other; nosafari
}
# one X Y : Swoop clicks there once. GOT: clicks that reached the test window. SAID: what came back
one() {
  local n; n=$(downs); plan "[{\"calls\":[{\"name\":\"left_click\",\"input\":{\"coordinate\":[$1,$2]}}],\"tag\":\"one\"},{\"text\":\"Over.\"}]"
  local a; a=$(nasks); say "click it"; finish 10; sleep 0.5; GOT=$(( $(downs)-n )); SAID=""; [ $(( $(nasks)-a )) -ge 2 ] && SAID=$(last); OPENED=$([ -n "$SAID" ] && echo 1 || echo 0)
}
part_front() {
  need part_front || return
  section "Swoop: Settings behind the app in front, and in front"
  pkill -x Safari; pkill -x "Google Chrome"; wopen WinA "Alpha one:500,150,900,700"; local at x y lies
  settings Swoop; hand frame dev.perch.Perch 520 120 840 760; wfront WinA; echo "in front: $(puppet front)"; shot settings-behind
  for at in "700 400" "1100 700" "900 250"; do
    read -r x y <<< "$at"; lies=$(hand at $x $y); one $x $y
    judge "a click where Settings lies behind reaches the app in front, $x,$y" $(( $(echo "$lies" | grep -c "WinA .*Perch “Perch Settings”") > 0 )) $OPENED $(( GOT == 1 && $(has "$SAID" OK) && $(no $(has "$SAID" "part of Perch")) )) "clicks $GOT, came back: $SAID. There: $lies"
  done
  open -a /Applications/Perch.app; sleep 1.2; echo "in front: $(puppet front)"; shot settings-front
  for at in "700 400" "1100 700"; do
    read -r x y <<< "$at"; lies=$(hand at $x $y); one $x $y
    judge "a click on Settings in front is refused, $x,$y" $(( $(echo "$lies" | grep -c "Perch “Perch Settings”.*WinA") > 0 )) $OPENED $(( GOT == 0 && $(has "$SAID" "part of Perch") )) "clicks $GOT, came back: $SAID. There: $lies"
  done
  closewin; wfront WinA; lies=$(hand at 960 1036); one 960 1036
  judge "a click on the dock is refused" $(has "$lies" Perch) $OPENED $(has "$SAID" "part of Perch") "came back: $SAID. There: $lies"
  plan '[{"calls":[{"name":"left_click","input":{"coordinate":[28,12]}}]},{"delay":1.6,"calls":[{"name":"key","input":{"text":"Escape"}}]},{"text":"Over."}]'; OPENED=0; say "open the menu" && OPENED=1; local menu=0 i; for i in $(seq 1 30); do puppet windows | grep -q "layer 101 " && { menu=1; break; }; sleep 0.15; done; finish 8; sleep 0.4
  judge "a click in the menu bar opens the menu" $OPENED $(( $(nasks) > 0 )) $menu "came back: $(python3 -c "import json;print([e['results'] for e in map(json.loads,open('$EV')) if e['kind']=='ask'][-2:])")"
}
part_late() {
  need part_late || return
  section "Swoop: a window comes up just before the click"
  local k f open hit; for k in 1 2 3 4 5; do room 15 late || return; wfront WinA; f=/tmp/late$k.txt; hand late 760 300 380 260 > $f 2>&1 & sleep 1.2; one 950 420; sleep 0.4; open=$(grep -c "late open" $f); hit=$(grep -c "late clicked" $f)
  if [ "$open" = 1 ] && [ "$GOT" = 1 ]; then v VOID "late window $k: the click was there before the window. $SAID"
  else judge "a late window at the place gets no click, try $k" $open $OPENED $(( hit == 0 && GOT == 0 && $(has "$SAID" "Another window came up") )) "clicks in it $hit, in the app $GOT, came back: $SAID"; fi; sleep 2.4; done
}
part_stop() {
  need part_stop || return
  section "Swoop: Esc, a click, a key and the Stop button"
  local many='[{"calls":[' i; for i in $(seq 1 14); do many="$many{\"name\":\"left_click\",\"input\":{\"coordinate\":[$((560+i*50)),400]}},{\"name\":\"wait\",\"input\":{\"duration\":0.4}},"; done; many="${many%,}]},{\"text\":\"Over.\"}]"
  stopby() { # stopby WHAT EXPECTED COMMAND...
    local what=$1 want=$2 n0 n1 n2 a1 a2 said i ready=0; shift 2; room 25 "$what" || return; wfront WinA; n0=$(downs); plan "$many"; say "many clicks" || { v VOID "$what: Swoop did not open"; return; }
    for i in $(seq 1 60); do [ $(( $(downs)-n0 )) -ge 3 ] && { ready=1; break; }; sleep 0.1; done
    touch /tmp/hand; "$@"; sleep 0.8; said=$(hand box); rm -f /tmp/hand; n1=$(downs); a1=$(nasks); sleep 5; n2=$(downs); a2=$(nasks)
    if [ "$what" = "nothing" ]; then finish 12; sleep 0.5; judge "left alone, all 14 clicks are made" $ready 1 $(is $(( $(downs)-n0 )) 14) "clicks $(( $(downs)-n0 ))"; return; fi
    judge "$what stops it" $ready $(( n1-n0 < 14 )) $(( n2 == n1 && a2 == a1 && $(has "$said" "$want") )) "clicks before $((n1-n0)), in the 5 s after $((n2-n1)), asked the service again $((a2-a1)) times, the box: $said"
  }
  stopby nothing "" true
  stopby Esc "Stopped" puppet key esc
  echo "  Esc keys that reached the app: $(grep -c "KEY 53" "$OUT/WinA-keys.log")"
  stopby "a click elsewhere" "You took over" puppet click 250 500
  stopby "a key" "You took over" puppet key x
  stopby "the Stop button" "Stopped" hand press Stop
  room 20 slow || return; wfront WinA; local n0 a1 said; n0=$(downs); plan '[{"delay":5,"calls":[{"name":"left_click","input":{"coordinate":[700,400]}}]},{"text":"Over."}]'; say "be slow"; a1=$(nasks); for i in $(seq 1 25); do [ "$(nasks)" -gt "$a1" ] && break; sleep 0.1; done
  local asked=$(( $(nasks) > a1 )); esc; sleep 0.4; said=$(hand box); a1=$(nasks); sleep 7; judge "Esc while the service thinks" $asked 1 $(( $(downs) == n0 && $(nasks) == a1 && $(has "$said" Stopped) )) "clicks after it $(( $(downs)-n0 )), asked again $(( $(nasks)-a1 )), the box: $said"
}
saidlog() { python3 - "$BOX" "$1" <<'P'
import json,sys
print(" > ".join(e["text"] for e in map(json.loads,open(sys.argv[1])) if e["kind"]=="box" and e["t"]>=float(sys.argv[2]) and e["text"]))
P
}
part_limit() {
  need part_limit || return
  section "Swoop: too many requests and no money left"
  quit || force; defaults write $D swoop.model gpt-6.2-sol; hstart || return; typekey made-up-openai; local t a s
  limit() { t=$(python3 -c 'import time;print(time.time())'); a=$(nasks); plan "$1"; say "hello" || return 1; finish "${2:-20}"; sleep 1; a=$(( $(nasks)-a )); s=$(saidlog $t); }
  limit '[{"status":429,"body":{"error":{"message":"Rate limit reached for requests","type":"requests","param":null,"code":"rate_limit_exceeded"}}},{"text":"Over."}]'
  judge "too many requests: it waits and goes on" 1 $(( a >= 1 )) $(( a == 2 && $(has "$s" "Waiting for ChatGPT") && $(has "$s" "Over.") && $(no $(has "$s" credit)) )) "asked $a times, the box: $s"
  limit '[{"status":429,"body":{"error":{"message":"You exceeded your current quota","type":"insufficient_quota","param":null,"code":"insufficient_quota"}}}]' 5
  judge "no money left: it says so at once" 1 $(( a >= 1 )) $(( a == 1 && $(has "$s" "no credit left") )) "asked $a times, the box: $s"; shot no-credit
  if room 50 "the limit four times"; then limit '[{"status":429,"body":{"error":{"message":"Rate limit reached","type":"tokens","param":null,"code":"rate_limit_exceeded"}}},{"status":429,"body":{"error":{"message":"Rate limit reached","type":"tokens","param":null,"code":"rate_limit_exceeded"}}},{"status":429,"body":{"error":{"message":"Rate limit reached","type":"tokens","param":null,"code":"rate_limit_exceeded"}}},{"status":429,"body":{"error":{"message":"Rate limit reached","type":"tokens","param":null,"code":"rate_limit_exceeded"}}}]' 20
  judge "too many requests to the end: it says that, not no credit" 1 $(( a >= 1 )) $(( a == 4 && $(has "$s" "is limiting requests") && $(no $(has "$s" credit)) )) "asked $a times, the box: $s"; shot limit-end; fi
  quit || force; defaults write $D swoop.model claude-opus-5-6; hstart
}
# one picture of each kind of question: the asker takes it when a kind comes up for the first time
kindsay() { local a; a=$(nq); plan "$2"; say "$1" || { v VOID "$1: Swoop did not open"; return; }; finish 10; sleep 0.7; judge "$1 asks first" 1 $(( $(num "$(state | cut -d' ' -f1)") > 1 )) $(( $(nq) > a )) "$(grep '"kind":"question"' "$BOX" | tail -1 | grep -o '"text":"[^}]*' | cut -c1-200) then $(last | cut -c1-120)"; }
part_kinds() {
  need part_kinds || return
  section "one picture of each kind of question"; local p x y a
  pgrep -x WinA >/dev/null || wopen WinA "Alpha one:500,150,900,700"; wfront WinA; kindsay "quit an app" '[{"calls":[{"name":"key","input":{"text":"cmd+q"}}]},{"text":"Over."}]'; pgrep -x WinA >/dev/null && echo "  WinA is still open"
  kindsay "a yes or no of the model" '[{"calls":[{"name":"ask_user","input":{"question":"Shall I order the tea for $12?","kind":"confirm"}}]},{"text":"Over."}]'
  plan '[{"calls":[{"name":"ask_user","input":{"question":"Which color do you want?","kind":"answer"}}]},{"text":"Over."}]'; say "ask me something"; sleep 1.6; shot kind-answer; a=$(hand box); puppet type "blue"; sleep 0.3; puppet key return; finish 8; judge "a question of the model takes a written answer" $(has "$a" "Which color") 1 $(has "$(last)" blue) "$a, then $(last)"
  room 60 Terminal || return; guard 20 open -a Terminal; sleep 4; kindsay "a line in Terminal" '[{"calls":[{"name":"type","input":{"text":"echo hello"}},{"name":"key","input":{"text":"Return"}}]},{"text":"Over."}]'; pkill -x Terminal
  room 60 Finder || return; mkdir -p ~/hid; echo a > ~/hid/plain.txt; open ~/hid; sleep 1.5; open -R ~/hid/plain.txt; sleep 1.5; kindsay "delete in Finder" '[{"calls":[{"name":"key","input":{"text":"cmd+BackSpace"}}]},{"text":"Over."}]'; [ -f ~/hid/plain.txt ] && echo "  the file is still there"; puppet key cmd+w
  room 60 "System Settings" || return; guard 20 open "x-apple.systempreferences:com.apple.Appearance-Settings.extension"; sleep 5; read -r x y <<< "$(python3 - <<'P'
import subprocess,re
o=subprocess.run(["puppet","ax","com.apple.systempreferences","40"],capture_output=True,text=True).stdout
for r in ("AXCheckBox","AXRadioButton","AXPopUpButton"):
    m=[tuple(map(int,g)) for l in o.splitlines() if r in l for g in re.findall(r"\[(-?\d+),(-?\d+) (\d+)x(\d+)\]",l)]
    m=[g for g in m if g[2]>8 and g[1]>120 and g[1]<900]
    if m: x,y,w,h=m[0]; print(x+w//2,y+h//2); break
P
)"; echo "  a switch at $x,$y"; [ -n "$y" ] && kindsay "a switch in System Settings" "[{\"calls\":[{\"name\":\"left_click\",\"input\":{\"coordinate\":[$x,$y]}}]},{\"text\":\"Over.\"}]"; osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; pkill -x "System Settings"
  part_asks Safari "${KINDPAGES:-news paidnews first bare card contact onenumber}"; nosafari
}
