# app: 0.19.0
# os: macos-26
# minutes: 35
. .github/app-test/zones/widgets/common.sh
J() { defaults write $D "$1" -data "$(printf %s "$2" | xxd -p | tr -d '\n')"; }
R() { defaults export $D /tmp/d.plist; python3 -c "
import plistlib; v=plistlib.load(open('/tmp/d.plist','rb')).get('$1'); print('$1 =', v.decode() if isinstance(v,bytes) else v)"; }
own() { texts | awk '/Search settings/{exit} {print}' | cut -c1-120; }
pom() { own | awk '/Pomodoro settings/{n++} n<2' | grep -oE '(value|desc)="[^"]*"' | head -9 | tr '\n' ' '; echo; }
press() { puppet axpress "$1" | head -1 | cut -c1-90; }
day() { date +%F; }
section "a pomodoro cycle of one minute"
J pomodoro.settings '{"focus":1,"shortBreak":1,"longBreak":2,"cycle":2,"autoBreak":true,"autoFocus":true,"sound":"Chime","volume":0.7}'; defaults delete $D pomodoro.today 2>/dev/null
lay "pomodoro:w,pomodoro:m,focus:m,sounds:m,toggles:w,toggles:m,weather:w,date:m"; away; pom; press "Start the timer"; date +%T; sleep 20; pom; press "Pause the timer"; date +%T; sleep 1; pom; sleep 10; echo "ten seconds later"; pom; R pomodoro.today; press "Start the timer"; date +%T
for i in $(seq 1 13); do sleep 19; echo "$(date +%T) $(pom)"; done; R pomodoro.today
section "quit, kill and skip in the middle"
press "Pomodoro settings"; sleep 0.8; shot pomodoro-menu; puppet find Skip | head -2; puppet find Reset | head -2; puppet key escape
quit; R pomodoro.today; start; sleep 2; pom; press "Start the timer"; sleep 40; pom; quit; R pomodoro.today; start; sleep 2; echo "after quitting 40 s into a focus"; pom
press "Start the timer"; sleep 30; pom; force; start; sleep 2; echo "after a kill 30 s into a focus"; pom; R pomodoro.today
section "focus tile note"
press "Start the timer"; sleep 1; press "Turn on focus"; sleep 1; own | grep -i 'timer running'; press "Pause the timer"; quit; start; press "Start the timer"; sleep 1; press "Turn on focus"; sleep 65; echo "a minute later, in the break:"; own | grep -i 'timer running'; pom; press "Pause the timer"; sleep 2; echo "timer paused:"; own | grep -i 'timer running'; press "Turn on focus"; sleep 1; echo "focus now:"; own | grep -i 'locked in\|timer running'
section "dark mode changed elsewhere"
quit; start; sleep 1; dark() { osascript -e 'tell application "System Events" to tell appearance preferences to get dark mode'; }; tog() { own | grep 'Dark Mode' | grep -oE 'value="[a-zA-Z]*"' | tr '\n' ' '; echo; }
echo "system $(dark), tiles $(tog)"; osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to not dark mode'; sleep 5; echo "changed outside: system $(dark), tiles $(tog)"; puppet clickon "Dark Mode" | cut -c1-80; sleep 2; echo "after a click: system $(dark), tiles $(tog)"; away; sleep 20; echo "later: system $(dark), tiles $(tog)"; bar dark
section "sound"
cost() { A=$(ps -o time= -p $(pid)); sleep 40; echo "$1: $A -> $(ps -o time= -p $(pid)) in 40 s"; }
away; cost "sound off"; press "Play Rain"; sleep 3; cost "sound on"; bar sound; press "Pause Rain"; sleep 3; cost "sound off again"; echo "coreaudiod $(ps -o time= -p $(pgrep coreaudiod))"
section "weather gone old"
quit; defaults write $D weatherCity -string "Lisbon"; defaults delete $D weather.place 2>/dev/null; start; sleep 5; own | grep -i weather | head -8; away; bar weather-fresh
echo "127.0.0.1 api.open-meteo.com geocoding-api.open-meteo.com" | sudo tee -a /etc/hosts >/dev/null; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder; sudo systemsetup -setusingnetworktime off >/dev/null 2>&1; E0=$(date +%s); M0=$(python3 -c 'import time; print(int(time.monotonic()))')
sudo date $(date -v+7H +%m%d%H%M%Y.%S) >/dev/null; date; sleep 130; bar weather-old; own | grep -iE 'help="(Lisbon|Weather)' | cut -c1-110; hover weather:w weather-old-card; texts | head -14 | cut -c1-110
sudo date $(date -r $((E0 + $(python3 -c 'import time; print(int(time.monotonic()))') - M0)) +%m%d%H%M%Y.%S) >/dev/null; sudo sed -i '' '/open-meteo/d' /etc/hosts; sudo systemsetup -setusingnetworktime on >/dev/null 2>&1; date
section "copied links"
rg() { printf '{"id":"%s","name":"%s","enabled":true,"sameEveryDay":true,"everyDay":{"on":true,"start":{"hour":%d,"minute":0},"end":{"hour":%d,"minute":0}},"perDay":{},"shortcutAtEnd":""}' "$1" "$2" $3 $4; }
quit; J daylight.settings "{\"enabled\":true,\"ranges\":[$(rg a 'Work & Study' 1 2),$(rg b Work 3 4)]}"; start; settings Daylight; sleep 1; echo "$(puppet axpress 'Copy turns a range off' | cut -c1-90)"; pbpaste; echo; open "$(pbpaste)"; sleep 2; shot link-copied 560 0 800 260
R daylight.settings | grep -oE '"name":"[^"]*"|"enabled":(true|false)' | tr '\n' ' '; echo
section "the focus button of the toggles"
quit; lay "toggles:m,date:m"; away; own | grep '"Focus"' | cut -c1-90; puppet clickon "Focus" --exact | cut -c1-80; sleep 4; own | grep '"Focus"' | cut -c1-90; shot toggles-focus; puppet key escape
section end
alive; crashes; head -20 "$OUT/perch-err.log"
