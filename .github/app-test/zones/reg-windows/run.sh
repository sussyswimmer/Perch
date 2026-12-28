# app: f7041d84198fd01a756325965a3c1a984ee3b54f
# os: macos-15 macos-26
# minutes: 25
# Windows and keys in the merged version: places by key and by hand, the way back, Perch while it starts, Accessibility off and on, the switcher, questions of macOS, the Dock, desktops, Finder.
# To look at another version, only the first line changes. Parts run in this order; what the time did not allow is named at the end.
BEGAN=$(date +%s); LATE=""; T1="$HOME/t1.txt"; SYS="/Library/Application Support/com.apple.TCC/TCC.db"
spent() { echo $(($(date +%s) - BEGAN)); }
# time_left WHAT [UNTIL] : is there time for this? What had to be left out is remembered and named at the end
time_left() { [ "$(spent)" -lt "${2:-1360}" ] && return 0; echo "NO TIME LEFT for: $1"; LATE="$LATE$1; "; return 1; }
source .github/app-test/zones/reg-windows/common.sh
echo "this is $(git -C src rev-parse --short=7 HEAD), macOS $(sw_vers -productVersion), up $(uptime)"
defaults write com.apple.universalaccess reduceMotion -bool false
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool false
for part in a-start b-access c-asks d-quick e-away f-tiles g-edges h-windows i-finder j-more; do echo; echo "##### $part $(date +%T), $(spent) s"; time_left "$part, $(head -1 $Z/$part.sh | sed 's/^# //')" 1300 && source $Z/$part.sh; done
section "end, $(spent) s"; quit; clearlog; tally 80; echo "NOT REACHED: ${LATE:-nothing}"; crashes; head -20 "$OUT/perch-err.log"
