# Uninstall and reset by clicking: apps that are opened while the question is on the screen, an app that is a link, parts that stay.
A=/Applications; L="$HOME/Library"; C="$L/Caches"; AS="$L/Application Support"
full() { # full ID NAME: what an app leaves
  put "$AS/$1/data.json" "data of $1"; blob "$C/$1/c.bin" 2000000; plistfile "$L/Preferences/$1.plist"
  put "$L/HTTPStorages/$1/x"; blob "$L/Logs/$1/l.log" 100000; put "$L/Saved Application State/$1.savedState/w"
}
of() { local f; for f in "$AS/$1" "$C/$1" "$L/Preferences/$1.plist" "$L/HTTPStorages/$1" "$L/Logs/$1" "$L/Saved Application State/$1.savedState"; do is "$f" && echo "$f"; done; }
places() { of "$1" | grep -c .; }
# The window positions are left out: macOS itself clears them away when an app opens.
state() { local IFS=$'\n'; sums $(of "$1" | grep -v savedState); }
runs() { pgrep -f "$1/Contents/MacOS/" >/dev/null; }
opened() { open -g "$1"; local i; for i in 1 2 3 4 5 6; do runs "$1" && break; sleep 0.5; done; sleep 1.5; }
only() { local i; for i in 1 2 3; do dump | grep -q 'desc="Search settings"' || return 0; osascript -e "tell application \"System Events\" to tell (first process whose bundle identifier is \"$D\") to click (first button of (first window whose name is \"Perch Settings\") whose subrole is \"AXCloseButton\")" >/dev/null 2>&1; sleep 0.8; done; echo "Settings is still open"; }
page() { dump > "$T/page.txt"; }
pick() { tap 'AXTextField ' 1 0.3 >/dev/null; puppet key cmd+a; puppet type "$1"; sleep 1; tap "AXButton desc=\"$1, ${2:-}" 1 0.5; local i; for i in 1 2 3 4 5 6; do page; grep -qE 'value="[0-9]+ PARTS?"' "$T/page.txt" && break; sleep 1; done; }
onpage() { grep -q "value=\"$1\"" "$T/page.txt"; }
rows() { { python3 $ZD/ui.py rows < "$T/page.txt"; puppet scroll 1200 600 -400; sleep 0.5; dump | python3 $ZD/ui.py rows; puppet scroll 1200 600 2000; sleep 0.3; } | sort -u > "$OUT/$1-rows.txt"; sed 's/^/    /' "$OUT/$1-rows.txt"; }
ask() { tap "AXButton desc=\"$1…\"" 1 1; local i; for i in 1 2 3; do dump | python3 $ZD/ui.py sheet > "$OUT/$2-sheet.txt" && break; sleep 1; done; sed 's/^/    | /' "$OUT/$2-sheet.txt"; shot "$2-sheet"; }
asks() { grep -q "to the Trash?" "$OUT/$1-sheet.txt"; }
NOTE=""; SAID='in the Trash|to the Trash\.|could not|reset|Quit .* first|is uninstalled'
HOW=one
go() { # presses Move to Trash and waits for what Perch says after it. In a try that does not count nothing is moved.
  local i; NOTE=""; [ $OK = 1 ] || { tap 'AXButton desc="Cancel"' 1 1; page; return 1; }
  case $HOW in
    clicks) local p; p=$(axxy 'AXButton desc="Move to Trash"'); puppet click $p 2; echo "clicked Move to Trash twice at $p"; sleep 1.2;;
    keys) puppet key return return; echo "pressed Return twice"; sleep 1.2;;
    *) tap 'AXButton desc="Move to Trash"' 1 1.2;;
  esac
  for i in $(seq 1 25); do page; if grep -q AXSheet "$T/page.txt"; then [ $i = 3 ] && tap 'AXButton desc="Move to Trash"' 1 1; else NOTE=$(python3 $ZD/ui.py note "$SAID" < "$T/page.txt"); fi; [ -n "$NOTE" ] && break; sleep 1; done
  echo "    says: $NOTE"; shot "$1-after"; }
says() { has "$NOTE" "$1"; }
closed() { grep -q "^end of tree" "$T/page.txt" && not grep -q AXSheet "$T/page.txt"; }
ticked() { grep -qE "^1\|.*$2" "$OUT/$1-rows.txt"; }
trash() { ls -A ~/.Trash | wc -l | tr -d ' '; }

section "A0 the made-up apps"
for n in Late Again Plain Fresh Locked Part Twice Return WithAVeryLongNameIndeed; do low=$(echo $n | tr A-Z a-z); mkapp $A/Probe$n.app com.probe.$low; full com.probe.$low Probe$n; done
mkapp $A/ProbeAgent.app com.probe.agent 1.0 "<key>LSUIElement</key><true/>"; full com.probe.agent ProbeAgent
mkapp $A/ProbeTwo.app com.probe.two 2.0; full com.probe.two ProbeTwo; mkapp "$HOME/Elsewhere/ProbeTwo.app" com.probe.two 1.0
mkapp "$HOME/Tools/ProbeLink.app" com.probe.link; full com.probe.link ProbeLink; ln -sfn "$HOME/Tools/ProbeLink.app" $A/ProbeLink.app
chflags uchg "$AS/com.probe.locked/data.json" "$AS/com.probe.locked"
LONG=com.probe.withaverylongnameindeed; chflags uchg "$AS/$LONG/data.json" "$AS/$LONG"; put "$C/$LONG/keep/x"; defaults write $D cleanup.ignore -string "~/Library/Caches/$LONG/keep"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$HOME/Elsewhere/ProbeTwo.app" "$HOME/Tools/ProbeLink.app" $A/Probe*.app 2>/dev/null
source $ZD/c-brew.sh make
start; cleaner; only; apps_open; page; shot apps

section "A1 uninstall, the app is opened while the question stands"
B=$(state com.probe.late); try "opened during the question"; pick ProbeLate; had "its page" onpage com.probe.late; had "its data" eq "$(places com.probe.late)" 6; ask Uninstall late; had "the question" asks late; had "it did not run" not runs $A/ProbeLate.app
N0=$(trash); opened $A/ProbeLate.app; had "it runs now" runs $A/ProbeLate.app; go late; did "the question is answered" closed; did "Perch says something" says .
saw "Perch says to quit it first" says '^Quit ProbeLate first\.$'; saw "the app stays" is $A/ProbeLate.app; saw "its data is as it was" intact "$B" "$(state com.probe.late)"; saw "nothing came into the Trash" eq "$(trash)" "$N0"; saw "it still runs" runs $A/ProbeLate.app
try "its Quit button, then uninstall"; had "the button is there" grep -q 'AXButton desc="Quit ProbeLate"' "$T/page.txt"; had "it runs" runs $A/ProbeLate.app; tap 'AXButton desc="Quit ProbeLate"' 1 3; did "it quit" not runs $A/ProbeLate.app
ask Uninstall late2; did "the question" asks late2; go late2; did "the app went" gone $A/ProbeLate.app; saw "all its data went" eq "$(places com.probe.late)" 0; saw "Perch says so" says '^ProbeLate is in the Trash, with .* MB in all\.$'

section "A2 reset, the app is opened while the question stands"
B=$(state com.probe.again); try "opened during the question of a reset"; pick ProbeAgain; had "its page" onpage com.probe.again; had "its data" eq "$(places com.probe.again)" 6; ask Reset again; had "the question" asks again; had "it did not run" not runs $A/ProbeAgain.app
opened $A/ProbeAgain.app; had "it runs now" runs $A/ProbeAgain.app; N0=$(trash); go again; did "the question is answered" closed; did "Perch says something" says .
saw "Perch says to quit it first" says '^Quit ProbeAgain first\.$'; saw "nothing came into the Trash" eq "$(trash)" "$N0"; saw "its data is as it was" intact "$B" "$(state com.probe.again)"
pkill -f ProbeAgain.app; sleep 2; try "once it is closed the reset works"; page; had "it is closed" not runs $A/ProbeAgain.app; ask Reset again2; had "the question" asks again2; go again2; did "its data went" eq "$(places com.probe.again)" 0; saw "the app stays" is $A/ProbeAgain.app; saw "Perch says it is reset" says '^ProbeAgain is reset\. .* MB of its data is in the Trash\.$'

section "A3 an app without a window"
B=$(state com.probe.agent); try "opened during the question, no window and no Dock icon"; pick ProbeAgent; had "its page" onpage com.probe.agent; had "its data" eq "$(places com.probe.agent)" 6; ask Uninstall agent; had "the question" asks agent; had "it did not run" not runs $A/ProbeAgent.app
opened $A/ProbeAgent.app; had "it runs now" runs $A/ProbeAgent.app; go agent; did "the question is answered" closed; did "Perch says something" says .
saw "Perch says to quit it first" says '^Quit ProbeAgent first\.$'; saw "the app stays" is $A/ProbeAgent.app; saw "its data is as it was" intact "$B" "$(state com.probe.agent)"; saw "its page has a button that quits it" grep -q 'AXButton desc="Quit ProbeAgent"' "$T/page.txt"
pkill -f ProbeAgent.app; sleep 3; page; try "the page follows it"; had "it is closed" not runs $A/ProbeAgent.app; had "the page shows it as closed" not grep -q 'AXButton desc="Quit ProbeAgent"' "$T/page.txt"; opened $A/ProbeAgent.app; did "it runs" runs $A/ProbeAgent.app; page; saw "the page shows it as open" grep -q 'AXButton desc="Quit ProbeAgent"' "$T/page.txt"; saw "Uninstall cannot be pressed" grep -qE 'AXButton desc="Uninstall…".*DISABLED' "$T/page.txt"; pkill -f ProbeAgent.app

section "A4 a second copy of the program"
B=$(state com.probe.two); try "the copy in another folder is opened during the question"; pick ProbeTwo; had "its page" onpage com.probe.two; rows two; ask Uninstall two; had "the question" asks two; had "none runs" not pgrep -f ProbeTwo.app
opened "$HOME/Elsewhere/ProbeTwo.app"; had "the other copy runs" runs "$HOME/Elsewhere/ProbeTwo.app"; had "this one does not" not runs $A/ProbeTwo.app; N0=$(trash); go two; did "the question is answered" closed; did "Perch says something" says .
saw "Perch says to quit it first" says '^Quit ProbeTwo first\.$'; saw "nothing came into the Trash" eq "$(trash)" "$N0"; saw "the app stays" is $A/ProbeTwo.app; saw "its data is as it was" intact "$B" "$(state com.probe.two)"; pkill -f ProbeTwo.app; sleep 2
try "once it is closed the copy goes"; had "none runs" not pgrep -f ProbeTwo.app; ask Uninstall two2; had "the question" asks two2; go two2; did "the copy went" gone $A/ProbeTwo.app; saw "the other copy stays" is "$HOME/Elsewhere/ProbeTwo.app"; saw "the data stays for it" intact "$B" "$(state com.probe.two)"

section "A5 an app that is a link"
B=$(state com.probe.link); try "a link in Applications"; pick ProbeLink; had "its page" onpage com.probe.link; had "it is a link" test -L $A/ProbeLink.app; had "its data" eq "$(places com.probe.link)" 6; shot link; grep -E 'ProbeLink|[Ss]ize' "$T/page.txt" | sed 's/ \[.*//;s/^ */    /' | head; rows link
saw "the list does not give it a size" grep -qE 'AXButton desc="ProbeLink, .*, Link"' "$T/page.txt"; saw "the row shows where the app is" grep -qF "$A/ProbeLink.app → ~/Tools/ProbeLink.app" "$OUT/link-rows.txt"; saw "its data is not ticked" not ticked link 'Library/'; saw "and says why" grep -q 'Used by the app at ~/Tools/ProbeLink.app, which stays' "$OUT/link-rows.txt"
ask Uninstall link; had "the question" asks link; saw "the question says that the app stays" grep -qF 'Only the link goes. The app stays at ~/Tools/ProbeLink.app' "$OUT/link-sheet.txt"; go link; did "the link went" gone $A/ProbeLink.app
saw "Perch says that the link went and the app is there" says '^The link to ProbeLink is in the Trash\. The app itself is still at ~/Tools/ProbeLink\.app\.$'; saw "the app is there" is "$HOME/Tools/ProbeLink.app/Contents/Info.plist"; saw "its data is as it was" intact "$B" "$(state com.probe.link)"

section "A6 a reset of which something stays"
try "a folder that cannot go"; pick ProbeLocked; had "its page" onpage com.probe.locked; had "its data" eq "$(places com.probe.locked)" 6; ask Reset locked; had "the question" asks locked; go locked; did "the cache went" gone "$C/com.probe.locked"; did "the folder is still there" is "$AS/com.probe.locked/data.json"
saw "Perch says that it is only partly reset" says '^ProbeLocked is only partly reset\. .*1 item could not be moved\.$'
try "a part that was not ticked"; pick ProbePart; had "its page" onpage com.probe.part; had "its data" eq "$(places com.probe.part)" 6; tap 'AXCheckBox.*desc="Cache"' 1 0.8; page; rows part; had "the cache is not ticked" grep -qE '^0\|.*Caches/com.probe.part' "$OUT/part-rows.txt"; ask Reset part; had "the question" asks part; go part
did "the settings went" gone "$L/Preferences/com.probe.part.plist"; did "the cache is there" is "$C/com.probe.part/c.bin"; saw "Perch says so" says '^ProbePart is reset, apart from the part that was not ticked\. '

section "A7 a plain uninstall and a plain reset"
try "uninstall"; pick ProbePlain; had "its page" onpage com.probe.plain; had "its data" eq "$(places com.probe.plain)" 6; rows plain; ask Uninstall plain; had "the question" asks plain; go plain; did "the app went" gone $A/ProbePlain.app; saw "all its data went" eq "$(places com.probe.plain)" 0; saw "Perch says so" says '^ProbePlain is in the Trash, with .* MB in all\.$'
try "reset"; pick ProbeFresh; had "its page" onpage com.probe.fresh; had "its data" eq "$(places com.probe.fresh)" 6; ask Reset fresh; had "the question" asks fresh; go fresh; did "all its data went" eq "$(places com.probe.fresh)" 0; saw "the app stays" is $A/ProbeFresh.app; saw "Perch says it is reset" says '^ProbeFresh is reset\. .* MB of its data is in the Trash\.$'

section "A8 a fast second click"
again() { sleep 2.5; page; NOTE=$(python3 $ZD/ui.py note "$SAID" < "$T/page.txt"); echo "    and then: $NOTE"; }
try "two quick clicks on Move to Trash"; pick ProbeTwice; had "its page" onpage com.probe.twice; had "its data" eq "$(places com.probe.twice)" 6; ask Uninstall twice; had "the question" asks twice; N0=$(trash); HOW=clicks; go twice; HOW=one; did "the app went" gone $A/ProbeTwice.app; again; shot twice-then
saw "all its data went" eq "$(places com.probe.twice)" 0; saw "Perch says what went" says '^ProbeTwice is in the Trash, with 2\.[0-9] MB in all\.$'; saw "each part is in the Trash once" eq "$(trash)" $((N0+7))
try "Return twice for a reset"; pick ProbeReturn; had "its page" onpage com.probe.return; had "its data" eq "$(places com.probe.return)" 6; ask Reset return; had "the question" asks return; N0=$(trash); HOW=keys; go return; HOW=one; did "its data went" eq "$(places com.probe.return)" 0; again
saw "the app stays" is $A/ProbeReturn.app; saw "Perch says it is reset" says '^ProbeReturn is reset\. 2\.[0-9] MB of its data is in the Trash\.$'; saw "each part is in the Trash once" eq "$(trash)" $((N0+6))

section "A9 a long note"
try "a reset of which one part is skipped and one cannot go"; pick ProbeWithAVeryLongNameIndeed; had "its page" onpage $LONG; had "its data" eq "$(places $LONG)" 6; ask Reset long; had "the question" asks long; go long; did "the logs went" gone "$L/Logs/$LONG"; did "both others are there" is "$C/$LONG/keep/x"; did "both others are there" is "$AS/$LONG/data.json"
saw "Perch says both" says 'only partly reset\. .*1 item stayed, as your skip list says\. 1 item could not be moved\.$'
source $ZD/c-brew.sh click
