# Windows with a smallest size at the edges of the screen.
MINW=1100x700
big() { hand set WinM Big 200 150 1200 760; hand raise WinM Big; sleep 0.15; }
fits() { python3 $Z/tile.py fit "$1" "$AREA" "$2" "$(fr WinM Big)" $MINW; }
code() { local i; for i in "${!ACT[@]}"; do [ "${ACT[$i]}" = "$1" ] && echo "${KEY[$i]}"; done; }
section "B1 a smallest size of 1100x700"
defaults write $D tiling.gap -float 0; defaults write $D tiling.animate -bool true; restart; shut
wopen WinA "Alpha one:300,200,700,500"; hand raise WinA "Alpha one"; do_ maximize; AREA=$(fr WinA "Alpha one"); echo "area $AREA"; wopen WinM "Big:200,150,1200,760;min=$MINW"
for anim in true; do for gap in 0 11; do defaults write $D tiling.animate -bool $anim; defaults write $D tiling.gap -float $gap; restart; shut
  for a in right lastThird bottom topRight centerThird; do try "$a, glide $anim, gap $gap"; big; had "it is where it began" eq "$(fr WinM Big)" "200 150 1200 760"
  if [ $anim = true ]; then hand glide "$(code $a)" WinM Big 1.6 > "$OUT/glide-$a-$gap.txt"; else do_ $a 1.2; fi; echo "    $(python3 $Z/tile.py fit $a "$AREA" $gap "$(fr WinM Big)" $MINW)"; did "it moved" not eq "$(fr WinM Big)" "200 150 1200 760"; saw "it is at its edge, on the screen" fits $a $gap
  if [ $anim = true ]; then echo "    $(python3 $Z/tile.py glide "$AREA" < "$OUT/glide-$a-$gap.txt")"; saw "no jump at the end, never off the screen" eval 'python3 $Z/tile.py glide "$AREA" < "$OUT/glide-$a-$gap.txt"'; fi; [ $anim$gap$a = true0lastThird ] && shot tile-lastThird; done; done; done
section "B2 windows that fit go where they went"
defaults write $D tiling.animate -bool true; defaults write $D tiling.gap -float 0; restart; shut
for a in left right top bottom topLeft topRight bottomLeft bottomRight firstThird centerThird lastThird  maximize; do try "$a"; hand set WinA "Alpha one" 303 207 701 503; hand raise WinA "Alpha one"; sleep 0.15; had "it is where it began" eq "$(fr WinA "Alpha one")" "303 207 701 503"; hand glide "$(code $a)" WinA "Alpha one" 1.1 > "$T1"; did "it moved" not eq "$(fr WinA "Alpha one")" "303 207 701 503"; saw "its frame" eq "$(fr WinA "Alpha one")" "$(want $a "$AREA")"; saw "a glide without a jump" eval 'python3 $Z/tile.py glide "$AREA" < "$T1"'; done
section "B3 the first size comes back"
defaults write $D windows.maximize -bool true; restart; shut
drop() { local f; read -r -a f <<< "$1"; puppet drag $((${f[0]}+500)) $((${f[1]}+14)) $2 $3; sleep 1.4; }
back() { E=$(fr WinM Big); echo "    $R then $E"; did "it changed" not eq "$E" "$R"; saw "$1" has "$E" "$2"; }
for r in 1 2; do
try "right half, Size Before ($r)"; big; do_ right 1.2; R=$(fr WinM Big); had "it was placed" fits right 0; do_ restore 1.2; back "it is where it was" '^200 150 1200 760$'
try "right half, dragged away ($r)"; big; do_ right 1.2; R=$(fr WinM Big); had "it was placed" fits right 0; drop "$R" 900 300; back "it is 1200 by 760 again" ' 1200 760$'; [ $r = 1 ] && shot dragged
try "bottom half, dragged away ($r)"; big; do_ bottom 1.2; R=$(fr WinM Big); had "it was placed" fits bottom 0; drop "$R" 700 120; back "it is 1200 by 760 again" ' 1200 760$'
try "right half, dragged to the left edge, Size Before ($r)"; big; do_ right 1.2; R=$(fr WinM Big); had "it was placed" fits right 0; drop "$R" 1 500; did "it is in the left half" fits left 0; do_ restore 1.2; back "it is 1200 by 760 again" ' 1200 760$'
try "a smaller window, dragged away ($r)"; hand set WinA "Alpha one" 303 207 701 503; hand raise WinA "Alpha one"; sleep 0.15; do_ right 1.2; R=$(fr WinA "Alpha one"); had "it was placed" eq "$R" "$(want right "$AREA")"; drop "$R" 900 300; E=$(fr WinA "Alpha one"); echo "    $R then $E"; did "it changed" not eq "$E" "$R"; saw "it is 701 by 503 again" has "$E" ' 701 503$'
try "dragged with no place of Perch's before ($r)"; hand set WinA "Alpha one" 303 207 701 503; hand raise WinA "Alpha one"; sleep 0.3; R="303 207 701 503"; had "it is where it began" eq "$(fr WinA "Alpha one")" "$R"; drop "$R" 900 300; E=$(fr WinA "Alpha one"); echo "    $R then $E"; did "it moved" not eq "$E" "$R"; saw "its size is the same" has "$E" ' 701 503$'
try "maximized, the green button ($r)"; big; do_ maximize 1.2; R=$(fr WinM Big); had "it fills the room" eq "$R" "$AREA"; puppet click $(hand button WinM Big AXFullScreenButton 2>/dev/null || hand button WinM Big AXZoomButton); sleep 1.8; back "it is where it was" '^200 150 1200 760$'
done
defaults write $D windows.maximize -bool false; restart; shut

section "B4 Terminal, and a slow app"
open -a Terminal; sleep 3; TT=$(hand list | grep ' Terminal "' | head -1 | sed -E 's/^[0-9]+ Terminal "(.*)" \[.*/\1/'); echo "Terminal: $TT"
for a in right bottomRight lastThird; do try "Terminal $a"; hand set Terminal '*' 303 207 600 400; hand raise Terminal '*'; sleep 0.3; S=$(hand frame Terminal '*'); hand glide "$(code $a)" Terminal '*' 1.8 > "$T1"; E=$(hand frame Terminal '*'); echo "    wanted $(want $a "$AREA"), is $E"; echo "    $(python3 $Z/tile.py glide "$AREA" < "$T1")"; did "it moved" not eq "$E" "$S"; saw "inside the area, off by less than a letter" python3 -c "
a=[float(v) for v in '$AREA'.split()]; w=[float(v) for v in '$(want $a "$AREA")'.split()]; f=[float(v) for v in '$E'.split()]; print(w,f)
assert f[0]>=a[0]-1 and f[1]>=a[1]-1 and f[0]+f[2]<=a[0]+a[2]+1 and f[1]+f[3]<=a[1]+a[3]+1 and all(abs(p-q)<20 for p,q in zip(w,f))"; done; quitall Terminal; pkill -x Terminal
wquit WinM WinA; asks after-B
