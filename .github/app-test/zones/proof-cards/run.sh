# app: 25a92782cce9fd265798a94712738dd1e5cee139
# os: macos-26 macos-15
# minutes: 25
. .github/app-test/zones/proof-cards/common.sh
sw_vers | tr '\n' ' '; echo; echo "started $(date +%T)"
. $PZ/cards.sh
if [ "$OS" = 15 ]; then . $PZ/weather.sh; . $PZ/daylight.sh
else . $PZ/pomodoro.sh; section "toggles"; lay "toggles:w,focus:m,pomodoro:w,date:m,dotClock:w"; . $PZ/toggles.sh; . $PZ/system.sh; fi
section end
alive && pass "still runs" || fail "gone"; quit; crashes; head -30 "$OUT/perch-err.log"; echo "ended $(date +%T)"
