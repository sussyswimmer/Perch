# Uninstalling by clicking: what goes, and what has to stay.
A=/Applications; L="$HOME/Library"; C="$L/Caches"; U=0F1E2D3C-1111-2222-3333-444455556666
full() { # full ID NAME: what an app leaves
  put "$L/Application Support/$1/data.json" "data of $1"; blob "$C/$1/c.bin" 2000000; plistfile "$L/Preferences/$1.plist"
  put "$L/HTTPStorages/$1/x"; blob "$L/Logs/$1/l.log" 100000; put "$L/Saved Application State/$1.savedState/w"; put "$L/Application Support/$2/by-name"
}
more() { # more ID PROGRAM: and what lies in the shared places
  plistfile "$L/Preferences/ByHost/$1.$U.plist"; put "$L/Group Containers/group.$1/x" "shared of $1"; agent "$L/LaunchAgents/$1.agent.plist" "$1.agent" "$2"
}
of() { local f; for f in "$L/Application Support/$1" "$C/$1" "$L/Preferences/$1.plist" "$L/HTTPStorages/$1" "$L/Logs/$1" "$L/Saved Application State/$1.savedState" "$L/Preferences/ByHost/$1.$U.plist" "$L/Group Containers/group.$1" "$L/LaunchAgents/$1.agent.plist"; do is "$f" && echo "$f"; done; }
state() { local IFS=$'\n'; sums $(of "$1"); }
only() { local i; for i in 1 2 3; do dump | grep -q 'desc="Search settings"' || return 0; osascript -e "tell application \"System Events\" to tell (first process whose bundle identifier is \"$D\") to click (first button of (first window whose name is \"Perch Settings\") whose subrole is \"AXCloseButton\")" >/dev/null 2>&1; sleep 0.8; done; echo "Settings is still open"; }
pick() { tap 'AXTextField ' 1 0.3 >/dev/null; puppet key cmd+a; puppet type "$1"; sleep 1; tap "AXButton desc=\"$1, ${2:-}" 1 0.5; local i; for i in 1 2 3 4 5 6; do dump > "$T/page.txt"; grep -qE 'value="[0-9]+ PARTS?"' "$T/page.txt" && break; sleep 1; done; }
onpage() { grep -q "value=\"$1\"" "$T/page.txt"; }
rows() { # every row of the list, scrolled through
  { python3 $ZD/ui.py rows < "$T/page.txt"; puppet scroll 1200 600 -260; sleep 0.5; dump | python3 $ZD/ui.py rows; puppet scroll 1200 600 -600; sleep 0.5; dump | python3 $ZD/ui.py rows; puppet scroll 1200 600 2000; sleep 0.3; } | sort -u > "$OUT/$1-rows.txt"; sed 's/^/    /' "$OUT/$1-rows.txt"; }
ask() { tap "AXButton desc=\"$1…\"" 1 1 >/dev/null; local i; for i in 1 2 3; do dump | python3 $ZD/ui.py sheet > "$OUT/$2-sheet.txt" && break; sleep 1; done; sed 's/^/    | /' "$OUT/$2-sheet.txt"; shot "$2-sheet"; }
asks() { grep -q "to the Trash?" "$OUT/$1-sheet.txt"; }
NOTE=""
go() { # presses Move to Trash and waits for what Perch says after it
  tap 'AXButton desc="Move to Trash"' 1 1 >/dev/null; local i; NOTE=""
  for i in $(seq 1 25); do dump > "$T/page.txt"; grep -q AXSheet "$T/page.txt" || NOTE=$(python3 $ZD/ui.py note 'in the Trash|to the Trash\.|could not|is reset\.|already gone|skip list|Quit .* first|password' < "$T/page.txt"); [ -n "$NOTE" ] && break; sleep 1; done
  echo "    says: $NOTE"; shot "$1-after"; }
says() { has "$NOTE" "$1"; }
ticked() { grep -qE "^1\|.*$2" "$OUT/$1-rows.txt"; }
listed() { grep -qE "^[01]-?\|.*$2" "$OUT/$1-rows.txt"; }
row() { grep -E "^[01]-?\|[^|]*$2" "$OUT/$1-rows.txt" | head -1; }

section "A0 the made-up apps"
mkapp $A/ProbeSuite.app com.probe.suite; full com.probe.suite ProbeSuite; more com.probe.suite $A/ProbeSuite.app/Contents/MacOS/ProbeSuite
mkapp $A/ProbeSuiteBeta.app com.probe.suite.beta; full com.probe.suite.beta ProbeSuiteBeta; more com.probe.suite.beta /usr/bin/true
mkapp $A/ProbeTwin.app com.probe.twin 2.0; full com.probe.twin ProbeTwin; more com.probe.twin $A/ProbeTwin.app/Contents/MacOS/ProbeTwin; mkapp "$HOME/Applications/ProbeTwin.app" com.probe.twin 1.0
mkapp $A/ProbeSolo.app com.probe.solo 1.0 "" SUITE12345.shared; mkdir -p $A/Suite/Tools; mkapp $A/Suite/Tools/ProbeDeep.app com.probe.deep 1.0 "" SUITE12345.shared; put "$L/Group Containers/SUITE12345.shared/both" "both use it"
mkapp $A/ProbeLone.app com.probe.lone 1.0 "" LONER12345.shared; mkapp "$HOME/Elsewhere/ProbeAway.app" com.probe.away 1.0 "" LONER12345.shared; put "$L/Group Containers/LONER12345.shared/both" "both use it"
mkapp $A/ProbeRoot.app com.probe.root; full com.probe.root ProbeRoot; sudo chown -R root:wheel $A/ProbeRoot.app
mkapp "$HOME/Tools/ProbeLink.app" com.probe.link; full com.probe.link ProbeLink; ln -sfn "$HOME/Tools/ProbeLink.app" $A/ProbeLink.app
mkapp $A/ProbeOdd.app ../../ProbeProjects; put "$HOME/ProbeProjects/work.txt" "years of work"; mkdir -p "$L/Application Support"
mkapp $A/ProbeWord.app Documents; put "$HOME/Documents/ProbeKeep.txt" "a letter"; put "$L/Application Support/Documents/x" "of somebody else"; put "$L/Caches/Documents/x"
mkapp "$HOME/Tools/ProbeBig.app" com.probe.big; mkapp "$HOME/Tools/ProbeBig.app/Contents/Helpers/ProbeSmall.app" com.probe.small; codesign --force --sign - "$HOME/Tools/ProbeBig.app" 2>/dev/null
mkapp $A/ProbeSmall.app com.probe.small; full com.probe.small ProbeSmall
mkapp $A/ProbeLate.app com.probe.late; full com.probe.late ProbeLate
mkapp $A/ProbeReset.app com.probe.reset; full com.probe.reset ProbeReset; chflags uchg "$L/Application Support/com.probe.reset/data.json" "$L/Application Support/com.probe.reset"
mkapp $A/ProbeKept.app com.probe.kept; full com.probe.kept ProbeKept; put "$L/Application Support/com.probe.kept/mine/m.txt" "keep me"
EXE=Electron mkapp $A/ProbeElOne.app com.probe.elone; full com.probe.elone ProbeElOne; EXE=Electron mkapp $A/ProbeElTwo.app com.probe.eltwo
R="$L/Logs/DiagnosticReports"; mkdir -p "$R"; ips() { printf '{"app_name":"Electron","bundleID":"%s","bug_type":"309"}\n{"procName":"Electron"}\n' "$2" > "$R/Electron-2026-12-0$1-101010.ips"; }; ips 1 com.probe.elone; ips 2 com.probe.eltwo; ips 3 com.probe.elone
mkapp $A/ProbeSigned.app com.probe.signed 1.0 "" ZZZZZ12345.vault
G="$L/Group Containers"; AS="$L/Application Support"
put "$G/ZZZZZ12345.vault/x"; put "$G/QQQQQ12345.locker/x" "of a later app"; put "$AS/com.departed.gone/x"; put "$AS/com.probe.comeback/x" "of one that comes back"
find "$G/ZZZZZ12345.vault" "$G/QQQQQ12345.locker" "$AS/com.departed.gone" "$AS/com.probe.comeback" -exec touch -t 202601011200 {} +
LS=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
$LS -f "$HOME/Applications/ProbeTwin.app" "$HOME/Elsewhere/ProbeAway.app" "$HOME/Tools/ProbeBig.app" "$HOME/Tools/ProbeBig.app/Contents/Helpers/ProbeSmall.app" $A/Probe*.app $A/Suite/Tools/ProbeDeep.app 2>/dev/null
defaults write $D cleanup.ignore "~/Library/Caches/ProbeSkip/keep
~/Library/Application Support/com.probe.kept/mine"

section "A1 com.probe.suite goes, com.probe.suite.beta stays"
start; cleaner; only; apps_open; shot apps
BETA=$(state com.probe.suite.beta); SUITE=$(of com.probe.suite | grep -c .); echo "files of the beta: $(echo "$BETA" | grep -c .), places of the other: $SUITE"
try "a longer identifier"; pick ProbeSuite; rows suite; ask Uninstall suite
had "its page" onpage com.probe.suite; had "the beta has files in all nine places" eq "$(echo "$BETA" | grep -c .)" 9; had "the other too" eq "$SUITE" 9; had "the question" asks suite
go suite; did "ProbeSuite.app went" gone $A/ProbeSuite.app; did "its data went" gone "$AS/com.probe.suite"
saw "no file of the beta was in the list" not listed suite 'suite\.beta'
saw "none was in the question" not grep -q 'suite\.beta' "$OUT/suite-sheet.txt"
saw "every file of the beta is there as it was" intact "$BETA" "$(state com.probe.suite.beta)"
saw "all nine places of the other went" eq "$(of com.probe.suite | grep -c .)" 0

section "A2 two copies of one app, the old one goes"
TW=$(state com.probe.twin); try "two copies"; pick ProbeTwin 1.0; rows twin; ask Uninstall twin
had "its page" onpage com.probe.twin; had "the data" eq "$(echo "$TW" | grep -c .)" 9; had "it is the old one" grep -q '~/Applications/ProbeTwin.app' "$OUT/twin-sheet.txt"; had "the question" asks twin
go twin; did "the old copy went" gone "$HOME/Applications/ProbeTwin.app"
saw "the new copy stays" is $A/ProbeTwin.app; saw "all its data is as it was" intact "$TW" "$(state com.probe.twin)"
saw "the list gives the reason" has "$(row twin 'Application Support/com.probe.twin')" 'other copy too'

section "A3 data that apps of one maker share"
try "a team of two in the app folders"; pick ProbeSolo; rows solo; ask Uninstall solo
had "its page" onpage com.probe.solo; had "the shared folder" is "$G/SUITE12345.shared/both"; had "the question" asks solo
go solo; did "ProbeSolo went" gone $A/ProbeSolo.app; saw "the shared folder stays" is "$G/SUITE12345.shared/both"
echo "    row: $(row solo SUITE12345)"
try "the other app of the team is outside the app folders"; pick ProbeLone; rows lone; ask Uninstall lone
had "its page" onpage com.probe.lone; had "the shared folder" is "$G/LONER12345.shared/both"; had "the question" asks lone
go lone; did "ProbeLone went" gone $A/ProbeLone.app; saw "the shared folder stays" is "$G/LONER12345.shared/both"
echo "    row: $(row lone LONER12345)"

section "A4 an app that cannot go keeps its data"
RT=$(state com.probe.root); try "an app of root"; pick ProbeRoot; ask Uninstall root
had "its page" onpage com.probe.root; had "the data" eq "$(echo "$RT" | grep -c .)" 6; had "the question" asks root
go root; did "macOS did not let the app go" is $A/ProbeRoot.app; did "Perch says so" says 'could not be moved'
saw "its data is as it was" intact "$RT" "$(state com.probe.root)"

section "A5 an app that is a link"
LK=$(state com.probe.link); try "a link in Applications"; pick ProbeLink; rows link; ask Uninstall link
had "its page" onpage com.probe.link; had "the data" eq "$(echo "$LK" | grep -c .)" 6; had "the question" asks link
go link; did "the link went" gone $A/ProbeLink.app; saw "the app stays" is "$HOME/Tools/ProbeLink.app"; saw "its data is as it was" intact "$LK" "$(state com.probe.link)"

section "A6 identifiers that are none"
try "a path as the identifier"; pick ProbeOdd; rows odd; ask Uninstall odd
had "its page" onpage '../../ProbeProjects'; had "the folder it points at" is "$HOME/ProbeProjects/work.txt"; had "the question" asks odd
go odd; did "ProbeOdd went" gone $A/ProbeOdd.app; saw "the folder stays" is "$HOME/ProbeProjects/work.txt"; saw "only the app was offered" eq "$(grep -c '^1' "$OUT/odd-rows.txt")" 1
try "a plain word as the identifier"; pick ProbeWord; rows word; ask Uninstall word
had "its page" onpage Documents; had "the other's folder" is "$AS/Documents/x"; had "the question" asks word
go word; did "ProbeWord went" gone $A/ProbeWord.app; saw "Documents stays" is "$HOME/Documents/ProbeKeep.txt"; saw "a folder of that name stays" is "$AS/Documents/x"

section "A7 an app that also sits in a bigger one"
SM=$(state com.probe.small); try "a helper in ~/Tools"; pick ProbeSmall; rows small; ask Uninstall small
had "its page" onpage com.probe.small; had "the data" eq "$(echo "$SM" | grep -c .)" 6; had "the question" asks small
go small; did "ProbeSmall went" gone $A/ProbeSmall.app; saw "the data stays for the bigger app" intact "$SM" "$(state com.probe.small)"
echo "    row: $(row small 'Application Support/com.probe.small')"

section "A8 an app that is open"
LT=$(state com.probe.late); try "open before"; open -g $A/ProbeLate.app; sleep 2; had "it runs" pgrep -f ProbeLate.app; pick ProbeLate; shot late-open; did "its page" onpage com.probe.late
saw "Uninstall cannot be pressed" grep -qE 'AXButton desc="Uninstall…".*DISABLED' "$T/page.txt"; saw "Perch offers to quit it" grep -q 'desc="Quit ProbeLate"' "$T/page.txt"
pkill -f ProbeLate.app; sleep 2
try "opened while the question is on screen"; pick ProbeLate; ask Uninstall late; had "its page" onpage com.probe.late; had "the question" asks late; had "the data" eq "$(echo "$LT" | grep -c .)" 6; open -g $A/ProbeLate.app; sleep 2; had "it runs now" pgrep -f ProbeLate.app
go late; did "Perch answered" says '.'; saw "the open app stays" is $A/ProbeLate.app; saw "its data is as it was" intact "$LT" "$(state com.probe.late)"
pkill -f ProbeLate; sleep 0.5

section "A9 reset, with one folder that cannot go"
try "a reset with a locked folder"; pick ProbeReset; ask Reset reset; had "its page" onpage com.probe.reset; had "the question" asks reset
go reset; did "the cache went" gone "$C/com.probe.reset"; saw "the locked folder is there" is "$AS/com.probe.reset/data.json"; saw "Perch says that one stayed" says '1 item could not be moved'

section "A10 a folder on the skip list inside the data"
try "skipped data"; pick ProbeKept; rows kept; ask Uninstall kept; had "its page" onpage com.probe.kept; had "the skipped folder" is "$AS/com.probe.kept/mine/m.txt"; had "the question" asks kept
go kept; did "ProbeKept went" gone $A/ProbeKept.app; did "its cache went" gone "$C/com.probe.kept"; saw "the skipped folder stays" is "$AS/com.probe.kept/mine/m.txt"; saw "Perch says so" says 'skip list'

section "A11 crash reports of two apps with a program of one name"
try "reports"; pick ProbeElOne; rows elone; ask Uninstall elone; had "its page" onpage com.probe.elone; had "three reports" eq "$(ls "$R" | grep -c '^Electron')" 3; had "the question" asks elone
go elone; did "ProbeElOne went" gone $A/ProbeElOne.app; did "its reports went" gone "$R/Electron-2026-12-01-101010.ips"; saw "the other's report stays" is "$R/Electron-2026-12-02-101010.ips"

section "A12 leftovers of removed apps"
apps_rescan; tap 'AXButton desc="Leftovers' 1 2; waitfor 'com.departed.gone' 40; shot orphans; dump > "$T/page.txt"; python3 $ZD/ui.py rows < "$T/page.txt" | tee "$OUT/orphans-rows.txt" | sed 's/^/    /'
try "a container only named in a signature"; had "the container" is "$G/ZZZZZ12345.vault/x"; did "the list is made, with one without an app" listed orphans QQQQQ12345; saw "it is not in the list" not listed orphans ZZZZZ12345
try "apps installed after the list was made"
had "three rows" eq "$(grep -cE 'QQQQQ12345|departed|comeback' "$OUT/orphans-rows.txt")" 3
mkapp $A/ProbeLater.app com.probe.later 1.0 "" QQQQQ12345.locker; mkapp $A/ProbeBack.app com.probe.comeback
for w in Gone:departed Comeback:comeback Locker:QQQQQ12345; do puppet axpress "${w%:*}" --exact --role AXCheckBox >/dev/null; sleep 0.5; dump | python3 $ZD/ui.py rows | grep -qE "^1\\|.*${w#*:}" || tap "AXCheckBox.*desc=\"${w%:*}\"" 1 0.5; done
dump | python3 $ZD/ui.py rows > "$OUT/ticks-rows.txt"; sed 's/^/    /' "$OUT/ticks-rows.txt"; had "all three are ticked" eq "$(grep -cE '^1\|.*(QQQQQ12345|departed|comeback)' "$OUT/ticks-rows.txt")" 3
ask "Move to Trash" orphans; had "the question" asks orphans; go orphans
did "the folder of the app that is gone went" gone "$AS/com.departed.gone"; saw "the container of the later app stays" is "$G/QQQQQ12345.locker/x"; saw "the data of the app that came back stays" is "$AS/com.probe.comeback/x"
quit; sudo rm -rf $A/Probe*.app $A/Suite
