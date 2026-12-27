# app: 2170d604a56bd990787fae97862d83105701f42b
# os: macos-15 macos-26
# minutes: 25
# The second look: a window dragged away from its half, and what the first two runs could not judge.
source .github/app-test/zones/proof-system-2/common.sh; source .github/app-test/zones/proof-system/tools.sh; source $Z/judge.sh; Z3=.github/app-test/zones/proof-system-3; T1="$HOME/t1.txt"
for i in "${!ACT[@]}"; do [ "${ACT[$i]}" = bottomRight ] && KEY[$i]=39; done
shut() { local i; for i in 1 2 3; do [ "$(puppet front)" = Perch ] && { puppet key cmd+w; sleep 0.4; }; sleep 0.2; done; }
until_() { local i w="$1"; shift; for i in $(seq 1 14); do [ "$("$@")" = "$w" ] && return 0; sleep 0.3; done; echo "[$("$@")] and [$w]"; return 1; }
infront() { until_ "$1" puppet front; }
defaults write com.apple.universalaccess reduceMotion -bool false
still() { osascript -l JavaScript -e 'ObjC.import("AppKit"); $.NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion' 2>&1; }
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool false
for part in b-drag f-rest g-feeds h-away; do echo; echo "##### $part $(date +%T)"; source $Z3/$part.sh; done
section "end"; echo "windows: $(puppet windows | sed -E 's/ .*//' | sort | uniq -c | tr -s ' \n' ' ')"; plutil -p "$HOME/Library/Group Containers/group.com.apple.replayd/ScreenCaptureApprovals.plist" 2>&1 | grep -A6 perch; quit; tally 40; crashes; head -20 "$OUT/perch-err.log"
