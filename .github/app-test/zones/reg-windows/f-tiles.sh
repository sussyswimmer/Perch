# halves, corners and Maximize by key, without and with a gap, and the way back by Size Before and by Undo
section "F halves, corners, Maximize"
alpha; big; [ -n "$AREA" ] || area
for gap in 0 11; do defaults write $D tiling.gap -float $gap; restart; shut; [ $gap = 0 ] && way=restore || way=undo
for one in right:WinA right:WinM left:WinA maximize:WinA maximize:WinM bottomRight:WinM topLeft:WinA bottomRight:WinA topRight:WinA bottomLeft:WinA top:WinA bottom:WinA top:WinM; do a=${one%:*}; n=${one#*:}; time_left "$n, $a, gap $gap" || break
  try "$n, $a, gap $gap, then $way"; begin $n; had "it is where it began" eq "$F0" "$(home $n)"; do_ $a 0.95; R=$(w $n); saw "it is at its place, on the screen" placed $n $a $gap; [ "$gap$one" = 11right:WinM ] || [ "$gap$one" = 11topLeft:WinA ] && shot tile
  do_ $way 0.95; saw "it is where it was" eq "$(w $n)" "$F0"
done; done
defaults write $D tiling.gap -float 0; restart; shut
