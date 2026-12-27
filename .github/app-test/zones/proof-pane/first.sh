# The first permission: Perch was never allowed, the person presses its button and then the switch of macOS.
ALL="windows.maximize windows.yellowHides windows.modifierDrag windows.unminimize windows.quitOnClose snippets.enabled keys.quitHold keys.closeHold keys.debounce mouse.invert mouse.clickFilter finder.cut finder.returnOpens finder.escUp finder.middleClick dictation.enabled swoop.enabled"
DB() { sudo sqlite3 "$SYS" "SELECT auth_value FROM access WHERE client='dev.perch.Perch' AND service='kTCCServiceAccessibility';" | tr '\n' ' '; }
n() { hand taps Perch | grep -c ' on '; }
closeset() { osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; sleep 0.8; }
page() { closeset; open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"; sleep 6; }
stored() { local i; for i in $(seq 1 16); do [ "$(DB)" = "$1" ] && return 0; sleep 0.2; done; return 1; }
W0="303 207 701 503"
# does Perch itself hear the keys: right Option and the left arrow put the window on the left half
rings() { local f; hand set WinA "Alpha one" $W0 >/dev/null; hand raise WinA "Alpha one"; sleep 0.3; [ "$(hand frame WinA "Alpha one")" = "$W0" ] || { echo "    the test window is not where it was put: $(hand frame WinA "Alpha one")"; return 2; }
  hand ring left; sleep 0.5; f=$(hand frame WinA "Alpha one"); hand ring z; echo "    after right Option and left: $f"; case "$f" in "0 "*) return 0 ;; esac; return 1; }
RIGHTS="com.apple.CoreAnalytics com.apple.DiskManagement.reserveKEK com.apple.ServiceManagement.daemons.modify com.apple.securityd com.apple.tcc.util.admin system.preferences system.preferences.security system.services.directory.configure"
answer() { local r; for r in $*; do security authorizationdb read "$r" >/dev/null 2>&1 && sudo security authorizationdb write "$r" allow >/dev/null 2>&1; done; }
answer $RIGHTS
learn() { answer $(log show --last 14s --info --debug --style compact --predicate 'process == "authd" OR subsystem == "com.apple.Authorization"' 2>/dev/null | grep -oE "(system|com\.apple)\.[A-Za-z0-9._-]+" | grep -vE "Authorization$|SecurityAgent|systempreferences$|authd|xpc" | sort -u | head -14); }
turn_on() { local p; p="$(flip press)"; T0=$(echo "$p" | sed -nE 's/^pressed ([0-9.]+) .*/\1/p'); echo "    the switch: $p"; [ "$T0" ] && stored "2 "; }
TABLE=""; TRY=0; CAME=0; COUNTED=0; ENDS=""
# newmac HOW PANE BUTTON WORDS : HOW is film, open, closed or all. WORDS are on the pane while the permission is missing
newmac() { local how="$1" v="" i WARN="" t="-" l="-" r=no w; TRY=$((TRY+1)); w="try $TRY, $how, $2"; echo; echo "- $w, $(date +%T)"
  [ $TRY = 1 ] || { quit || force; closeset; tccutil reset Accessibility $D >/dev/null; sleep 1; [ -z "$(DB)" ] || { void "$w: still stored [$(DB)]"; return; }; }
  for i in $ALL; do defaults write $D $i -bool $([ $how = all ] && echo true || echo false); done; [ $how = film ] && for i in $ALL; do defaults delete $D $i 2>/dev/null; done
  if [ $how = film ]; then start --fresh; sleep 5; shot film; puppet key esc; sleep 2; shot steps; for i in Continue Continue "Open Settings"; do puppet axpress "$i" --exact --role AXButton | cut -c1-120; sleep 1; done; else up; fi
  shows || fresh_ui; settings "$2" | cut -c1-120
  eyes found "$4" || { void "$w: the pane does not say that it is missing"; shot "no-line-$TRY"; return; }
  [ "$(n)" = 0 ] || { void "$w: $(n) taps without the permission"; return; }
  rings; [ $? = 1 ] || { void "$w: the ring before the permission"; return; }
  echo "    stored before Perch asks [$(DB)]"; puppet axpress "$3" --role AXButton | cut -c1-140
  for i in $(seq 1 24); do puppet windows | grep -q '^universalAccessAuthWarn ' && { WARN=com.apple.accessibility.universalAccessAuthWarn; break; }; sleep 0.25; done; sleep 0.5
  if [ "$WARN" ]; then [ $TRY -le 2 ] && shot "asks-$TRY"; AXAPP=$WARN puppet axpress "Open System Settings" --exact --role AXButton | cut -c1-140; else echo "    macOS put no question"; shot "no-question-$TRY"; page; fi
  for i in $(seq 1 24); do v=$(flip value); [ "$v" = 0 ] && break; sleep 0.5; done; [ "$v" = 0 ] || { page; v=$(flip value); }
  [ $TRY -le 2 ] && shot "list-$TRY"
  [ "$v" = 0 ] && [ "$(DB)" != "2 " ] || { void "$w: the switch is [$v], stored [$(DB)]"; shot "no-switch-$TRY"; return; }
  if [ $how = closed ]; then fresh_ui; puppet key cmd+w; sleep 0.6; shows && { void "$w: Settings did not close"; return; }; page; fi
  turn_on || { echo "    not stored, [$(DB)]"; shot "asked-$TRY"; learn; puppet key esc; sleep 1; page; [ "$(DB)" != "2 " ] && turn_on || { void "$w: macOS did not store it, [$(DB)]"; return; }; }
  COUNTED=$((COUNTED+1)); eyes watch 30 "$T0" "$4" > "$OUT/watch-$TRY.txt"; sed 's/^/    /' "$OUT/watch-$TRY.txt"
  t=$(awk '$1=="taps" && $3>0 {print $2; exit}' "$OUT/watch-$TRY.txt"); l=$(awk '$1=="line" && $3=="gone" {print $2; exit}' "$OUT/watch-$TRY.txt"); ENDS=$(n)
  [ "$t" ] && pass "$w: Perch listens after $t s, $ENDS taps" || { fail "$w: no tap after 30 s"; sample $(pid) 1 -file "$OUT/deaf-$TRY.txt" >/dev/null 2>&1; }
  [ $how = closed ] && l="-" || { [ "$l" ] && pass "$w: the pane says it after $l s" || fail "$w: the pane still says that it is missing"; }
  rings && { r=yes; CAME=$((CAME+1)); pass "$w: the ring works"; } || fail "$w: the ring does not work"
  TABLE="$TABLE$w | listens ${t:-never} | line ${l:-never} | ring $r | taps $ENDS
"; }
# the same count after a fresh start with the permission there
settled() { up; sleep 3; local c; c=$(n); [ "$c" = "$ENDS" ] && [ "$c" -gt 0 ] && pass "as many taps as after a fresh start: $c" || fail "taps $ENDS, after a fresh start $c"; }
ended() { closeset; echo; echo "$TABLE"; note "$COUNTED tries counted, $VOIDS void, the ring works in $CAME"; [ $COUNTED -gt 0 ] || fail "nothing was tried"; }
