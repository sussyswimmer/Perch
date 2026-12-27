# app: 25a92782cce9fd265798a94712738dd1e5cee139
# os: macos-15
# minutes: 25
# What the first two runs left open: the taps after a standstill, the way out of a password field, the lines about
# Accessibility, copying in Settings, TextEdit in the switcher, edge tiling, the super key and the switches of the dock.
Z=.github/app-test/zones/proof-base-2; source $Z/common.sh; APPS1="$APPS"; source $Z/d.sh; APPS="$APPS1"
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool false
hand input com.apple.keylayout.US; start; closewin
for part in again-keys again-mac again-panes again-soak; do echo; echo "##### $part $(date +%T)"; source $Z/$part.sh; done
section "end"; crashes; head -20 "$OUT/perch-err.log"
