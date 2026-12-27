# app: 25a92782cce9fd265798a94712738dd1e5cee139
# os: macos-15
# minutes: 20
# The last points: the clipboard in Settings with another app as the measure, the lines about Accessibility, edge tiling
# with a real drag, half a minute in a password field, a Space without a look, the switcher when the permission goes.
Z=.github/app-test/zones/proof-base-2; source $Z/common.sh; APPS1="$APPS"; source $Z/d.sh; APPS="$APPS1"
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool false
hand input com.apple.keylayout.US; start; closewin; wopen WinA "Alpha one:300,200,700,500"; back
for part in last-keys last-mac last-panes; do echo; echo "##### $part $(date +%T)"; source $Z/$part.sh; done
section "end"; crashes; head -20 "$OUT/perch-err.log"
# run 1798386522
# run 1798391032
