DB() { sudo sqlite3 "$SYS" "SELECT auth_value FROM access WHERE client='dev.perch.Perch' AND service='kTCCServiceAccessibility';" | tr '\n' ' '; }
EVERY="windows.maximize windows.yellowHides windows.modifierDrag windows.unminimize windows.quitOnClose snippets.enabled keys.quitHold keys.closeHold keys.debounce mouse.invert mouse.clickFilter finder.cut finder.returnOpens finder.escUp finder.middleClick dictation.enabled swoop.enabled"
section "Accessibility switched off in System Settings"
isw() { AXAPP=com.apple.systempreferences puppet find Perch_Toggle | grep -o 'value="[01]"' | head -1 | tr -dc 01; }
pane() { osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; sleep 1; open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"; sleep 6; }
come() { local a="$(hand arrive key 8)"; echo "  $(date +%T) $a | $(hand arrive move 4)"; case "$a" in *"arrived 0"*) return 1 ;; esac; return 0; }
wopen WinA "Alpha one:300,200,700,500"; pane; echo "switch $(isw), stored $(DB)"; AXAPP=com.apple.systempreferences puppet axpress Perch_Toggle >/dev/null; sleep 2; echo "switch $(isw), stored $(DB)"
log show --last 8s --info --debug --style compact --predicate 'process == "authd" OR subsystem == "com.apple.Authorization"' 2>/dev/null | cut -c1-260 | tail -14
R=$(log show --last 12s --info --debug --style compact --predicate 'process == "authd" OR subsystem == "com.apple.Authorization"' 2>/dev/null | grep -oE "(system|com\.apple)\.[A-Za-z0-9._-]+" | grep -vE "Authorization$|SecurityAgent|systempreferences$|authd|xpc" | sort -u | head -12); echo "rights: $(echo $R)"
for r in $R; do security authorizationdb read "$r" >/dev/null 2>&1 && sudo security authorizationdb write "$r" allow >/dev/null 2>&1 && echo "  $r"; done; puppet key esc; sleep 1
for t in usual every every; do for k in $EVERY; do defaults write $D $k -bool $([ $t = every ] && echo true || echo false); done; quit || force; giveback; sleep 0.5; start; sleep 1; pane; hand raise WinA "Alpha one"; echo "- $t: switch $(isw), stored $(DB), taps $(hand taps Perch | grep -c ACTIVE)"; come
  AXAPP=com.apple.systempreferences puppet axpress Perch_Toggle >/dev/null; sleep 1.5; now="$(DB)"; echo "  switch $(isw), stored $now"
  if [ "$now" = "2 " ]; then echo "  NOT TAKEN AWAY, says nothing"; puppet key esc; continue; fi
  sleep 1; if come && come && come; then pass "keys still come, $t"; else fail "no keys any more, $t"; fi; echo "  taps left $(hand taps Perch | grep -c ACTIVE)"; force; sleep 0.5; come && echo "  fine once Perch is gone"; done
for k in $EVERY; do defaults write $D $k -bool false; done; osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; quit || force; giveback; wquit WinA
