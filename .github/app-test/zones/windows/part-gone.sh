DB() { sudo sqlite3 "$SYS" "SELECT auth_value FROM access WHERE client='dev.perch.Perch' AND service='kTCCServiceAccessibility';" | tr '\n' ' '; }
ALL="windows.maximize windows.yellowHides windows.modifierDrag windows.unminimize windows.quitOnClose snippets.enabled keys.quitHold keys.closeHold keys.debounce mouse.invert mouse.clickFilter finder.cut finder.returnOpens finder.escUp finder.middleClick dictation.enabled swoop.enabled"
wopen WinA "Alpha one:300,200,700,500"; wopen WinB "Beta one:200,300,520,360"
only() { local k; for k in $ALL; do defaults write $D $k -bool false; done; for k in "$@"; do defaults write $D $k -bool true; done; }
fresh() { quit || force; giveback; sleep 0.5; start >/dev/null; hand raise WinB "Beta one"; hand raise WinA "Alpha one"; echo "taps $(hand taps Perch | sed -E 's/latency.*//;s/.*events //' | sort | tr '\n' ' ') front $(hand front)"; }
N=0
# says whether keys and clicks still come through, and looks closer when they do not
come() { local a="$(hand arrive key 8)"; echo "  $(date +%T) $a | $(hand arrive move 4)"; case "$a" in *"arrived 0"*) return 1 ;; esac; return 0; }
look() { N=$((N+1)); sample $(pid) 2 -file "$OUT/gone-$N.txt" >/dev/null 2>&1; echo "sample gone-$N.txt"; log show --last 20s --style compact --predicate '(process == "WindowServer" AND (eventMessage CONTAINS[c] "tap" OR eventMessage CONTAINS[c] "TCC" OR eventMessage CONTAINS[c] "access")) OR (process == "tccd" AND eventMessage CONTAINS "Perch")' 2>/dev/null | cut -c1-240 | grep -v "^Timestamp" | tail -8; hand taps Perch | cut -c1-110; }
afterit() { # what happened to the keys: come or not, for how long, and what ends it
  local n="$1"; sleep 1; if come && come && come; then words WinA "$n"; clicks WinA "$n"; else fail "no keys: $n"; clicks WinA "$n"; look; sleep 15; come; echo "  given back"; giveback; sleep 6; come && echo "  it came back by itself" || echo "  still nothing"; echo "  Perch asked to quit"; quit; come; fi
  force; sleep 0.5; come && echo "  fine once Perch is gone"; }
section "the permission removed while Perch runs, by command"
I=0; for t in "finder.cut" "" "dictation.enabled" "keys.quitHold" "finder.cut" "" "windows.modifierDrag" "dictation.enabled" "windows.maximize" "all"; do I=$((I+1)); echo "- $I. ${t:-usual}"; if [ "$t" = all ]; then only $ALL; else only $t; fi; fresh; come; tccutil reset Accessibility dev.perch.Perch >/dev/null; afterit "$I ${t:-usual}, by command"; done
section "by the switch in System Settings"
for r in com.apple.tcc.util.admin system.preferences system.preferences.security; do sudo security authorizationdb write $r allow >/dev/null 2>&1; done
isw() { AXAPP=com.apple.systempreferences puppet find Perch_Toggle | grep -o 'value="[01]"' | head -1 | tr -dc 01; }
I=0; for t in "finder.cut" "" "dictation.enabled" "swoop.enabled" "all" "finder.cut"; do I=$((I+1)); echo "- $I. ${t:-usual}"; if [ "$t" = all ]; then only $ALL; else only $t; fi
  osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; fresh; sleep 1; open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"; sleep 6; hand raise WinA "Alpha one"; echo "  switch $(isw), stored $(DB)"; come
  AXAPP=com.apple.systempreferences puppet axpress Perch_Toggle >/dev/null; sleep 1; echo "  $(date +%T) switch $(isw), stored $(DB)"; [ $I = 1 ] && shot "switched-off"; afterit "$I ${t:-usual}, by the switch"; done
section "by the minus button in System Settings"
only finder.cut; osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; fresh; open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"; sleep 6; export AXAPP=com.apple.systempreferences; puppet ax com.apple.systempreferences 40 | grep -i "button" | tail -8 | cut -c1-160; puppet clickon Perch_Title; sleep 0.6; puppet clickon Remove --role AXButton || puppet clickon remove; sleep 1.5; shot minus; echo "stored $(DB)"; unset AXAPP; hand raise WinA "Alpha one"; afterit "finder.cut, by the minus button"
osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; only; giveback; defaults delete $D windows.dragMods 2>/dev/null
section "a click on an app in the dock, twice"
defaults write $D showRunning -bool true; defaults write $D windows.dockMinimize -bool true; start; closewin; wquit WinA WinB; wopen WinA "Alpha one:300,200,700,500" "Alpha two:350,260,640,420" "Alpha three:400,320,600,400"; sleep 1
st() { local w; for w in "Alpha one" "Alpha two" "Alpha three"; do echo "    $w $(hand attr WinA "$w" AXMinimized AXSubrole)"; done; echo "    front $(hand front)"; }
for r in 1 2; do hand raise WinA "Alpha one"; puppet clickon WinA --role AXButton >/dev/null; sleep 1.5; echo "  first click"; st; puppet clickon WinA --role AXButton >/dev/null; sleep 1.5; echo "  second click"; st; puppet clickon WinA --role AXButton >/dev/null; sleep 1.5; echo "  third click"; st; for w in "Alpha one" "Alpha two" "Alpha three"; do hand put WinA "$w" AXMinimized false >/dev/null; done; sleep 1; done
defaults write $D windows.dockMinimize -bool false; wquit WinA; quit || force
