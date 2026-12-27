# app: 3291400a91b825eac84c3efb4b51089f52bb20c5
# os: macos-15
# minutes: 25
# Windows: the dock and minimized windows, windows with a smallest size, the switcher and the pictures across desktops and full screen.
source .github/app-test/zones/proof-system-2/common.sh; source $Z/judge.sh; T1="$HOME/t1.txt"
for i in "${!ACT[@]}"; do [ "${ACT[$i]}" = bottomRight ] && KEY[$i]=39; done
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool false
for part in a-dock b-tiles c-spaces; do echo; echo "##### $part $(date +%T)"; source $Z/$part.sh; done
section "end"; quit; tally 70; crashes; head -20 "$OUT/perch-err.log"
