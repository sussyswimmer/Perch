# app: 0.19.0
# os: macos-26
# minutes: 30
. .github/app-test/zones/widgets/common.sh
section "clock tiles against date"
sudo systemsetup -gettimezone; date
defaults write $D weatherCity -string "Zürich"
C="dotClock:m,dotClock:w,digitalClock:c,digitalClock:m,numeralClock:c,numeralClock:c:round,timeConverter:m,timeConverter:w,date:c,date:m,monthGrid:c,monthGrid:m,daysLeft:c,daysLeft:m,daysLeft:w"
lay "$C"; away; date; bar clocks-12h; texts; cal; python3 -c "
import datetime as d; n=d.date.today(); e=d.date(n.year,12,31); print('days left in the year', (e-n).days, 'day of year', n.timetuple().tm_yday, 'iso week', n.isocalendar()[1])"
section "24 hours, week from Monday"
defaults write $D clockFormat -string twentyFour; defaults write -g AppleFirstWeekday -dict gregorian 2
lay "$C"; away; date; bar clocks-24h-monday; texts
section "time zones while it runs"
for z in Asia/Kathmandu America/St_Johns Pacific/Chatham America/Los_Angeles Pacific/Auckland; do
  sudo systemsetup -settimezone $z >/dev/null 2>&1; sleep 4; echo "--- $z"; date; bar zone-$(basename $z); texts | head -60
done
sleep 62; date; bar zone-auckland-a-minute-later
restart; sleep 2; away; date; bar zone-auckland-new-start; texts | head -40
quit; sudo systemsetup -settimezone GMT >/dev/null 2>&1; date
section "weather, daylight, focus tiles"
defaults write $D weatherUnits -string metric
lay "daylight:c,daylight:m,daylight:w,weather:c,weather:m,weather:w,weather:w:sentence,events:m,events:w,sounds:m,screenTime:m"; sleep 5; away; date; bar weather-metric; texts
curl -s "https://api.open-meteo.com/v1/forecast?latitude=47.36667&longitude=8.55&current=temperature_2m,apparent_temperature,wind_speed_10m,weather_code,is_day&daily=temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=1"; echo
defaults write $D weatherUnits -string imperial; restart; sleep 5; away; bar weather-imperial; texts | grep -i '°\|mph\|km'
defaults write $D weatherUnits -string auto; defaults write -g AppleTemperatureUnit -string Celsius; restart; sleep 5; away; bar weather-auto-celsius; texts | grep -i '°\|mph\|km'
defaults delete -g AppleTemperatureUnit
lay "pomodoro:m,pomodoro:w,focus:m,focus:w,toggles:m,toggles:w,screenTime:w,listening:m,listening:w,music:c,music:m,music:w"; sleep 2; away; bar others; texts
section "system tiles"
yes > /dev/null & Y=$!
open -a Safari https://example.com; sleep 6
lay "monitor:w,cpu:c,cpu:m,cpu:w,ram:c,ram:m,network:c,network:m,disk:c,disk:m,battery:c,battery:m,topMemory:m,topCPU:m"; away
( curl -s -o /dev/null --max-time 20 https://speed.cloudflare.com/__down?bytes=400000000 ) & 
A=$(netstat -ibn -I en0 | awk 'NR==2{print $7,$10}'); sleep 5; bar system-busy; texts > "$OUT/system-texts.txt"; B=$(netstat -ibn -I en0 | awk 'NR==2{print $7,$10}'); echo "en0 bytes before $A after $B in about 5 s"
cat "$OUT/system-texts.txt"
top -l 2 -n 8 -o cpu -stats pid,command,cpu,mem | tail -22
vm_stat; memory_pressure | tail -3; sysctl hw.memsize hw.ncpu; df -k /; df -H /; df -H /System/Volumes/Data; diskutil info / | grep -E 'Free|Total|Used'
osascript -e 'tell application "System Events" to get (free space of startup disk) as string' -e 'tell application "Finder" to get {capacity, free space} of startup disk' 2>&1
ps -axo rss=,comm= | sort -rn | head -12; ps -axo rss=,comm= | grep -i 'safari\|webcontent' 
pgrep -x Safari | while read p; do ps -o comm= -p $p; lsof -p $p 2>/dev/null | grep txt | head -2; done
sleep 4; bar system-later
kill $Y
sleep 8; bar system-quiet
section "idle cost with every kind of tile"
osascript -e 'quit app "Safari"'
idle() { local p=$(pid) a b; a=$(ps -o time= -p $p); sleep 60; b=$(ps -o time= -p $p); echo "CPU time $1: $a -> $b in 60 s"; }
idle "system tiles"
lay "dotClock:m,numeralClock:c,timeConverter:m,date:c,monthGrid:c,daysLeft:c,daylight:m,events:m,monitor:w,ram:c,network:c,disk:c,topMemory:m,topCPU:m,weather:m,pomodoro:m"; away; sleep 10; idle "sixteen kinds"
lay "date:c"; away; sleep 10; idle "one date tile"
section end
quit; crashes; head -30 "$OUT/perch-err.log"
