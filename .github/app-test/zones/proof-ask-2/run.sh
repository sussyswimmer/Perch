# app: 38a7304f29b6af1d07cecb967447ee9678fdef7c
# os: macos-15
# minutes: 25
# A window dragged away from its half, once more, with drags that leave the window at once. And whether questions of macOS about the screen pile up.
BEGAN=$(date +%s); time_left() { [ $(($(date +%s) - BEGAN)) -lt 1330 ] || { echo "NO TIME LEFT for: ${NOW:-the rest}"; return 1; }; }
source .github/app-test/zones/proof-ask-2/common.sh; source $Z/judge.sh; source $Z/ask.sh; source $Z/e-pile.sh; T1="$HOME/t1.txt"
for i in "${!ACT[@]}"; do [ "${ACT[$i]}" = bottomRight ] && KEY[$i]=39; done
shut() { local i; for i in 1 2 3; do [ "$(puppet front)" = Perch ] && { puppet key cmd+w; sleep 0.4; }; sleep 0.2; done; }
still() { osascript -l JavaScript -e 'ObjC.import("AppKit"); $.NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion' 2>&1; }
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool false
REF=$(git -C src rev-parse --short=7 HEAD); echo "this is $REF"; sw_vers -productVersion
( sudo log stream --level debug --style compact --predicate 'process == "replayd" AND (eventMessage CONTAINS "SCAlert" OR eventMessage CONTAINS "acknowledge")' 2>/dev/null | awk '{ print substr($0, 1, 260); fflush() }' > "$OUT/replayd.log" ) &
sleep 1
drags() { defaults write com.apple.universalaccess reduceMotion -bool false; tilekeys; sleep 0.5; source $Z/b-drag.sh; }
pass_ "coming back to an app, a person who said yes 5 days ago, 40 looks since" asked-40 4 a-two
source $Z/f-pics.sh
drags; TRIES=0; VOIDS=0; set -- 3; source $Z/d-more.sh; source $Z/b-full.sh; wquit WinM WinA WinS WinL; echo "the drags:"; tally 50
pass_ "coming back to an app, a person who was asked 40 days ago" old 4 a-two
section "end"; sudo pkill -f "log stream"; sleep 1; quit; crashes; head -20 "$OUT/perch-err.log"; wc -l "$OUT/replayd.log"
