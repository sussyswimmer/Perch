section "words: a line in a pane of System Settings"
ABOUT="x-apple.systempreferences:com.apple.SystemProfiler.AboutExtension"; SP=com.apple.systempreferences
away_() { osascript -e "tell application id \"$1\" to quit" >/dev/null 2>&1; sleep 1.5; }
at() { echo "$1" | awk '{for(i=1;i<=NF;i++) if($i=="at"){print $(i+1),$(i+2); exit}}'; }
frame_() { puppet windows "System Settings" | grep "layer 0 " | grep -oE '\[-?[0-9]+,-?[0-9]+ [0-9]+x[0-9]+\]' | head -1; }
line_() { see fields $SP | grep -v AXSearchField | head -1; }
pane() { # NAME : the words go to the line, then letters typed by hand say whether it had the keyboard at all
  local how clip val typed fr f mark hand_; WORD=${WORDS%% *}; WORDS=${WORDS#* }; mark="mark $RANDOM$RANDOM"; hand_="zz$RANDOM"; kit pbset "$mark"; fr=$(frame_); f=$(puppet front)
  ask " start in " 3 start; sleep 1; ask " say " 6 "say please bring the $WORD"; how=$(echo "$A" | awk '{print $2}'); waitm "$ASKED" " after " 3; f="$f ; ${A#after }"; sleep 1.2; clip=$(eye get)
  shot "pane-$WORD"; puppet type "$hand_"; sleep 0.5; val=$(see fields $SP | grep -v AXSearchField | cut -c1-260); typed=$(has "$val" "$hand_")
  judge "$1" "$(both "$typed" "$(is "$fr" "$FR")")" "$(either "$(is "$how" copied)" "$(is "$how" written)")" "$(both "$(is "$how" written)" "$(has "$val" "$WORD")" "$(is "$clip" "$mark")")" "$how; clipboard “$(printf %s "$clip" | head -c 40)”, letters by hand arrived $typed, the line: $val | window $fr | $f"
}
# The window has another size now and then, and the place of the line goes with it. Each open either tells
# where the line is in a window of that size, or, when that is known, is a test in which nothing was asked before.
: > /tmp/places; TESTS=0
for i in 1 2 3 4 5 6 7; do [ $TESTS -lt 3 ] || break; open "$ABOUT"; sleep 6; FR=$(frame_); F=$(grep -F "$FR = " /tmp/places | tail -1 | sed 's/.* = //')
  if [ -z "$F" ]; then F=$(line_); [ -n "$F" ] && echo "$FR = $F" >> /tmp/places; echo "  open $i: window $FR, the line: $F"
  else TESTS=$((TESTS+1)); echo "  open $i: window $FR, known"; puppet click $(at "$F") 3; sleep 0.8; pane "a line in a pane just opened, try $TESTS"; [ $TESTS = 2 ] && { puppet click $(at "$F") 3; sleep 0.6; pane "the same line again"; }; fi
  puppet key esc; sleep 0.3; away_ $SP; done; cat /tmp/places | cut -c1-150
section "words: the search of the App Store and of System Settings"
S=com.apple.AppStore; open -b $S; sleep 9; words "App Store as it opens" kept "App Store" "field $S"
AXAPP=$S puppet axpress Continue --role AXButton 2>/dev/null | cut -c1-100; sleep 3; shot store; AXAPP=$S puppet ax $S 2>/dev/null | grep -i "not now\|continue" | cut -c1-160
# "Not Now" of the second question, by its place in the window: macOS gives none.
see fields $S | head -1 | cut -c1-120; puppet click 772 740; sleep 2.5; shot store-asked
G=$(see fields $S | head -1); [ -n "$G" ] || { AXAPP=$S puppet clickon Search 2>/dev/null | cut -c1-90; sleep 2; G=$(see fields $S | head -1); }; echo "  its field: $G"
[ -n "$G" ] && { puppet click $(at "$G"); sleep 0.8; words "App Store, its search field" written "App Store" "field $S"; }; shot store-2; away_ $S
open -b $SP; sleep 5; G=$(see fields $SP | grep AXSearchField | head -1); [ -n "$G" ] && { puppet click $(at "$G"); sleep 0.8; words "System Settings, its search field" written "System Settings" "field $SP"; }; shot settings-search; away_ $SP
section "words: Finder and its own lines"
finder() { osascript -e "tell application \"Finder\"
$1
end tell"; }
finder 'activate
close every window
open home'; sleep 1.5; words "a window of Finder" copied Finder true
puppet key cmd+f; sleep 1.2; words "the search of Finder" written Finder 'field com.apple.finder'; shot finder-search; puppet key esc esc; finder 'close every window'; sleep 0.6
finder 'activate
open home'; sleep 1.2; puppet key cmd+shift+g; sleep 1.5; words "Go to Folder" written Finder 'field com.apple.finder'; shot finder-go; puppet key esc; sleep 0.6
puppet key cmd+space; sleep 1.5; words "Spotlight over Finder" written Finder 'field com.apple.Spotlight'; shot spotlight; puppet key esc esc; sleep 0.5
lopen && words "the launcher over Finder" written any 'eye rows 1'; shot launcher-finder; puppet key esc; lclose
