# Searching in Settings: how long a key takes, and that everything in the list still works.
lines_() { wc -l < "$LOG" | tr -d ' '; }
pp() { tail -n +$(( $1 + 1 )) "$LOG" | grep "$2"; }
# quiet : until Perch is free for a second and works no more than at rest, for 15 s at the most
REST=1
quiet() { local a b c d i=0; while :; do a=$(grep -c "PP busy" "$LOG"); c=$(grep -c "PP alive" "$LOG"); sleep 1; b=$(grep -c "PP busy" "$LOG"); d=$(grep -c "PP alive" "$LOG"); i=$((i+1)); [ $((b-a)) -le $REST ] && [ $((d-c)) -ge 3 ] && return; [ $i -ge 15 ] && { echo "    not quiet after 15 s"; return; }; done; }
empty() { puppet key cmd+a delete; quiet; }
field() { shows || fresh_ui; puppet move 1700 900; puppet key cmd+f; sleep 0.8; empty; }
# measure NAME args... : a fresh Perch, single letters and words typed fast
measure() { local w="$1" F q; shift; up --pane-keys "$@"; grep "^PP names\|^PP find\|^PP watching" "$LOG"; sleep 3; field; [ "$AXON" ] && { eyes switches >/dev/null; echo "    read once by an accessibility client"; }; F=$(lines_); sleep 3; q=$(pp $F "PP busy" | wc -l | tr -d ' '); REST=$((q/2+1)); echo "    at rest $q pieces of work in 3 s, $(pp $F "PP busy" | awk '$4-$3>0.015' | wc -l | tr -d ' ') of more than 15 ms"; F=$(lines_)
  for q in t r c t r c t r c; do eyes type $q 0.1 >/dev/null; quiet; again; done
  for q in color window screenshot tab wheel; do eyes type $q 0.07 >/dev/null; quiet; again; done
  python3 $Z/keys.py "$LOG" $F "$w" || { VOIDS=$((VOIDS+1)); shot "void-$w"; tail -5 "$LOG"; }; }
# again : the field empty and in use. 0.19.0 lets go of the field when it is emptied
again() { empty; puppet key cmd+f; sleep 0.4; }
# sampled NAME args... : where the time goes while one letter is typed and taken away again and again
sampled() { local w="$1"; shift; up --pane-keys "$@"; sleep 2; field; sample $(pid) 6 -file "$OUT/sample-$w.txt" >/dev/null 2>&1 & local job=$!; sleep 1; for q in t r c; do eyes type $q 0.1 >/dev/null; sleep 0.7; puppet key cmd+a delete; sleep 0.5; done; wait $job; ls -la "$OUT/sample-$w.txt" | cut -c20-120; }
lastpane() { pp $1 "PP pane" | tail -1 | sed -E 's/.*\[(.*)\]/\1/'; }
# works : scrolling, a click on a hit, Return and the arrow keys. The same lines for every version
works() { local F r x y name rest; up --pane-keys "$@"; sleep 2; field
  eyes type window 0.08 >/dev/null; quiet; puppet key right; sleep 0.3; echo "DO $(grep "PP place" "$LOG" | tail -1)"; eyes rows > "$OUT/rows-a.txt"; echo "DO rows in view for window: $(wc -l < "$OUT/rows-a.txt" | tr -d ' '), first $(head -1 "$OUT/rows-a.txt" | cut -d' ' -f3-)"; shot results
  [ -s "$OUT/rows-a.txt" ] || { void "no rows for window"; return; }
  read -r x y rest < "$OUT/rows-a.txt"; puppet scroll $x $((y+200)) -400; sleep 1; eyes rows > "$OUT/rows-b.txt"; echo "DO after scrolling: first $(head -1 "$OUT/rows-b.txt" | cut -d' ' -f3-)"
  cmp -s "$OUT/rows-a.txt" "$OUT/rows-b.txt" && fail "the list does not scroll" || pass "the list scrolls"; shot results-scrolled
  F=$(lines_); r=$(sed -n 5p "$OUT/rows-b.txt"); read -r x y name <<< "$r"; puppet click $x $y; sleep 1.2; echo "DO a click on [$name] opens [$(lastpane $F)]"; case "$name" in *", in $(lastpane $F)") pass "a click on a hit opens its pane" ;; *) fail "a click on [$name] opened [$(lastpane $F)]" ;; esac
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do puppet scroll $x $y -900; done; sleep 1; eyes rows > "$OUT/rows-c.txt"; echo "DO the last hit: $(tail -1 "$OUT/rows-c.txt" | cut -d' ' -f3-)"; shot results-end
  F=$(lines_); eyes type " s" 0.1 >/dev/null; sleep 1.5; echo "DO letters after the click: $(pp $F "PP query" | tail -1 | sed -E 's/.*\[/[/')"
  field; F=$(lines_); eyes type dictation 0.07 >/dev/null; puppet key return; quiet; echo "DO dictation and Return at once: [$(lastpane $F)]"; [ "$(lastpane $F)" = Dictation ] && pass "Return opens the first hit" || fail "Return opens nothing"
  F=$(lines_); puppet key down down up; sleep 0.8; echo "DO the arrows in the results: [$(lastpane $F)], $(pp $F "PP query" | wc -l | tr -d ' ') changes of the word"
  x=($(puppet find "Search settings" | head -1 | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) .*/\1 \2/')); echo "DO the search field begins at [${x[*]}]"; field; eyes type color 0.07 >/dev/null; quiet; puppet click 1073 130; sleep 0.5; shot field-at-rest; [ "${x[0]}" ] && { empty; puppet axpress Notices --exact --role AXButton >/dev/null; sleep 0.5; shot field-empty; F=$(lines_); puppet click $((x[0]-14)) $((x[1]+8)); sleep 0.4; eyes type q 0.1 >/dev/null; sleep 0.8; echo "DO a click on the symbol, then q: $(pp $F "PP query" | tail -1 | sed -E 's/.*\[/[/')"; }
  field; puppet axpress Notices --exact --role AXButton >/dev/null; puppet clickon Notices --exact --role AXButton >/dev/null; sleep 0.8; F=$(lines_); puppet key down down up; sleep 1; echo "DO the arrows in the list of panes: $(pp $F "PP pane" | sed -E 's/.*\[(.*)\]/\1/' | paste -sd, -)"; [ "$(pp $F "PP pane" | wc -l | tr -d ' ')" = 3 ] && pass "the arrow keys walk the panes" || fail "the arrow keys: $(pp $F "PP pane" | wc -l) steps"
  field; eyes type zzzz 0.05 >/dev/null; quiet; eyes found "No results" && pass "No results is said" || fail "No results is not said"; empty; }
# The version of before, built on this Mac the way the workflow builds the other, while the rest is tested.
old_build() { mkdir -p oldbuild; git -C src worktree add -f "$PWD/oldbuild/src" "$1" >/dev/null 2>&1; cp -R src/vendor oldbuild/src/ 2>/dev/null
  ( cd oldbuild; eval "$(grep -m1 "sed -i ''" ../.github/workflows/app-test.yml)"; cd src; nice -n 5 ./build.sh > ../build.txt 2>&1; echo $? > ../done ) & }
old_ready() { local i; for i in $(seq 1 $1); do [ -f oldbuild/done ] && break; sleep 5; done; [ "$(cat oldbuild/done 2>/dev/null)" = 0 ] && [ -d oldbuild/src/build/Perch.app ] && return 0; grep -A6 "error:" oldbuild/build.txt | head -20; tail -3 oldbuild/build.txt; return 1; }
# version PATH : that copy of Perch in Applications, with nothing kept from the other
version() { wipe; rm -rf /Applications/Perch.app; ditto "$1" /Applications/Perch.app; sleep 1; echo "    now $(shasum "$P" | cut -c1-10), $(du -sk /Applications/Perch.app | cut -f1) KB"; }
compared() { old_ready 130 || { void "the version of before was not built"; AXON= measure now; AXON=1 measure now-ax; return; }
  version app/Perch.app; measure now; version oldbuild/src/build/Perch.app; measure old; echo "- the same steps in 0.19.0"; works; WHO=old; smallest; AXON=1 measure old-ax; version app/Perch.app; AXON=1 measure now-ax; measure now-again; }
