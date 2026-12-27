# Does everything start again when the permission comes back?
source .github/app-test/zones/windows/common.sh
sed '/^section "the permission removed while Perch runs, by command"/,$d' $Z/part-gone.sh > /tmp/gone.sh; source /tmp/gone.sh
for r in com.apple.tcc.util.admin system.preferences system.preferences.security; do sudo security authorizationdb write $r allow >/dev/null 2>&1; done
isw() { AXAPP=com.apple.systempreferences puppet find Perch_Toggle | grep -o 'value="[01]"' | head -1 | tr -dc 01; }
press() { AXAPP=com.apple.systempreferences puppet axpress Perch_Toggle >/dev/null; }
n() { hand taps Perch | grep -c ' on '; }
over() { local i s=""; for i in $(seq 1 "$1"); do s="$s $(n)"; sleep 1; done; echo "  taps, second by second:$s"; }
pane() { osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; fresh; sleep 1; open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"; sleep 6; hand raise WinA "Alpha one"; }
judge() { local w="$1" b="$2" now; now=$(n); [ "$now" = "$b" ] && pass "$w: $now of $b watchers back" || fail "$w: $now of $b watchers back"; words WinA "$w"; come; }
( notifyutil -t com.apple.tcc.access.changed > "$OUT/notice.txt" 2>&1 & )
for t in usual all; do
  if [ $t = all ]; then only $ALL; else only; fi
  section "$t: off by the switch, on again after 8 s"; pane; B=$(n); echo "  before $B, switch $(isw)"; press; over 8; echo "  switch $(isw)"; press; over 25; echo "  switch $(isw)"; judge "$t, switch off and on" $B
  section "$t: off and on by the switch at once"; pane; B=$(n); press; sleep 0.3; press; over 20; echo "  switch $(isw)"; judge "$t, off and on at once" $B
  section "$t: off for 90 s, then on"; pane; B=$(n); press; over 5; sleep 85; press; over 25; judge "$t, off for 90 s" $B
done
section "removed by command, given back in the file only"
only $ALL; osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; fresh; B=$(n); tccutil reset Accessibility dev.perch.Perch >/dev/null; over 6; giveback; over 40; echo "  a notice by hand"; notifyutil -p com.apple.tcc.access.changed; over 10
cat > /tmp/post.swift <<'S'
import Foundation
DistributedNotificationCenter.default().postNotificationName(.init("com.apple.accessibility.api"), object: nil, userInfo: nil, deliverImmediately: true); RunLoop.main.run(until: Date() + 0.5)
S
swiftc /tmp/post.swift -o /tmp/post && /tmp/post; over 15; note "$(n) of $B watchers back after file only"
open -a /Applications/Perch.app; sleep 1.5; puppet axpress "What macOS lets Perch see" >/dev/null; sleep 1; shot permissions-after
section "and after Perch starts again"; quit; start; sleep 2; note "$(n) of $B"
tail -20 "$OUT/notice.txt"; crashes
