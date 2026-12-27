# Windows with a smallest size at the edges of the screen.
MINW=1100x700
big() { hand set WinM Big 200 150 1200 760; hand raise WinM Big; sleep 0.15; }
fits() { python3 $Z/tile.py fit "$1" "$AREA" "$2" "$(fr WinM Big)" $MINW; }
code() { local i; for i in "${!ACT[@]}"; do [ "${ACT[$i]}" = "$1" ] && echo "${KEY[$i]}"; done; }
section "D1 the windows"
defaults write $D tiling.gap -float 0; defaults write $D tiling.animate -bool true; tilekeys; start; shut
wopen WinA "Alpha one:300,200,700,500"; hand raise WinA "Alpha one"; do_ maximize; AREA=$(fr WinA "Alpha one"); echo "area $AREA"; wopen WinM "Big:200,150,1200,760;min=$MINW"
section "D0 the glide"
SCREEN=$(osascript -e 'tell application "Finder" to get bounds of window of desktop' | tr -d ,); echo "Reduce Motion: $(still), screen [$SCREEN]"
glid() { local f; echo "    $(python3 $Z/tile.py glide "$SCREEN" < "$1")"; did "it glided, seen at 5 places or more" test "$(grep -c . "$1")" -ge 5; saw "no jump at the end, never off the screen" eval "python3 $Z/tile.py glide '$SCREEN' < '$1'"; }
for gap in 0 11; do defaults write $D tiling.gap -float $gap; restart; shut
  for a in right lastThird bottom topRight centerThird; do try "$a, a smallest size of 1100x700, gap $gap"; big; had "Reduce Motion is off" eq "$(still)" false; had "it is where it began" eq "$(fr WinM Big)" "200 150 1200 760"; hand glide "$(code $a)" WinM Big 1.6 > "$OUT/glide-$a-$gap.txt"; did "it moved" not eq "$(fr WinM Big)" "200 150 1200 760"; saw "it is at its edge, on the screen" fits $a $gap; glid "$OUT/glide-$a-$gap.txt"; done; done
defaults write $D tiling.gap -float 0; restart; shut
for a in left right top bottomRight lastThird maximize; do try "$a, a window that fits"; hand set WinA "Alpha one" 303 207 701 503; hand raise WinA "Alpha one"; sleep 0.15; had "Reduce Motion is off" eq "$(still)" false; had "it is where it began" eq "$(fr WinA "Alpha one")" "303 207 701 503"; hand glide "$(code $a)" WinA "Alpha one" 1.2 > "$OUT/glide-fits-$a.txt"; did "it moved" not eq "$(fr WinA "Alpha one")" "303 207 701 503"; saw "its frame" eq "$(fr WinA "Alpha one")" "$(want $a "$AREA")"; glid "$OUT/glide-fits-$a.txt"; done
section "D2 the first size comes back"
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
# With the edge tiling of macOS on, Perch does not tile a drag; what macOS does with the window has to stand.
section "D3 the edge tiling of macOS"
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool true; restart; shut
for r in 1 2; do try "right half, dragged to the left edge, macOS tiles it ($r)"; big; do_ right 1.2; R=$(fr WinM Big); had "it was placed" fits right 0; drop "$R" 1 500; sleep 1; E=$(fr WinM Big); echo "    $R then $E"; did "it moved" not eq "$E" "$R"; did "macOS tiled it" python3 -c "
f=[float(v) for v in '$E'.split()]; print(f); assert abs(f[0])<12 and f[3]>900"; saw "it stays tiled, not at its first size" not has "$E" ' 760$'; [ $r = 1 ] && shot macos-tile; done
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; wquit WinM WinA; quit
