# app: 0.19.0
# os: macos-15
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


section "20 Finder again: F2 as a keyboard sends it"
quit; rm -rf ~/.Trash/* 2>/dev/null
[ -x "$T/bits" ] || swiftc -O "$ZD/bits.swift" -o "$T/bits" 2>&1 | grep error:
F="$HOME/FinderTest"; mkdir -p "$F"
fdo() { guard 20 osascript -e "tell application \"Finder\" to $1" 2>&1; }
fsel() { fdo "select (POSIX file \"$1\" as alias)" >/dev/null; sleep 0.4; }
fopen() { osascript -e 'tell application "Finder" to activate' -e "tell application \"Finder\" to open (POSIX file \"$1\" as alias)" -e 'tell application "Finder" to set bounds of front window to {300,120,1300,700}' -e "tell application \"Finder\" to set current view of front window to ${2:-list view}" >/dev/null 2>&1; sleep 1.2; }
fclose() { fdo "close every window" >/dev/null; sleep 0.4; }
fwhere() { fdo "return POSIX path of (target of front window as alias)"; }
fset() { rm -rf "$F"; mkdir -p "$F/box" "$F/inner/deep"; local n; for n in alpha beta gamma; do echo "$n" > "$F/$n.txt"; done; echo old > "$F/box/alpha.txt"; }
ls1() { (cd "$1" && find . -mindepth 1 | sort | tr '\n' ' '); echo; }
trash() { ls -A ~/.Trash | tr '\n' ' '; echo; }
goto() { sleep 1.5; shot "$2"; puppet key cmd+shift+g; sleep 1; puppet type "$1"; sleep 0.8; puppet key return; sleep 1.2; puppet key return; sleep 1.8; }
fpos() { AXAPP=Finder puppet find "$1" | grep -E 'AXTextField|AXStaticText|AXImage' | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk '$1>200 && $2>100 {print int($1+$3/2), int($2+$4/2); exit}'; }
OPTS="finder.cut finder.returnOpens finder.deleteTrash finder.escUp finder.pasteAsFile finder.reopenTab finder.quitCloses files.renameKey finder.moveCopy"
fset; on $OPTS; start; closewin
for v in "list view" "icon view" "column view"; do echo "-- F2, a name, two times Delete, in $v"; fset; sleep 0.5; fopen "$F" "$v"; fsel "$F/alpha.txt"; puppet key fn+f2; sleep 0.8; puppet type "omega12"; puppet key delete delete; puppet key return; sleep 0.8; ls1 "$F"; trash; done
echo "-- how soon after F2 a Delete goes to the name"
for gap in 0 0.03 0.06 0.1 0.15 0.25; do fset; sleep 0.6; fopen "$F"; fsel "$F/alpha.txt"; "$T/bits" quickfn 120 51 $gap; sleep 1; [ -e "$F/alpha.txt" ] && echo "gap $gap: the file is there" || echo "gap $gap: THE FILE IS GONE"; puppet key esc; sleep 0.3; done; trash
echo "-- the same with ⇧Return"
for gap in 0 0.03 0.06; do fset; sleep 0.6; fopen "$F"; fsel "$F/alpha.txt"; "$T/bits" quickshift 36 51 $gap; sleep 1; [ -e "$F/alpha.txt" ] && echo "gap $gap: the file is there" || echo "gap $gap: THE FILE IS GONE"; puppet key esc; sleep 0.3; done; trash
echo "-- Esc in a rename, ⌘V in a rename"
fset; fopen "$F"; fsel "$F/gamma.txt"; puppet key shift+return; sleep 0.7; puppet type "zzz"; puppet key esc; sleep 0.6; ls1 "$F"; fwhere
fopen "$F"; fsel "$F/beta.txt"; printf 'pasted' | pbcopy; puppet key shift+return; sleep 0.7; puppet key cmd+a; puppet key cmd+v; sleep 0.4; puppet key return; sleep 0.8; ls1 "$F"
echo "-- on the desktop"
echo d > "$HOME/Desktop/desk.txt"; fclose; sleep 1; fdo "select (POSIX file \"$HOME/Desktop/desk.txt\" as alias)" >/dev/null; puppet key shift+return; sleep 0.8; puppet type "desk12"; puppet key delete delete; puppet key return; sleep 0.8; echo "desktop: $(ls ~/Desktop | tr '\n' ' ')"

section "21 questions and menus of Finder, with the options on and off"
menus() {
  echo "-- $1: a question about the same name, then Esc"; fset; fclose; fopen "$F"; fsel "$F/alpha.txt"; puppet key cmd+c; sleep 0.8; fopen "$F/box"; puppet key cmd+v; sleep 1.5; AXAPP=Finder puppet find Stop --role AXButton | head -1; puppet key esc; sleep 1; shot "$1-question-esc"; AXAPP=Finder puppet count Stop --role AXButton
  echo "-- $1: then Return"; [ "$(AXAPP=Finder puppet count Stop --role AXButton)" = 0 ] && { puppet key cmd+v; sleep 1.5; }; puppet key return; sleep 1.2; shot "$1-question-return"; AXAPP=Finder puppet count Stop --role AXButton; ls1 "$F"; AXAPP=Finder puppet axpress Stop --role AXButton >/dev/null 2>&1; sleep 0.8
  echo "-- $1: a menu, then Esc"; fset; fclose; fopen "$F"; fsel "$F/alpha.txt"; c=$(fpos alpha.txt); echo "alpha at $c"; puppet rclick $c; sleep 1; shot "$1-menu"; puppet key esc; sleep 0.8; shot "$1-menu-esc"; fwhere
  echo "-- $1: a menu, an item, Return"; puppet key esc; sleep 0.4; fopen "$F"; fsel "$F/alpha.txt"; puppet rclick $c; sleep 1; puppet type "dup"; sleep 0.5; shot "$1-menu-item"; puppet key return; sleep 1.5; ls1 "$F"; puppet key esc; sleep 0.4
}
menus on
echo "-- cut, the question answered with Stop, then ⌘V again"
fset; fclose; fopen "$F"; fsel "$F/alpha.txt"; puppet key cmd+x; sleep 0.8; fopen "$F/box"; puppet key cmd+v; sleep 1.5; AXAPP=Finder puppet axpress Stop --role AXButton; sleep 1; puppet key cmd+v; sleep 1.5; shot cut-again; AXAPP=Finder puppet axpress "Keep Both" --role AXButton; sleep 1; ls1 "$F"

section "22 move and copy, once more"
fset; fclose; fopen "$F"; fsel "$F/gamma.txt"; puppet key ctrl+opt+shift+m; goto "$F" same; shot same-after; ls1 "$F"
fset; blob "$F/inner/deep/big.bin" 5000000; blob "$F/inner/a.bin" 5000000; fopen "$F"; fsel "$F/inner"; puppet key ctrl+opt+shift+c; goto "$F/inner/deep" inside; shot inside-after; sleep 3; find "$F/inner" | wc -l; find "$F/inner" -name '*.bin' | wc -l; du -sh "$F/inner"; du -shA "$F/inner"
echo "-- a name with a line break"
fset; printf 'one' > "$F/gam"; printf 'two' > "$F/gam
ma"; fopen "$F"; fdo "select (every item of folder \"FinderTest\" of home whose name contains (ASCII character 10))"; fdo "return count of (selection as list)"; puppet key ctrl+opt+shift+m; goto "$F/box" break; ls "$F" "$F/box" | cat -v; cat "$F/box/gam"

section "23 closed windows and New File"
fset; fclose; fopen "$F"; sleep 2; fopen "$F/box"; sleep 2; fdo "return count of Finder windows"; puppet key cmd+w; sleep 2; puppet key cmd+shift+t; sleep 1.5; shot reopen-one; fdo "return count of Finder windows"; fwhere
fclose; sleep 1; fopen "$F/box"; sleep 2; puppet key cmd+w; sleep 2; puppet key cmd+shift+t; sleep 1; shot reopen-last; sleep 1; fdo "return count of Finder windows"
quit; off $OPTS; start; pane Finder 1; flip "Add New File to Finder's menu"; shot new-file-on; sleep 2; pluginkit -m -i dev.perch.Perch.FinderSync; closewin; fset; fclose; fopen "$F" "icon view"; sleep 2; puppet rclick 1200 640; sleep 2; shot new-file-menu; p=$(AXAPP=Finder puppet find "New File" --exact | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk '{print int($1+$3/2), int($2+$4/2); exit}'); echo "New File at $p"
if [ -n "$p" ]; then puppet move $p; sleep 1; shot new-file-kinds; AXAPP=Finder puppet clickon "Markdown" --exact; sleep 2; ls1 "$F"; puppet type "notes"; puppet key return; sleep 0.8; ls1 "$F"; shot new-file-made; else puppet key esc; fi
menus off
quit
section "end"
cpu; crashes; head -30 "$OUT/perch-err.log"
