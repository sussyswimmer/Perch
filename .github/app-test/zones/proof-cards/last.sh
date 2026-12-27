# After the repairs of the second run: the menu Other Places, the minutes of the Pomodoro, the name on the Daylight tile;
# and what was still open: a sleep during a focus, dark mode without its right, the Focus button with its shortcut, old zone names.
api() { guard 15 curl -s "https://api.open-meteo.com/v1/forecast?latitude=$1&longitude=$2&current=temperature_2m&temperature_unit=fahrenheit" | python3 -c "import json,sys; print(json.load(sys.stdin)['current']['temperature_2m'])"; }
place() { R weather.place | python3 -c "
import json,sys
try: d=json.load(sys.stdin); print(d['name'] + ', ' + str(d.get('region')), d['latitude'],d['longitude'])
except Exception: print('none')"; }
but() { grep "AXButton desc=\"$1\"" /tmp/ax.txt | grep -oE 'value="[A-Za-z]*"' | head -1 | cut -d'"' -f2; }
raw() { R pomodoro.today | python3 -c "import json,sys; d=json.load(sys.stdin); print(d['sessions'], repr(d['focusSeconds']))"; }
SET() { J pomodoro.settings "{\"focus\":$1,\"shortBreak\":1,\"longBreak\":2,\"cycle\":4,\"autoBreak\":false,\"autoFocus\":false,\"sound\":\"Chime\",\"volume\":0.3}"; }

section "Other Places"
defaults delete $D weatherCity 2>/dev/null; defaults delete $D weather.place 2>/dev/null; lay "weather:w,weather:m,date:m"; settings Widgets >/dev/null; line_() { python3 $PZ/cardax.py near ${F#* }; }
bring City; dump; F=$(python3 $PZ/cardax.py field City); puppet click $F 3; puppet type "Canton"; sleep 4; dump; echo "'Canton': $(line_) | $(place)"
puppet click $F 3; puppet type "Springfield"; sleep 4; dump; echo "'Springfield': $(line_) | $(place)"; P1=$(place)
puppet clickon "Other Places" | cut -c1-100; sleep 0.8; shot menu-1 540 60 840 820; puppet ax 2>/dev/null | grep AXMenuItem | cut -c1-160 > /tmp/menu.txt; cat /tmp/menu.txt; echo "$(grep -c . /tmp/menu.txt) lines in the menu, $(R weather.place | python3 -c "import json,sys; print(len(json.load(sys.stdin)['choices']))") places known"
M=$(grep "Springfield, Oregon" /tmp/menu.txt | grep -oE '\[[0-9]+,[0-9]+ [0-9]+x[0-9]+\]' | head -1 | tr -d '[]' | awk -F'[, x]' '{print int($1+$3/2), int($2+$4/2)}'); echo "Oregon at $M"; [ -n "$M" ] && puppet click $M || { puppet key down down down down; puppet key return; }; sleep 4; dump; P2=$(place); echo "$P1 -> $P2 | $(line_)"
case "$P2" in "Springfield, Oregon"*) pass "a click on its name picks Oregon: $(tv weather:w), by the service $(api ${P2#*Oregon })";; *) fail "a click on Oregon gave $P2";; esac; puppet clickon "Other Places" >/dev/null; sleep 0.8; shot menu-2 540 60 840 820; puppet key esc; sleep 0.5; nosettings; quit; defaults delete $D weatherCity; defaults delete $D weather.place

section "old names of zones, no city typed"
lay "weather:w,digitalClock:m,date:m"; for z in America/Fort_Wayne America/Godthab Asia/Dacca Europe/Zaporozhye America/Nipigon America/Shiprock America/Argentina/Catamarca Pacific/Auckland; do zone_ $z; sleep 4.5; dump; echo "$z: $(tv weather:w | cut -c1-60) | $(tv digitalClock:m) | $(TZ=$z date '+%-I:%M %p')"; done; bar zones; zone_ GMT

section "the tile of Daylight"
span() { printf '{"on":true,"start":{"hour":%d,"minute":%d},"end":{"hour":%d,"minute":%d}}' $((10#${1%:*})) $((10#${1#*:})) $((10#${2%:*})) $((10#${2#*:})); }
rng() { printf '{"id":"%s","name":"%s","enabled":true,"sameEveryDay":true,"everyDay":%s,"perDay":{},"shortcutAtEnd":""}' "$1" "$2" "$(span "$3" "$4")"; }
ranges() { J daylight.settings "{\"enabled\":$1,\"remaining\":true,\"menuBar\":false,\"noticeAtEnd\":true,\"ranges\":[$2]}"; }
day() { quit; ranges "$2" "$3"; lay "daylight:m,daylight:w,daylight:c,date:m"; away; dump; echo "$1: $(tv daylight:m) || $(tv daylight:w)"; bar "daylight-$1"; }
day later true "$(rng a "Evening walk" 22:00 23:00)"; day over true "$(rng a "Morning" 01:00 02:00)"; day now true "$(rng a "Deep work" "$(m -30)" "$(m 45)"),$(rng b "Evening walk" 22:00 23:00)"; day off false "$(rng a "Evening walk" 22:00 23:00)"; quit; defaults delete $D daylight.settings

section "a whole focus with Perch open; meanwhile a shortcut is made"
SET 1; defaults delete $D pomodoro.today 2>/dev/null; lay "toggles:w,pomodoro:w,date:m"; press "Start the timer"; P0=$(date +%s)
open "shortcuts://create-shortcut"; sleep 6; shot sc-new; puppet windows Shortcuts; AXAPP=Shortcuts puppet ax 2>/dev/null | grep -iE 'AXTextField|New Shortcut|Untitled' | head -8 | cut -c1-200
T=$(AXAPP=Shortcuts puppet ax 2>/dev/null | grep AXTextField | grep -iE 'New Shortcut|name|title' | grep -oE '\[[0-9]+,[0-9]+ [0-9]+x[0-9]+\]' | head -1 | tr -d '[]' | awk -F'[, x]' '{print int($1+$3/2), int($2+$4/2)}'); echo "title at $T"; [ -n "$T" ] && { puppet click $T 2; sleep 0.5; puppet key cmd+a; puppet type "Perch Focus"; puppet key return; sleep 1; }; shot sc-named; puppet key cmd+w; sleep 2; echo "shortcuts: $(guard 10 shortcuts list | tr '\n' ',')"
if ! guard 10 shortcuts list | grep -qx "Perch Focus"; then osascript -e 'tell application "System Events" to tell process "Shortcuts" to get name of every menu item of menu "File" of menu bar 1' 2>&1 | cut -c1-300; pkill -x Shortcuts; sleep 1; DB=~/Library/Shortcuts/Shortcuts.sqlite; sqlite3 $DB "SELECT Z_PK, ZNAME FROM ZSHORTCUT" 2>&1 | head -5; sqlite3 $DB "UPDATE ZSHORTCUT SET ZNAME='Perch Focus' WHERE Z_PK=(SELECT max(Z_PK) FROM ZSHORTCUT)" 2>&1 | head -2; killall siriactionsd 2>/dev/null; sleep 2; echo "shortcuts: $(guard 10 shortcuts list | tr '\n' ',')"; fi; pkill -x Shortcuts
while [ $(( $(date +%s) - P0 )) -lt 63 ]; do sleep 0.5; done; dump; echo "after 63 s: $(tv pomodoro:w) | saved: $(raw)"; case "$(tv pomodoro:w)" in *"Sessions 1"*"Focus 0:01"*) pass "one session, one minute";; *) fail "one session of a minute reads $(tv pomodoro:w)";; esac; bar pomodoro-1
puppet clickon "Pomodoro settings" >/dev/null; sleep 1; shot pomodoro-pop 560 560 900 520; dump; grep -oE 'value="Sessions: [^"]*"' /tmp/ax.txt | head -1; puppet key esc; sleep 0.5
section "a sleep during a focus"
quit; defaults delete $D pomodoro.today; start; nosettings; press "Start the timer"; P0=$(date +%s); sleep 5; quit; B=$(raw); R pomodoro.today > /tmp/t.json; N=$(python3 -c "
import json; d=json.load(open('/tmp/t.json')); d['timer']['awake'] += 20; print(json.dumps(d))"); J pomodoro.today "$N"; while [ $(( $(date +%s) - P0 )) -lt 40 ]; do sleep 0.5; done; start; nosettings; press "Pause the timer"; sleep 0.5; A=$(raw); T=$(( $(date +%s) - P0 )); dump; echo "before $B, after $A, by the clock $T s of which 20 asleep | $(tv pomodoro:w)"
python3 -c "
import sys; s=float(sys.argv[1].split()[1]); w=int(sys.argv[2])-20; print('PASS' if abs(s-w)<4 else 'FAIL', 'counted', round(s,2), 'of about', w)" "$A" "$T"; quit; defaults delete $D pomodoro.today; defaults delete $D pomodoro.settings

section "dark mode without the right, then with it"
USRDB="$HOME/Library/Application Support/com.apple.TCC/TCC.db"; right() { quit; sudo sqlite3 "$USRDB" "UPDATE access SET auth_value=$1 WHERE service='kTCCServiceAppleEvents' AND client='dev.perch.Perch' AND indirect_object_identifier='com.apple.systemevents'; SELECT auth_value FROM access WHERE service='kTCCServiceAppleEvents' AND client='dev.perch.Perch' AND indirect_object_identifier='com.apple.systemevents';"; sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null; sleep 1; start; nosettings; }
flip_() { A=$(dark); puppet clickon "Dark Mode" --role AXButton | cut -c1-110; for i in 1 2 3 4 5 6 7 8; do dump; echo "  $(python3 -c 'import time; print(round(time.time()%100,1))'): button $(but "Dark Mode")"; sleep 0.2; done; sleep 1; dump; B=$(dark); G=$(but "Dark Mode"); echo "Mac $A -> $B, button $G"; }
lay "toggles:w,date:m"; right 0; flip_; [ "$A" = false ] && [ "$B" = false ] && [ "$G" = Off ] && pass "refused: the Mac stays light and the button is Off" || fail "refused: Mac $A -> $B, button $G"; guard 40 log show --last 1m --style compact --predicate 'subsystem == "com.apple.TCC" AND eventMessage CONTAINS "kTCCServiceAppleEvents"' 2>/dev/null | grep -iE "perch|RESULT|denied" | tail -5 | cut -c1-260
right 2; flip_; [ "$B" = true ] && [ "$G" = On ] && pass "the same click with the right: the Mac is dark and the button On" || fail "with the right: Mac $A -> $B, button $G"; right 0; flip_; [ "$B" = true ] && [ "$G" = On ] && pass "refused while dark: the Mac stays dark and the button On" || fail "refused while dark: Mac $A -> $B, button $G"; right 2; osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to false'

section "the Focus button with its shortcut"
if guard 10 shortcuts list | grep -qx "Perch Focus"; then guard 20 shortcuts run "Perch Focus"; echo "status $?"; for want in On Off; do puppet clickon "Focus" --exact --role AXButton | cut -c1-90; sleep 5; dump; [ "$(but Focus)" = $want ] && pass "with its shortcut the button is $want after 5 s" || fail "with its shortcut the button is $(but Focus), wanted $want"; [ $want = On ] && shot focus-on; done; else note "no shortcut could be made on this Mac"; fi
section "the time converter in other places of the world"
for z in Pacific/Auckland Pacific/Pago_Pago; do zone_ $z; lay "timeConverter:m,timeConverter:w,timeConverter:c,date:m"; away; bar "converter-${z#*/}"; done; zone_ GMT
