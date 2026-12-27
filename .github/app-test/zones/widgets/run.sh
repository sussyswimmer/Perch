# app: 0.19.0
# os: macos-26
# minutes: 25
. .github/app-test/zones/widgets/common.sh
J() { defaults write $D "$1" -data "$(printf %s "$2" | xxd -p | tr -d '\n')"; }
own() { texts | awk '/Search settings/{exit} {print}' | cut -c1-120; }
C="date:m,date:c,monthGrid:m,daysLeft:w,daysLeft:m,events:w,daylight:m,pomodoro:w,dotClock:m,digitalClock:m"
day() { TZ=$1 date +%F; }
section "travel to another date"
sudo systemsetup -settimezone Pacific/Pago_Pago >/dev/null 2>&1; J pomodoro.today "{\"day\":\"$(day Pacific/Pago_Pago)\",\"sessions\":3,\"focusSeconds\":4500}"
lay "$C"; away; date; bar pago; own
sudo systemsetup -settimezone Pacific/Kiritimati >/dev/null 2>&1; sleep 10; date; bar kiritimati-10s; own
sleep 65; date; bar kiritimati-75s; own
hover date:m kiritimati-card; texts | head -5; away
restart; date; bar kiritimati-new-start; own
quit; sudo systemsetup -settimezone GMT >/dev/null 2>&1
section "week from Monday"
defaults write -g AppleFirstWeekday -dict gregorian -int 2; defaults read -g AppleFirstWeekday; printf 'import Foundation\nlet c = Calendar.current; print("first weekday", c.firstWeekday, "min days", c.minimumDaysInFirstWeek, "week", c.component(.weekOfYear, from: Date()))' > /tmp/w.swift; swift /tmp/w.swift
lay "$C"; away; bar monday; own | head -12; hover date:m monday-card; texts | sed -n 1,20p; defaults delete -g AppleFirstWeekday
section "network at a known rate"
lay "network:m,network:c,monitor:w,topMemory:m,topCPU:m,disk:m,disk:c,ram:m"; away
( for i in 1 2 3 4 5 6; do curl -sL --limit-rate 3M -o /dev/null https://nodejs.org/dist/v22.12.0/node-v22.12.0.tar.gz; done ) & N=$!
sleep 5; for i in 1 2 3 4; do A=$(netstat -ibn -I en0 | awk 'NR==2{print $7}'); sleep 4; B=$(netstat -ibn -I en0 | awk 'NR==2{print $7}'); echo "netstat $(( (B-A)/4 )) bytes a second, tile: $(own | grep 'B/s' | tr '\n' ' ' | cut -c1-160)"; done; bar network; hover network:m network-card; texts | grep -i 'load\|minute'; kill $N; pkill -P $N curl
section "memory of Safari and its pages"
for u in https://www.apple.com https://en.wikipedia.org/wiki/Clock https://www.bbc.com https://github.com/apple/swift; do open -a Safari $u; sleep 4; done; sleep 6; away; bar safari-memory; own | grep -A1 -i 'safari'
for p in $(pgrep -x Safari) $(pgrep -f com.apple.WebKit.WebContent) $(pgrep -f com.apple.WebKit.GPU); do footprint -p $p 2>/dev/null | grep -E 'Footprint:' | head -1; done
osascript -e 'tell application "Finder" to get {capacity, free space} of startup disk'; quit
section "one midnight, watched for two minutes"
sudo systemsetup -setusingnetworktime off >/dev/null 2>&1; MONO() { python3 -c 'import time; print(int(time.monotonic()))'; }; E0=$(date +%s); M0=$(MONO)
J daylight.settings '{"enabled":true,"ranges":[{"id":"late","name":"Late","enabled":true,"sameEveryDay":true,"everyDay":{"on":true,"start":{"hour":22,"minute":0},"end":{"hour":23,"minute":0}},"perDay":{},"shortcutAtEnd":""}]}'
sudo date 043023592027.15 >/dev/null; J pomodoro.today '{"day":"2027-04-30","sessions":3,"focusSeconds":4500}'; lay "$C"; away; date; bar april-before; own | tail -14
while [ "$(date +%H)" = 23 ]; do sleep 1; done; for s in 5 40 80; do sleep $s; date; bar april-after-$s; own | grep -i 'range\|Sessions\|Focus 1\|Starts\|MAY\|value="1"'; done
restart; date; bar april-new-start; own | grep -i 'range\|Late\|Sessions\|Focus '
quit; sudo date $(date -r $((E0 + $(MONO) - M0)) +%m%d%H%M%Y.%S) >/dev/null; sudo systemsetup -setusingnetworktime on >/dev/null 2>&1; date; defaults delete $D daylight.settings
section end
crashes; head -30 "$OUT/perch-err.log"
