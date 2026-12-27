# Helpers of the dock zone.
Z=.github/app-test/zones/proof-base-2
st() { local a d o; o=$(defaults read com.apple.dock orientation 2>/dev/null || echo -); a=$(defaults read com.apple.dock autohide 2>/dev/null || echo -); d=$(defaults read com.apple.dock autohide-delay 2>/dev/null || echo -); echo "$o/$a/$d"; }
# both wait up to 8 s for the state, and say how long it took when it was not there at once
waitfor() { local i; for i in $(seq 0 40); do [ "$(st)" = "$1" ] && { [ $i -gt 2 ] && echo "  ($(python3 -c "print(round($i*0.25,1))") s and more)"; return 0; }; sleep 0.2; done; return 1; }
want() { waitfor "$2" && pass "$1: $2" || fail "$1: is $(st), should be $2"; }
hid() { waitfor right/1/1000 && pass "$1: hidden" || fail "$1: not hidden, $(st)"; }
setdock() { # orientation autohide delay, - for none
  if [ "$1" = - ]; then defaults delete com.apple.dock orientation 2>/dev/null; else defaults write com.apple.dock orientation -string "$1"; fi
  if [ "$2" = - ]; then defaults delete com.apple.dock autohide 2>/dev/null; else defaults write com.apple.dock autohide -bool "$2"; fi
  if [ "$3" = - ]; then defaults delete com.apple.dock autohide-delay 2>/dev/null; else defaults write com.apple.dock autohide-delay -float "$3"; fi
  killall Dock; sleep 2; }
sysdock() { puppet windows Dock | grep '"Dock" layer 20' || echo "no Dock window on screen"; }
kept() { echo "kept: $(defaults read $D 2>/dev/null | grep nativeDock | tr -s ' ' | tr '\n' ' ') ticket: $(tr '\n' '|' < "$SUP/dock-restore" 2>/dev/null || echo none)"; }
pane() { open -a /Applications/Perch.app; sleep 1; puppet axpress "$1" >/dev/null || echo "no pane $1"; sleep 0.8; }
GENERAL="Whether Perch is the dock"; BEHAVIOR="The size of the dock, when it hides"; APPEARANCE="The colors of the bar"; APPS="The apps in the dock, their order"
ICONS="New icons for apps and folders"; WIDGETS="The tiles in the dock, the clocks"; SPACES="Whole docks you switch between"; PERMS="What macOS lets Perch see"
# flip "Title": presses the switch in the row of that title
flip() { local at; puppet hoveron "$1" --exact >/dev/null; at=$(python3 $Z/ui.py switch "$1") || { echo "no switch $1"; return 1; }; set -- "$1" $at; puppet click "$2" "$3"; sleep 0.8; echo "switch $1: $4 -> $(python3 $Z/ui.py switch "$1" | cut -d' ' -f3)"; }
lay() { python3 $Z/l.py "$@"; }
looks() { defaults write $D film.lookMigrated -bool true; defaults write $D soft.lookMigrated -bool true; defaults write $D migrations.heal -int 3; defaults write $D drawer.appsMoved -bool true; }
# the interface
tools() { swiftc -O $Z/dk.swift -o bin/dk 2>&1 | grep -A4 error:; }
F="$SUP/layout.json"
put() { quit >/dev/null 2>&1; mkdir -p "$SUP"; python3 $Z/layouts.py "$1" "$F" && echo "layout $1 written"; }
at() { python3 $Z/dockax.py at "$@"; }       # anything, by its name
tp() { python3 $Z/dockax.py tile "$@"; }     # a tile of the dock, by a pattern
edge() { python3 $Z/dockax.py edge "$@"; }   # a free place at the left end of the bar
tiles() { python3 $Z/dockax.py list; }
MISS=0
m() { local p="$1"; shift; [ -n "$p" ] || { echo "no place for: $*"; return; }; puppet rclick $p; sleep 0.6; if ! dk menu "$@"; then echo "at $p"; MISS=$((MISS+1)); [ $MISS -lt 7 ] && shot miss; puppet key esc; sleep 0.2; puppet key esc; fi; sleep 0.8; }  # m "x y" Item [Sub]
mi() { [ -n "$1" ] || { echo "no place for a menu"; return; }; puppet rclick $1; sleep 0.6; dk items; puppet key esc; sleep 0.5; }
tap() { [ -n "$1" ] || { echo "nothing to click"; return 1; }; puppet click $1; }
idle() { puppet move 1500 500; sleep 0.5; }
grp() { tp ', [0-9]+ apps|Travel'; }
add() { python3 -c "print(int('$1'.split()[0]) + $2, int('$1'.split()[1]) + ${3:-0})"; }   # add "x y" dx [dy]
drag() { local a; for a in "$2" "$3"; do [ -n "$a" ] || { echo "no place to drag: from [$2] to [$3]"; return; }; done; dk path "$1" $2 $3; sleep 1; }
inpanel() { python3 $Z/dockax.py panel "$1"; }   # a named icon in the open folder or group
