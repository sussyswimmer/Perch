# What the first run left open: a city typed in Settings, two ends of Daylight at once, a range that ends while Perch is
# away, a phase of the Pomodoro that ends by the real clock, the memory of Safari, the dark mode button without its right,
# the Focus button with its shortcut, the time converter on another day, the globe on a second display and with a hidden dock.
api() { guard 15 curl -s "https://api.open-meteo.com/v1/forecast?latitude=$1&longitude=$2&current=temperature_2m&temperature_unit=fahrenheit" | python3 -c "import json,sys; print(json.load(sys.stdin)['current']['temperature_2m'])"; }
near() { python3 -c "
import re,sys
t=re.search(r'(-?\d+)°', sys.argv[1]); sys.exit(0 if t and abs(int(t[1]) - float(sys.argv[2])) <= 1.6 else 1)" "$1" "$2"; }
helpof() { grep -oE 'help="[^"]*"' /tmp/ax.txt | grep -E ': (Clear|Partly|Mostly|Cloudy|Fog|Drizzle|Rain|Snow|Showers|Thunder|Freezing)' | head -1; }
city() { local g a; g=$(tv weather:w); a=$(api $3 $4); case "$g" in "$2 |"*) near "$g" "$a" && pass "$1: $2, about $a | $(helpof)" || fail "$1: $2 but not about $a: $g";; *) fail "$1: wanted $2 (about $a), got: $g";; esac; }
place() { R weather.place | python3 -c "
import json,sys
try: d=json.load(sys.stdin); print(d['latitude'],d['longitude'])
except Exception: print('0 0')"; }

section "a city typed in Settings"
defaults delete $D weatherCity 2>/dev/null; defaults delete $D weather.place 2>/dev/null; lay "weather:w,weather:m,date:m"; settings Widgets >/dev/null; puppet windows Perch | grep Settings
line_() { python3 $PZ/cardax.py near ${F#* }; }
typed() { bring City; dump; F=$(python3 $PZ/cardax.py field City); puppet click $F 3; puppet type "$1"; sleep 4; dump; echo "'$1' at $F: $(line_)"; [ -z "${2:-}" ] || city "typed $1" "$2" $3 $4; }
typed "Saigon" "Ho Chi Minh City" 10.82 106.63; typed "London, UK" London 51.51 -0.13; shot typed-london 540 60 840 820; typed "Paris, Texas" Paris 33.66 -95.56; typed "Hà Nội" Hanoi 21.03 105.85; typed "東京" Tokyo 35.69 139.69; typed "Xyzzyqq"; tv weather:w; typed "Springfield"; shot typed-springfield 540 60 840 820; tv weather:w; R weather.place | cut -c1-700
P1=$(place); T1=$(line_); puppet clickon "Other Places" | cut -c1-100; sleep 0.8; shot places-menu 540 60 1100 1000; puppet key down down down return; sleep 4; dump; P2=$(place); echo "$P1 -> $P2: $(line_) | $(helpof)"
[ "$P1" != "$P2" ] && [ "$T1" != "$(line_)" ] && city "another Springfield picked" Springfield $P2 || fail "picking another place changed nothing"; shot places-picked 540 60 840 820; nosettings; restart; nosettings; sleep 3; dump; [ "$(place)" = "$P2" ] && city "and after a restart" Springfield $P2 || fail "after a restart the place is $(place)"
quit; defaults delete $D weatherCity; defaults delete $D weather.place

section "Daylight: two ends passed at once"
span() { printf '{"on":true,"start":{"hour":%d,"minute":%d},"end":{"hour":%d,"minute":%d}}' $((10#${1%:*})) $((10#${1#*:})) $((10#${2%:*})) $((10#${2#*:})); }
rng() { printf '{"id":"%s","name":"%s","enabled":true,"sameEveryDay":true,"everyDay":%s,"perDay":{},"shortcutAtEnd":""}' "$1" "$2" "$(span "$3" "$4")"; }
ranges() { local IFS=,; J daylight.settings "{\"enabled\":true,\"remaining\":true,\"menuBar\":true,\"noticeAtEnd\":true,\"ranges\":[$*]}"; }
E="$OUT/ended.txt"; : > "$E"; notif listen 900000 dev.perch.Perch.daylightEnded >> "$E" & L=$!
told() { grep -c "name\"*): *$1" "$E"; }
echo "Old ends $(m 2), Late ends $(m 35), clock goes 40 minutes on"; ranges "$(rng old Old "$(m -2)" "$(m 2)")" "$(rng late Late "$(m -2)" "$(m 35)")"; lay "daylight:w,toggles:w,date:m"; leave; ahead 2400; for i in 1 2 3 4 5; do sleep 0.7; shot "ends-$i" 560 0 800 90; done; sleep 1; cat "$E"; for r in Old Late; do [ "$(told $r)" = 1 ] && pass "$r told once" || fail "$r told $(told $r) times"; done; [ "$(grep -n Old "$E" | cut -d: -f1)" -lt "$(grep -n Late "$E" | cut -d: -f1)" ] && pass "in their order" || fail "not in their order"
restart; nosettings; sleep 1; [ "$(told Old)$(told Late)" = 11 ] && pass "nothing told again after a restart" || fail "told again: $(cat "$E")"; back_; sleep 2; [ "$(told Old)$(told Late)" = 11 ] && pass "nothing told again with the clock right" || fail "told again: $(cat "$E")"
section "Daylight: a range for today that ends while Perch is away"
quit; : > "$E"; ranges "$(rng day Day 01:00 02:00)"; start; nosettings; open "perch://daylight/add?name=Nap&start=$(m 0)&end=$(m 3)"; sleep 1.5; echo "one-off: $(R daylight.oneOffs)"; quit; leave; ahead 300; start; sleep 0.5; shot nap 560 0 800 90; cat "$E"; [ "$(told Nap)" = 1 ] && pass "Nap told once" || fail "Nap told $(told Nap) times"; restart; sleep 1; [ "$(told Nap)" = 1 ] && pass "and not again" || fail "Nap told $(told Nap) times"; quit; back_; kill $L; wait $L 2>/dev/null; defaults delete $D daylight.settings; defaults delete $D daylight.oneOffs 2>/dev/null

section "a focus that ends while Perch is away, by the real clock; meanwhile a shortcut is made"
J pomodoro.settings '{"focus":1,"shortBreak":1,"longBreak":2,"cycle":4,"autoBreak":true,"autoFocus":false,"sound":"Chime","volume":0.7}'; defaults delete $D pomodoro.today 2>/dev/null
lay "toggles:w,pomodoro:w,date:m"; press "Start the timer"; P0=$(date +%s); sleep 5; quit
python3 - <<'P'
import plistlib
plistlib.dump({"WFWorkflowActions": [{"WFWorkflowActionIdentifier": "is.workflow.actions.nothing", "WFWorkflowActionParameters": {}}], "WFWorkflowClientVersion": "2302.0.4",
  "WFWorkflowMinimumClientVersion": 900, "WFWorkflowMinimumClientVersionString": "900", "WFWorkflowIcon": {"WFWorkflowIconStartColor": 4282601983, "WFWorkflowIconGlyphNumber": 59511},
  "WFWorkflowImportQuestions": [], "WFWorkflowInputContentItemClasses": [], "WFWorkflowOutputContentItemClasses": [], "WFWorkflowTypes": [], "WFWorkflowHasShortcutInputVariables": False}, open("/tmp/u.shortcut", "wb"), fmt=plistlib.FMT_BINARY)
P
guard 25 shortcuts sign --mode anyone --input /tmp/u.shortcut --output "/tmp/Perch Focus.shortcut" 2>&1 | tail -2 | cut -c1-200; ls -l /tmp/*.shortcut; [ -s "/tmp/Perch Focus.shortcut" ] && open "/tmp/Perch Focus.shortcut" || open -a Shortcuts; sleep 7; shot shortcuts-1
AXAPP=Shortcuts puppet clickon "Continue" --role AXButton 2>&1 | cut -c1-80; sleep 1; AXAPP=Shortcuts puppet clickon "Add Shortcut" 2>&1 | cut -c1-80; sleep 3; shot shortcuts-2; echo "shortcuts: $(guard 10 shortcuts list | tr '\n' ',')"; pkill -x Shortcuts
while [ $(( $(date +%s) - P0 )) -lt 72 ]; do sleep 0.5; done; start; nosettings; dump; N=$(( $(date +%s) - P0 )); G=$(tv pomodoro:w); C=$(R pomodoro.today | python3 -c "import json,sys; d=json.load(sys.stdin); print(d['sessions'], round(d['focusSeconds'],1))"); echo "$N s after the start: $G | $C"
[ "$C" = "1 60.0" ] && pass "one session and its whole minute" || fail "counts $C"; python3 -c "
import re,sys
t=re.search(r'(\d+):(\d\d)', sys.argv[1]); have=int(t[1])*60+int(t[2]); want=120-int(sys.argv[2]); print('PASS' if 'Break' in sys.argv[1] and abs(have-want)<=2 else 'FAIL', 'break has', have, 'wanted', want)" "$G" "$N"
press "Pause the timer"

section "the Focus button with its shortcut"
but() { grep "AXButton desc=\"$1\"" /tmp/ax.txt | grep -oE 'value="[A-Za-z]*"' | head -1 | cut -d'"' -f2; }
if guard 10 shortcuts list | grep -qx "Perch Focus"; then for want in On Off; do puppet clickon "Focus" --exact --role AXButton >/dev/null; sleep 6; dump; [ "$(but Focus)" = $want ] && pass "with its shortcut the button is $want after 6 s" || fail "with its shortcut the button is $(but Focus), wanted $want"; done; shot focus-kept 560 0 800 90; else note "no shortcut could be made on this Mac"; fi
section "dark mode without the right to ask System Events"
USRDB="$HOME/Library/Application Support/com.apple.TCC/TCC.db"; quit; sudo sqlite3 "$USRDB" "UPDATE access SET auth_value=0 WHERE service='kTCCServiceAppleEvents' AND client='dev.perch.Perch' AND indirect_object_identifier='com.apple.systemevents';"; sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null; sleep 1; start; nosettings
A=$(dark); puppet clickon "Dark Mode" --role AXButton >/dev/null; for i in 1 2 3 4 5 6; do sleep 0.5; dump; echo "  button $(but "Dark Mode"), Mac $(dark)"; done; B=$(dark); G=$(but "Dark Mode"); shot dark-refused; if [ "$A" = "$B" ]; then [ "$G" = Off ] && [ "$B" = false ] && pass "refused: Mac $B, button $G" || fail "refused: Mac $B, button $G"; else note "the Mac changed although the right was taken"; fi
quit; sudo sqlite3 "$USRDB" "UPDATE access SET auth_value=2 WHERE service='kTCCServiceAppleEvents' AND client='dev.perch.Perch' AND indirect_object_identifier='com.apple.systemevents';"; sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null

section "the time converter where it is another day elsewhere"
zone_ Pacific/Kiritimati; lay "timeConverter:m,timeConverter:w,date:m"; away; bar converter-kiritimati; zone_ Asia/Tokyo; sleep 3; bar converter-tokyo; zone_ GMT; sleep 3; bar converter-gmt

section "a card on a second display"
defaults write $D world.cities -string "Europe/Oslo|Oslo|59.92|10.75,Europe/London|London|51.50|-0.12,America/New_York|New York|40.75|-73.98,Asia/Tokyo|Tokyo|35.69|139.75"; T="dotClock:m,date:m,weather:m,timeConverter:m,cpu:m,ram:c,network:c,disk:c,events:m,digitalClock:c,monthGrid:c,daysLeft:c,topCPU:m"
bin/vdisplay 1440 900 > /tmp/v.txt & V=$!; sleep 4; cards place; sleep 2; puppet screens; lay "$T"; sleep 2; puppet windows Perch
two() { guard 12 screencapture -x -D2 "$OUT/9-$1.png"; echo "  $1: $(cards pin "$OUT/9-$1.png" 453 552 667 776)  names '$(hint 2360 2600 180)'"; }
puppet move 2640 400; sleep 1; puppet move 2077 855 10; sleep 1.3; two second-open; puppet move 2480 663 15; sleep 0.6; two second-named; puppet scroll 2480 663 200; sleep 0.6; two second-near; case "$(hint 2360 2600 180)" in ""|Click*) fail "second display: '$(hint 2360 2600 180)'";; *) pass "second display: '$(hint 2360 2600 180)'";; esac
puppet click 2160 560; puppet click 2282 794; puppet type "lima"; sleep 0.6; puppet key return; sleep 1; [ "$(first)" = Lima ] && pass "second display, typed: $(cities)" || fail "second display, typed: $(cities)"; two second-typed; kill $V; wait $V 2>/dev/null; sleep 3
section "a card over a dock that hides"
quit; defaults write $D autohide -bool true; lay "$T"; away; sleep 2; low hidden; X=$(pos dotClock:m | cut -d' ' -f1); puppet move $X 1079 10; sleep 1.2; puppet move $X 1035 4; sleep 1.5; puppet move 798 843 15; sleep 0.5; puppet scroll 798 843 200; sleep 5; low hidden-card; case "$(hint)" in ""|Click*) fail "hidden dock: '$(hint)'";; *) pass "hidden dock: '$(hint)' after 5 s on the globe";; esac; away; sleep 2; low hidden-again; quit; defaults delete $D autohide

section "memory of Safari with its pages"
lay "topMemory:m,date:m"; for u in https://www.apple.com https://en.wikipedia.org/wiki/Clock https://www.bbc.com https://github.com/apple/swift https://www.nasa.gov; do open -a Safari $u; sleep 4; done
cat > /tmp/hog.command <<'P'
perl -e '$x = "a" x 1200000000; sleep 60'
P
chmod +x /tmp/hog.command; open -a Terminal /tmp/hog.command; sleep 14; away
mb() { footprint -p $1 2>/dev/null | grep -oE 'Footprint: [0-9.]+ [KMG]B' | head -1 | awk '{v = $2; if ($3 == "GB") v = v * 1024; if ($3 == "KB") v = v / 1024; print v}'; }
dump; A=$(tv topMemory:m); cards works Safari | grep ' for Safari$' > /tmp/w.txt; S=0; O=0; while read -r p n _; do F=$(mb $p); F=${F:-0}; [ "$n" = Safari ] && O=$F; S=$(python3 -c "print(round($S + $F, 1))"); done < /tmp/w.txt; dump; B=$(tv topMemory:m); echo "tile before: $A"; echo "tile after: $B"; echo "footprint: Safari alone $O MB, with its $(wc -l < /tmp/w.txt) helpers $S MB; perl $(mb $(pgrep -n perl)) MB, Terminal alone $(mb $(pgrep -x Terminal)) MB"; bar memory
python3 -c "
import re,sys
t=re.search(r'Safari \| ([0-9.]+) ([MG])B', sys.argv[1]); v=float(t[1])*(1024 if t[2]=='G' else 1) if t else -1; s=float(sys.argv[2]); print('PASS' if v>0 and abs(v-s)/s<0.15 else 'FAIL', 'Safari on the tile', v, 'MB, by footprint', s, 'MB')
t=re.search(r'Terminal \| ([0-9.]+) ([MG])B', sys.argv[1]); print('PASS' if t and t[2]=='M' and float(t[1])<400 else 'FAIL', 'Terminal is not blamed for the work in it:', t and t[0])" "$B" "$S"; pkill perl; pkill -x Terminal; pkill -x Safari
section "cost at rest"
lay "dotClock:m,numeralClock:c,timeConverter:m,date:c,monthGrid:c,daysLeft:c,daylight:m,events:m,monitor:w,ram:c,network:c,disk:c,topMemory:m,topCPU:m,weather:m,pomodoro:m"; away; sleep 15; A=$(ps -o time= -p $(pid)); sleep 60; echo "sixteen kinds: $A -> $(ps -o time= -p $(pid)) in 60 s"
