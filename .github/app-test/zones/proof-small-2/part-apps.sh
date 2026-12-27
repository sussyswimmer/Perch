section "words: a line in a pane of System Settings"
ABOUT="x-apple.systempreferences:com.apple.SystemProfiler.AboutExtension"; SP=com.apple.systempreferences
away_() { osascript -e "tell application id \"$1\" to quit" >/dev/null 2>&1; sleep 1.5; }
at() { echo "$1" | awk '{for(i=1;i<=NF;i++) if($i=="at"){print $(i+1),$(i+2); exit}}'; }
frame_() { puppet windows "System Settings" | grep "layer 0 " | grep -oE '\[-?[0-9]+,-?[0-9]+ [0-9]+x[0-9]+\]' | head -1; }
line_() { see fields $SP | grep -v AXSearchField | head -1; }
# The window takes its last size only when it is opened again, and the place of the line goes with it.
open "$ABOUT"; sleep 6; line_ | cut -c1-120; away_ $SP; open "$ABOUT"; sleep 6; F=$(line_); FR=$(frame_); echo "  its line: $F | window $FR"; shot pane; away_ $SP
pane() { # NAME : the words go to the line, then letters typed by hand say whether it had the keyboard at all
  local how clip val typed fr f mark; WORD=${WORDS%% *}; WORDS=${WORDS#* }; mark="mark $RANDOM$RANDOM"; kit pbset "$mark"; fr=$(frame_); f=$(puppet front)
  ask " start in " 3 start; sleep 1; ask " say " 6 "say please bring the $WORD"; how=$(echo "$A" | awk '{print $2}'); waitm "$ASKED" " after " 3; f="$f ; ${A#after }"; sleep 1.2; clip=$(eye get)
  shot "pane-$WORD"; puppet type "qqq"; sleep 0.5; val=$(see fields $SP | grep -v AXSearchField | cut -c1-260); typed=$(has "$val" qqq)
  judge "$1" "$(both "$typed" "$(is "$fr" "$FR")")" "$(either "$(is "$how" copied)" "$(is "$how" written)")" "$(both "$(is "$how" written)" "$(has "$val" "$WORD")" "$(is "$clip" "$mark")")" "$how; clipboard “$(printf %s "$clip" | head -c 40)”, letters by hand arrived $typed, the line: $val | window $fr | $f"
}
for i in 1 2 3; do open "$ABOUT"; sleep 6; [ -n "$F" ] && puppet click $(at "$F") 3; sleep 0.8; pane "a line in a pane just opened, try $i"; [ $i = 3 ] && { puppet click $(at "$F") 3; sleep 0.6; pane "the same line again"; }; puppet key esc; sleep 0.3; away_ $SP; done
section "words: the search of the App Store and of System Settings"
S=com.apple.AppStore; open -b $S; sleep 9; words "App Store as it opens" kept "App Store" "field $S"
for k in 1 2; do for b in "Not Now" Continue Retry; do AXAPP=$S puppet axpress "$b" --role AXButton 2>/dev/null | cut -c1-100 && sleep 2; done; done; shot store
G=$(see fields $S | head -1); [ -n "$G" ] || { AXAPP=$S puppet clickon Search 2>/dev/null | cut -c1-90; sleep 2; G=$(see fields $S | head -1); }; echo "  its field: $G"
[ -n "$G" ] && { puppet click $(at "$G"); sleep 0.8; words "App Store, its search field" written "App Store" "field $S"; }; shot store-2; away_ $S
open -b $SP; sleep 5; G=$(see fields $SP | grep AXSearchField | head -1); [ -n "$G" ] && { puppet click $(at "$G"); sleep 0.8; words "System Settings, its search field" written "System Settings" "field $SP"; }; shot settings-search; away_ $SP
