# The edge tiling of macOS switched on: it gives the place, Perch keeps out of it, and Perch's keys still know the way back.
section "F the edge tiling of macOS"
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool true; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool true; killall WindowManager 2>/dev/null; sleep 2; restart; shut
wopen WinA "Alpha one:300,200,700,500"
halfleft() { python3 -c "
f=[float(v) for v in '$1'.split()]; a=[float(v) for v in '$(eye areas | head -1)'.split()]; print(f, a); raise SystemExit(0 if abs(f[0]-a[0])<14 and abs(f[2]-a[2]/2)<16 and f[3]>a[3]*0.8 else 1)"; }
for r in 1 2; do time_left || break
  try "a drag to the left edge ($r)"; begin WinA; had "it is where it began" eq "$F0" "$HOME1"; grab WinA 350 1 500 0.8 1.2; R=$(w WinA); echo "    $R"; did "macOS gave it a place" halfleft "$R"; sleep 1.2; saw "it stays there" eq "$(w WinA)" "$R"
  do_ right 1.1; did "it moved" not eq "$(w WinA)" "$R"; saw "the key for the right half works" placed WinA right 0; do_ restore 1.1; E=$(w WinA); echo "    $E"; saw "Size Before goes back to that place" near "$E" "$R"; [ $r = 1 ] && shot macos-tiling
  try "dragged away from the place macOS gave ($r)"; begin WinA; grab WinA 350 1 500 0.8 1.2; R=$(w WinA); had "macOS gave it a place" halfleft "$R"; grab WinA 350 900 300; E=$(w WinA); echo "    $R then $E"; did "it was dragged away" moved "$R" "$E"; saw "its title bar is within reach" eye reach WinA "Alpha one"; echo "    size $(echo $E | cut -d' ' -f3-), at first 701 503"
done
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool false; wquit WinA
