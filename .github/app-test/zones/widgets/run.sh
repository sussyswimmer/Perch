# app: 0.19.0
# os: macos-26
# minutes: 40
. .github/app-test/zones/widgets/common.sh
J() { defaults write $D "$1" -data "$(printf %s "$2" | xxd -p | tr -d '\n')"; }
R() { defaults read $D "$1" 2>/dev/null | sed -n 's/.*bytes = 0x\([0-9a-f ]*\).*/\1/p' | xxd -r -p; defaults export $D - | python3 -c "
import plistlib,sys; v=plistlib.load(sys.stdin.buffer).get('$1'); print('$1 =', v.decode() if isinstance(v,bytes) else v)"; }
m() { date -v+$1M +%H:%M; }
vis() { osascript -e "tell application \"System Events\" to get visible of process \"$1\"" 2>&1; }
span() { printf '{"on":true,"start":{"hour":%d,"minute":%d},"end":{"hour":%d,"minute":%d}}' $((10#${1%:*})) $((10#${1#*:})) $((10#${2%:*})) $((10#${2#*:})); }
rng() { printf '{"id":"%s","name":"%s","enabled":true,"sameEveryDay":true,"everyDay":%s,"perDay":{},"shortcutAtEnd":""}' "$1" "$2" "$(span "$3" "$4")"; }
/tmp/notif listen 2400 dev.perch.Perch.daylightEnded > "$OUT/ended.txt" & L=$!
T="pomodoro:w,pomodoro:m,daylight:w,daylight:m,daylight:c,focus:m,focus:w,date:m"
section "daylight ranges that overlap, and a pomodoro cycle"
J pomodoro.settings '{"focus":1,"shortBreak":1,"longBreak":2,"cycle":2,"autoBreak":true,"autoFocus":true,"sound":"Chime","volume":0.7}'
S=$(date +%S); [ $((10#$S)) -gt 40 ] && sleep 21
A1=$(m 1); A2=$(m 3); B1=$(m 2); B2=$(m 5); echo "now $(date +%T): Alpha $A1 to $A2, Beta $B1 to $B2"
J daylight.settings "{\"enabled\":true,\"remaining\":true,\"menuBar\":true,\"noticeAtEnd\":true,\"ranges\":[$(rng alpha Alpha $A1 $A2),$(rng beta Beta $B1 $B2)]}"
lay "$T"; away; bar day-before; texts; R pomodoro.today
puppet axpress "Start" | head -1 || puppet clickon "Start"; date +%T; sleep 3; bar pomodoro-started; texts | head -20
sleep 15; puppet axpress "Pause" | head -1; date +%T; sleep 1; texts | head -12; sleep 8; texts | head -12; R pomodoro.today; puppet axpress "Start" | head -1; date +%T
for i in $(seq 1 17); do sleep 18; echo "$(date +%T) $(texts | grep -oE '(value|desc)="[^"]*"' | tr '\n' ' ' | cut -c1-420)"; cat "$SUP/daylight.json"; echo; done
R pomodoro.today; cat "$OUT/ended.txt"; shot after-cycle
section "quit and kill in the middle"
puppet axpress "Reset" | head -1; puppet find Skip; puppet axpress "Start" | head -1; sleep 40; texts | head -10; quit; R pomodoro.today; start; sleep 2; bar pomodoro-after-quit; texts | head -10
puppet axpress "Start" | head -1; sleep 20; force; start; sleep 2; texts | head -10; R pomodoro.today; cat "$SUP/daylight.json"; echo
section "a range inside another while the screen is locked"
S=$(date +%S); [ $((10#$S)) -gt 30 ] && sleep 31
C1=$(m 0); C2=$(m 6); N1=$(m 1); N2=$(m 2); echo "now $(date +%T): Outer $C1 to $C2, Inner $N1 to $N2"
quit; J daylight.settings "{\"enabled\":true,\"remaining\":true,\"menuBar\":true,\"noticeAtEnd\":true,\"ranges\":[$(rng outer Outer $C1 $C2),$(rng inner Inner $N1 $N2)]}"; start; sleep 1
/tmp/notif post com.apple.screenIsLocked; echo "locked $(date +%T)"; sleep 135; cat "$SUP/daylight.json"; echo; /tmp/notif post com.apple.screenIsUnlocked; echo "unlocked $(date +%T)"; sleep 3; cat "$OUT/ended.txt"; cat "$SUP/daylight.json"; echo
section "links"
quit; defaults delete $D daylight.settings; defaults delete $D daylight.oneOffs 2>/dev/null; start; sleep 1
link() { open "$1"; sleep 1.6; echo "--- $1"; [ -n "${2:-}" ] && shot "$2" 560 0 800 260; }
link "perch://daylight/set?range=Day&start=09:00&end=17:30&days=mon,tue,wed" link-set; R daylight.settings
link "perch://daylight/off?range=day"; R daylight.settings | cut -c1-200; link "perch://daylight/on?range=DAY"; R daylight.settings | cut -c1-200
link "perch://daylight/on?range=Nobody" link-nobody; link "perch://daylight/set?range=Day&start=25:00&end=17:00" link-bad-time; link "perch://daylight/set?range=Day&start=09:00&end=17:00&days=foo" link-bad-days
link "perch://daylight/frobnicate" link-unknown; link "perch://daylight" link-bare; link "perch://daylight/add?name=Nap&start=$(m 1)&end=$(m 2)"; R daylight.oneOffs; bar link-added
link "perch://daylight/add?name=$(python3 -c 'print("A"*5000)')&start=00:00&end=23:59"; link "perch://daylight/add?name=%00%0A%F0%9F%98%80%22%7B&start=00:00&end=00:00"; for i in $(seq 1 30); do open "perch://daylight/add?name=N$i&start=00:00&end=23:59"; done; sleep 3; R daylight.oneOffs | head -c 3000; echo; defaults export $D - | python3 -c "
import plistlib,sys,json; v=plistlib.load(sys.stdin.buffer).get('daylight.oneOffs'); print('one-offs', len(json.loads(v)))"
bar link-piled; cat "$SUP/daylight.json"; echo; alive && pass "alive after links" || fail "gone after links"
"$P" --daylight-check | tail -15
quit; defaults delete $D daylight.oneOffs; defaults delete $D daylight.settings
section "a focus session"
defaults write $D focus.minutes -int 3; defaults write $D focus.apps -array com.apple.TextEdit com.apple.calculator
open -a TextEdit /etc/hosts; sleep 2; open -a Safari https://example.com; sleep 4; open -a Finder; sleep 1
lay "$T"; away; puppet find focus; puppet axpress "Turn on focus" | head -1; date +%T; sleep 1.5; bar focus-on; texts | grep -i 'focus\|lock\|:'; echo "TextEdit in the background, visible: $(vis TextEdit)"; shot focus-start
puppet axpress "Focus is on"; sleep 0.5; texts | grep -i 'focus'; puppet rclick $(pos focus:m); sleep 0.8; shot focus-menu; puppet key escape
open -a TextEdit; sleep 1.5; shot focus-textedit; echo "TextEdit visible: $(vis TextEdit), front: $(puppet front)"
open -a Calculator; sleep 3; echo "Calculator started cold, visible: $(vis Calculator), front: $(puppet front)"; shot focus-calculator
for u in https://www.dropbox.com https://www.netflix.com https://www.fedex.com https://x.com https://www.youtube.com https://example.com; do open -a Safari "$u"; sleep 7; echo "$u -> $(guard 5 osascript -e 'tell application "Safari" to get URL of current tab of front window' 2>&1) Safari visible: $(vis Safari) front: $(puppet front)"; shot "site-$(echo $u | sed 's/[^a-z]/-/g')" 560 0 800 400; done
echo "pomodoro while focus is on:"; puppet axpress "Start" | head -1; sleep 1; texts | head -8
date +%T; sleep 100; date +%T; bar focus-over; texts | grep -i focus; open -a TextEdit; sleep 2; echo "after the session TextEdit visible: $(vis TextEdit)"; open -a Calculator; sleep 1; echo "Calculator: $(vis Calculator)"
echo "kill in the middle"; puppet axpress "Turn on focus" | head -1; sleep 2; texts | grep -i focus | head -4; force; open -a TextEdit; sleep 1; echo "after a kill: $(vis TextEdit)"; start; texts | grep -i focus | head -4; open -a Finder; sleep 1; open -a TextEdit; sleep 1; echo "after a new start: $(vis TextEdit)"
echo "focus while a pomodoro runs"; puppet axpress "Start" | head -1; sleep 1; puppet axpress "Turn on focus" | head -1; sleep 1; bar focus-refused; texts | grep -i 'focus\|timer'; puppet axpress "Pause" | head -1; sleep 1; bar focus-refused-later; texts | grep -i 'timer run'
section "toggles"
lay "toggles:w,toggles:m,sounds:m"; osascript -e 'tell application "System Events" to tell appearance preferences to get dark mode'; away; bar toggles0; texts; osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to not dark mode'; sleep 3; bar toggles-after-change; texts | grep -i dark; puppet clickon "Dark" ; sleep 2; bar toggles-pressed; osascript -e 'tell application "System Events" to tell appearance preferences to get dark mode'
puppet clickon "Play " ; sleep 2; bar sound-on; texts | grep -i 'pause\|play\|sound'; echo "CPU with the background sound"; cpu; 
section "weather names"
for q in "Xyzzyqq" "Hà Nội" "London, UK" "Saigon" "東京" ""; do quit; defaults delete $D weather.place 2>/dev/null; defaults write $D weatherCity -string "$q"; python3 $Z/tiles.py "weather:w,weather:m,weather:c" $W $H $ICON; start; sleep 4; bar "weather-$(printf %s "$q" | tr -dc 'A-Za-z')"; echo "city '$q'"; texts | head -8; R weather.place; done
echo "no network"; quit; defaults write $D weatherCity -string "Lisbon"; defaults delete $D weather.place 2>/dev/null; echo "127.0.0.1 api.open-meteo.com geocoding-api.open-meteo.com" | sudo tee -a /etc/hosts >/dev/null; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder; start; sleep 5; away; bar weather-offline; texts | head -8; hover weather:w weather-offline-card; sudo sed -i '' '/open-meteo/d' /etc/hosts; sudo dscacheutil -flushcache; sleep 75; bar weather-back; texts | head -8
section "the city when none is typed"
sudo systemsetup -listtimezones | grep -E 'Calcutta|Kolkata|Kiev|Kyiv|Saigon|Ho_Chi|St_Johns|Rangoon|Yangon|Katmandu|Kathmandu' | tr '\n' ' '; echo
python3 $Z/tiles.py "weather:w,weather:m,date:m" $W $H $ICON; defaults delete $D weatherCity; defaults delete $D weather.place 2>/dev/null
for z in Asia/Kolkata Asia/Calcutta Europe/Kiev Europe/Kyiv Asia/Ho_Chi_Minh America/St_Johns Europe/Lisbon GMT; do quit; sudo systemsetup -settimezone $z 2>&1 | head -2; ls -l /etc/localtime | sed 's/.*-> //'; start; sleep 4; echo "zone $z: $(texts | grep -oE 'value="[^"]*"' | head -4 | tr '\n' ' ')"; R weather.place; bar "city-$(basename $z)"; done
section end
kill $L; cat "$OUT/ended.txt"; alive && pass "still runs" || fail "gone"; quit; crashes; head -30 "$OUT/perch-err.log"
