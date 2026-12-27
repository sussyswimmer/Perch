# Quick Toggles, and a dock that hides although a panel of a tile was open.
section "Desktop Icons after Terminal"
F=com.apple.finder; kind_() { defaults read-type $F CreateDesktop 2>&1 | awk '{print $NF}'; }
defaults write $F CreateDesktop false; killall Finder; sleep 2; T0_=$(kind_); lay "toggles:w:icons+dnd+dark,date:m"; V=$(but "Desktop Icons"); shot icons-off
judge "Desktop Icons is on when Terminal hid the icons with the word false" "$(both "$(is "$T0_" string)" "$(is "$(defaults read $F CreateDesktop)" false)")" "$([ -n "$V" ] && echo 1 || echo 0)" "$(is "$V" On)" "Finder has a $T0_, the button says $V"
puppet clickon "Desktop Icons" --exact --role AXButton | cut -c1-110; sleep 2.5; V=$(but "Desktop Icons"); N=$(defaults read $F CreateDesktop)
judge "the first click brings the icons back" "$(is "$T0_" string)" "$(is "$(kind_)" boolean)" "$(both "$(is "$N" 1)" "$(is "$V" Off)")" "Finder now has a $(kind_) that is $N, the button says $V"; shot icons-on

section "two quick clicks on Focus"
# The first process that switches Focus is held still, so the second click comes while it runs. A last click shows that clicks arrive.
RUNS="$OUT/shortcut-runs.txt"; : > "$RUNS"
perl -e '$|=1; my %s; my $end=time+40; while (time<$end) { for my $p (split /\s+/, `pgrep -x shortcuts`) { next if !$p || $s{$p}++; kill "STOP",$p if keys(%s)==1; open(F,">>",$ARGV[0]); print F "$p\n"; close F; } select(undef,undef,undef,0.005); }' "$RUNS" & HOLD=$!
sleep 0.5; read -r X Y <<< "$(puppet center Focus --exact --role AXButton)"; B0=$(but Focus); puppet click $X $Y; for i in 1 2 3 4 5 6 7 8 9 10; do [ -s "$RUNS" ] && break; sleep 0.1; done
P1=$(head -1 "$RUNS"); S1=$(ps -o stat= -p "${P1:-1}"); puppet click $X $Y; sleep 1.2; S2=$(ps -o stat= -p "${P1:-1}"); N1=$(sort -u "$RUNS" | grep -c .); B1=$(but Focus); shot focus-two
kill -CONT $P1 2>/dev/null; sleep 4; B2=$(but Focus); puppet click $X $Y; sleep 3; N2=$(sort -u "$RUNS" | grep -c .); kill $HOLD 2>/dev/null; wait $HOLD 2>/dev/null
judge "two quick clicks on Focus switch once" "$(both "$(has "$S1" T)" "$(has "$S2" T)")" "$([ "$N2" -gt "$N1" ] && echo 1 || echo 0)" "$(both "$(is "$N1" 1)" "$(is "$B1" On)")" "at place ${X:-?} ${Y:-?}, the button $B0, then $B1 with $N1 run(s) while the first was held ($S1/$S2), after it $B2, a later click made it $N2"

section "a panel of a tile whose tile goes"
dockup() { puppet windows Perch | grep 'layer 20 ' | grep -oE '\[-?[0-9]+,-?[0-9]+ [0-9]+x[0-9]+\]' | tr -d '[]' | awk -F'[, x]' '$2+$4<=1090 {n=1} END {print n+0}'; }
quit || force; python3 "$Z/two.py" "pomodoro:w,date:m" "date:m,digitalClock:m"; defaults write $D autohide -bool true; start; sleep 1; nosettings; puppet move 960 400; sleep 3; U0=$(dockup); puppet move 960 700; puppet move 960 1079 20; sleep 1.2; U1=$(dockup); echo "  with nothing open: away $U0, at the edge $U1"
puppet clickon "Pomodoro settings" --role AXButton | cut -c1-110; sleep 0.8; puppet move 960 400; sleep 3.5; U2=$(dockup); dump; W1=$(grep -c "Sessions: " /tmp/ax.txt); puppet windows Perch; shot panel-open
puppet key ctrl+cmd+right; sleep 1.5; dump; G=$(grep -c 'desc="Pomodoro settings"' /tmp/ax.txt); sleep 3; U3=$(dockup); puppet windows Perch; shot panel-gone; python3 -c "import json,os; print('  the Space now:', json.load(open(os.path.expanduser('~/Library/Application Support/Perch/layout.json')))['current'])"
judge "the dock hides after the tile of the open panel is gone" "$(both "$(is "$U0" 0)" "$(is "$U1" 1)" "$(is "$U2" 1)" "$([ "$W1" -gt 0 ] && echo 1 || echo 0)")" "$(is "$G" 0)" "$(is "$U3" 0)" "up while the panel was open $U2, buttons of the panel left $G, up afterwards $U3"
puppet move 960 1079 20; sleep 1; echo "  at the edge again: $(dockup)"; quit; defaults write $D autohide -bool false
