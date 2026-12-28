# app: 5c93aa972e371bb126dfb2c20c0f487576c703e8 675b8012cd845e096c87d3e91f86c430c264afd7
# os: macos-15 macos-26
# minutes: 20
# The Finder keys and Perch's own windows over Finder: who gets Escape, Return, Delete and Q. The version before this repair runs beside it.
Z="$PWD/.github/app-test/zones/proof-seams-2"; T0=$SECONDS; source "$Z/common.sh"; HERE=$(git -C src rev-parse HEAD); OSV=$(sw_vers -productVersion)
case "$HERE" in 675b801*) VER=before ;; *) VER=repaired ;; esac
section "ready: $VER, ${HERE:0:8}, macOS $OSV"; caffeinate -dis & CAFF=$!
quit; for k in switcher launcher.enabled launcher.guideShown shots.enabled; do defaults write $D $k -bool true; done
defaults write $D shots.folder "$HOME/Pictures/Test"; mkdir -p "$HOME/Pictures/Test"
defaults write $D shots.keys -data "$(data '{"combos":{"area":{"code":21,"mods":6400}},"cleared":[]}')"
only; build; python3 "$Z/tiles.py" "pomodoro:w,date:c,activeApps:c" 1920 1080; cat /tmp/pos.txt
FOLD="$HOME/Documents/Garden/Beds/Tulips"; mkdir -p "$FOLD"; echo tulip > "$FOLD/note.txt"; start; shut; rest
source "$Z/tries.sh"
section "end, second $((SECONDS-T0))"; kill $CAFF 2>/dev/null; quit; crashes; tail -8 "$OUT/perch-err.log"; tally 18
