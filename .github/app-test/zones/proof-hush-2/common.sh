# Temporary: shared by the parts of this zone.
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 OUT Z
osascript() { guard 15 /usr/bin/osascript "$@"; }
OSV=$(sw_vers -productVersion)
upto() { local e=$(( SECONDS + $1 )); shift; while :; do "$@" >/dev/null 2>&1 && return 0; [ $SECONDS -lt $e ] || return 1; sleep 0.1; done; }
closewin() { local i; for i in 1 2 3; do nt closeall >/dev/null 2>&1; sleep 0.4; puppet windows Perch | grep -q '"Perch Settings"' || return 0; done; }
# icons_new: macOS forgets every picture of an icon it has made, as on a Mac that never showed them
icons_new() {
  sudo rm -rf /Library/Caches/com.apple.iconservices.store
  sudo find /private/var/folders -maxdepth 6 -type d -name 'com.apple.iconservices*' -prune -exec rm -rf {} + 2>/dev/null
  sudo killall iconservicesagent iconservicesd 2>/dev/null; sleep 2.5
}
# open_: opens Perch as at login and comes back the moment it runs
open_() {
  defaults write $D didFirstRun -bool true; enter & local i; for i in $(seq 1 200); do alive && return 0; sleep 0.05; done; fail "Perch did not start"; return 1
}
end_() { quit || force; }
seconds() { awk -F: '{ t = 0; for (i = 1; i <= NF; i++) t = t * 60 + $i; print t }'; }
spent() { local p="$1"; [ -n "$p" ] && ps -o time= -p $p 2>/dev/null | tr -d ' ' | seconds | awk '{s += $1} END {printf "%.2f", s}'; }
# makers: the seconds the two services that make the pictures have worked
makers() { spent "$(pgrep -d, 'iconservices(agent|d)')"; }
# weigh NAME: what Perch takes now
weigh() { local p; p=$(pid); echo "WEIGH $1: Perch has worked $(spent "$p") s, holds $(sudo vmmap --summary "$p" 2>/dev/null | awk '/^Physical footprint:/ {print $3}') ($(ps -o rss= -p "$p" | awk '{print int($1/1024)}') MB in memory); the makers of icons have worked $(makers) s"; }
# work SECONDS: how much the makers of icons work in each second from now, to see when the drawing ahead is over
work() { local i a b l=""; a=$(makers); for i in $(seq 1 "$1"); do sleep 1; b=$(makers); l="$l $(awk -v a="${a:-0}" -v b="${b:-0}" 'BEGIN {d = b - a; if (d < 0) d = 0; printf("%.1f", d)}')"; a=$b; done; echo "WORK of the makers of icons in each second:$l"; }
