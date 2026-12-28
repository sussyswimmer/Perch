# a drag to each edge and corner, the way back by Size Before and by Undo, and the green button there and back
section "G a drag to each edge and corner"
alpha; big; [ -n "$AREA" ] || area
spot() { case $1 in left) echo 1 500;; right) echo 1918 500;; maximize) echo 900 1;; topLeft) echo 1 45;; topRight) echo 1918 45;; bottomLeft) echo 1 1070;; bottomRight) echo 1918 1070;; esac; }
edge() { local a=$1 way=$2 gap=$3 T; T="$(spot $a)"; time_left "gap $gap, dragged to the edge for $a, then $way" || return
  try "gap $gap, dragged to $T for $a, then $way"; begin WinA; had "it is where it began" eq "$F0" "$HOME1"; grab WinA 350 $T; R=$(w WinA); did "it is no longer where it began" moved "$HOME1" "$R"; saw "it is in the place of that edge" placed WinA $a $gap; do_ $way 1.0; E=$(w WinA); echo "    $R then $E"
  saw "it is where it was when the drag began" eq "$E" "$HOME1"; saw "its title bar is within reach" eye reach WinA "Alpha one"; }
edge left restore 0; edge right undo 0; edge maximize restore 0; edge topLeft undo 0; edge topRight restore 0; edge bottomLeft undo 0; edge bottomRight restore 0
for way in restore undo; do time_left "from the right half to the left edge, then $way" || break
  try "in the right half, dragged to the left edge, then $way"; begin WinM; had "it is where it began" eq "$F0" "$HOME2"; do_ right 1.1; H=$(w WinM); had "it was placed" placed WinM right 0; grab WinM 500 1 500; R=$(w WinM); did "it left the right half" moved "$H" "$R"; saw "it is in the left half" placed WinM left 0
  do_ $way 1.1; E=$(w WinM); echo "    $H, $R, $E"
  if [ $way = restore ]; then saw "it is where it was at first" eq "$E" "$HOME2"; else saw "it is back in the right half" near "$E" "$H"; do_ undo 1.1; saw "a second Undo: where it was at first" eq "$(w WinM)" "$HOME2"; fi
done
section "G2 the green button"
defaults write $D windows.maximize -bool true; defaults write $D tiling.gap -float 11; restart; shut
time_left "the green button" && { try "the green button there and back, gap 11"; begin WinM; had "it is where it began" eq "$F0" "$HOME2"; green WinM; R=$(w WinM); saw "it fills the room" placed WinM maximize 11; green WinM; saw "it is where it was" eq "$(w WinM)" "$HOME2"; }
edge left restore 11; edge bottomRight undo 11
defaults write $D tiling.gap -float 0; restart; shut
time_left "the green button after the top edge" && { try "dragged to the top edge, then the green button"; begin WinA; had "it is where it began" eq "$F0" "$HOME1"; grab WinA 350 900 1; R=$(w WinA); did "it fills the room" eq "$R" "$AREA"; green WinA; E=$(w WinA); saw "it is where it was when the drag began" eq "$E" "$HOME1"; shot green
  try "the green button there and back"; begin WinM; had "it is where it began" eq "$F0" "$HOME2"; green WinM; R=$(w WinM); saw "it fills the room" eq "$R" "$AREA"; green WinM; saw "it is where it was" eq "$(w WinM)" "$HOME2"; }
defaults write $D windows.maximize -bool false; restart; shut; wquit WinA WinM
