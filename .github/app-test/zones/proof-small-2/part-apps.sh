section "words: Finder and the desktop"
WM=com.apple.WindowManager; defaults write $WM HasDisplayedShowDesktopEducation -bool true; killall WindowManager; sleep 2
finder 'activate
close every window'; sleep 0.8; words "the bare desktop" copied Finder true
finder 'activate
select file "desk one.txt" of desktop'; sleep 0.8; words "a file chosen on the desktop" copied Finder true; puppet key return; sleep 0.8; words "a file name on the desktop" written Finder 'field com.apple.finder'; shot desk-name; puppet key esc; sleep 0.4
section "words: a line in a pane of System Settings"
ABOUT="x-apple.systempreferences:com.apple.SystemProfiler.AboutExtension"; SP=com.apple.systempreferences
away_() { osascript -e "tell application id \"$1\" to quit" >/dev/null 2>&1; sleep 1.2; }
at() { echo "$1" | awk '{for(i=1;i<=NF;i++) if($i=="at"){print $(i+1),$(i+2); exit}}'; }
open "$ABOUT"; sleep 6; see fields $SP | cut -c1-160; F=$(see fields $SP | grep -v -i "AXSearchField" | head -1); echo "  its line: $F"; shot pane; away_ $SP
for i in 1 2; do open "$ABOUT"; sleep 6; [ -n "$F" ] && puppet click $(at "$F") 2; sleep 0.8; words "a line in a pane just opened, try $i" written "System Settings" "field $SP"; shot pane-$i; puppet key esc; sleep 0.3; away_ $SP; done
open "x-apple.systempreferences:com.apple.Displays-Settings.extension"; sleep 5; words "a pane without a line to write in" kept "System Settings" "field $SP"; away_ $SP
section "words: apps to look and listen in"
player() { # PICTURE BUNDLE WAIT NAME
  local n=$4 b k; open -b "$2"; sleep "$3"; words "$n as it opens" kept "$n" "field $2"; shot "app-$1"
  for k in 1 2; do for b in Continue "Start Listening" "Start Watching" "Get Started" "Not Now" "Skip"; do AXAPP=$2 puppet axpress "$b" --role AXButton >/dev/null 2>&1 && { echo "  pressed $b"; sleep 2; }; done; done
  F=$(see fields "$2" | grep -v AXSecure | head -1); [ -n "$F" ] || { AXAPP=$2 puppet clickon Search 2>/dev/null | cut -c1-90; sleep 2; F=$(see fields "$2" | grep -v AXSecure | head -1); }; echo "  its field: $F"
  [ -n "$F" ] && { puppet click $(at "$F"); sleep 0.8; words "$n, its search field" written "$n" "field $2"; }
  shot "app-$1-2"; away_ "$2"; pkill -x "$n"; sleep 0.5
}
player store com.apple.AppStore 8 "App Store"; player tv com.apple.TV 9 TV; player podcasts com.apple.podcasts 9 Podcasts; player music com.apple.Music 9 Music; player photos com.apple.Photos 9 Photos
