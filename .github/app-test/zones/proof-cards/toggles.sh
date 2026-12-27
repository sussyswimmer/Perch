# The buttons of Quick Toggles, and the words on the Focus tile. The tiles are up already.
USRDB="$HOME/Library/Application Support/com.apple.TCC/TCC.db"
events() { sudo sqlite3 "$USRDB" "UPDATE access SET auth_value=$1 WHERE service='kTCCServiceAppleEvents' AND client='dev.perch.Perch' AND indirect_object_identifier='com.apple.systemevents';"; sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null; sleep 1; }
but() { grep "AXButton desc=\"$1\"" /tmp/ax.txt | grep -oE 'value="[A-Za-z]*"' | head -1 | cut -d'"' -f2; }
says() { dump; echo "$(but "Dark Mode")"; }
want() { [ "$1" = true ] && echo On || echo Off; }
agree() { local s b; s=$(want "$(dark)"); b=$(says); [ "$s" = "$b" ] && pass "$1: Mac $s, button $b" || fail "$1: Mac $s, button $b"; }
section "dark mode"
agree "at the start"; for i in 1 2; do osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to not dark mode'; sleep 1.2; agree "changed elsewhere, $i"; A=$(dark); puppet clickon "Dark Mode" --role AXButton >/dev/null; sleep 2; B=$(dark); [ "$A" != "$B" ] && pass "a click turns the Mac from $A to $B" || fail "a click leaves the Mac at $A"; agree "after the click, $i"; done; away; bar toggles-dark
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to false'; sleep 1; events 0; A=$(dark); puppet clickon "Dark Mode" --role AXButton >/dev/null; sleep 2.5; B=$(dark); [ "$A" = "$B" ] && agree "without the right to ask" || note "the Mac changed although the right was taken"; away; shot toggles-refused; events 2
section "the Focus button without a shortcut"
shortcuts run "Perch Focus" 2>&1 | head -2; shortcuts run "Perch Focus" >/dev/null 2>&1; echo "status $?"; dump; A=$(but Focus); puppet clickon "Focus" --exact --role AXButton >/dev/null; sleep 0.3; dump; echo "just after the click: $(but Focus)"; for i in 1 2 3 4 5 6 7 8; do sleep 0.5; dump; [ "$(but Focus)" = Off ] && break; done; shot focus-notice 560 0 800 260; [ "$A" = Off ] && [ "$(but Focus)" = Off ] && pass "the button is Off again" || fail "the button: $A, then $(but Focus)"; R toggles.dnd; box 560 0 1360 220
section "the words on the Focus tile"
press "Start the timer"; sleep 1; press "Turn on focus"; sleep 1; dump; case "$(tv focus:m)" in *"Timer running"*) pass "with the timer: $(tv focus:m)";; *) fail "with the timer: $(tv focus:m)";; esac; press "Pause the timer"; sleep 1; dump; case "$(tv focus:m)" in *"Timer running"*) fail "timer paused: $(tv focus:m)";; *) pass "timer paused: $(tv focus:m)";; esac
