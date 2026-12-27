# On macOS 26, after the repairs of the second run: the menu Other Places, the minutes of the Pomodoro, the name on the Daylight tile;
# and what was still open: a sleep during a focus, dark mode without its right, the Focus button with its shortcut, old zone names.
api() { guard 15 curl -s "https://api.open-meteo.com/v1/forecast?latitude=$1&longitude=$2&current=temperature_2m&temperature_unit=fahrenheit" | python3 -c "import json,sys; print(json.load(sys.stdin)['current']['temperature_2m'])"; }
place() { R weather.place | python3 -c "
import json,sys
try: d=json.load(sys.stdin); print(d['name'], d['latitude'],d['longitude'])
except Exception: print('none')"; }
but() { grep "AXButton desc=\"$1\"" /tmp/ax.txt | grep -oE 'value="[A-Za-z]*"' | head -1 | cut -d'"' -f2; }
raw() { R pomodoro.today | python3 -c "import json,sys; d=json.load(sys.stdin); print(d['sessions'], repr(d['focusSeconds']))"; }
SET() { J pomodoro.settings "{\"focus\":$1,\"shortBreak\":1,\"longBreak\":2,\"cycle\":4,\"autoBreak\":false,\"autoFocus\":false,\"sound\":\"Chime\",\"volume\":0.3}"; }

section "Other Places"
defaults delete $D weatherCity 2>/dev/null; defaults delete $D weather.place 2>/dev/null; lay "weather:w,weather:m,date:m"; settings Widgets >/dev/null; line_() { python3 $PZ/cardax.py near ${F#* }; }
bring City; dump; F=$(python3 $PZ/cardax.py field City); puppet click $F 3; puppet type "Canton"; sleep 4; dump; echo "'Canton': $(line_) | $(place)"
puppet click $F 3; puppet type "Springfield"; sleep 4; dump; echo "'Springfield': $(line_) | $(place)"; P1=$(place)
puppet clickon "Other Places" | cut -c1-100; sleep 0.8; shot menu-1 540 60 840 1020; puppet ax 2>/dev/null | grep AXMenuItem | grep Springfield | cut -c1-160 > /tmp/menu.txt; cat /tmp/menu.txt; echo "$(grep -c . /tmp/menu.txt) lines in the menu, $(R weather.place | python3 -c "import json,sys; print(len(json.load(sys.stdin)['choices']))") places known"
M=$(grep "Springfield, Oregon" /tmp/menu.txt | grep -oE '\[[0-9]+,[0-9]+ [0-9]+x[0-9]+\]' | head -1 | tr -d '[]' | awk -F'[, x]' '{print int($1+$3/2), int($2+$4/2)}'); echo "Oregon at $M"; [ -n "$M" ] && puppet click $M || { puppet key down down down down; puppet key return; }; sleep 4; dump; P2=$(place); echo "$P1 -> $P2 | $(line_)"
case "$(line_) $P2" in *"Springfield, Oregon"*" 44.0"*) pass "a click on its name picks Oregon: $(tv weather:w), by the service $(api ${P2#Springfield })";; *) fail "a click on Oregon gave $P2, $(line_)";; esac; puppet clickon "Other Places" >/dev/null; sleep 0.8; shot menu-2 540 60 840 1020; puppet key esc; sleep 0.5; nosettings; quit; defaults delete $D weatherCity; defaults delete $D weather.place

section "a shortcut named Perch Focus, with one action"
ed() { AXAPP=Shortcuts puppet ax 2>/dev/null > /tmp/sc.txt; }
mid() { grep -oE '\[[0-9]+,[0-9]+ [0-9]+x[0-9]+\]' | head -1 | tr -d '[]' | awk -F'[, x]' '{print int($1+$3/2), int($2+$4/2)}'; }
open -a Shortcuts; sleep 5; AXAPP=Shortcuts puppet clickon "Continue" 2>&1 | cut -c1-60; sleep 1; open "shortcuts://create-shortcut"; sleep 5; ed; T=$(grep shortcutname /tmp/sc.txt | mid); Q=$(grep AXSearchField /tmp/sc.txt | head -1 | mid); echo "title at $T, search at $Q"
[ -n "$T" ] && { puppet click $T 2; sleep 0.5; puppet key cmd+a; puppet type "Perch Focus"; puppet key return; sleep 1; }; [ -n "$Q" ] && { puppet click $Q; puppet type "Wait"; sleep 2; }; ed; A1=$(grep -E 'AXStaticText (value=)?"Wait"' /tmp/sc.txt | mid); grep -i '"Wait' /tmp/sc.txt | head -5 | cut -c1-160; echo "action at $A1"; [ -n "$A1" ] && puppet click $A1 2; sleep 1.5; shot sc-made; puppet key cmd+w; sleep 2; pkill -x Shortcuts; echo "shortcuts: $(guard 10 shortcuts list | tr '\n' ',')"; guard 20 shortcuts run "Perch Focus"; echo "status $?"

section "the Focus button with its shortcut"
lay "toggles:w,date:m"; if guard 20 shortcuts run "Perch Focus" 2>/dev/null; then for want in On Off On; do puppet clickon "Focus" --exact --role AXButton >/dev/null; sleep 6; dump; [ "$(but Focus)" = $want ] && pass "with its shortcut the button is $want 6 s after the click" || fail "with its shortcut the button is $(but Focus), wanted $want"; [ $want = On ] && shot focus-on 560 0 800 90; done; bar focus-bar; restart; nosettings; dump; [ "$(but Focus)" = On ] && pass "still On after a restart" || fail "after a restart $(but Focus)"; puppet clickon "Focus" --exact --role AXButton >/dev/null; sleep 4; else note "no shortcut that runs could be made"; fi

section "the tile of Daylight"
span() { printf '{"on":true,"start":{"hour":%d,"minute":%d},"end":{"hour":%d,"minute":%d}}' $((10#${1%:*})) $((10#${1#*:})) $((10#${2%:*})) $((10#${2#*:})); }
rng() { printf '{"id":"%s","name":"%s","enabled":true,"sameEveryDay":true,"everyDay":%s,"perDay":{},"shortcutAtEnd":""}' "$1" "$2" "$(span "$3" "$4")"; }
ranges() { J daylight.settings "{\"enabled\":$1,\"remaining\":true,\"menuBar\":false,\"noticeAtEnd\":true,\"ranges\":[$2]}"; }
day() { quit; ranges "$2" "$3"; lay "daylight:m,daylight:w,daylight:c,date:m"; away; dump; echo "$1: $(tv daylight:m) || $(tv daylight:w)"; bar "daylight-$1"; }
day later true "$(rng a "Evening walk" 22:00 23:00)"; day over true "$(rng a "Morning" 01:00 02:00)"; day now true "$(rng a "Deep work" "$(m -30)" "$(m 45)"),$(rng b "Evening walk" 22:00 23:00)"; day off false "$(rng a "Evening walk" 22:00 23:00)"; quit; defaults delete $D daylight.settings

section "a whole focus with Perch open"
SET 1; defaults delete $D pomodoro.today 2>/dev/null; lay "toggles:w,pomodoro:w,date:m"; press "Start the timer"; P0=$(date +%s)
while [ $(( $(date +%s) - P0 )) -lt 63 ]; do sleep 0.5; done; dump; echo "after 63 s: $(tv pomodoro:w) | saved: $(raw)"; case "$(tv pomodoro:w)" in *"Sessions 1"*"Focus 0:01"*) pass "one session, one minute";; *) fail "one session of a minute reads $(tv pomodoro:w)";; esac; bar pomodoro-1
puppet clickon "Pomodoro settings" >/dev/null; sleep 1; shot pomodoro-pop 560 560 900 520; dump; grep -oE 'value="Sessions: [^"]*"' /tmp/ax.txt | head -1; puppet key esc; sleep 0.5
quit; defaults delete $D pomodoro.today; defaults delete $D pomodoro.settings

section "the time converter in other places of the world"
for z in Pacific/Auckland Pacific/Pago_Pago Pacific/Kiritimati; do zone_ $z; lay "timeConverter:m,timeConverter:w,timeConverter:c,date:m"; away; bar "converter-${z#*/}"; done; zone_ GMT

section "zones with an old name, no city typed"
ls -l /etc/localtime | sed 's/.*-> //'; for z in America/Fort_Wayne Asia/Dacca America/Coral_Harbour Australia/Currie Europe/Tiraspol America/Araguaina; do quit; [ -e /var/db/timezone/zoneinfo/$z ] || echo "no $z on this Mac"; sudo ln -sf /var/db/timezone/zoneinfo/$z /etc/localtime; lay "weather:w,digitalClock:m"; sleep 3; dump; echo "$z: $(tv weather:w | cut -c1-60) | $(tv digitalClock:m) | $(TZ=$z date '+%-I:%M %p')"; done; zone_ GMT; sleep 1; ls -l /etc/localtime | sed 's/.*-> //'
