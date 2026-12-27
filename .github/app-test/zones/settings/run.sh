# app: 0.19.0
# os: macos-26
# minutes: 20
Z=.github/app-test/zones/settings
export OUT
swiftc -O $Z/walk.swift -o bin/walk 2>&1 | grep -A4 error:
walk() { guard "${LIMIT:-600}" bin/walk "$@"; }
dockstate() { for k in autohide autohide-delay orientation; do echo "  Dock $k: $(defaults read com.apple.dock $k 2>&1 | tail -1 | cut -c1-70)"; done; echo "  Perch: $(defaults read $D 2>/dev/null | tr -d '\n' | tr -s ' ' | cut -c1-1500)"; }
wins() { puppet windows Perch | sed 's/^/  /'; }

section "the search field, slowly"
start; settings General; W=$(puppet windows Perch | grep "Perch Settings" | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) .*/\1 \2/'); set -- $W; puppet click $(($1+500)) $(($2+20)); sleep 0.5
fld() { puppet ax $D 14 | grep AXSearchField | head -1 | sed -E 's/ help=.*//; s/ \[.*//; s/^ *//'; }
puppet key cmd+f; sleep 0.8; puppet type gap; sleep 1.2; echo "typed gap: $(fld)"; shot s-1
for i in 1 2 3; do puppet key delete; sleep 0.5; done; echo "three times backspace: $(fld)"; sleep 1; puppet type spacing; sleep 1.2; echo "typed spacing: $(fld)"; shot s-2
puppet key cmd+f; sleep 0.8; puppet type dock; sleep 1.2; echo "after cmd+f and dock: $(fld)"; shot s-3
puppet key cmd+a; sleep 0.4; puppet key delete; sleep 1; puppet type tile; sleep 1.2; echo "all, delete, tile: $(fld)"; shot s-4
puppet key cmd+f; sleep 0.5; puppet type license; sleep 1; echo "license: $(fld)"; shot s-license; puppet key return; sleep 1; shot s-license-return
section "quit after half a minute"
dk() { echo "autohide $(defaults read com.apple.dock autohide 2>/dev/null || echo -) delay $(defaults read com.apple.dock autohide-delay 2>/dev/null || echo -) edge $(defaults read com.apple.dock orientation 2>/dev/null || echo -) | saved $(defaults read $D nativeDock.saved 2>/dev/null || echo -) autohide '$(defaults read $D nativeDock.autohide 2>/dev/null || echo -)'"; }
clean() { local k; for k in autohide autohide-delay orientation; do defaults delete com.apple.dock $k 2>/dev/null; done; for k in saved autohide delay orientation foreign; do defaults delete $D nativeDock.$k 2>/dev/null; done; killall Dock; sleep 2; }
quit; sleep 4; BAD=0
for i in $(seq 1 16); do clean; B=$(dk); start >/dev/null; sleep 20.$((RANDOM % 90 + 10)); quit; A=$(dk); sleep 5; C=$(dk); echo "$i before: $B"; echo "   at once: $A"; echo "   5 s on:  $C"
  case "$C" in "autohide - delay - edge - | saved -"*) ;; *) BAD=$((BAD+1)); [ $BAD = 1 ] && { shot bad-1; start >/dev/null; sleep 6; echo "   opened again: $(dk)"; quit; sleep 5; echo "   and quit: $(dk)"; shot bad-2; };; esac; done
echo "wrong after quit: $BAD of 16"; clean
section "end"
crashes
