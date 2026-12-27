ALL="windows.maximize windows.yellowHides windows.modifierDrag windows.unminimize windows.quitOnClose snippets.enabled keys.quitHold keys.closeHold keys.debounce mouse.invert mouse.clickFilter finder.cut finder.returnOpens finder.escUp finder.middleClick dictation.enabled swoop.enabled"
wopen WinA "Alpha one:300,200,700,500"; wopen WinB "Beta one:200,300,520,360"
only() { local k; for k in $ALL; do defaults write $D $k -bool false; done; for k in "$@"; do defaults write $D $k -bool true; done; }
fresh() { quit || force; giveback; sleep 0.5; start >/dev/null; hand raise WinB "Beta one"; hand raise WinA "Alpha one"; hand taps Perch | sed -E 's/latency.*//' | cut -d' ' -f4- | sort | tr '\n' ';'; echo; }
seenlog() { log show --last "$1" --style compact --predicate '(process == "WindowServer" OR process == "Perch" OR process == "tccd") AND (eventMessage CONTAINS[c] "event tap" OR eventMessage CONTAINS[c] "eventtap" OR eventMessage CONTAINS[c] "tap_" OR (process == "Perch" AND eventMessage CONTAINS[c] "access"))' 2>/dev/null | cut -c1-230 | tail -"$2"; }
trial() { # name keys... : the permission goes while Perch runs
  local n="$1"; shift; section "$n"; only "$@"; fresh; watching 1; words WinA before
  tccutil reset Accessibility dev.perch.Perch >/dev/null; sleep 1; watching 3; words WinA "permission gone, $n"; clicks WinA "permission gone, $n"; hand state; }
after() { kill -9 $(pid); sleep 1; echo "Perch ended"; watching 1; words WinA "Perch ended"; hand state; }
trial "all, first" $ALL
(sample $(pid) 2 -file "$OUT/sample.txt" >/dev/null 2>&1); seenlog 1m 15; hand taps Perch
for i in 1 2 3 4 5 6; do sleep 25; watching 1; done
echo "- given back while it is so"; giveback; sleep 10; watching 2; words WinA "given back"; hand taps Perch | cut -c1-90; after
trial "usual" ; after
trial "keys held to quit" keys.quitHold; after
trial "mouse filter" mouse.clickFilter; after
trial "Control Option move" windows.modifierDrag; after
trial "green button" windows.maximize; after
trial "dictation" dictation.enabled; after
trial "Swoop's key" swoop.enabled; after
trial "cut in Finder" finder.cut; after
section "by the switch in System Settings"
for r in com.apple.tcc.util.admin system.preferences system.preferences.security; do sudo security authorizationdb write $r allow 2>&1 | head -1; done
bypane() { # name keys...
  local n="$1"; shift; echo "- $n"; only "$@"; fresh; open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"; sleep 7; export AXAPP=com.apple.systempreferences; puppet find perch | head -5; shot "pane-$n"
  hand raise WinA "Alpha one"; watching 1; words WinA before; echo "off at $(date +%T)"; puppet axpress perch --role AXCheckBox || puppet axpress perch; sleep 0.5; watching 5; words WinA "switched off, $n"; clicks WinA "switched off, $n"; shot "off-$n"; hand taps Perch | cut -c1-90; hand state
  echo "on at $(date +%T)"; puppet axpress perch --role AXCheckBox || puppet axpress perch; sleep 8; watching 2; words WinA "switched on, $n"; export AXAPP=dev.perch.Perch; hand taps Perch | cut -c1-90; hand cmdtab tab | tail -2; after; }
bypane usual; bypane all $ALL
osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; only; giveback; start; unset AXAPP
section "moving with keys held"
defaults write $D windows.modifierDrag -bool true; defaults delete $D windows.dragMods 2>/dev/null; quit || force; start; hand raise WinB "Beta one"
hand set WinA "Alpha one" 303 207 701 503; hand raise WinA "Alpha one"; hand mods 600 450 800 550; same "move by 200,100" "503 307 701 503" "$(hand frame WinA "Alpha one")"; hand mods 1100 700 1150 740 shift; same "size by 50,40 at the bottom right" "503 307 751 543" "$(hand frame WinA "Alpha one")"; hand set WinA "Alpha one" 303 207 701 503; hand mods 350 260 330 240 shift; same "size by -20,-20 at the top left" "283 187 721 523" "$(hand frame WinA "Alpha one")"; hand state
section "signs with Right Option on other keyboards"
back() { hand set WinA "Alpha one" 303 207 701 503; hand raise WinA "Alpha one"; }
sign() { hand input com.apple.keylayout.$1; for s in 0.08 0.18 0.3; do back; local n; n=$(grep -c KEY "$OUT/WinA-keys.log"); hand opt $s "$2"; echo "$1, $3 after $s s: typed [$(tail -n +1 "$OUT/WinA-keys.log" | grep KEY | tail -n +$((n+1)) | cut -c14-40 | tr '\n' ' ')] window $(hand frame WinA "Alpha one")"; done; }
sign Spanish-ISO 2 "at sign"; sign Italian-Pro "[" "left bracket"; sign French - "right brace"; sign British 3 "number sign"; sign German l "at sign"
hand input com.apple.keylayout.US
section "Right Option in a password field"
hand secure 14 & sleep 1; hand input com.apple.keylayout.German; for s in 0.08 0.18 0.3; do back; hand opt $s l; echo "German at sign after $s s with secure input on: window $(hand frame WinA "Alpha one")"; done; wait %1 2>/dev/null; hand input com.apple.keylayout.US; back
echo "- the key alone"; hand opt 0.3; echo "Right Option alone for 0.3 s: window $(hand frame WinA "Alpha one")"; hand state
