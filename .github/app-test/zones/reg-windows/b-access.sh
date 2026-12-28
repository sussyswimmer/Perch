# Accessibility switched off and on again in System Settings, then the keys, the ring, the drags, the green button, the switcher and Finder
section "B Accessibility off and on again while Perch runs"
DB() { sudo sqlite3 "$SYS" "SELECT auth_value FROM access WHERE client='$D' AND service='kTCCServiceAccessibility';" | tr '\n' ' '; }
giveback() { sudo sqlite3 "$SYS" "UPDATE access SET auth_value=2 WHERE client='$D' AND service='kTCCServiceAccessibility';"; sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null; sleep 1; }
closeset() { osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; }
pane() { closeset; sleep 1; open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"; sleep 6; }
sw() { local v; v=$(flip value); case "$v" in 0|1) echo "$v" ;; *) pane; flip value ;; esac; }
hits() { hand taps Perch | grep -c ' on '; }
clock() { perl -MTime::HiRes=time -e 'printf "%.2f", time'; }
since() { perl -e 'printf "%.1f", $ARGV[0]-$ARGV[1]' "$(clock)" "$1"; }
press() { local p; p="$(flip press)"; T0=$(echo "$p" | sed -nE 's/^pressed ([0-9.]+) .*/\1/p'); [ "$T0" ] || T0=$(clock); echo "    switched $1: $p"; }
stored() { local i; for i in $(seq 1 24); do [ "$(DB)" = "$1" ] && return 0; sleep 0.25; done; echo "stored $(DB)"; return 1; }
# On this test Mac nobody can type a password, so its switch is set up to answer without one.
open_switch() { local R r
  for r in com.apple.tcc.util.admin system.preferences system.preferences.security; do sudo security authorizationdb write $r allow >/dev/null 2>&1; done
  pane; echo "switch $(sw), stored $(DB)"; press "first"; sleep 2
  R=$(log show --last 14s --info --debug --style compact --predicate 'process == "authd" OR subsystem == "com.apple.Authorization"' 2>/dev/null | grep -oE "(system|com\.apple)\.[A-Za-z0-9._-]+" | grep -vE "Authorization$|SecurityAgent|systempreferences$|authd|xpc" | sort -u | head -12); echo "rights: $(echo $R)"
  for r in $R; do security authorizationdb read "$r" >/dev/null 2>&1 && sudo security authorizationdb write "$r" allow >/dev/null 2>&1; done
  puppet key esc; sleep 1; pane; echo "switch $(sw), stored $(DB)"
  [ "$(DB)" = "2 " ] && { press "off"; stored "0 " || { echo "the switch does not take"; shot switch; flip tree > "$OUT/tree.txt"; }; sleep 1; }
  [ "$(DB)" = "0 " ] && { press "on"; stored "2 "; }; echo "switch $(sw), stored $(DB)"; }
none() { local i; for i in $(seq 1 12); do [ "$(hits)" = 0 ] && { echo "after $(since $T0) s"; return 0; }; sleep 0.2; done; echo "$(hits) left after $(since $T0) s"; return 1; }
return_() { local e; while :; do [ "$(hits)" = "$B" ] && { echo "after $(since $T0) s"; return 0; }; e=$(since $T0); [ "${e%.*}" -ge 20 ] && { echo "$(hits) of $B after $e s"; return 1; }; sleep 0.3; done; }
for k in windows.maximize finder.reopenTab snippets.enabled; do defaults write $D $k -bool true; done
tccutil reset PostEvent $D; tccutil reset ListenEvent $D
alpha; big; wopen WinB "Beta:700,420,640,420"; restart; shut; area; open_switch
[ "$(DB)" = "2 " ] || { echo "the switch is not on, given back without it"; giveback; }
restart; shut; hand raise WinA "Alpha one" >/dev/null; sleep 1; B=$(hits); RUNS=$(pid); hand taps Perch | sed 's/^/    /'; pane; echo "Perch watches in $B places, switch $(sw), stored $(DB)"; WENT=""
# gone_ SECONDS : off for about that long and on again, with a window in the left half all the time
gone_() { WENT=""
  try "Accessibility off for about $1 s"; begin WinA; had "the window is where it began" eq "$F0" "$HOME1"; hearing WinA; H=$HEARS; [ "$H" ] || void "what is typed does not arrive in its window even before the switch goes off"; [ "$H" ] || OK=1; do_ left 1.1; had "it is in the left half" placed WinA left 0; had "Perch watches everywhere" eq "$(hits)" "$B"; had "it watches somewhere" test "$B" -ge 3; had "Accessibility is on" eq "$(DB)" "2 "; X=$(w WinA)
  press off; did "macOS stored that it is off" stored "0 "; saw "every watcher closed" none; hand raise WinA "Alpha one" >/dev/null; if [ "$H" ]; then saw "what is typed arrives while it is off" typed WinA || hearing WinA; fi
  if [ "$1" -ge 5 ]; then do_ right 1.1; saw "a window key leaves the window alone while it is off" eq "$(w WinA)" "$X"; echo "    Perch says: $(puppet ax $D 40 2>/dev/null | grep -oE '"(Moving needs[^"]*|Allow Perch[^"]*)"' | sort -u | tr '\n' ' ')"; shot off; hand cmdtab tab esc | sed 's/^/    the switcher while off: /' | head -3; saw "still no watcher" eq "$(hits)" 0; sleep "$(($1-5))"; else sleep "$1"; fi
  press on; did "macOS stored that it is on" stored "2 "; did "it is the same Perch" eq "$(pid)" "$RUNS"; [ $OK = 1 ] && WENT=yes; saw "Perch watches in all $B places again" return_; hand raise WinA "Alpha one" >/dev/null; sleep 5; }
went() { had "Accessibility was off and is on again" test "$WENT"; }
after_keys() { try "after $1 s off: what is typed"; went; had "it did before" test "$H"; hand raise WinA "Alpha one" >/dev/null; saw "it arrives" typed WinA || hearing WinA
  try "after $1 s off: Size Before for the window that was in the left half before"; went; had "it still is" placed WinA left 0; do_ restore 1.1; saw "it is where it was at first" eq "$(w WinA)" "$HOME1"
  try "after $1 s off: right Option and the left arrow"; went; begin WinA; had "it is where it began" eq "$F0" "$HOME1"; hand ring left >/dev/null; sleep 0.6; saw "it is in the left half" placed WinA left 0; hand ring z >/dev/null; sleep 0.6; saw "right Option and Z: it is where it was" eq "$(w WinA)" "$HOME1"; }
after_place() { local a; for a in $2; do try "after $1 s off: $a by its key"; went; begin WinA; had "it is where it began" eq "$F0" "$HOME1"; do_ $a 1; R=$(w WinA); saw "it is at its place" placed WinA $a 0; do_ restore 1; saw "Size Before: it is where it was" eq "$(w WinA)" "$HOME1"; done; }
after_drag() { try "after $1 s off: a window dragged out of the right half"; went; begin WinM; had "it is where it began" eq "$F0" "$HOME2"; do_ right 1.1; R=$(w WinM); had "it was placed" placed WinM right 0; grab WinM 500 900 300; E=$(w WinM); echo "    $R then $E"; did "it was dragged away" moved "$R" "$E"; saw "it has its first size again" has "$E" " 1200 760\$"; }
after_edge() { try "after $1 s off: a window dragged to the $2 edge"; went; begin WinA; had "it is where it began" eq "$F0" "$HOME1"; grab WinA 350 $3; saw "it is in the place of that edge" placed WinA $2 0; do_ restore 1; saw "Size Before: it is where it was" eq "$(w WinA)" "$HOME1"; }
after_tab() { try "after $1 s off: Command-Tab to another app"; went; hand raise WinA "Alpha one" >/dev/null; sleep 0.4; had "WinA is in front" at WinA "Alpha one"; R=$(hand cmdtab tab b e t a ${2:-}); echo "$R" | grep -E 'marked|card' | tail -2 | sed 's/^/    /'; saw "the card of Beta was there and chosen" has "$R" 'marked .*Beta'; saw "WinB is in front, with the keys" soonat WinB Beta; saw "what is typed goes there" typed WinB; }
gone_ 8; after_keys 8; after_place 8 "right topLeft maximize"; after_drag 8; after_edge 8 left "1 500"
try "after 8 s off: the green button"; went; begin WinM; had "it is where it began" eq "$F0" "$HOME2"; green WinM; saw "it fills the room" eq "$(w WinM)" "$AREA"; green WinM; saw "a second click: it is where it was" eq "$(w WinM)" "$HOME2"
after_tab 8 shot:tab-after-the-switch
echo; echo "Finder, after 8 s off"; TRIES=$((TRIES+1)); if [ "$WENT" ]; then KEEP=1 ONLY="^Accessibility was off" BUDGET=60 python3 -u $Z/finder.py || FAILS=$((FAILS+1)); else NOW="Finder after 8 s off"; void "Accessibility did not go off and on"; fi
hand raise WinA "Alpha one" >/dev/null; echo "    after Finder, typed: $(typed WinA)"; pane; hand raise WinA "Alpha one" >/dev/null; gone_ 1; after_keys 1; after_drag 1; after_edge 1 right "1918 500"; after_tab 1
shot after-the-switch; closeset; [ "$(DB)" = "2 " ] || giveback
for k in windows.maximize finder.reopenTab snippets.enabled; do defaults write $D $k -bool false; done; wquit WinB; restart; shut
