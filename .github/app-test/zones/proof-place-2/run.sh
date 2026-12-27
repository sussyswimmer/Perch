# app: 9df6cb13c58e37c49fab658fb053cc5425908416
# os: macos-15 macos-26
# minutes: 25
# Where windows go back to: tiles, drags to the edges, displays that go away. How soon after its start Perch takes a key. All windows into the Dock and back, other desktops.
BEGAN=$(date +%s); time_left() { [ $(($(date +%s) - BEGAN)) -lt "${1:-1320}" ] || { echo "NO TIME LEFT for: ${NOW:-the rest}"; return 1; }; }
source .github/app-test/zones/proof-place-2/common.sh; source $Z/judge.sh; source $Z/hands.sh; T1="$HOME/t1.txt"
defaults write com.apple.universalaccess reduceMotion -bool false
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool false
echo "this is $(git -C src rev-parse --short=7 HEAD), macOS $(sw_vers -productVersion), up $(uptime)"
for part in a-first h-quick b-tiles c-away d-edges e-displays g-windows f-macos; do echo; echo "##### $part $(date +%T)"; NOW="$part"; time_left && source $Z/$part.sh; done
section "end"; quit; tally 105; crashes; head -20 "$OUT/perch-err.log"
