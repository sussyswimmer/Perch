# Every place by its key, a normal window and one with a smallest size, two gaps, and the way back.
section "B tiles"
defaults write $D tiling.gap -float 0; restart; shut; pgrep -x WinA >/dev/null || wopen WinA "Alpha one:300,200,700,500"; wopen WinM "Big:200,150,1200,760;min=$MINW"; area
for gap in 0 11; do defaults write $D tiling.gap -float $gap; restart; shut; [ $gap = 0 ] && way=restore || way=undo
for a in left right top bottom topLeft topRight bottomLeft bottomRight firstThird centerThird lastThird maximize; do for n in WinA WinM; do time_left 900 || break
  try "$n, $a, gap $gap, then $way"; begin $n; had "it is where it began" eq "$F0" "$(home $n)"; do_ $a 0.95; R=$(w $n); did "it moved" not eq "$R" "$F0"; saw "it is at its place, on the screen" placed $n $a $gap
  do_ $way 0.95; did "it moved back" not eq "$(w $n)" "$R"; saw "it is where it was" eq "$(w $n)" "$F0"; [ $gap$a$n = 11lastThirdWinM ] && { do_ $a 0.95; shot tile; do_ undo; }
done; done; done
defaults write $D tiling.gap -float 0; restart; shut
