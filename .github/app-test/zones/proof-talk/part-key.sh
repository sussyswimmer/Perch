# Temporary: the question of macOS about the key after an update of Perch.
agent() { puppet windows | grep -c "^SecurityAgent"; }
agentwait() { local i; for i in $(seq 1 ${1:-30}); do [ "$(agent)" -gt 0 ] && return 0; sleep 0.2; done; return 1; }
agentgone() { local i; for i in $(seq 1 25); do [ "$(agent)" = 0 ] && return 0; sleep 0.2; done; return 1; }
# answers the question of macOS: allow (password and Return) or deny (Esc). It may ask twice: to use the key, and to read it
answer() {
  local f x y w h id k i n=0
  for k in 1 2 3 4; do
    f=$(puppet windows | grep "^SecurityAgent" | head -1); [ -n "$f" ] || break; id=$(echo "$f" | grep -o '#[0-9]*' | head -1); read -r x y w h <<< "$(echo "$f" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/')"; [ -n "$h" ] || break; n=$((n+1))
    if [ "$1" = allow ]; then puppet click $((x+w*2/3)) $((y+h-76)); sleep 0.4; puppet key cmd+a; puppet type "pw"; sleep 0.3; [ -z "${2:-}" ] || shot "$2"; puppet key return; else puppet click $((x+w/2)) $((y+20)); sleep 0.2; puppet key esc; fi
    for i in 1 2 3 4 5 6 7 8 9 10; do puppet windows | grep -q "^SecurityAgent $id " || break; sleep 0.2; done; sleep 1.3
  done
  [ $n -gt 0 ] && agentgone && echo "  macOS was answered: $1, questions $n" || { echo "  the question of macOS is still there, or was never there (answered $n)"; shot "agent-stays-$1"; return 1; }
}
quick() { # how long Perch takes to answer, three times, the longest in tenths of a second
  python3 - <<'P'
import subprocess,time
w=0
for _ in range(3):
    t=time.time()
    try: subprocess.run(["puppet","ax","dev.perch.Perch","2"],capture_output=True,timeout=15)
    except subprocess.TimeoutExpired: pass
    w=max(w,time.time()-t)
print(int(w*10))
P
}
stored() { security find-generic-password -s dev.perch.Perch.ai -a claude 2>/dev/null | grep -c '"acct"'; }
keyline() { puppet find "is in the Keychain" 2>/dev/null | grep -c "is in the Keychain"; }
update() { quit || force; /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $1" /Applications/Perch.app/Contents/Info.plist; codesign --force --sign - /Applications/Perch.app 2>&1 | tail -1; allback; sleep 1; }
part_key() {
  need part_key || return
  section "the key after an update"
  local x y w h saved
  saved=$(security find-generic-password -s dev.perch.Perch.ai -a claude 2>/dev/null | grep -c '"acct"'); security find-generic-password -s dev.perch.Perch.ai -a claude 2>&1 | head -2
  plan '[{"text":"Over."}]'; local a; a=$(nasks); say "before the update"; finish 6; sleep 0.5; echo "before the update: asked the service $(( $(nasks)-a )) times, windows of macOS $(agent), key $(tail -4 "$EV" | grep -o '"key": "[^"]*"' | tail -1)"
  quit || force; local c0 c1; c0=$(codesign -dvvv /Applications/Perch.app 2>&1 | grep -m1 CDHash=); /usr/libexec/PlistBuddy -c "Set :CFBundleVersion 9999" /Applications/Perch.app/Contents/Info.plist; codesign --force --sign - /Applications/Perch.app 2>&1 | tail -1; c1=$(codesign -dvvv /Applications/Perch.app 2>&1 | grep -m1 CDHash=); echo "$c0 then $c1"
  allback; sleep 1; hstart || return; local new=$(( saved == 1 && $(no $(is "$c0" "$c1")) )) up said t
  # 1: nothing stands still while macOS asks, and a second request brings no second question
  plan '[{"text":"Over."}]'; a=$(nasks); say "the first"; agentwait; up=$(( $(agent) > 0 )); sleep 0.9; said=$(hand box); shot key-asked
  judge "Swoop says that macOS asks" $new $up $(has "$said" "macOS asks if Perch may use the key") "the box: $said, windows of macOS: $(puppet windows | grep "^SecurityAgent" | head -2 | tr '\n' ' ')"
  t=$(num "$(quick)" 999); judge "Perch goes on while macOS asks" $new $(( up == 1 && $(agent) > 0 )) $(( t <= 15 )) "the slowest answer of three took $t tenths of a second (0.19.0: about 120)"
  open -a /Applications/Perch.app; sleep 1.5; puppet axpress Dock --exact --role AXButton >/dev/null 2>&1; puppet axpress Behavior --exact --role AXButton | cut -c1-80; sleep 0.6; shot key-settings; judge "Settings opens and turns its pages meanwhile" $new $(( $(agent) > 0 )) $(( $(puppet windows Perch | grep -c "Perch Settings") > 0 )) ""
  say "the second"; sleep 1.2; judge "a second request brings no second question" $new $(( $(agent) > 0 )) $(is "$(agent)" 1) "windows of macOS $(agent), the box: $(hand box)"
  judge "nothing was sent before the answer" $new 1 $(is "$(nasks)" "$a") ""
  if answer allow key-password; then sleep 3; local got; got=$(python3 -c "
import json; print(' + '.join(w for e in map(json.loads,open('$EV')) if e['kind']=='ask' and e['n']>$a for w in e['words'] if not w.startswith('(')))"); judge "after Allow both requests go on" $new 1 $(( $(has "$got" "the first") && $(has "$got" "the second") )) "sent: $got, the box: $(hand box)"; else v VOID "after Allow both requests go on: the question could not be answered"; fi
  closewin; sleep 4
  # 2: Stop while it stands, then Allow
  plan '[{"text":"Over."}]'; a=$(nasks); say "the third"; agentwait; up=$(( $(agent) > 0 )); sleep 0.9; hand press Stop; sleep 0.5; said=$(hand box); if answer allow; then sleep 4; judge "Stop while macOS asks: nothing begins afterwards" $new $up $(( $(nasks) == a && $(has "$said" Stopped) )) "the box after Stop: $said, asked the service $(( $(nasks)-a )) times"; else v VOID "Stop while macOS asks (asked: $up, the box: $said)"; pkill -x SecurityAgent; sleep 1; fi
  # 3: no
  plan '[{"text":"Over."}]'; a=$(nasks); say "the fourth"; agentwait; up=$(( $(agent) > 0 )); sleep 0.6; if answer deny; then sleep 1.5; said=$(hand box); judge "after Deny Swoop says what it needs" $new $up $(( $(nasks) == a && $(has "$said" "Swoop needs a key for Claude") )) "the box: $said"; shot key-denied; else v VOID "after Deny"; pkill -x SecurityAgent; fi
  sleep 3
  # 4: the launcher
  puppet key alt+space; sleep 0.8; puppet type "?short"; sleep 0.5; echo "  $(hand bar)"; a=$(nasks); puppet key return; agentwait; up=$(( $(agent) > 0 )); sleep 0.9; said=$(hand bar 400); shot key-launcher
  judge "the launcher stays and says that macOS asks" $new $up $(has "$said" "macOS asks if Perch may use the key") "$said"
  if answer allow; then sleep 5.5; said=$(hand bar 400); puppet type "abc"; sleep 0.5; judge "after Allow the answer comes in the launcher" $new $up $(has "$said" "Two and two are four.") "$said"; said=$(hand bar); judge "and it has the keyboard" $new $up $(has "$said" "field “abc”") "$said"; shot key-launcher-after; else v VOID "the launcher after Allow"; pkill -x SecurityAgent; fi
  puppet key esc esc esc; sleep 0.5
  # 5: Remove in Settings while it stands
  local rc gone; plan '[{"text":"Over."}]'; say "the fifth"; agentwait; up=$(( $(agent) > 0 )); pane_ Swoop; said=$(keyline); rc=$(puppet axpress Remove --exact --role AXButton | tail -1); echo "  $rc"; t=$(num "$(quick)" 999); shot key-remove
  judge "Remove in Settings while macOS asks: Perch goes on" $(( new == 1 && $said > 0 )) $(( up == 1 && $(agent) > 0 && $(has "$rc" "> 0") )) $(( t <= 15 )) "the slowest answer of three took $t tenths of a second"
  if answer deny; then sleep 1.5; gone=$(stored); judge "and then the key is gone, in Settings and in the keychain" $(( new == 1 && $said > 0 )) $(has "$rc" "> 0") $(( gone == 0 && $(keyline) == 0 )) "keys stored $gone, lines that say so $(keyline)"; shot key-removed; else v VOID "the key after Remove"; pkill -x SecurityAgent; sleep 1; fi
  up=$(is "$(alive && echo yes)" yes); i=1; quit || { i=0; force; }; judge "Perch quits after it" $(( up == 1 && $said > 0 )) $(has "$rc" "> 0") $i ""
  # 6: Remove in the other pane after one more update, with nothing asked
  hstart; typekey made-up-claude; served; update 9998; hstart; pane_ Launcher; said=$(keyline); up=$(agent); rc=$(puppet axpress Remove --exact --role AXButton | tail -1); echo "  $rc"; t=$(num "$(quick)" 999); sleep 1; gone=$(stored); i=$(agent); shot key-removed-launcher
  judge "Remove after an update, Settings, Launcher" $(( $said > 0 && up == 0 )) $(has "$rc" "> 0") $(( t <= 15 && gone == 0 && $(keyline) == 0 )) "keys stored $gone, lines that say so $(keyline), windows of macOS $i, the slowest answer $t tenths of a second"
  [ "$i" = 0 ] || answer deny; nt closeall >/dev/null; typekey made-up-claude; served
  crashes
}
