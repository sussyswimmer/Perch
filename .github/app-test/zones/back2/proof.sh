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
  press "off"; [ $1 -ge 1 ] && shut; stored "0 " || { void "$w: macOS did not store it, switch $(sw), stored $(DB)"; puppet key esc; pane; on_; fresh; return; }
  if [ $1 -ge 3 ]; then soon "$SHUT" 1 && { CLOSED=$((CLOSED+1)); pass "$w: all $B watchers closed after $SHUT s"; } || fail "$w: watchers closed after ${SHUT:-never} s, $(n) left"; stood "$w, just off"; HELD=$((HELD+1)); soon "$STOOD" 0.5 && CALM=$((CALM+1)); s=$STOOD; CLOSEDTRIES=$((CLOSEDTRIES+1)); c=${SHUT:-never}; watch 0 8; keysok "$w, while off"
    [ $1 -ge 10 ] && { rings && fail "$w: the ring works without the permission"; [ "$(n)" = 0 ] || fail "$w: $(n) watchers while it is off"; }
    rest=$(perl -e 'my $r=$ARGV[0]-$ARGV[1]; print $r>0?$r:0' $1 "$(since $T0)"); sleep $rest
    [ "$(n)" = 0 ] || fail "$w: $(n) watchers at the end of the time off"
  elif [ $1 -ge 1 ]; then c=${SHUT:-never}; CLOSEDTRIES=$((CLOSEDTRIES+1)); soon "$SHUT" 1 && { CLOSED=$((CLOSED+1)); pass "$w: all $B watchers closed after $SHUT s"; } || fail "$w: watchers closed after ${SHUT:-never} s, $(n) left"; sleep 0.5; fi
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
# slow : macOS announces the change, and it counts only some seconds later
slow() { local w="$SET, on some seconds after it was announced" r=no b; echo; echo "- $w, $(date +%T)"; hand raise WinA "Alpha one"; fit "$w" || return
  press "off"; stored "0 " || { void "$w: not stored"; fresh; return; }; watch 0 6; sleep 1; echo "    $(flip notice)"; sleep 4; row_ 2; T0=$(now); notifyutil -p com.apple.tcc.access.changed; stored "2 " || { void "$w: stored $(DB)"; pane; fresh; return; }
  hand raise WinA "Alpha one"; watch "$B" 20; b=${HIT:-never}; keysok "$w"; SLOW=$((SLOW+1)); rings && r=yes; [ "$HIT" ] && [ $r = yes ] && { SLOWOK=$((SLOWOK+1)); pass "$w: $B of $B watchers back after $HIT s, the ring works"; } || fail "$w: $(n) of $B watchers back, ring $r"
  row "$w | back $b | ring $r"; pane; [ "$HIT" ] || fresh; }
# moved : a switch of Perch goes off while the permission is away for a moment
WHEEL="Reverse the mouse wheel"
wheel() { puppet value "$WHEEL" --role AXCheckBox 2>/dev/null; }
moved() { local w="$SET, a switch moved while it is off for a moment" b away; echo; echo "- $w, $(date +%T)"; fit "$w" || return
  [ "$(wheel)" ] || settings "Mouse & Keyboard" >/dev/null; [ "$(wheel)" = 1 ] || { puppet axpress "$WHEEL" --role AXCheckBox >/dev/null; sleep 1; }; [ "$(wheel)" = 1 ] && [ "$(n)" = "$B" ] || { void "$w: the wheel says $(wheel), $(n) of $B watchers"; shot wheel; return; }
  press "off"; local t=$T0; stored "0 " || { void "$w: not stored"; fresh; return; }; shut; puppet axpress "$WHEEL" --role AXCheckBox | cut -c1-110; press "on"; away=$(perl -e 'printf "%.1f", $ARGV[0]-$ARGV[1]' "$T0" "$t"); stored "2 " || { void "$w: not back on"; fresh; return; }
  [ "$(wheel)" = 0 ] || { void "$w: the switch of Perch did not move"; return; }
  hand raise WinA "Alpha one"; watch "$B" 20; b=${HIT:-never}; keysok "$w"; MOVED=$((MOVED+1)); [ "$HIT" ] && { MOVEDOK=$((MOVEDOK+1)); pass "$w: off for $away s, $B of $B watchers back after $HIT s"; } || fail "$w: off for $away s, $(n) of $B watchers back"
  row "$w | off for $away | back $b"; [ "$HIT" ] || fresh; }
HELD=0; SLOW=0; SLOWOK=0; MOVED=0; MOVEDOK=0
if [ "$BEFORE" ]; then feat all; fresh; for i in 1 2; do slow; done; for i in 1 2 3 4 5 6; do moved; done; else
section "every feature on"; feat all; fresh; echo "  $B watchers"
for t in 0 1 3 10 30 60 3 0 1; do one $t; done; again 1; again 3; again 5; late; late; late; fresh; slow; slow; for i in 1 2 3 4 5 6; do moved; done
section "the usual settings"; feat usual; fresh; echo "  $B watchers"
for t in 0 1 3 10 30 0 1; do one $t; done; again 2; again 3
late; late; late; fresh; slow
section "taken away by command"
feat all; fresh; w="by command"; T0=$(now); tccutil reset Accessibility dev.perch.Perch; if stored ""; then hand raise WinA "Alpha one"; watch 0 40; keysok "$w"; words WinA "$w"; rings && r=yes || r=no; row "$w | $(n) of $B watchers at the end, closed ${HIT:-never} | ring $r"; 
  # The same Perch goes on. It is put on the list again and switched on.
  w="by command, then switched on"; row_ 0; sleep 1; pane; [ "$(sw)" = 0 ] && [ "$(pid)" = "$RUNS" ] && press "on" && stored "2 " && { hand raise WinA "Alpha one"; watch "$B" 20; r=no; rings && r=yes; [ "$HIT" ] && [ $r = yes ] && pass "$w: $B of $B watchers back after $HIT s, the ring works" || fail "$w: $(n) of $B watchers back, ring $r"; row "$w | back ${HIT:-never} | ring $r"; } || void "$w: switch $(sw), stored $(DB)"
else void "$w: stored $(DB)"; fi
fi
source $Z/asked.sh
section "end"; echo "$TABLE"; note "$COUNTED tries counted, $VOIDS void, closed within a second $CLOSED of $CLOSEDTRIES, keys still for at most half a second $CALM of $HELD, back $CAME of $COUNTED, ring at work $WORKS of $COUNTED, back after off on off on $TWICEOK of $TWICE, first allowed $FIRSTOK of $FIRST, late change $SLOWOK of $SLOW, switch moved $MOVEDOK of $MOVED, with a password $ASKEDOK of $ASKED, no key in $LOST of $TK looks"
[ "$BEFORE" ] || [ $COUNTED -ge 12 ] || fail "too few tries counted to say anything"; quit; [ -f "$OUT/tree.txt" ] && head -40 "$OUT/tree.txt"; crashes
