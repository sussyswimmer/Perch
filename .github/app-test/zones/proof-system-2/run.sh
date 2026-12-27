# app: caf236e05dd6e42a70dc4bb684d8085d6a507e4c
# os: macos-15
# minutes: 25
# Windows: the dock and minimized windows, windows with a smallest size, the switcher and the pictures across desktops and full screen.
source .github/app-test/zones/proof-system-2/common.sh; source $Z/judge.sh; T1="$HOME/t1.txt"
# asks WHEN : how many windows each program has, so the questions of macOS show, and what it has noted as answered
asks() { echo "windows $1: $(puppet windows | sed -E 's/ .*//' | sort | uniq -c | sort -rn | head -6 | tr -s ' \n' ' ')"; plutil -p "$HOME/Library/Group Containers/group.com.apple.replayd/ScreenCaptureApprovals.plist" 2>&1 | head -14; }
for i in "${!ACT[@]}"; do [ "${ACT[$i]}" = bottomRight ] && KEY[$i]=39; done
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool false
asks at-first
for part in a-dock b-tiles c-spaces; do echo; echo "##### $part $(date +%T)"; source $Z/$part.sh; done
section "end"; quit; tally 50; crashes; head -20 "$OUT/perch-err.log"
