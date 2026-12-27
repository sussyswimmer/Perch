section "tiles: every action, above Perch's dock"
wquit WinA WinB WinC; wopen WinA "Alpha one:300,200,700,500" "Alpha two:350,260,640,420"
base() { hand set WinA "Alpha one" 303 207 701 503; hand raise WinA "Alpha one"; sleep 0.15; }
T=WinA; W="Alpha one"
base; puppet screens; do_ maximize; AREA=$(fr $T "$W"); echo "area taken: $AREA"; shot maximize
round() { local a g="$1"; for a in almostMaximize left right top bottom topLeft topRight bottomLeft bottomRight firstThird centerThird lastThird firstTwoThirds lastTwoThirds topThird middleThird bottomThird topTwoThirds bottomTwoThirds; do base; do_ $a; same "$a" "$(want $a "$AREA" $g)" "$(fr $T "$W")"; done; }
round 0
base; do_ center; echo "center $(fr $T "$W")"; base; do_ larger; echo "larger $(fr $T "$W")"; do_ larger; do_ larger; echo "larger x3 $(fr $T "$W")"; for k in 1 2 3 4 5 6 7 8 9 10; do do_ larger 0.5; done; echo "larger to the end $(fr $T "$W") of $AREA"; for k in $(seq 1 14); do do_ smaller 0.5; done; echo "smaller to the end $(fr $T "$W")"
section "tiles: undo and size before"
base; B="$(fr $T "$W")"; do_ left; L="$(fr $T "$W")"; do_ right; do_ undo; same "undo once" "$L" "$(fr $T "$W")"; do_ undo; same "undo twice" "$B" "$(fr $T "$W")"; do_ undo; same "undo with nothing left" "$B" "$(fr $T "$W")"
base; do_ left; do_ topRight; do_ maximize; do_ restore; same "size before" "$B" "$(fr $T "$W")"; do_ restore; same "size before again" "$B" "$(fr $T "$W")"
base; do_ left 0.12; do_ right 0.12; do_ topLeft; same "three in a hurry" "$(want topLeft "$AREA")" "$(fr $T "$W")"; do_ restore; same "back from a hurry" "$B" "$(fr $T "$W")"
base; do_ minimize 1.2; hand isset $T "$W" AXMinimized; hand put $T "$W" AXMinimized false; sleep 1; do_ hide 1; puppet front; hand list | grep -c WinA; open -a "$APPS/WinA.app"; sleep 0.8; do_ fullScreen 2.5; hand isset $T "$W" AXFullScreen; do_ left 1; echo "left while full $(fr $T "$W")"; do_ fullScreen 2.5; hand isset $T "$W" AXFullScreen; echo "after full screen $(fr $T "$W")"
section "tiles: with a gap of 11, glide off"
defaults write $D tiling.gap -float 11; defaults write $D tiling.animate -bool false; restart; base; do_ maximize; same "maximize with a gap" "$(want maximize "$AREA" 11)" "$(fr $T "$W")"; round 11
defaults write $D tiling.gap -float 0; defaults write $D tiling.animate -bool true
section "tiles: the dock hides by itself"
defaults write $D autohide -bool true; restart; base; do_ maximize; echo "area $(fr $T "$W")"; shot maximize-autohide; do_ bottom; echo "bottom $(fr $T "$W")"; defaults write $D autohide -bool false; restart
section "tiles: a smallest size, no resizing"
wopen WinM "Big:200,150,1200,760;min=1100x700" "Fixed:300,250,640,480;fixed" "Alpha one:300,200,700,500"
for w in Big Fixed; do for a in left right lastThird bottom bottomRight topRight maximize; do hand set WinM "$w" 200 150 1200 760; hand raise WinM "$w"; do_ $a; f=$(fr WinM "$w"); echo "$w $a: $f, right edge $(echo $f | awk '{print $1+$3}') bottom edge $(echo $f | awk '{print $2+$4}')"; [ $a = lastThird ] && shot "$w-$a"; [ $w$a = Bigbottom ] && shot "$w-$a"; done; do_ restore; echo "$w back: $(fr WinM "$w")"; done; wquit WinM
section "ring: keys"
key() { base; hand ring "$@"; }
for p in "left:left" "right:right" "up:top" "down:bottom" "return:maximize" "1:firstThird" "2:centerThird" "3:lastThird" "two:left,up:topLeft" "two:right,up:topRight" "two:left,down:bottomLeft" "two:down,right:bottomRight"; do k="${p%:*}"; key "$k"; same "ring $k" "$(want "${p##*:}" "$AREA")" "$(fr $T "$W")"; done
key left left; same "ring left twice" "$(want firstTwoThirds "$AREA")" "$(fr $T "$W")"; key left left left; same "ring left 3 times" "$(want firstThird "$AREA")" "$(fr $T "$W")"; key left left left left; same "ring left 4 times" "$(want left "$AREA")" "$(fr $T "$W")"
key right right; same "ring right twice" "$(want lastTwoThirds "$AREA")" "$(fr $T "$W")"; key 2 2; same "ring 2 twice" "$(want middleThird "$AREA")" "$(fr $T "$W")"
key left; hand ring left; same "left in two holds" "$(want left "$AREA")" "$(fr $T "$W")"
key left; hand ring z; same "ring undo" "$B" "$(fr $T "$W")"; key left; hand ring delete; same "ring size before" "$B" "$(fr $T "$W")"; key left esc; same "ring escape" "$B" "$(fr $T "$W")"; key; same "ring in the middle" "$AREA" "$(fr $T "$W")"
section "ring: pointer"
i=0; for v in "90,0:right" "70,-70:topRight" "0,-90:top" "-70,-70:topLeft" "-90,0:left" "-70,70:bottomLeft" "0,90:bottom" "70,70:bottomRight"; do base; puppet move 900 500; i=$((i+1)); if [ $i = 2 ]; then hand ring "aim:${v%:*}" shot:ring-open; else hand ring "aim:${v%:*}"; fi; same "ring aim $v" "$(want "${v##*:}" "$AREA")" "$(fr $T "$W")"; done
base; puppet move 900 500; hand ring aim:90,0 click; same "aim right and click" "$(want lastTwoThirds "$AREA")" "$(fr $T "$W")"; base; puppet move 900 500; hand ring aim:90,0 sclick; same "aim right and shift click" "$(want lastThird "$AREA")" "$(fr $T "$W")"
base; puppet move 900 500; hand ring aim:90,0 aim:-90,0 rclick; same "right click cancels" "$B" "$(fr $T "$W")"; puppet key esc; base; puppet move 900 500; hand ring aim:90,0 esc; same "escape cancels" "$B" "$(fr $T "$W")"; hand state
section "ring: signs typed with Right Option"
base; : ; for s in 0.05 0.25 0.6; do base; hand opt $s 3; echo "Right Option held $s s, then 3: $(tail -4 "$OUT/WinA-keys.log" | grep KEY | tail -1), frame $(fr $T "$W")"; done; hand input com.apple.keylayout.British; base; hand opt 0.25 3; echo "British #: $(tail -4 "$OUT/WinA-keys.log" | grep KEY | tail -1) frame $(fr $T "$W")"; hand input com.apple.keylayout.US
section "stash"
base; hand ring shift+left; echo "stashed left $(fr $T "$W")"; shot stashed; hand front; puppet move 1 420; sleep 1; echo "touched $(fr $T "$W")"; puppet move 1400 420; sleep 1.2; echo "left alone $(fr $T "$W")"; force; echo "killed: $(fr $T "$W")"; start; sleep 2; echo "after a new start $(fr $T "$W")"
base; hand ring shift+right; echo "stashed right $(fr $T "$W")"; quit; echo "after quit $(fr $T "$W")"; start
section "a second display"
bin/vdisplay 1366 768 & V=$!; sleep 4; puppet screens; base; puppet move 600 400
do_ nextDisplay 1.2; echo "next, free window: $(fr $T "$W")"; do_ previousDisplay 1.2; echo "back: $(fr $T "$W") was $B"
do_ left; do_ previousDisplay 1.2; echo "left half on the other: $(fr $T "$W")"; do_ maximize 1; A2=$(fr $T "$W"); echo "area 2: $A2"; for a in left right firstThird centerThird lastThird firstTwoThirds lastTwoThirds topThird middleThird bottomThird bottomRight; do do_ $a; same "display 2 $a" "$(want $a "$A2")" "$(fr $T "$W")"; done
puppet move 600 400; do_ stashLeft 1; echo "stash on display 2: $(fr $T "$W")"; puppet screens | tail -1; do_ stashLeft 1; do_ stashRight 1; echo "stash to the side with a display: $(fr $T "$W")"; do_ nextDisplay 1.2; shot two-displays
do_ previousDisplay 1.2; echo "on display 2: $(fr $T "$W")"; kill $V; sleep 3; puppet screens; echo "display gone: $(fr $T "$W")"; do_ left; same "left after the display went" "$(want left "$AREA")" "$(fr $T "$W")"
