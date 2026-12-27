# The Pomodoro over a quit, a kill, a long absence and midnight.
P_TILES="date:m,date:c,monthGrid:m,daysLeft:w,daysLeft:m,events:w,daylight:m,pomodoro:w,dotClock:m,digitalClock:m"
SET() { J pomodoro.settings "{\"focus\":$1,\"shortBreak\":1,\"longBreak\":2,\"cycle\":4,\"autoBreak\":true,\"autoFocus\":false,\"sound\":\"Chime\",\"volume\":0.7}"; }
rec() { R pomodoro.today | python3 -c "import json,sys; d=json.load(sys.stdin); print(d['sessions'], round(d['focusSeconds'],1))"; }
# left WHAT START LENGTH : the time left on the tile is what the clock says
left() { local n g; dump; n=$(date +%s); g=$(tv pomodoro:w); python3 -c "
import re,sys
t=re.search(r'(\d+):(\d\d)', sys.argv[1]); want=int(sys.argv[3])-(int(sys.argv[4])-int(sys.argv[2])); have=int(t[1])*60+int(t[2]) if t else -999
ok=abs(have-want)<=2 and 'Focus' in sys.argv[1].split('|')[0]; print(('PASS ' if ok else 'FAIL ')+sys.argv[5]+': left', have, 'wanted', want, '|', sys.argv[1]); sys.exit(0 if ok else 1)" "$g" "$2" "$3" "$n" "$1" || FAILS=$((FAILS+1)); }
near2() { python3 -c "import sys; sys.exit(0 if abs(float(sys.argv[1])-float(sys.argv[2]))<=2.5 else 1)" "$1" "$2"; }
# rings SECONDS : whether Perch makes a sound in that time
rings() { local i n=0; for i in $(seq 1 $(( $1 * 3 ))); do pmset -g assertions | grep -i 'audio' | grep -qi "perch\|coreaudiod" && n=$((n+1)); sleep 0.25; done; echo "$n of $(( $1 * 3 )) looks with sound"; }
section "a focus of 25 minutes over a quit and a kill"
quit; defaults delete $D pomodoro.today 2>/dev/null; SET 25; lay "$P_TILES"; away; dump; echo "$(tv pomodoro:w)"; press "Start the timer"; P0=$(date +%s); sleep 40; left "after 40 s" $P0 1500; bar pom-before
quit; echo "kept: $(R pomodoro.today)"; sleep 10; start; nosettings; left "after a quit" $P0 1500; bar pom-after-quit; sleep 30; left "30 s later" $P0 1500; force; start; nosettings; left "after a kill" $P0 1500; sleep 5; left "5 s later" $P0 1500
press "Pause the timer"; P1=$(date +%s); sleep 0.5; set -- $(rec); near2 $2 $((P1-P0)) && pass "focus counted once: $2 s of $((P1-P0))" || fail "focus counted $2 s of $((P1-P0))"; A=$(tv pomodoro:w); restart; nosettings; dump; echo "paused, before and after a restart: $A || $(tv pomodoro:w)"; set -- $(rec); near2 $2 $((P1-P0)) && pass "still $2 s" || fail "now $2 s"
section "phases that end while Perch is away"
quit; defaults delete $D pomodoro.today; SET 1; lay "$P_TILES"; leave; press "Start the timer"; sleep 5; quit; ahead 125; open -a /Applications/Perch.app; rings 6; dump; echo "$(tv pomodoro:w) | $(rec)"; [ "$(rec)" = "1 60.0" ] && pass "one session, 60 s" || fail "counts $(rec)"; nosettings
press "Start the timer"; sleep 5; quit; ahead 600; open -a /Applications/Perch.app; rings 6; dump; echo "$(tv pomodoro:w) | $(rec)"; [ "$(rec)" = "2 120.0" ] && pass "two sessions, 120 s" || fail "counts $(rec)"; nosettings
echo "a phase that ends while Perch runs, for comparison"; press "Start the timer"; sleep 56; rings 7; dump; echo "$(tv pomodoro:w) | $(rec)"
section "midnight, with nothing running"
quit; back_; leave; J daylight.settings '{"enabled":true,"ranges":[{"id":"late","name":"Late","enabled":true,"sameEveryDay":true,"everyDay":{"on":true,"start":{"hour":22,"minute":0},"end":{"hour":23,"minute":0}},"perDay":{},"shortcutAtEnd":""}]}'; J pomodoro.today "{\"day\":\"$(date +%F)\",\"sessions\":3,\"focusSeconds\":4500}"
sudo date "$(date +%m%d)2359$(date +%Y).30" >/dev/null; lay "$P_TILES"; away; dump; echo "$(date '+%F %T'): $(tv pomodoro:w) || $(tv daylight:m) || $(tv date:m) || $(tv date:c) || $(tv monthGrid:m) || $(tv daysLeft:m) || $(tv events:w)"; bar mid-before; while [ "$(date +%H)" = 23 ]; do sleep 0.5; done; sleep 3; dump; echo "$(date '+%F %T'): $(tv pomodoro:w) || $(tv daylight:m) || $(tv date:m) || $(tv date:c) || $(tv monthGrid:m) || $(tv daysLeft:m) || $(tv events:w)"; bar mid-after
case "$(tv pomodoro:w)" in *"Sessions 0"*) pass "Today starts at 0";; *) fail "Today: $(tv pomodoro:w)";; esac; case "$(tv daylight:m)" in *"No range"*) fail "Daylight: $(tv daylight:m)";; *) pass "Daylight: $(tv daylight:m)";; esac; for k in date:m date:c; do case "$(tv $k)" in *"$(date +%a | tr a-z A-Z)"*"$(date +%-d)"*) pass "$k is the new day";; *) fail "$k: $(tv $k)";; esac; done
back_; sleep 3; dump; case "$(tv pomodoro:w)" in *"Sessions 3"*) pass "back on the day before, its count is back";; *) fail "back on the day before: $(tv pomodoro:w)";; esac; quit; defaults delete $D daylight.settings; defaults delete $D pomodoro.today
