# app: 0.19.0
# os: macos-26
# minutes: 40
source .github/app-test/zones/cleaner/tools.sh
C="$HOME/Library/Caches"; L="$HOME/Library"

section "4 things for the real cleanup"
blob "$C/ProbeSwap/a.bin" 3000000
put "$HOME/Documents/Precious/thesis.txt"; blob "$HOME/Documents/Precious/photo.bin" 2000000
blob "$C/ProbeLinks/a.bin" 3000000; put "$HOME/Documents/Precious2/letter.txt"; ln -s "$HOME/Documents/Precious2" "$C/ProbeLinks/link"
blob "$C/ProbeSkip/keep/k.bin" 3000000; blob "$C/ProbeSkip/other/o.bin" 3000000
blob "$HOME/Documents/hard.bin" 30000000; mkdir -p "$C/ProbeHard"; ln "$HOME/Documents/hard.bin" "$C/ProbeHard/h.bin"
blob "$C/ProbeLocked/big.bin" 40000000; blob "$C/ProbeLocked/small.bin" 2000000; chflags uchg "$C/ProbeLocked/big.bin"
blob "$C/BraveSoftware/Brave-Browser/c.bin" 5000000
blob "$C/com.probe.open/c.bin" 5000000
blob "$C/a \"quote\" and
line/x.bin" 3000000
put "$C/pypoetry/virtualenvs/my-project-py3.12/bin/python"; blob "$C/pypoetry/virtualenvs/my-project-py3.12/lib/site.bin" 4000000
deep="$C/ProbeDeep"; mkdir -p "$deep"; (cd "$deep"; for i in $(seq 1 60); do mkdir "level-with-a-long-name-$i" && cd "level-with-a-long-name-$i"; done; head -c 3000000 /dev/urandom > d.bin)
blob "$L/Logs/ProbeLog/p.log" 3000000
mkapp "$HOME/Applications/Brave Browser.app" com.brave.Browser; mkapp "$HOME/Applications/ProbeOpen.app" com.probe.open
open "$HOME/Applications/Brave Browser.app"; open "$HOME/Applications/ProbeOpen.app"; sleep 2
defaults write $D cleanup.ignore "~/Library/Caches/ProbeSkip/keep"
guard 300 "$P" --cleanup-dry-run > "$OUT/dry-real.json" 2>"$OUT/err.txt"; tail -1 "$OUT/err.txt"; rowsof < "$OUT/dry-real.json"

section "5 the real cleanup, by clicking"
start; cleaner; shot cleaner-first
tap 'AXButton desc="Scan"' 1 1; waitfor 'AXButton desc="Review"' 300; shot cleaner-summary; detail | head -60
tap 'AXButton desc="Review"' 1 1.5; shot cleaner-list; detail | head -90
rm -rf "$C/ProbeSwap"; ln -s "$HOME/Documents/Precious" "$C/ProbeSwap"; echo "swapped one folder for a link"
tap 'AXButton desc="Move to Trash…"' 1 1.5; shot cleaner-sheet; dump | grep -A60 AXSheet | grep AXStaticText | head -50
tap 'AXButton desc="Move to Trash"' 1 2; waitfor 'Moved ' 240; detail | grep -i "moved"; shot cleaner-after
echo "-- on the disk now"
there "$HOME/Documents/Precious/thesis.txt" "$HOME/Documents/Precious/photo.bin" "$HOME/Documents/Precious2/letter.txt" "$C/ProbeLinks/a.bin" "$C/ProbeSkip/keep/k.bin" "$C/ProbeSkip/other/o.bin" "$HOME/Documents/hard.bin" "$C/ProbeLocked/big.bin" "$C/ProbeLocked/small.bin" "$C/BraveSoftware/Brave-Browser/c.bin" "$C/com.probe.open/c.bin" "$C/pypoetry/virtualenvs" "$C/ProbeDeep" "$L/Logs/ProbeLog/p.log" "$C/ProbeSwap"
echo "-- in the Trash"; ls -la ~/.Trash | head -80
pgrep -fl "Brave Browser" | head -2

section "6 apps for the uninstaller"
osascript -e 'tell application id "com.brave.Browser" to quit' 2>/dev/null; pkill -f "Brave Browser.app"; pkill -f ProbeOpen.app
A=/Applications
full() { # full ID NAME: what an app leaves
  put "$L/Application Support/$1/data.json"; blob "$C/$1/c.bin" 2000000; plistfile "$L/Preferences/$1.plist"
  put "$L/HTTPStorages/$1/x"; put "$L/WebKit/$1/x"; blob "$L/Logs/$1/l.log" 100000; put "$L/Saved Application State/$1.savedState/w"
  put "$L/Application Support/$2/by-name"
}
seen() { there "$1" "$L/Application Support/$2/data.json" "$C/$2" "$L/Preferences/$2.plist" "$L/HTTPStorages/$2" "$L/WebKit/$2" "$L/Logs/$2" "$L/Saved Application State/$2.savedState" "$L/Application Support/$3/by-name"; }
mkapp $A/ProbeOne.app com.probe.one; full com.probe.one ProbeOne
agent "$L/LaunchAgents/com.probe.one.helper.plist" com.probe.one.helper "$A/ProbeOne.app/Contents/MacOS/ProbeOne"
mkapp $A/ProbeRoot.app com.probe.root; full com.probe.root ProbeRoot; sudo chown -R root:wheel $A/ProbeRoot.app
mkapp $A/ProbeTwin.app com.probe.twin 2.0; full com.probe.twin ProbeTwin; mkapp "$HOME/Applications/ProbeTwin-old.app" com.probe.twin 1.0
mkapp $A/ProbeSuite.app com.probe.suite; full com.probe.suite ProbeSuite; mkapp $A/ProbeSuiteBeta.app com.probe.suite.beta
plistfile "$L/Preferences/ByHost/com.probe.suite.beta.0F1E2D3C-1111-2222-3333-444455556666.plist"; put "$L/Group Containers/group.com.probe.suite.beta/x"
agent "$L/LaunchAgents/com.probe.suite.beta.agent.plist" com.probe.suite.beta.agent "/usr/bin/true"
mkapp $A/ProbeLate.app com.probe.late; full com.probe.late ProbeLate
mkapp $A/ProbeReset.app com.probe.reset; full com.probe.reset ProbeReset; chflags uchg "$L/Application Support/com.probe.reset/data.json" "$L/Application Support/com.probe.reset"
mkapp "$HOME/Tools/ProbeLink.app" com.probe.link; full com.probe.link ProbeLink; ln -sfn "$HOME/Tools/ProbeLink.app" $A/ProbeLink.app
mkdir -p "$L/Containers/com.probe.one/Data" && put "$L/Containers/com.probe.one/Data/state"; ls -d "$L/Containers/com.probe.one"
sleep 1; apps_open; shot apps-list; dump | grep 'AXButton desc="Probe'
move() { shot "$1-sheet"; dump | grep -A60 AXSheet | grep AXStaticText | sed 's/ \[.*//' | head -40; tap 'AXButton desc="Move to Trash"' 1 3; shot "$1-after"; detail | grep -E "Trash|reset|could|password|Quit" ; }

section "7 a plain uninstall"
choose ProbeOne; shot one; detail | sed -n '/ProbeOne/,$p' | head -60; tap 'AXButton desc="Uninstall…"' 1 1.5; move one; seen $A/ProbeOne.app com.probe.one ProbeOne; there "$L/LaunchAgents/com.probe.one.helper.plist" "$L/Containers/com.probe.one"
section "8 an app a .pkg installed: it belongs to root"
choose ProbeRoot; tap 'AXButton desc="Uninstall…"' 1 1.5; move root; seen $A/ProbeRoot.app com.probe.root ProbeRoot
section "9 two copies of one app: the old one is uninstalled"
choose ProbeTwin-old; shot twin; tap 'AXButton desc="Uninstall…"' 1 1.5; move twin; there "$HOME/Applications/ProbeTwin-old.app"; seen $A/ProbeTwin.app com.probe.twin ProbeTwin
section "10 com.probe.suite goes, com.probe.suite.beta stays"
choose ProbeSuite; shot suite; tap 'AXButton desc="Uninstall…"' 1 1.5; move suite; there $A/ProbeSuiteBeta.app "$L/Preferences/ByHost/com.probe.suite.beta.0F1E2D3C-1111-2222-3333-444455556666.plist" "$L/Group Containers/group.com.probe.suite.beta/x" "$L/LaunchAgents/com.probe.suite.beta.agent.plist"
section "11 the app is opened while the question is on screen"
choose ProbeLate; tap 'AXButton desc="Uninstall…"' 1 1.5; open $A/ProbeLate.app; sleep 2; open -a /Applications/Perch.app; sleep 1; puppet front; move late; pgrep -fl ProbeLate; seen $A/ProbeLate.app com.probe.late ProbeLate; pkill -f ProbeLate
section "12 reset, with one folder that cannot go"
choose ProbeReset; tap 'AXButton desc="Reset…"' 1 1.5; move reset; seen $A/ProbeReset.app com.probe.reset ProbeReset
section "13 an app that is a link in Applications"
choose ProbeLink; shot link; detail | sed -n '/com.probe.link/,$p' | head -20; tap 'AXButton desc="Uninstall…"' 1 1.5; move link; seen "$HOME/Tools/ProbeLink.app" com.probe.link ProbeLink; there $A/ProbeLink.app
echo "-- in the Trash"; ls -la ~/.Trash | tail -60

section "end"
cpu; crashes; head -30 "$OUT/perch-err.log"; quit
