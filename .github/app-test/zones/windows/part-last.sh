section "TextEdit: full screen and its other window"
where() { echo "$(hand spaces | tail -1), $(hand front)"; }
judge() { local f="$(hand front)" a t i j r; IFS='|' read -r a t i j r <<< "$f"; if [ "$a" = "$2" ] && [ "$t" = "$3" ] && [ "$i" = "$j" ]; then pass "$1: $(where)"; else fail "$1: wanted $2 $3, $(where)"; fi; }
reach() { local w="$1" a="$2" t="$3"; shift 3; hand cmdtab tab "$@" | grep marked | tail -1; sleep 2.2; judge "$w" "$a" "$t"; }
mkdir -p ~/docs; echo red > ~/docs/red.txt; echo blue > ~/docs/blue.txt; open -a TextEdit ~/docs/red.txt ~/docs/blue.txt; sleep 6; hand list | grep TextEdit; hand raise TextEdit red.txt; hand put TextEdit red.txt AXFullScreen true; sleep 3.5; where
for r in 1 2; do reach "from full screen to the other document" TextEdit blue.txt b l u e; hand menu TextEdit blue.txt; sleep 2.5; judge "for comparison, the Window menu" TextEdit blue.txt; reach "from the desktop to the full screen document" TextEdit red.txt r e d; hand menu TextEdit red.txt; sleep 2.5; judge "for comparison, the Window menu" TextEdit red.txt; done
hand put TextEdit red.txt AXFullScreen false; sleep 2; osascript -e 'tell application "TextEdit" to quit' >/dev/null 2>&1; sleep 1
sed '/^for t in usual every every/,$d' $Z/part-switchoff.sh > /tmp/off.sh; source /tmp/off.sh
trial() { # trial NAME : the permission is gone now or not; what do the keys do?
  local now="$(DB)"; echo "  stored '$now'"; if [ "$now" = "2 " ]; then echo "  NOT TAKEN AWAY, says nothing"; puppet key esc; return; fi
  sleep 1; if come && come && come && come; then pass "keys still come, $1"; else fail "no keys any more, $1"; fi; echo "  taps left $(hand taps Perch | grep -c ACTIVE), Perch $(alive && echo runs || echo ended)"; force; sleep 0.5; come && echo "  fine once Perch is gone"; }
again() { quit || force; giveback; sleep 1; start; sleep 1.5; pane; hand raise WinA "Alpha one"; echo "- $1: switch $(isw), stored $(DB), taps $(hand taps Perch | grep -c ACTIVE)"; come; }
for k in $EVERY; do defaults write $D $k -bool true; done
for r in 1 2 3 4 5 6; do again "switch $r"; AXAPP=com.apple.systempreferences puppet axpress Perch_Toggle >/dev/null; sleep 1.5; trial "switch $r"; done
for r in 1 2 3 4 5; do again "minus $r"; AXAPP=com.apple.systempreferences puppet clickon Perch_Title >/dev/null; sleep 0.6; AXAPP=com.apple.systempreferences puppet clickon Remove --role AXButton >/dev/null; sleep 1.5; [ $r = 1 ] && shot minus; trial "minus $r"; done
for r in 1 2 3; do again "tccutil $r"; tccutil reset Accessibility dev.perch.Perch >/dev/null; sleep 1.5; trial "tccutil $r"; done
for k in $EVERY; do defaults write $D $k -bool false; done; quit || force
