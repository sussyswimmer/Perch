# What macOS answers while Accessibility is switched off and on again. Perch writes it down itself; "arm" is how it asks.
source .github/app-test/zones/back2/base.sh
wopen WinA "Alpha one:300,200,700,500"; feat all
tccutil reset PostEvent dev.perch.Perch; tccutil reset ListenEvent dev.perch.Perch; echo "more rows: [$(extras)]"
section "the switch"; open_switch
( sudo python3 $Z/db.py 34 > "$OUT/db.txt" 2>&1 & )
( sudo log stream --level debug --style compact --predicate 'subsystem == "com.apple.TCC" AND eventMessage CONTAINS "AUTHREQ" AND eventMessage CONTAINS[c] "perch"' 2>/dev/null | cut -c1-420 > "$OUT/service.txt" & )
( notifyutil -v -w com.apple.tcc.access.changed > "$OUT/notice.txt" 2>&1 & )
res() { echo "RES $*"; }
arm() { echo "$1" > /tmp/perch-arm; }
# start_ : a fresh Perch for the features SET; without watchers the two rows the test Mac has more than a person's come back
start_() { ready && return 0; echo "  no watchers with the switch alone"; grant() { sudo sqlite3 "$SYS" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('$1','dev.perch.Perch',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; }; [ "$(extras)" ] || { grant kTCCServicePostEvent; grant kTCCServiceListenEvent; sudo killall tccd; echo "  more rows: [$(extras)]"; }; ready; }
# one ARM OFF
one() { local w="$SET, arm [$1], off for $2 s" c="-" b="-" r="-"; echo; echo "- $w, $(date +%T)"; arm "$1"; hand raise WinA "Alpha one"; sleep 1.7
  if [ "$(n)" != "$B" ] || [ "$(DB)" != "2 " ]; then start_ || { void "$w: no watchers to begin with"; return; }; sleep 1.7; fi
  press "off"; stored "0 " || { void "$w: macOS did not store it, switch $(sw), stored $(DB)"; shot "not-taken"; puppet key esc; return; }
  if [ $2 != 0 ]; then watch 0 8; keysok "$w, while off"; c=${HIT:-stay}; sleep $2; fi
  press "on"; stored "2 " || { void "$w: not back on, switch $(sw), stored $(DB)"; return; }
  COUNTED=$((COUNTED+1)); hand raise WinA "Alpha one"; watch "$B" 13; keysok "$w, on again"; b=${HIT:-never}
  if [ "$HIT" ]; then rings && r=works || r=dead; res "$w | closed $c | back $b | ring $r"
  else rings && r=works || r=dead; T0=$(now); flip notice; watch "$B" 9; local a=${HIT:-never}; res "$w | closed $c | back never | ring $r | after the notice once more $a"
    [ "$a" = never ] && { up; echo "    Perch alone started again: $(n) of $B watchers"; }; fi; }
# late ARM : Perch starts while it is off, then it is switched on for the first time
late() { local w="$SET, arm [$1], first allowed while Perch runs" b r=dead; echo; echo "- $w, $(date +%T)"; arm "$1"; [ "$(sw)" = 1 ] && { press "off"; stored "0 "; }; up; sleep 4; [ "$(n)" = 0 ] || { void "$w: $(n) watchers without it"; return; }
  press "on"; stored "2 " || { void "$w: not on"; return; }; COUNTED=$((COUNTED+1)); hand raise WinA "Alpha one"; watch "$B" 14; b=${HIT:-never}; rings && r=works; res "$w | came $b ($(n) of $B) | ring $r"; }
section "every feature on"
start_ || fail "Perch has no watchers"; echo "  $B watchers"
for t in "- 0" "w 0" "- 3" "w 3" "- 10" "w 10" "-t 3" "wt 3" "- 1" "w 1" "-t 10" "wt 0"; do one $t; done
section "the usual settings"
feat usual; start_; echo "  $B watchers"
for t in "- 3" "w 3" "- 12" "w 20"; do one $t; done
section "first allowed while Perch runs"
late -; late w; late -
section "taken away by command"
feat all; for i in 1 2; do w="command $i"; arm "-t"; start_ || { void "$w: no watchers, stored $(DB)"; continue; }; sleep 2
  T0=$(now); echo "    command $T0"; tccutil reset Accessibility dev.perch.Perch; stored "" || { void "$w: stored $(DB)"; continue; }; COUNTED=$((COUNTED+1)); hand raise WinA "Alpha one"
  watch 0 24; keysok "$w"; r=dead; rings && r=works; res "$w | watchers $(n) of $B, closed ${HIT:-never} | ring $r | rows [$(extras)]"; sleep 9
  # back onto the list: a fresh Perch asks, then the switch
  up; echo "    after a fresh start: stored [$(DB)], $(n) watchers"; [ "$(DB)" ] || { settings Permissions; puppet find "Allow…" | cut -c1-120; puppet axpress "Allow…" --n 1; sleep 3; [ "$(DB)" ] || { puppet axpress "Allow…" --n 0; sleep 3; }; shot asked; AXAPP=com.apple.accessibility.universalAccessAuthWarn puppet axpress Deny; sleep 1; echo "    after asking: stored [$(DB)]"; closewin; }
  pane; done
section "end"; note "$COUNTED tries counted, $VOIDS void, no key in $LOST of $TK looks"; quit; sudo pkill -f db.py; sudo pkill -x log; pkill notifyutil; sleep 1
grep -h "^BL" "$OUT"/err-*.log "$OUT/perch-err.log" | grep -v " tick\| not admitted" | tail -60 | cut -c1-200; tail -20 "$OUT/db.txt"; wc -c "$OUT"/*.txt "$OUT"/*.log | tail -30; crashes
