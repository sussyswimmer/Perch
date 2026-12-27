# Temporary: Swoop with the made-up service. What asks first, what does not, what stops it.
swoopset() { defaults write $D swoop.enabled -bool true; defaults write $D swoop.talk -bool false; defaults write $D swoop.asks -bool true; defaults write $D swoop.model claude-opus-5-6; }
browser() { # Safari or Chrome, with the blank page
  curl -s "$U/setnav?p=blank" >/dev/null
  if [ "$1" = Safari ]; then BAPP=Safari; open -a Safari "$U/page?p=blank"; sleep 7
  else BAPP="Google Chrome"; [ -d "/Applications/Google Chrome.app" ] || { echo "no Chrome on this Mac"; return 1; }; open -na "Google Chrome" --args --no-first-run --no-default-browser-check --disable-features=Translate --user-data-dir=/tmp/chrome-test "$U/page?p=blank"; sleep 8; fi
  hand frame "$BAPP" 200 60 1300 860; sleep 0.8; echo "in front: $(puppet front)"
}
page() { # page NAME : one page, all its steps in one request
  local p=$1 i r="" line
  curl -s "$U/setnav?p=$p" >/dev/null
  for i in $(seq 1 45); do r=$(curl -s "$U/ready?p=$p"); [ "$r" = yes ] && break; sleep 0.2; done
  [ "$r" = yes ] || { v VOID "$BAPP, $p: the page did not open"; shot "page-$p"; return; }
  [ "$(puppet front)" = "$BAPP" ] || { open -a "$BAPP"; sleep 0.8; }; sleep 0.7
  curl -s "$U/run?p=$p&b=${BAPP// /-}" >/dev/null
  say "do the steps of $p" || { v VOID "$BAPP, $p: Swoop did not open"; shot "page-$p"; return; }
  finish 14 || { echo "  it stands still at step $(state): $(hand box)"; shot "stuck-$p"; esc; sleep 1; esc; }
  sleep 0.9
  while IFS= read -r line; do echo "$line" >> "$OUT/steps.txt"; v "${line%% *}" "${line#* }"; done < <(python3 "$Z/judge.py" "$EV" "$BOX" "$p" "${BAPP// /-}")
}
part_asks() {
  need part_asks || return
  section "Swoop: which steps ask first, $1"; [ "$1" = Safari ] && nosafari; browser "$1" || return
  local p; for p in ${2:-acts numbers card checkout total contact news profile plain search flight signin}; do room 45 "$p" && page $p; [ $p = acts ] && shot "after-acts"; done
}
# fresh : a Safari that was just opened, with the blank page. Nobody has asked about what is in its pages
fresh() { nosafari; browser Safari; }
nosafari() {
  osascript -e 'tell application "Safari" to quit' >/dev/null 2>&1; local i; for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -x Safari >/dev/null || break; sleep 0.3; done; pkill -x Safari; sleep 0.8
  rm -rf "$HOME/Library/Saved Application State/com.apple.Safari.savedState" "$HOME/Library/Containers/com.apple.Safari/Data/Library/Saved Application State/com.apple.Safari.savedState" 2>/dev/null
}
# snapq NAME : a picture of the first question that comes up in the next seconds
snapq() { local i; for i in $(seq 1 60); do hand box 2>/dev/null | grep -q "?.*Allow" && { /usr/sbin/screencapture -x "$OUT/question-$1.png"; return; }; command sleep 0.05; done; }
# opened PAGE : waits until the page is there
opened() { local i; curl -s "$U/setnav?p=$1" >/dev/null; for i in $(seq 1 45); do [ "$(curl -s "$U/ready?p=$1")" = yes ] && return 0; sleep 0.2; done; echo "  the page $1 did not open"; return 1; }
part_first() {
  need part_first || return
  section "Swoop: the first step in a page that was just opened"; local k p w
  echo "what macOS answers when it is asked for the first time about a button of a new page"
  for k in 1 2; do fresh; opened first && { sleep 0.7; w=$(curl -s "$U/where?p=first&k=Envoyer"); echo " try $k, the button at $w"; hand awake $w 2.5; }; done
  for p in first firstkey first firstkey first heavy; do room 40 "the first step, $p" || return; fresh; k=$((k+1)); snapq "$k-$p" & page $p; wait $!; done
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
