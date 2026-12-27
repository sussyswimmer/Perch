# Temporary: shared by the parts of this zone.
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8
PZ=.github/app-test/zones/proof-cards
swiftc -O $PZ/cards.swift -o bin/cards 2>&1 | grep -A4 error:; swiftc -O $PZ/notif.swift -o bin/notif 2>&1 | grep -A4 error:
W=1920; H=1080; ICON=52; OS=$(sw_vers -productVersion | cut -d. -f1); LOG=/tmp/b.txt; : > $LOG
defaults write $D film.lookMigrated -bool true; defaults write $D soft.lookMigrated -bool true
nosettings() { puppet windows Perch | grep -q '"Perch Settings"' || return 0; osascript -e 'tell application "System Events" to tell process "Perch" to click (first button of window "Perch Settings" whose subrole is "AXCloseButton")' >/dev/null 2>&1; sleep 0.6; }
# lay "kind:size,..." : Perch starts again with these tiles, Settings closed
lay() { quit || force; python3 $PZ/tiles.py "$1" $W $H $ICON; start; sleep 1.5; nosettings; }
pos() { grep "^$1 " /tmp/pos.txt | head -1 | cut -d' ' -f2,3; }
low() { shot "$1" 0 $((H-460)) $W 460; }
bar() { shot "$1" 0 $((H-90)) $W 90; }
away() { puppet move 960 500 4; sleep 0.9; }
dump() { puppet ax 2>/dev/null > /tmp/ax.txt; }
box() { python3 $PZ/cardax.py box "$@"; }
# tv KIND:S : the words on that tile, from the last dump
tv() { local x y w; read -r _ x y w < <(grep "^$1 " /tmp/pos.txt | head -1); box $((x-w/2)) 1000 $((x+w/2)) 1078; }
month() { dump; python3 $PZ/cardax.py month; }
hint() { dump; python3 $PZ/cardax.py hint "${1:-680}" "${2:-915}" "${3:-0}"; }
# over KIND:S [NAME] : rests on a tile until its card is open
over() { away; puppet move $(pos "$1") 6; sleep 1.2; CARD=$(puppet windows Perch | grep 'layer 21' | grep -oE '#[0-9]+' | tr -d '#' | head -1); [ -n "$CARD" ] || fail "no card over $1"; [ -z "${2:-}" ] || low "$2"; }
open_() { puppet windows Perch | grep -q 'layer 21'; }
clear_() { : > $LOG; }
got() { tr '\n' ';' < $LOG; }
# took WHAT X Y : a click on the card; the window behind must get nothing
took() { clear_; puppet click $2 $3; sleep 0.35; if [ -s $LOG ]; then fail "$1 ($2,$3): the window behind got $(got)"; else pass "$1 ($2,$3): nothing reaches the window behind"; fi; }
# through WHAT X Y : a click beside the card; the window behind must get it
through() { clear_; puppet click $2 $3; sleep 0.35; if grep -q "^click $2,$3" $LOG; then pass "$1 ($2,$3): the window behind has it"; else fail "$1 ($2,$3): the window behind got '$(got)'"; fi; }
J() { defaults write $D "$1" -data "$(printf %s "$2" | xxd -p | tr -d '\n')"; }
R() { defaults export $D /tmp/d.plist; python3 -c "
import plistlib; v=plistlib.load(open('/tmp/d.plist','rb')).get('$1'); print(v.decode() if isinstance(v,bytes) else v)"; }
cities() { R world.cities | python3 -c "import sys; print(' '.join('[' + c.split('|')[1] + ']' for c in sys.stdin.read().strip().split(',') if c.count('|') > 1))"; }
first() { cities | grep -oE '^\[[^]]*\]' | tr -d '[]'; }
press() { puppet axpress "$1" | head -1 | cut -c1-90; }
m() { date -r $(( $(date +%s) + $1 * 60 )) +%H:%M; }
# The clock: leave() notes the true time, ahead SECONDS sets it on, back_ puts it right.
MONO() { python3 -c 'import time; print(int(time.monotonic()))'; }
leave() { sudo systemsetup -setusingnetworktime off >/dev/null 2>&1; E0=$(date +%s); M0=$(MONO); }
setclock() { sudo date "$(date -r "$1" +%m%d%H%M%Y.%S)" >/dev/null; }
ahead() { setclock $(( $(date +%s) + $1 )); echo "clock now $(date '+%F %T')"; }
back_() { setclock $((E0 + $(MONO) - M0)); echo "clock right again $(date '+%F %T')"; }
zone_() { sudo systemsetup -settimezone "$1" >/dev/null 2>&1; }
dark() { osascript -e 'tell application "System Events" to tell appearance preferences to get dark mode'; }
# bring LABEL : scrolls the open Settings pane until that row is in the middle of the window
bring() { local i y; for i in $(seq 1 16); do y=$(puppet center "$1" --exact --role AXStaticText 2>/dev/null | cut -d' ' -f2); [ -n "$y" ] || { echo "no row $1"; return 1; }; if [ "$y" -gt 760 ]; then puppet scroll 1100 600 -160; elif [ "$y" -lt 330 ]; then puppet scroll 1100 600 90; else return 0; fi; sleep 0.4; done; return 1; }
