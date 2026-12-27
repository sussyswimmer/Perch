# The second look: the calculator's smallest size from every side and with both lines, a window 0.19.0 kept too small,
# a second display, more panes, and the list of results after one more letter.
TEXT1="Not saved. Perch cannot write your sheets to the disk and keeps trying."
TEXT2="Your saved sheets cannot be read right now, so nothing is saved. Perch keeps trying."
grab() { puppet drag "$1" "$2" "$3" "$4" 0.8; sleep 0.8; }
# right X Y, left X Y : the lower right or the lower left corner of the calculator is drawn to that point
right() { local b; b=($(bounds)); grab $((b[0]+b[2]-2)) $((b[1]+b[3]-2)) "$1" "$2"; }
left() { local b; b=($(bounds)); grab $((b[0]+2)) $((b[1]+b[3]-2)) "$1" "$2"; }
small() { [ "$1" = full ] && echo "460 280" || echo "280 200"; }
near() { local d=$(( $1 - $2 )); [ ${d#-} -le 2 ]; }
form() { [ "$1" = compact ] && puppet axpress "Open as Scratchpad" --exact --role AXButton | cut -c1-60 || puppet axpress "Open in Full Window" --exact --role AXButton | cut -c1-60; sleep 1.2; }
# corners FORM : drawn in from both lower corners, and out again
corners() { local s=$1 a b c; a=($(bounds)); [ "${#a[@]}" = 4 ] && [ "${a[2]} ${a[3]}" != "$(small $s)" ] || { void "$s: it is not larger than its smallest size to begin with, [${a[*]}]"; return; }
  left $((a[0]+a[2]-90)) $((a[1]+90)); b=($(bounds)); echo "DO $s, lower left corner drawn in: [${a[*]}] to [${b[*]}]"
  [ "${b[2]} ${b[3]}" = "$(small $s)" ] && near $((b[0]+b[2])) $((a[0]+a[2])) && near ${b[1]} ${a[1]} && pass "$s: from the left it stops at its smallest size, and its right edge stays" || fail "$s: from the left [${b[*]}]"
  left $((a[0]+10)) $((a[1]+a[3]-10)); c=($(bounds)); echo "DO $s, lower left corner drawn out: [${c[*]}]"; [ "${c[2]:-0}" -gt $((b[2]+20)) ] && [ "${c[3]:-0}" -gt $((b[3]+20)) ] || { void "$s: it did not grow"; return; }
  right $((c[0]+90)) $((c[1]+90)); b=($(bounds)); echo "DO $s, lower right corner drawn in: [${b[*]}]"
  [ "${b[2]} ${b[3]}" = "$(small $s)" ] && near ${b[0]} ${c[0]} && near ${b[1]} ${c[1]} && pass "$s: from the right it stops at its smallest size and stays where it is" || fail "$s: from the right [${b[*]}]"; }
# unsaved FORM NAME : the folder is read only and a line is typed
unsaved() { local n="$1-$2"; TEXT="$TEXT1"; WAS=$(bounds); echo "- $n: [$WAS]"; line_ && { void "$n: the line is there before anything is wrong"; return; }
  chmod 500 "$SUP/tally"; puppet key cmd+down; puppet type $'\n2 + 2'
  until_ 14 line_ && sleep 1 && held "$n" || { void "$n: nothing says that it is not saved"; shot "calc-nothing-$n"; chmod 700 "$SUP/tally"; sleep 11; return; }
  chmod 700 "$SUP/tally"; until_ 16 noline_ && pass "$n: the line goes" || fail "$n: the line stays"; sleep 0.6; [ "$(bounds)" = "$WAS" ] && pass "$n: the same size afterwards" || fail "$n: was $WAS, afterwards $(bounds)"; }
unread() { local n="$1-$2"; TEXT="$TEXT2"; WAS=$(bounds); echo "- $n: [$WAS]"; until_ 12 line_ && held "$n" || { void "$n: nothing says that the sheets cannot be read"; shot "calc-nothing-$n"; }; }
calculator() { local s b; up; defaults write $D tools.tallyKey -bool true; up; fresh_ui; puppet key cmd+w; opencalc || { void "the calculator does not open by its key"; return; }
  puppet key cmd+n; sleep 0.5; puppet type "Rent 100"; sleep 2; [ -f "$SUP/tally/sheets.json" ] || { void "no file of sheets"; return; }
  for s in full compact; do [ $s = compact ] && form compact; unsaved $s own; corners $s; [ "$(bounds | cut -d' ' -f3-)" = "$(small $s)" ] && unsaved $s small || void "$s: not at its smallest size, [$(bounds)]"; done
  quit; chmod 000 "$SUP/tally/sheets.json"; chmod 500 "$SUP/tally"; up; fresh_ui; puppet key cmd+w; opencalc; sleep 1
  for s in full compact; do [ $s = compact ] && form compact; b=($(bounds)); [ "${b[2]} ${b[3]}" = "$(small $s)" ] && pass "$s: it opens at the size it was left with" || fail "$s: left at $(small $s), opens at [${b[*]}]"; unread $s small
    [ $s = full ] && right $((b[0]+778)) $((b[1]+498)) || right $((b[0]+338)) $((b[1]+298)); unread $s large; done
  chmod 700 "$SUP/tally"; chmod 600 "$SUP/tally/sheets.json"; TEXT="$TEXT2"; until_ 20 noline_ && pass "the second line goes" || fail "the second line stays"; }
frame_() { defaults read $D "NSWindow Frame $1" 2>/dev/null; }
# within NAME x y w h X Y W H : the window lies on that display
within() { local n="$1"; shift; [ "${1:-x}" != x ] && [ $1 -ge $5 ] && [ $2 -ge $6 ] && [ $(($1+$3)) -le $(($5+$7)) ] && [ $(($2+$4)) -le $(($6+$8)) ] && pass "$n: whole on the display" || fail "$n: [$1 $2 $3 $4] is not whole on [$5 $6 $7 $8]"; }
swap() { quit || force; rm -rf /Applications/Perch.app; ditto "$1" /Applications/Perch.app; sleep 1; echo "    now $(shasum "$P" | cut -c1-10)"; }
# opens NAME : the calculator opened in both forms after something was kept
opens() { local a b; defaults write $D tools.tallyKey -bool true; up; fresh_ui; puppet key cmd+w; opencalc || { void "$1: the calculator does not open"; return 1; }; a=$(bounds); form compact >/dev/null; b=$(bounds); echo "DO $WHO, $1: full [$a], compact [$b]"; FULL="$a"; COMPACT="$b"; }
keep_() { defaults write $D "NSWindow Frame $1" "$2"; }
size_() { echo "$1" | cut -d' ' -f3-; }
OLDAPP=oldbuild/src/build/Perch.app; NEWAPP=app/Perch.app
old() { WHO=old; swap $OLDAPP; }; new() { WHO=now; swap $NEWAPP; }
# corner NAME X Y : in 0.19.0 the small form, drawn in as far as it goes, is put there and Perch is quit. KEPT is what it kept
corner() { local n="$1"; KEPT=""; old; opens "before the corner" || return 1; least; hand set Perch "Calculator Scratchpad" $2 $3 178 92 || hand set Perch Calculator $2 $3 178 92; sleep 0.8; echo "DO old, $n: put to [$(bounds)]"
  [ "$(bounds)" = "$2 $3 178 92" ] || { void "$n: it could not be put there"; return 1; }; quit; KEPT=$(frame_ PerchTallyCompact); echo "DO old, $n: kept [$KEPT]"; opens "$n"; shot "$4-old"; quit; }
# comes NAME X Y W H : after that, this version opens it large enough and whole on that display, and the same the next time
comes() { local n="$1" at; shift; quit; keep_ PerchTallyCompact "$KEPT"; opens "$n" || return; [ "$(size_ "$COMPACT")" = "280 200" ] && pass "$n: the smallest size" || fail "$n: [$COMPACT]"; within "$n" $COMPACT "$@"; at="$COMPACT"; quit; opens "$n, once more"; [ "$COMPACT" = "$at" ] && pass "$n: the same the next time" || fail "$n: was [$at], the next time [$COMPACT]"; }
kept() { local f c s v a b d; old_ready 130 || { void "the version of before was not built"; return; }
  WHO=old; version $OLDAPP; opens "first time"; a="$FULL | $COMPACT"; quit; WHO=now; version $NEWAPP; opens "first time"; [ "$a" = "$FULL | $COMPACT" ] && pass "both forms open the first time where they did" || fail "the first time: $a, now $FULL | $COMPACT"
  WHO=old; version $OLDAPP; smallest; quit; f=($(frame_ PerchTally)); c=($(frame_ PerchTallyCompact)); echo "DO old, kept: full [${f[*]}] compact [${c[*]}]"; [ "${f[2]:-999}" -lt 460 ] && [ "${c[2]:-999}" -lt 280 ] || { void "0.19.0 kept no window that is too small"; return; }
  opens "small ones again"; quit; keep_ PerchTally "${f[*]} "; keep_ PerchTallyCompact "${c[*]} "; new; opens "small ones" || return; shot after-old
  [ "$FULL" = "${f[0]} $((1080-f[1]-f[3])) 460 280" ] && pass "full: it opens at its smallest size, where it was" || fail "full: kept [${f[*]}], opens at [$FULL]"
  [ "$COMPACT" = "${c[0]} $((1080-c[1]-c[3])) 280 200" ] && pass "compact: it opens at its smallest size, where it was" || fail "compact: kept [${c[*]}], opens at [$COMPACT]"
  d="${c[*]:4:4} "; for WHO in old new; do $WHO; quit; keep_ PerchTally "1400 300 900 400 $d"; keep_ PerchTallyCompact "1700 500 340 300 $d"; opens "usual sizes over the right edge"; [ $WHO = old ] && a="$FULL | $COMPACT"; done
  [ "$(size_ "$FULL") $(size_ "$COMPACT")" = "900 400 340 300" ] && [ "$a" = "$FULL | $COMPACT" ] && pass "windows of a usual size open where they did" || fail "usual sizes: $a, now $FULL | $COMPACT"
  quit; defaults delete $D "NSWindow Frame PerchTallyCompact"; keep_ PerchScratchpad "1200 600 340 260 $d"; opens "the place of the Scratchpad"; [ "$COMPACT" = "1200 220 340 260" ] && pass "without a place of its own it takes the Scratchpad's" || fail "the Scratchpad's place: [$COMPACT]"
  corner "in the lower right corner" 1730 890 corner && { new; comes "in the lower right corner" 0 0 1920 1080; shot corner-now; }
  quit; bin/vdisplay 1440 900 > "$OUT/vdisplay.txt" 2>&1 & v=$!; sleep 5; puppet screens | tee "$OUT/screens.txt" | cut -c1-120; s=($(grep "^Test" "$OUT/screens.txt" | head -1 | grep -oE "\(-?[0-9.]+, -?[0-9.]+, [0-9.]+, [0-9.]+\)" | head -1 | tr -d '(),' | sed -E 's/\.[0-9]+//g'))
  [ "${#s[@]}" = 4 ] || { void "no second display, [${s[*]}]"; kill $v; return; }; s[1]=$((1080-s[1]-s[3]))
  corner "second display" $((s[0]+s[2]-188)) $((s[1]+s[3]-104)) second && { screencapture -x -D2 "$OUT/900-second-old.png"; new; comes "second display" ${s[*]}; screencapture -x -D2 "$OUT/901-second-now.png"; }
  quit; kill $v; sleep 4; [ "$KEPT" ] && comes "second display unplugged" 0 0 1920 1080; }
panes() { local p F; up --pane-keys; fresh_ui; for p in Features Panel Widgets Clipboard Sound; do F=$(lines_); tree "$p"; [ "$(lastpane $F)" = "$p" ] || void "$p: the pane that came is [$(lastpane $F)]"; done; }
rows_() { eyes rows > "$OUT/r.txt"; wc -l < "$OUT/r.txt" | tr -d ' '; }
first_() { head -1 "$OUT/r.txt" | cut -d' ' -f3-; }
# refine : scrolled to the end of a long list, then one more letter, and one more
refine() { local n a i x y rest; [ $WHO = now ] && up --pane-keys; sleep 1; field; eyes type t 0.1 >/dev/null; quiet; n=$(rows_); a=$(first_); echo "DO $WHO, t: $n rows in view, first [$a]"; [ "$n" -gt 5 ] || { void "$WHO: no rows for t"; return; }
  read -r x y rest < "$OUT/r.txt"; for i in $(seq 1 26); do puppet scroll $x $((y+200)) -900; done; sleep 1; n=$(rows_); echo "DO $WHO, at the end: $n rows, first [$(first_)], last [$(tail -1 "$OUT/r.txt" | cut -d' ' -f3-)]"; [ "$(first_)" != "$a" ] || { void "$WHO: it did not scroll"; return; }
  for i in a b; do eyes type $i 0.1 >/dev/null; quiet; n=$(rows_); echo "DO $WHO, then $i: $(grep "PP query" "$LOG" | tail -1 | sed -E 's/.*\[/[/'), $n rows, first [$(first_)]"; shot "refined-$WHO-$i"; [ $WHO = now ] && { [ "$n" -gt 2 ] && pass "after one more letter ($i) the list is there" || fail "after one more letter ($i) $n rows"; }; done; empty; }
