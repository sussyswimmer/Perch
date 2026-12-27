# Windows with a smallest size at the edges of the screen.
MINW=1100x700
big() { hand set WinM Big 200 150 1200 760; hand raise WinM Big; sleep 0.15; }
fits() { python3 $Z/tile.py fit "$1" "$AREA" "$2" "$(fr WinM Big)" $MINW; }
code() { local i; for i in "${!ACT[@]}"; do [ "${ACT[$i]}" = "$1" ] && echo "${KEY[$i]}"; done; }
section "B1 a smallest size of 1100x700"
defaults write $D tiling.gap -float 0; defaults write $D tiling.animate -bool true; restart; closewin
wopen WinA "Alpha one:300,200,700,500"; hand raise WinA "Alpha one"; do_ maximize; AREA=$(fr WinA "Alpha one"); echo "area $AREA"; wopen WinM "Big:200,150,1200,760;min=$MINW"
for anim in true false; do for gap in 0 11; do defaults write $D tiling.animate -bool $anim; defaults write $D tiling.gap -float $gap; restart; closewin
  for a in right lastThird bottom topRight centerThird; do try "$a, glide $anim, gap $gap"; big; had "it is where it began" eq "$(fr WinM Big)" "200 150 1200 760"
  if [ $anim = true ]; then hand glide "$(code $a)" WinM Big 1.6 > "$OUT/glide-$a-$gap.txt"; else do_ $a 1.2; fi; echo "    $(python3 $Z/tile.py fit $a "$AREA" $gap "$(fr WinM Big)" $MINW)"; did "it moved" not eq "$(fr WinM Big)" "200 150 1200 760"; saw "it is at its edge, on the screen" fits $a $gap
  if [ $anim = true ]; then echo "    $(python3 $Z/tile.py glide "$AREA" < "$OUT/glide-$a-$gap.txt")"; saw "no jump at the end, never off the screen" eval 'python3 $Z/tile.py glide "$AREA" < "$OUT/glide-$a-$gap.txt"'; fi; [ $anim$gap$a = true0lastThird ] && shot tile-lastThird; done; done; done
section "B2 windows that fit go where they went"
defaults write $D tiling.animate -bool true; defaults write $D tiling.gap -float 0; restart; closewin
for a in left right top bottom topLeft topRight bottomLeft bottomRight firstThird centerThird lastThird firstTwoThirds lastTwoThirds topThird middleThird bottomThird topTwoThirds bottomTwoThirds maximize; do try "$a"; hand set WinA "Alpha one" 303 207 701 503; hand raise WinA "Alpha one"; sleep 0.15; had "it is where it began" eq "$(fr WinA "Alpha one")" "303 207 701 503"; hand glide "$(code $a)" WinA "Alpha one" 1.1 > "$T1"; did "it moved" not eq "$(fr WinA "Alpha one")" "303 207 701 503"; saw "its frame" eq "$(fr WinA "Alpha one")" "$(want $a "$AREA")"; saw "a glide without a jump" eval 'python3 $Z/tile.py glide "$AREA" < "$T1"'; done
section "B3 the first size comes back"
for w in restore drag green; do try "after right, $w"; big; do_ right 1.2; [ $w = green ] && do_ maximize 1.2; R=$(fr WinM Big); had "it was placed" not eq "$R" "200 150 1200 760"
case $w in restore) do_ restore 1.2;; drag) set -- $R; puppet drag $(($1+500)) $(($2+14)) 900 300; sleep 1.2;; green) puppet click $(hand button WinM Big AXFullScreenButton 2>/dev/null || hand button WinM Big AXZoomButton); sleep 1.8;; esac
E=$(fr WinM Big); echo "    $R then $E"; did "it changed" not eq "$E" "$R"; saw "it is 1200 by 760 again" has "$E" ' 1200 760$'; done
section "B4 Terminal, and a slow app"
open -a Terminal; sleep 3; TT=$(hand list | grep ' Terminal "' | head -1 | sed -E 's/^[0-9]+ Terminal "(.*)" \[.*/\1/'); echo "Terminal: $TT"
for a in right bottomRight lastThird; do try "Terminal $a"; hand set Terminal "$TT" 303 207 600 400; hand raise Terminal "$TT"; sleep 0.3; S=$(hand frame Terminal '*'); hand glide "$(code $a)" Terminal '*' 1.8 > "$T1"; E=$(hand frame Terminal '*'); echo "    wanted $(want $a "$AREA"), is $E"; echo "    $(python3 $Z/tile.py glide "$AREA" < "$T1")"; did "it moved" not eq "$E" "$S"; saw "inside the area, off by less than a letter" python3 -c "
a=[float(v) for v in '$AREA'.split()]; w=[float(v) for v in '$(want $a "$AREA")'.split()]; f=[float(v) for v in '$E'.split()]; print(w,f)
assert f[0]>=a[0]-1 and f[1]>=a[1]-1 and f[0]+f[2]<=a[0]+a[2]+1 and f[1]+f[3]<=a[1]+a[3]+1 and all(abs(p-q)<20 for p,q in zip(w,f))"; done; quitall Terminal; pkill -x Terminal
wquit WinM; wopen WinS --slow 0.3 "Slow:200,150,1200,760;min=$MINW"
for r in 1 2; do try "a slow app, last third ($r)"; hand set WinS Slow 200 150 1200 760; hand raise WinS Slow; sleep 1.5; had "it is where it began" eq "$(fr WinS Slow)" "200 150 1200 760"; do_ lastThird 2.5; E=$(fr WinS Slow); did "it moved" not eq "$E" "200 150 1200 760"; saw "it is on the screen" python3 $Z/tile.py fit lastThird "$AREA" 0 "$E" $MINW; done; wquit WinS
section "B5 a second display"
wopen WinM "Big:200,150,1200,760;min=$MINW"; bin/vdisplay 1366 768 & V=$!; sleep 4; puppet screens; hand set WinA "Alpha one" 303 207 701 503; hand raise WinA "Alpha one"; do_ nextDisplay 1.4; do_ maximize 1.2; A2=$(fr WinA "Alpha one"); echo "area 2: $A2"
try "from the right half to the smaller display"; big; do_ right 1.2; had "it is on the first" fits right 0; had "the second has room of its own" not eq "$A2" "$AREA"; do_ nextDisplay 1.8; E=$(fr WinM Big); did "it moved" not has "$E" '^820 '; echo "    $E"; shot second-display; saw "it ends at the right edge there, on that display alone" python3 $Z/tile.py fit right "$A2" 0 "$E" $MINW
kill $V; sleep 2.5; wquit WinM WinA
