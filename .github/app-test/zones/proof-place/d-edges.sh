# A drag to each edge and corner: the place, then back to where the window was when the drag began.
section "D the edges and corners"
where_() { case $1 in left) echo 1 500;; right) echo 1918 500;; maximize) echo 900 1;; topLeft) echo 1 45;; topRight) echo 1918 45;; bottomLeft) echo 1 1070;; bottomRight) echo 1918 1070;; esac; }
edge() { local a=$1 way=$2 gap=$3 T; T="$(where_ $a)"; time_left 1120 || return
  try "gap $gap, dragged to $T for $a, then $way"; begin WinA; had "it is where it began" eq "$F0" "$HOME1"; grab WinA 350 $T; R=$(w WinA); did "it is in the place of that edge" placed WinA $a $gap; do_ $way 1.0; E=$(w WinA); echo "    $R then $E"
  did "it moved" not eq "$E" "$R"; saw "it is where it was when the drag began" eq "$E" "$HOME1"; saw "its title bar is within reach" eye reach WinA "Alpha one"; }
for a in left right maximize topLeft topRight bottomLeft bottomRight; do edge $a restore 0; done; for a in left maximize bottomRight topLeft; do edge $a undo 0; done
for way in restore undo; do
  try "in the right half, dragged to the left edge, then $way"; begin WinM; had "it is where it began" eq "$F0" "$HOME2"; do_ right 1.1; H=$(w WinM); had "it was placed" placed WinM right 0; grab WinM 500 1 500; R=$(w WinM); did "it is in the left half" placed WinM left 0
  do_ $way 1.1; E=$(w WinM); echo "    $H, $R, $E"; did "it moved" not eq "$E" "$R"
  if [ $way = restore ]; then saw "it is where it was at first" eq "$E" "$HOME2"; else saw "it is back in the right half" near "$E" "$H"; do_ undo 1.1; saw "a second Undo: where it was at first" eq "$(w WinM)" "$HOME2"; fi; saw "its title bar is within reach" eye reach WinM Big
done
section "D2 the green button"
defaults write $D windows.maximize -bool true; restart; shut
for r in 1 2; do
  try "dragged to the top edge, then the green button ($r)"; begin WinA; had "it is where it began" eq "$F0" "$HOME1"; grab WinA 350 900 1; R=$(w WinA); did "it fills the room" eq "$R" "$AREA"; green WinA; E=$(w WinA); did "it changed" not eq "$E" "$R"; saw "it is where it was when the drag began" eq "$E" "$HOME1"; [ $r = 1 ] && shot green
  try "the green button there and back ($r)"; begin WinM; had "it is where it began" eq "$F0" "$HOME2"; green WinM; R=$(w WinM); did "it changed" not eq "$R" "$F0"; saw "it fills the room" eq "$R" "$AREA"; green WinM; saw "it is where it was" eq "$(w WinM)" "$HOME2"
done
defaults write $D tiling.gap -float 11; restart; shut
for a in left right maximize; do edge $a restore 11; done; edge bottomLeft undo 11
defaults write $D tiling.gap -float 0; restart; shut
