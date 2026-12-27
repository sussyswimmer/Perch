# Disk and memory figures, the time of Keep Awake, what Perch costs at rest.
section "disk"
lay "disk:m,disk:c,topMemory:m,topCPU:m,ram:m,cpu:m,toggles:w"; away; sleep 6; dump; echo "tiles: $(tv disk:m) || $(tv disk:c)"; over disk:m disk-card; dump; echo "card: $(box 200 660 1700 1000 | tr '|' '\n' | grep -A2 -i disk | tr '\n' '|')"
guard 20 osascript -e 'tell application "Finder" to get {capacity, free space} of startup disk' 2>&1; diskutil info / | grep -E 'Container (Total|Free)'; df -H /System/Volumes/Data | tail -1; bar disk
section "memory and processor of Safari with its pages"
for u in https://www.apple.com https://en.wikipedia.org/wiki/Clock https://www.bbc.com https://github.com/apple/swift; do open -a Safari $u; sleep 4; done
cat > /tmp/hog.command <<'P'
perl -e '$x = "a" x 1200000000; sleep 45'
P
chmod +x /tmp/hog.command; open -a Terminal /tmp/hog.command; sleep 12; away; dump; echo "tile: $(tv topMemory:m)"; bar memory; cards works Safari > /tmp/w.txt; cat /tmp/w.txt; T0=0; while read -r p _; do F=$(footprint -p $p 2>/dev/null | grep -m1 -oE 'Footprint: [0-9.]+ [KMG]B' | awk '{print $3=="GB" ? $2*1024 : $3=="KB" ? $2/1024 : $2}'); echo "   $p $F MB"; T0=$(python3 -c "print($T0 + ${F:-0})"); done < /tmp/w.txt; dump; echo "Safari and its pages: $T0 MB by footprint; tile $(tv topMemory:m)"
ps -axo rss=,comm= | sort -rn | head -6
echo '<script>function f(){let t=Date.now();while(Date.now()-t<200);setTimeout(f,0)}f()</script>busy' > /tmp/busy.html; open -a Safari /tmp/busy.html; sleep 9; away; dump; echo "busy page: tile $(tv topCPU:m)"; top -l 2 -n 5 -o cpu -stats pid,command,cpu | tail -5; bar busy; pkill -x Terminal; pkill perl; osascript -e 'quit app "Safari"' >/dev/null 2>&1 || pkill -x Safari
section "keep awake"
held() { pmset -g assertions | grep -c "Perch keeps the Mac awake"; }
puppet clickon "Keep Awake" --role AXButton | cut -c1-90; sleep 0.7; shot awake-menu 560 700 900 380; puppet key down return; sleep 1; pmset -g assertions | grep "Perch keeps" | head -2; [ "$(held)" -gt 0 ] && pass "held after the choice" || fail "not held"
leave; ahead 1740; sleep 3; [ "$(held)" -gt 0 ] && pass "still held after 29 minutes" || fail "gone after 29 minutes"; ahead 90; sleep 4; [ "$(held)" = 0 ] && pass "gone after 30.5 minutes" || fail "still held after 30.5 minutes"; back_
section "cost at rest"
lay "dotClock:m,numeralClock:c,timeConverter:m,date:c,monthGrid:c,daysLeft:c,daylight:m,events:m,monitor:w,ram:c,network:c,disk:c,topMemory:m,topCPU:m,weather:m,pomodoro:m"; away; sleep 12; A=$(ps -o time= -p $(pid)); sleep 40; echo "sixteen kinds: $A -> $(ps -o time= -p $(pid)) in 40 s"
