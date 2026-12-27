# The switch as on any Mac: macOS asks for the password before the change counts. Last, because it puts back how this
# throwaway Mac asks. The password is made up here and belongs to this Mac only.
section "macOS asks for the password"
( flip listen 420 > "$OUT/notices.txt" 2>&1 & ); ( sudo python3 $Z/db.py 7 > "$OUT/db.txt" 2>&1 & )
WORD=$(perl -e 'my @l=qw(a s d f h j k l e r t u i o n m); print join " ", map { $l[rand @l] } 1..12')
sudo dscl . -passwd "/Users/$USER" "$(echo $WORD | tr -d ' ')"; dscl . -authonly "$USER" "$(echo $WORD | tr -d ' ')" >/dev/null 2>&1 && echo "the password is set" || echo "the password is NOT set"
for f in "$KEEP"/*; do sudo security authorizationdb write "$(basename "$f")" < "$f" >/dev/null 2>&1 && echo "asks again: $(basename "$f")"; done
ASKED=0; ASKEDOK=0
# signed WHAT STORED : presses the switch, waits, and gives the password. T0 is the moment it was given
signed() { local a; pane; press "$1"; sleep 4; a=$(flip asks); echo "    after 4 s: $a, stored $(DB)"; shot "asks-$1"
  [ "$(DB)" = "$2" ] && { echo "    it counts already, without a password"; NOPASS=1; return 0; }; NOPASS=0
  hand type $WORD; sleep 0.3; T0=$(now); puppet key return; echo "    password given at $T0"; stored "$2" && return 0; shot "asks-$1-still"; echo "    after the password: $(flip asks), switch $(sw), stored $(DB)"; puppet key esc; return 1; }
judge() { local r=no; hand raise WinA "Alpha one"; watch "$B" 20; keysok "$1"; rings && r=yes; [ $NOPASS = 1 ] && { note "$1: macOS did not ask, ${HIT:-never}, ring $r"; return; }
  ASKED=$((ASKED+1)); [ "$HIT" ] && [ $r = yes ] && { ASKEDOK=$((ASKEDOK+1)); pass "$1: $B of $B watchers after $HIT s, the ring works"; } || fail "$1: $(n) of $B watchers, ring $r"; row "$1 | came ${HIT:-never} | ring $r"; }
fresh
for i in 1 2; do
  w="with a password, off and on"; echo; echo "- $w, $(date +%T)"
  if fit "$w"; then signed off "0 " && watch 0 6 && signed on "2 " && judge "$w" || void "$w: switch $(sw), stored $(DB)"; fi
  w="with a password, first allowed while Perch runs"; echo; echo "- $w, $(date +%T)"
  [ "$(DB)" = "0 " ] || signed off "0 "; up; sleep 4
  if [ "$(n)" = 0 ] && [ "$(DB)" = "0 " ]; then signed on "2 " && judge "$w" || void "$w: switch $(sw), stored $(DB)"; else void "$w: $(n) watchers, stored $(DB)"; fi; RUNS=$(pid)
done
echo; echo "what was stored"; cat "$OUT/db.txt"; echo "the notices"; cat "$OUT/notices.txt"
