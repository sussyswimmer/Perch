# A dock that hides although the tile of an open panel went away.
section "a panel of a tile whose tile goes"
dockup() { puppet windows Perch | grep 'layer 20 ' | grep -oE '\[-?[0-9]+,-?[0-9]+ [0-9]+x[0-9]+\]' | tr -d '[]' | awk -F'[, x]' '$2+$4<=1090 && $2+$4>1040 {n=1} END {print n+0}'; }
front() { ask " front " 3 front; echo "$A"; }
quit || force; python3 "$Z/two.py" "pomodoro:w,date:m" "date:m,digitalClock:m"; defaults write $D autohide -bool true; start; sleep 1; nosettings; puppet move 960 400; sleep 3; U0=$(dockup); puppet move 960 700; puppet move 960 1079 20; sleep 1.2; U1=$(dockup); echo "  with nothing open: away $U0, at the edge $U1 | $(front)"
tell arrow right ctrl cmd; sleep 1.2; K1=$(front); tell arrow left ctrl cmd; sleep 1.2; K2=$(front); echo "  the keys alone: $K1 | $K2"
puppet move 960 700; puppet move 960 1079 20; sleep 1; puppet clickon "Pomodoro settings" --role AXButton | cut -c1-110; sleep 0.8; puppet move 960 400; sleep 3.5; U2=$(dockup); F1=$(front); shot panel-open
[ "$(has "$F1" "popover=none")" = 1 ] && echo "  no panel open"
tell arrow right ctrl cmd; sleep 1.5; F2=$(front); dump; G=$(grep -c 'desc="Pomodoro settings"' /tmp/ax.txt); sleep 3; U3=$(dockup); F3=$(front); puppet windows Perch; shot panel-gone
judge "the dock hides after the tile of the open panel is gone" "$(both "$(is "$U0" 0)" "$(is "$U1" 1)" "$(is "$U2" 1)" "$(no "$(has "$F1" "popover=none")")" "$(has "$F1" "now=0")")" "$(both "$(is "$G" 0)" "$(has "$F2" "now=1")")" "$(both "$(is "$U3" 0)" "$(has "$F3" "popover=none")")" "with the panel: up $U2, $F1; after the key: $F2; buttons left $G; at last up $U3, $F3"
puppet move 960 700; puppet move 960 1079 20; sleep 1; echo "  at the edge again: $(dockup)"; quit; defaults write $D autohide -bool false
