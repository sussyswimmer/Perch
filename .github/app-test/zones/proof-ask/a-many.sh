# Temporary: Perch, each thing that takes a picture of the screen alone, then several in a row.
[ "$1" = short ] || wopen WinA --more Coral "Marble:300,200,700,500" "Slate:700,420,700,480" "Pane 1:340,240,600,400" "Pane 2:380,280,600,400" "Pane 3:420,320,600,400" "Pane 4:460,360,600,400" "Pane 5:500,400,600,400"; [ "$1" = short ] || pkill -USR1 -x WinA; sleep 0.8; [ "$1" = short ] || wopen WinB "Beta:200,300,520,360"
if [ "$1" != short ]; then
count dock old 4
count tab old 4
count dock rig 4
count tab rig 4
count dock forgotten 3
count tab forgotten 3
count shot old 3
count grab old 3
count record old 2
count sound old 2
fi
if time_left; then
section "all in a row, none answered"; ready old
for k in dock tab shot grab tab dock; do use $k; undo $k; echo "    questions: $(qs)"; done; watchq 3; ALL=$Q; echo "COUNT all in a row, old: $ALL"; shot all-old; feel
section "one is allowed"
answer Allow; watchq 2; echo "COUNT after one Allow: $Q of $ALL"; shot all-allowed-one; for i in $(seq 1 40); do [ "$(qs)" = 0 ] && break; answer Allow || break; done; echo "COUNT after all were answered: $(qs), $i clicks"; list_ dev.perch.Perch
use dock; watchq 2; shot dock-allowed; undo dock; use tab; use shot; undo shot; watchq 1; echo "COUNT after it was allowed, new questions: $Q"
restart; shut; hand raise WinA Marble; use dock; watchq 2; shot dock-restarted; undo dock; echo "COUNT after a restart: $Q"
fi
if time_left; then
section "one is refused"; ready old; use dock; use tab; watchq 2; undo dock; B=$Q; answer Settings; sleep 2; shot refused; killall "System Settings" 2>/dev/null; sleep 0.5; echo "COUNT after a refusal: $(qs) of $B"; list_ dev.perch.Perch
for i in 1 2; do use dock; undo dock; done; use tab; use dock; watchq 2; shot refused-then; undo dock; says; echo "COUNT after a refusal and three more uses: $Q"
fi
clearq; wquit WinA WinB; quit
