# Command and Q right after a start, when Swoop or the ring has right Command
others() { for k in dictation.enabled swoop.enabled ring.enabled; do defaults write $D $k -bool false; done; }
section "Swoop listens on right Command"
alpha; [ -n "$AREA" ] || area
[ $VER = before ] || {
others; defaults write $D swoop.enabled -bool true; defaults write $D swoop.talk -bool true; defaults write $D swoop.talkKey rightCommand; restart; shut; alpha; beta; sleep 1; raise WinA; sleep 0.4; echo "    taps $(seam taps)"; S="Swoop on right Command, after the start"
try "$S, held alone: does it listen at all"; had "WinA is in front and nothing listens" idle WinA; T1=$(now); seam seq +54 w1.4 -54 > "$W/seq.txt"; UP=$(awk '$1=="up" && $2==54 {print $3}' "$W/seq.txt"); sleep 0.6; report; saw "its microphone was on" test -n "$(micon "$T1")"; TALKS=$OK; calm
q_ "$S" 0.05 0.5; q_ "$S" 0.7; ql_ "$S" talk; shot swoop-q; }
section "the ring on right Command"
others; defaults write $D ring.enabled -bool true; defaults write $D ring.trigger rightCommand; restart; shut; alpha; sleep 1; raise WinA; sleep 0.4; echo "    taps $(seam taps)"; S="the ring on right Command, after the start"
try "$S, held alone: does it open at all"; seam seq +54 w0.9 -54 > "$W/seq.txt" & K=$!; sleep 0.6; R=$(puppet windows Perch | grep -c "#"); wait $K; sleep 0.8; echo "    windows of Perch while held $R, after it $(puppet windows Perch | grep -c '#')"; calm
for p in "0.05 0.6" "0.3 0.6" "0.6 0.1"; do q_ "$S" $p; done; ql_ "$S"
# the ring itself still works: the middle, and a key of its own
try "$S, held alone: the middle of the ring"; begin WinA "$HOME1"; had "it is where it began" eq "$F0" "$HOME1"; puppet move 700 640; seam seq +54 w0.6 -54 > "$W/seq.txt"; sleep 1.2; saw "the window fills the screen" not eq "$(w WinA)" "$HOME1"
try "$S, with the left arrow"; begin WinA "$HOME1"; had "it is where it began" eq "$F0" "$HOME1"; seam seq +54 w0.5 t123 w0.2 -54 > "$W/seq.txt"; sleep 1.2; saw "the window is in the left half" placed WinA left
for k in dictation.enabled ring.enabled; do defaults write $D $k -bool true; done; defaults write $D ring.trigger rightOption; defaults write $D swoop.enabled -bool false; restart; shut
