# Finder in front, the panel opened with the pointer, Escape twice
section "Escape over Finder"
mkdir -p "$HOME/Documents/Garden/Beds/Tulips"; defaults write $D finder.escUp -bool true; restart; shut
isopen() { puppet find "Open as a window" >/dev/null 2>&1; }
finds() { osascript -e 'tell application "Finder" to return name of front Finder window' 2>/dev/null; }
folder() { osascript -e 'tell application "Finder" to close every window' >/dev/null 2>&1; open "$HOME/Documents/Garden/Beds/Tulips"; sleep 1.6; }
panel_() { puppet move 700 300; sleep 0.2; puppet move 960 14; sleep 1; }
folder; try "Escape alone goes up a folder"; had "Finder is in front" eq "$(front)" Finder; had "it shows Tulips" eq "$(finds)" Tulips; puppet key esc; sleep 1; saw "it shows Beds" eq "$(finds)" Beds
for r in 1 2; do folder; try "the panel open over Finder, Escape twice ($r)"; panel_; had "the panel is open" isopen; had "Finder is in front" eq "$(front)" Finder; had "it shows Tulips" eq "$(finds)" Tulips; [ $r = 1 ] && shot finder-panel
  puppet key esc; sleep 1; A=$(finds); isopen && PN=open || PN=closed; echo "    after one Escape: panel $PN, folder $A"; [ $r = 1 ] && shot finder-esc1; did "Escape did something" not eq "$PN $A" "open Tulips"; saw "the panel is closed" eq "$PN" closed; saw "the folder stayed" eq "$A" Tulips
  puppet key esc; sleep 1; B=$(finds); isopen && PN=open || PN=closed; echo "    after the second: panel $PN, folder $B"; saw "it goes up a folder" eq "$B" Beds; saw "the panel is still closed" eq "$PN" closed; puppet move 700 640; sleep 0.8; done
osascript -e 'tell application "Finder" to close every window' >/dev/null 2>&1; defaults write $D finder.escUp -bool false
