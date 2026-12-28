# with the edge tiling of macOS switched on, Command-Tab to full screen, and more ways to close a Finder window
section "J1 the edge tiling of macOS"
start; shut; [ -n "$AREA" ] || { alpha; area; }
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool true; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool true; killall WindowManager 2>/dev/null; sleep 2; restart; shut; alpha
halfleft() { python3 -c "
f=[float(v) for v in '$1'.split()]; a=[float(v) for v in '$(eye areas | head -1)'.split()]; print(f, a); raise SystemExit(0 if abs(f[0]-a[0])<14 and abs(f[2]-a[2]/2)<16 and f[3]>a[3]*0.8 else 1)"; }
try "a drag to the left edge"; begin WinA; had "it is where it began" eq "$F0" "$HOME1"; grab WinA 350 1 500 0.8 1.2; R=$(w WinA); echo "    $R"; did "macOS gave it a place" halfleft "$R"; sleep 1.2; saw "it stays there" eq "$(w WinA)" "$R"
do_ right 1.1; did "it moved" not eq "$(w WinA)" "$R"; saw "the key for the right half works" placed WinA right 0; do_ restore 1.1; E=$(w WinA); echo "    $E"; saw "Size Before goes back to that place" near "$E" "$R"; shot macos-tiling
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool false; killall WindowManager 2>/dev/null; sleep 1; wquit WinA; restart; shut
section "J2 Command-Tab to full screen"
time_left "Command-Tab to full screen" && {
wopen WinA "Marble:100,100,700,500"; wopen WinB "Beta:200,300,520,360"; hand raise WinA Marble >/dev/null; hand put WinA Marble AXFullScreen true >/dev/null; sleep 3; echo "    $(where)"
full() { hand spaces | tail -1 | grep -qE " $(now)\(full\)"; }
desk 1; hand raise WinB Beta >/dev/null; sleep 0.8
try "from the desktop to a window in full screen"; had "Beta is in front" at WinB Beta; had "a window is in full screen, on a desktop of its own" has "$(hand spaces | tail -1)" "\(full\)"; had "this is not a full screen" not full; to WinA Marble m a r b; saw "this is the full screen" full; saw "what is typed goes there" typed WinA
try "from full screen to the desktop"; had "Marble is in front" at WinA Marble; had "this is a full screen" full; to WinB Beta b e t a; saw "this is the desktop" not full; saw "what is typed goes there" typed WinB
hand put WinA Marble AXFullScreen false >/dev/null; sleep 2; wquit WinA WinB; }
section "J3 more of Finder"
time_left "more ways to close a Finder window" 1290 && { FINDER="^closed behind|another folder|Recents$|three at once|twice, quickly"; source $Z/i-finder.sh; }
