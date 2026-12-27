sed '/^for t in usual every every/,$d' $Z/part-switchoff.sh > /tmp/off.sh; source /tmp/off.sh
SS=com.apple.systempreferences
look() { local k r=0; for k in 1 2 3 4 5; do come || r=$((r+1)); echo "      taps $(hand taps Perch | grep -c ACTIVE), $(hand state | tr '\n' ' '), front $(puppet front)"; sleep 1; done; return $r; }
again() { local i; for i in 1 2 3 4; do osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; quit || force; giveback; sleep 2; start >/dev/null; sleep 1.5; [ "$(hand taps Perch | grep -c ACTIVE)" = 8 ] && break; done; pane; echo "- $1: switch $(isw), stored $(DB), taps $(hand taps Perch | grep -c ACTIVE)"; }
trial() { local now="$(DB)" r; sleep 0.3; hand raise WinA "Alpha one"; echo "  $(date +%T) stored '$now'"; if [ "$now" = "2 " ]; then echo "  NOT TAKEN AWAY, says nothing"; puppet key esc; return; fi
  look; r=$?; if [ $r = 0 ]; then pass "keys come all the time, $1"; else fail "no keys in $r of 5 looks, $1"; clicks WinA "$1"; fi; force; sleep 0.5; come && echo "  fine once Perch is gone"; }
for k in $EVERY; do defaults write $D $k -bool true; done
for r in 1 2 3 4 5 6; do again "switch $r"; AXAPP=$SS puppet axpress Perch_Toggle >/dev/null; sleep 1.5; trial "switch $r"; done
for r in 1 2 3 4; do again "minus $r"; open -b $SS; sleep 1; AXAPP=$SS puppet clickon Perch_Title >/dev/null; sleep 0.7; AXAPP=$SS puppet find Remove | head -1 | cut -c1-90; AXAPP=$SS puppet clickon Remove --role AXButton >/dev/null; sleep 1.5; [ $r = 1 ] && shot minus; trial "minus $r"; done
for k in $EVERY; do defaults write $D $k -bool false; done; quit || force
