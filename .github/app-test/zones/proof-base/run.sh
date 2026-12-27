# app: 25a92782cce9fd265798a94712738dd1e5cee139
# os: macos-15
# minutes: 25
Z=.github/app-test/zones/proof-base; source $Z/common.sh
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool false
hand input com.apple.keylayout.US; tilekeys; start; closewin; puppet windows Perch
wopen WinA "Alpha one:$(echo $W0 | tr ' ' ',')"; back; do_ maximize; AREA=$(fr $T "$W"); echo "area for windows: $AREA"; shot begin
for part in signs quitkeys switch still own tiles panes; do echo; echo "##### $part $(date +%T)"; theresA; source $Z/$part.sh; alive && [ $part = still -o $part = own ] && quit; alive || { start >/dev/null; closewin; }; [ $part = own ] && back; done
section "end"; crashes; head -20 "$OUT/perch-err.log"
