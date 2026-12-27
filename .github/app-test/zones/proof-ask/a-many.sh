# Temporary: Perch, each thing that takes a picture of the screen alone, then several in a row.
wopen WinA --more Coral "Marble:300,200,700,500" "Slate:700,420,700,480"; pkill -USR1 -x WinA; sleep 0.8; wopen WinB "Beta:200,300,520,360"
AXAPP=com.apple.UserNotificationCenter; unset AXAPP
count dock old 4
count tab old 4
count shot old 3
count grab old 3
count record old 2
count sound old 2
count dock forgotten 4
count tab forgotten 4
section "all in a row, none answered"; ready old
for k in dock tab shot grab tab dock; do use $k; undo $k; echo "    questions: $(qs)"; done; watchq 3; ALL=$Q; echo "COUNT all in a row, old: $ALL"; shot all-old; feel
section "one is allowed"
AXAPP=com.apple.UserNotificationCenter puppet ax com.apple.UserNotificationCenter 6 2>&1 | grep -E "Button|Text" | head -8
answer Allow; watchq 2; echo "COUNT after one Allow: $Q of $ALL"; shot all-allowed-one; for i in $(seq 1 40); do [ "$(qs)" = 0 ] && break; answer Allow || break; done; echo "COUNT after all were answered: $(qs), $i clicks"; approvals
use dock; watchq 2; shot dock-allowed; undo dock; use tab; use shot; undo shot; watchq 1; echo "COUNT after it was allowed, new questions: $Q"
restart; shut; hand raise WinA Marble; use dock; watchq 2; shot dock-restarted; undo dock; echo "COUNT after a restart: $Q"
section "one is refused"; ready old; use dock; watchq 2; undo dock; B=$Q; answer Settings; sleep 2; shot refused; killall "System Settings" 2>/dev/null; sleep 0.5; echo "COUNT after a refusal: $(qs) of $B"; approvals
for i in 1 2; do use dock; undo dock; done; use tab; watchq 2; shot refused-then; says; echo "COUNT after a refusal and three more uses: $Q"
clearq; wquit WinA WinB; quit
