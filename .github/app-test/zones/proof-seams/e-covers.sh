# Escape while an area or a box is chosen, over the full-screen player and over the small window of a tile
section "Escape during a choice"
data() { printf '%s' "$1" | xxd -p | tr -d '\n'; }
defaults write $D shots.enabled -bool true; mkdir -p "$HOME/Pictures/Test"; defaults write $D shots.folder "$HOME/Pictures/Test"
defaults write $D shots.keys -data "$(data '{"combos":{"area":{"code":21,"mods":6400}},"cleared":[]}')"
quit || force; python3 $Z/tiles.py "pomodoro:w,date:c" 1920 1080; start; shut
player() { puppet windows Perch | grep -qE 'layer 26 .*1920x1080'; }
cover() { puppet windows Perch | grep -qE "layer $1 "; }
pop() { puppet find "Start focus automatically" >/dev/null 2>&1; }
over() { if [ "$1" = player ]; then player; else pop; fi; }
openit() { if [ "$1" = player ]; then pane_ "Now Playing"; puppet axpress "Open the Full-Screen Player" >/dev/null; sleep 2.2; else shut; rest; puppet clickon "Pomodoro settings" >/dev/null; sleep 1.2; fi; }
state_() { echo "$(cover "$2" && echo covers || echo no-covers) $(over "$1" && echo "$1" || echo "no-$1")"; }
esc_() { # esc_ player|small KEY LAYER WHAT
  local a b; openit "$1"; try "$4 over the $1"; had "the $1 is open" over "$1"; puppet key "$2"; sleep 1.4; had "the choice is on the screen" cover "$3"; had "the $1 is still open" over "$1"; shot "$1-$3"
  puppet key esc; sleep 1.2; a="$(state_ "$1" "$3")"; echo "    after one Escape: $a"; shot "$1-$3-esc"; did "Escape did something" not eq "$a" "covers $1"; saw "the choice has ended" has "$a" "no-covers"; saw "the $1 is still open" has "$a" " $1$"
  puppet key esc; sleep 1.2; b="$(state_ "$1" "$3")"; echo "    after the second: $b"; saw "both are gone" eq "$b" "no-covers no-$1"; for i in 1 2; do [ "$(state_ "$1" "$3")" = "no-covers no-$1" ] || { puppet key esc; sleep 0.8; }; done; }
esc_ player ctrl+opt+cmd+4 999 "an area"; esc_ player ctrl+opt+cmd+t 1000 "a box for text"
esc_ small ctrl+opt+cmd+4 999 "an area"; esc_ small ctrl+opt+cmd+t 1000 "a box for text"
defaults write $D shots.enabled -bool false; shut
