# Accessibility switched off and on again while Perch runs. A try counts only when macOS stored both changes and
# all watchers were there before. Everything else is VOID and never a PASS.
source .github/app-test/zones/back2/base.sh
wopen WinA "Alpha one:300,200,700,500"
tccutil reset PostEvent dev.perch.Perch; tccutil reset ListenEvent dev.perch.Perch; echo "more rows: [$(extras)]"
section "the switch"; open_switch
CLOSED=0; CLOSEDTRIES=0; CALM=0; CAME=0; WORKS=0; TWICE=0; TWICEOK=0; FIRST=0; FIRSTOK=0; TABLE=""
row() { TABLE="$TABLE$1
"; }
# fit WHAT : the state a try needs. When it is not there the try is void and Perch is started again for the next
fit() { [ "$(DB)" = "2 " ] && [ "$B" -gt 0 ] && [ "$(n)" = "$B" ] && [ "$(pid)" = "$RUNS" ] && return 0; void "$1: switch $(sw), stored $(DB), $(n) of $B watchers, Perch $(pid) and not $RUNS"; fresh; return 1; }
fresh() { ready || echo "    no watchers"; RUNS=$(pid); }
soon() { perl -e 'exit !($ARGV[0] ne "" && $ARGV[0] <= $ARGV[1])' "$1" "$2"; }
# shut : how long after the press no watcher is left
shut() { local e; SHUT=""; while :; do [ "$(n)" = 0 ] && { SHUT=$(perl -e 'printf "%.2f", $ARGV[0]-$ARGV[1]' "$(now)" "$T0"); return; }; e=$(since $T0); [ "${e%.*}" -ge 6 ] && return; done; }
# one SECONDS : off that long, then on again
one() { local w="$SET, off for $1 s" c="-" s="-" b r=no rest; echo; echo "- $w, $(date +%T)"; hand raise WinA "Alpha one"; fit "$w" || return
  [ $1 -ge 3 ] && still
  press "off"; [ $1 -ge 3 ] && shut; stored "0 " || { void "$w: macOS did not store it, switch $(sw), stored $(DB)"; puppet key esc; pane; on_; fresh; return; }
  if [ $1 -ge 3 ]; then soon "$SHUT" 1 && { CLOSED=$((CLOSED+1)); pass "$w: all $B watchers closed after $SHUT s"; } || fail "$w: watchers closed after ${SHUT:-never} s, $(n) left"; stood "$w, just off"; soon "$STOOD" 0.5 && CALM=$((CALM+1)); s=$STOOD; CLOSEDTRIES=$((CLOSEDTRIES+1)); c=${SHUT:-never}; watch 0 8; keysok "$w, while off"
    [ $1 -ge 10 ] && { rings && fail "$w: the ring works without the permission"; [ "$(n)" = 0 ] || fail "$w: $(n) watchers while it is off"; }
    rest=$(perl -e 'my $r=$ARGV[0]-$ARGV[1]; print $r>0?$r:0' $1 "$(since $T0)"); sleep $rest
    [ "$(n)" = 0 ] || fail "$w: $(n) watchers at the end of the time off"; else sleep $1; fi
  press "on"; stored "2 " || { void "$w: not back on, switch $(sw), stored $(DB)"; fresh; return; }
  COUNTED=$((COUNTED+1));
  hand raise WinA "Alpha one"; watch "$B" 20; b=${HIT:-never}; keysok "$w, on again"
  [ "$HIT" ] && { CAME=$((CAME+1)); pass "$w: $B of $B watchers back after $HIT s"; } || fail "$w: $(n) of $B watchers back"
  words WinA "$w"; rings && { r=yes; WORKS=$((WORKS+1)); pass "$w: the ring works again"; } || fail "$w: the ring does not work"
  row "$w | keys stood still $s | closed $c | back $b | ring $r"; [ "$HIT" ] || fresh; }
# again SECONDS : off, on, and off again that soon. It has to end closed
again() { local w="$SET, on for $1 s only"; echo; echo "- $w, $(date +%T)"; hand raise WinA "Alpha one"; fit "$w" || return
  press "off"; stored "0 " || { void "$w: not stored"; return; }; sleep 4; press "on"; stored "2 " || { void "$w: not stored"; fresh; return; }; sleep $1; press "off"; stored "0 " || { void "$w: not stored"; fresh; return; }
  watch 0 6; keysok "$w"; for i in 1 2 3 4 5 6 7 8 9 10 11 12; do C=$(n); [ "$C" = 0 ] || break; hand arrive key 3 | grep -q "arrived 3" || break; sleep 0.7; done; C=$(n)
  [ "$C" = 0 ] && [ "$HIT" ] && hand arrive key 5 | grep -q "arrived 5" && pass "$w: closed after $HIT s and stays closed, keys arrive" || fail "$w: $C watchers after it was switched off"
  press "on"; stored "2 "; watch "$B" 20; TWICE=$((TWICE+1)); [ "$HIT" ] && { TWICEOK=$((TWICEOK+1)); pass "$w: then on, back after $HIT s"; } || { fail "$w: then on, $(n) of $B back"; fresh; }; row "$w | ends with $C | back ${HIT:-never}"; }
# late : Perch starts while it is off, then it is switched on for the first time
late() { local w="$SET, first allowed while Perch runs" r=no; echo; echo "- $w, $(date +%T)"; [ "$(DB)" = "2 " ] && { press "off"; stored "0 "; }; up; sleep 4; [ "$(n)" = 0 ] && [ "$(DB)" = "0 " ] || { void "$w: $(n) watchers, stored $(DB)"; return; }
  press "on"; stored "2 " || { void "$w: not on"; return; }; hand raise WinA "Alpha one"; watch "$B" 20; FIRST=$((FIRST+1)); [ "$HIT" ] && { FIRSTOK=$((FIRSTOK+1)); pass "$w: $B of $B watchers after $HIT s"; } || fail "$w: $(n) of $B watchers"; rings && { r=yes; pass "$w: the ring works"; } || fail "$w: the ring does not work"; row "$w | came ${HIT:-never} | ring $r"; RUNS=$(pid); }
section "every feature on"; feat all; fresh; echo "  $B watchers"
for t in 0 1 3 10 30 60 3 0 1; do one $t; done; again 1; again 3; again 5; late; late; late
section "the usual settings"; feat usual; fresh; echo "  $B watchers"
for t in 0 1 3 10 30 60 5 0 1; do one $t; done; again 2; again 3
late; late; late
section "taken away by command"
feat all; fresh; w="by command"; T0=$(now); tccutil reset Accessibility dev.perch.Perch; if stored ""; then hand raise WinA "Alpha one"; watch 0 40; keysok "$w"; words WinA "$w"; rings && r=yes || r=no; row "$w | $(n) of $B watchers at the end, closed ${HIT:-never} | ring $r"; else void "$w: stored $(DB)"; fi
section "end"; echo "$TABLE"; note "$COUNTED tries counted, $VOIDS void, closed within a second $CLOSED of $CLOSEDTRIES, keys still for at most half a second $CALM of $CLOSEDTRIES, back $CAME of $COUNTED, ring at work $WORKS of $COUNTED, back after off on off on $TWICEOK of $TWICE, first allowed $FIRSTOK of $FIRST, no key in $LOST of $TK looks"
[ $COUNTED -ge 12 ] || fail "too few tries counted to say anything"; quit; [ -f "$OUT/tree.txt" ] && head -40 "$OUT/tree.txt"; crashes
