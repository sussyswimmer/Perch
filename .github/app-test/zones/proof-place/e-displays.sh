# A display is pulled out, plugged in, or gets smaller: a window that goes back is within reach.

section "E a second display"
ws() { puppet screens | grep -c visible; }
plug() { bin/vdisplay 1440 900 > "$OUT/vdisplay.txt" 2>&1 & V=$!; until_ 2 ws; sleep 2; AW=($(eye areas | sed -n 2p)); echo "    screens: $(eye areas | tr '\n' ';')"; }
pull() { kill $V 2>/dev/null; wait $V 2>/dev/null; until_ 1 ws; sleep 3; }
far() { echo "$((${AW[0]%.*}+200)) $((${AW[1]%.*}+150)) 701 503"; }
onfar() { local f; f=($(w WinA)); echo "${f[*]}, that screen is ${AW[*]}"; [ ${#AW[@]} = 4 ] && [ "${f[0]%.*}" -ge "$((${AW[0]%.*}-5))" ] && [ "${f[0]%.*}" -lt "$((${AW[0]%.*}+${AW[2]%.*}))" ]; }
fars() { hand set WinA "Alpha one" $(far); hand raise WinA "Alpha one"; sleep 0.3; }
plug
try "on the second display, Maximize, Size Before"; had "there are two screens" eq "$(ws)" 2; fars; had "it is on the second display" eq "$(w WinA)" "$(far)"; do_ maximize 1.1; R=$(w WinA); did "it was placed there" onfar; did "it moved" not eq "$R" "$(far)"; do_ restore 1.1; saw "it is where it was" eq "$(w WinA)" "$(far)"
for way in restore undo; do time_left 1180 || break; [ "$(ws)" = 2 ] || plug
  try "Maximize on the second display, that is pulled out, then $way"; had "there are two screens" eq "$(ws)" 2; fars; had "it is on the second display" eq "$(w WinA)" "$(far)"; do_ maximize 1.1; did "it was placed there" onfar; pull; did "that display is gone" eq "$(ws)" 1; hand raise WinA "Alpha one"; R=$(w WinA); do_ $way 1.1; E=$(w WinA); echo "    $R then $E"
  did "it moved" not eq "$E" "$R"; saw "all of it is on the screen" eye whole WinA "Alpha one"; saw "it has its size" has "$E" ' 701 503$'; [ $way = restore ] && shot display-gone
done
# That display stands to the left of the first: its free edge is the left one, and the first loses its own while it is there.
for r in 1 2; do time_left 1200 || break
  [ "$(ws)" = 2 ] || plug
  try "stashed at the left edge of the second display, that is pulled out ($r)"; had "there are two screens" eq "$(ws)" 2; had "the second one stands to the left" test "${AW[0]%.*}" -lt 0; fars; had "it is on the second display" eq "$(w WinA)" "$(far)"; rest; do_ stashLeft 1.2; echo "    $(w WinA)"; did "a strip of it shows" between "$(eye strip WinA "Alpha one")" 5 40; pull; sleep 1.5; did "that display is gone" eq "$(ws)" 1; echo "    $(w WinA)"
  saw "a strip of it shows at the edge of the other screen" between "$(eye strip WinA "Alpha one")" 5 40; [ $r = 1 ] && shot stash-moved; hand raise WinA "Alpha one"; rest; do_ stashLeft 1.2; echo "    $(w WinA)"; saw "it comes back whole" eye whole WinA "Alpha one"
  try "stashed at the left edge, and a display is plugged in there ($r)"; begin WinM; had "it is where it began" eq "$F0" "$HOME2"; had "there is one screen" eq "$(ws)" 1; rest; do_ stashLeft 1.2; echo "    $(w WinM)"; did "a strip of it shows" between "$(eye strip WinM Big)" 5 40; plug; sleep 1.5; did "there are two screens" eq "$(ws)" 2; did "the second one stands to the left" test "${AW[0]%.*}" -lt 0; echo "    $(w WinM)"; saw "it came back whole" eye whole WinM Big; [ $r = 1 ] && shot stash-back
  # another go when it still waits at the edge, so that the next try begins with a free window
  [ "$(eye strip WinM Big)" -le 40 ] 2>/dev/null && do_ stashLeft 1.2
done
[ "$(ws)" = 2 ] && pull
section "E2 the screen gets smaller"
SMALL=$(puppet mode | sed -nE 's/^([0-9]+)x([0-9]+) .*/\1 \2/p' | sort -u | awk '$1>=1000 && $1<=1440 && $2>=600 && $2<=900' | head -1); echo "smaller: [$SMALL] of $(puppet mode | cut -d' ' -f1 | sort -u | tr '\n' ' ')"
defaults write $D windows.maximize -bool true; restart; shut; wopen WinB "Beta:1250,420,600,500"; wopen WinC "Gamma:1240,430,610,480"
b() { fr WinB Beta; }; c() { fr WinC Gamma; }
for way in restore undo; do time_left 1240 || break
  hand set WinA "Alpha one" 1250 420 601 501; hand set WinB Beta 1250 420 600 500; hand set WinC Gamma 1240 430 610 480; sleep 0.3
  try "a screen of $SMALL, then $way"; had "three windows at the lower right" eq "$(w WinA), $(b), $(c)" "1250 420 601 501, 1250 420 600 500, 1240 430 610 480"; hand raise WinA "Alpha one"; do_ left 1.1; A1=$(w WinA); had "one in the left half" placed WinA left 0
  hand raise WinB Beta; puppet click $(hand button WinB Beta AXFullScreenButton); sleep 1.4; had "one filled with the green button" eq "$(b)" "$AREA"; hand raise WinC Gamma; rest; do_ stashRight 1.2; had "one stashed" between "$(eye strip WinC Gamma)" 5 40
  puppet mode $SMALL; sleep 4.5; did "the screen is smaller" eq "$(eye areas | head -1 | cut -d' ' -f3 | cut -d. -f1)" "${SMALL% *}"; echo "    now $(w WinA), $(b), $(c), free $(eye areas | head -1)"; [ $way = restore ] && shot smaller
  saw "the stashed one shows a strip at the new edge" between "$(eye strip WinC Gamma)" 5 40; hand raise WinC Gamma; do_ $way 1.2; saw "and comes back whole" eye whole WinC Gamma
  hand raise WinA "Alpha one"; do_ $way 1.1; saw "the one from the half is whole on the screen" eye whole WinA "Alpha one"; saw "with its size" has "$(w WinA)" ' 601 501$'
  hand raise WinB Beta; puppet click $(hand button WinB Beta AXFullScreenButton); sleep 1.4; saw "the green button's one is whole on the screen" eye whole WinB Beta; echo "    now $(w WinA), $(b), $(c)"; puppet mode 1920 1080; sleep 3
done
defaults write $D windows.maximize -bool false; wquit WinB WinC; restart; shut
