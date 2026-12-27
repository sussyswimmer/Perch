# Helpers of the dock zone.
Z=.github/app-test/zones/dock
st() { local a d o; o=$(defaults read com.apple.dock orientation 2>/dev/null || echo -); a=$(defaults read com.apple.dock autohide 2>/dev/null || echo -); d=$(defaults read com.apple.dock autohide-delay 2>/dev/null || echo -); echo "$o/$a/$d"; }
want() { local got; got=$(st); [ "$got" = "$2" ] && pass "$1: $got" || fail "$1: is $got, should be $2"; }
hid() { [ "$(st)" = right/1/1000 ] && pass "$1: hidden" || fail "$1: not hidden, $(st)"; }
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
