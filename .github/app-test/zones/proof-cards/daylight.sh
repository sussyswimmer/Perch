# Daylight: every end is told once, also behind the lock screen and after a jump; links; what the button says meanwhile.
span() { printf '{"on":true,"start":{"hour":%d,"minute":%d},"end":{"hour":%d,"minute":%d}}' $((10#${1%:*})) $((10#${1#*:})) $((10#${2%:*})) $((10#${2#*:})); }
rng() { printf '{"id":"%s","name":"%s","enabled":true,"sameEveryDay":true,"everyDay":%s,"perDay":{},"shortcutAtEnd":""}' "$1" "$2" "$(span "$3" "$4")"; }
ranges() { local IFS=,; J daylight.settings "{\"enabled\":true,\"remaining\":true,\"menuBar\":true,\"noticeAtEnd\":true,\"ranges\":[$*]}"; }
E="$OUT/ended.txt"; notif listen 90000 dev.perch.Perch.daylightEnded >> "$E" & L=$!
told() { grep -c "name.*$1" "$E"; }
D_TILES="daylight:w,daylight:m,toggles:w,focus:m,pomodoro:w,date:m,dotClock:w"
section "ranges that end behind each other and behind the lock screen"
quit; S=$(date +%S); [ $((10#$S)) -gt 25 ] && sleep $((61-10#$S)); T0=$(date +%s)
O=$(rng outer Outer "$(m 0)" "$(m 6)"); I=$(rng inner Inner "$(m 1)" "$(m 2)"); AL=$(rng alpha Alpha "$(m 0)" "$(m 3)"); BE=$(rng beta Beta "$(m 1)" "$(m 4)"); echo "now $(date +%T), Inner ends $(m 2), Alpha $(m 3), Beta $(m 4), Outer $(m 6)"
ranges "$O" "$I" "$AL" "$BE"; lay "$D_TILES"; dump; bar day-start; notif post com.apple.screenIsLocked; echo "locked $(date +%T)"
while [ $(( $(date +%s) - T0 )) -lt 200 ]; do sleep 20; echo "$(date +%T) $(tr -d '\n' < "$SUP/daylight.json")"; done; cat "$E"
notif post com.apple.screenIsUnlocked; echo "unlocked $(date +%T)"; sleep 2
. $PZ/toggles.sh
while [ $(( $(date +%s) - T0 )) -lt 366 ]; do sleep 3; done; cat "$E"; for r in Inner Alpha Beta Outer; do [ "$(told $r)" = 1 ] && pass "$r told once" || fail "$r told $(told $r) times"; done; cat "$SUP/daylight.json"; echo
section "two ends passed at once"
quit; : > "$E"; sleep 1; ranges "$(rng old Old "$(m -1)" "$(m 2)")" "$(rng late Late "$(m -1)" "$(m 35)")"; lay "$D_TILES"; leave; ahead 2400; for i in 1 2 3; do sleep 0.7; shot "ends-$i" 560 0 800 200; done; sleep 1; cat "$E"; for r in Old Late; do [ "$(told $r)" = 1 ] && pass "$r told once" || fail "$r told $(told $r) times"; done; back_; sleep 2; [ "$(told Old)$(told Late)" = 11 ] && pass "nothing told again" || fail "told again: $(cat "$E")"
section "a range for today that ends while Perch is away"
quit; : > "$E"; ranges "$(rng day Day 01:00 02:00)"; start; nosettings; open "perch://daylight/add?name=Nap&start=$(m 0)&end=$(m 3)"; sleep 1.5; R daylight.oneOffs; quit; leave; ahead 300; start; sleep 1; cat "$E"; [ "$(told Nap)" = 1 ] && pass "Nap told once" || fail "Nap told $(told Nap) times"; shot nap 560 0 800 200; restart; sleep 1; [ "$(told Nap)" = 1 ] && pass "and not again" || fail "Nap told $(told Nap) times"; quit; back_
section "copied links"
ranges "$(rng a 'Work & Study' 01:00 02:00)" "$(rng b Work 03:00 04:00)" "$(rng c 'Café #1 + 50%' 05:00 06:00)"; start; onoff() { R daylight.settings | python3 -c "import json,sys; print(' '.join('%s=%s' % (r['name'], 'on' if r['enabled'] else 'off') for r in json.load(sys.stdin)['ranges']))"; }
settings Daylight >/dev/null; press 'Copy turns a range off'; pbpaste; echo; open "$(pbpaste)"; sleep 1.5; [ "$(onoff)" = "Work & Study=off Work=on Café #1 + 50%=on" ] && pass "$(onoff)" || fail "$(onoff)"
open "perch://daylight/off?range=Caf%C3%A9%20%231%20%2B%2050%25"; sleep 1.5; [ "$(onoff)" = "Work & Study=off Work=on Café #1 + 50%=off" ] && pass "$(onoff)" || fail "$(onoff)"; nosettings
quit; defaults delete $D daylight.settings; defaults delete $D daylight.oneOffs 2>/dev/null; kill $L; wait $L 2>/dev/null; start; nosettings
