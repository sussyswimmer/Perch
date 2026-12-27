# app: 0.19.0
# os: macos-26
# minutes: 40
source .github/app-test/zones/cleaner/tools.sh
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
flip() { puppet hoveron "$1" --exact --role AXStaticText >/dev/null || { echo "no option $1"; return 1; }; sleep 0.4; local p; p=$(dump | awk -v t="value=\"$1\"" 'index($0,t){f=1;next} f&&/AXSwitch/{print;exit}' | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk '{print int($1+$3/2), int($2+$4/2)}'); [ -n "$p" ] || { echo "no switch $1"; return 1; }; puppet click $p; echo "flipped $1 at $p"; sleep 0.8; }
on() { local k; for k in "$@"; do defaults write $D "$k" -bool true; done; }
off() { local k; for k in "$@"; do defaults delete $D "$k" 2>/dev/null; done; }

section "0 what macOS itself does"
guard 40 "$T/bits" files "$HOME/bits-files"
osascript -e 'tell application "Finder" to return name of startup disk'

section "1 every Finder option on"
fset; quit
on finder.cut finder.returnOpens finder.deleteTrash finder.escUp finder.pasteAsFile finder.reopenTab finder.quitCloses files.renameKey finder.invert finder.moveCopy finder.newFile finder.middleClick
start; closewin
fopen "$F"; puppet front; shot finder
echo "-- F2, a new name, two times Delete"
fsel "$F/alpha.txt"; puppet key f2; sleep 0.7; puppet type "omega12"; puppet key delete delete; puppet key return; sleep 0.8; ls1 "$F"; trash
echo "-- ⇧Return, cut and paste of text inside the name"
fsel "$F/beta.txt"; puppet key shift+return; sleep 0.7; puppet key cmd+a; puppet key cmd+x; sleep 0.4; puppet type "x-"; puppet key cmd+v; sleep 0.3; puppet key return; sleep 0.8; ls1 "$F"; trash; echo "clipboard: $(pbpaste)"
echo "-- Esc during a rename"
fsel "$F/gamma.txt"; puppet key f2; sleep 0.7; puppet type "zzz"; puppet key esc; sleep 0.6; ls1 "$F"; fwhere
for v in "icon view" "column view"; do
  echo "-- the same in $v"; fset; sleep 0.5; fopen "$F" "$v"
  fsel "$F/alpha.txt"; puppet key f2; sleep 0.7; puppet type "omega12"; puppet key delete delete; puppet key return; sleep 0.8; ls1 "$F"; trash
done
echo "-- how soon after F2 a Delete goes to the name"
for gap in 0 0.05 0.1 0.2 0.35; do fset; sleep 0.6; fopen "$F"; fsel "$F/alpha.txt"; "$T/bits" quick 120 51 $gap; sleep 0.8; [ -e "$F/alpha.txt" ] && echo "gap $gap: the file is there" || echo "gap $gap: THE FILE IS GONE"; puppet key esc; sleep 0.3; ls1 "$F"; done; trash
echo "-- how soon after ⇧Return"
for gap in 0 0.05 0.1 0.2 0.35; do fset; sleep 0.6; fopen "$F"; fsel "$F/alpha.txt"; "$T/bits" quickshift 36 51 $gap; sleep 0.8; [ -e "$F/alpha.txt" ] && echo "gap $gap: the file is there" || echo "gap $gap: THE FILE IS GONE"; puppet key esc; sleep 0.3; done
echo "-- Delete in the search field"
fset; fopen "$F"; fsel "$F/alpha.txt"; puppet key cmd+f; sleep 1; puppet type "abc"; puppet key delete; sleep 1; ls1 "$F"; shot search; puppet key esc; sleep 0.5; puppet key esc; sleep 0.5
echo "-- Quick Look, then Delete, Return and Esc"
fclose; fopen "$F"; fsel "$F/alpha.txt"; puppet key space; sleep 1.5; shot quicklook; puppet windows | grep -v Perch | head -5; puppet key delete; sleep 0.6; ls1 "$F"; puppet key esc; sleep 0.8; fwhere
echo "-- an open menu: Esc, and Return on an item"
fsel "$F/alpha.txt"; c=$(AXAPP=Finder puppet center "alpha.txt" 2>/dev/null); echo "alpha at $c"; puppet rclick $c; sleep 1; shot menu; puppet key esc; sleep 0.8; shot menu-after-esc; fwhere
puppet rclick $c; sleep 1; puppet type "dup"; sleep 0.4; puppet key return; sleep 1.5; ls1 "$F"; shot menu-after-return; puppet key esc; sleep 0.4
echo "-- Return opens, Esc goes up, Delete trashes"
fclose; fopen "$F"; fsel "$F/inner"; puppet key return; sleep 1; fwhere; puppet key esc; sleep 1; fwhere; fsel "$F/gamma.txt"; puppet key delete; sleep 1; ls1 "$F"; trash
echo "-- on the desktop"
echo d > "$HOME/Desktop/desk.txt"; fclose; sleep 1; fdo "select (POSIX file \"$HOME/Desktop/desk.txt\" as alias)"; puppet key f2; sleep 0.7; puppet type "desk12"; puppet key delete delete; puppet key return; sleep 0.8; ls ~/Desktop; fdo "select every item of desktop" >/dev/null; puppet key delete; sleep 1; ls ~/Desktop

section "2 cut and paste"
echo "-- same name at the target, the question is cancelled, then ⌘V again"
fset; fclose; fopen "$F"; fsel "$F/alpha.txt"; puppet key cmd+x; sleep 0.8; shot cut; fopen "$F/box"; puppet key cmd+v; sleep 1.5; shot same-name; puppet key esc; sleep 1; ls1 "$F"
puppet key cmd+v; sleep 1.5; shot same-name-2; AXAPP=Finder puppet axpress "Keep Both" --role AXButton; sleep 1; ls1 "$F"
echo "-- a folder into itself"
fset; fclose; fopen "$F"; fsel "$F/inner"; puppet key cmd+x; sleep 0.8; fopen "$F/inner"; puppet key cmd+v; sleep 1.5; shot into-itself; puppet key return; sleep 0.5; puppet key esc; ls1 "$F"
echo "-- cut, then another file is copied"
fset; fclose; fopen "$F"; fsel "$F/beta.txt"; puppet key cmd+x; sleep 0.8; fsel "$F/gamma.txt"; puppet key cmd+c; sleep 0.5; fopen "$F/box"; puppet key cmd+v; sleep 1.2; ls1 "$F"
echo "-- to another volume"
hdiutil create -size 20m -fs APFS -volname PROBEVOL "$HOME/probevol.dmg" -quiet; hdiutil attach "$HOME/probevol.dmg" -quiet; sleep 1
fset; fclose; fopen "$F"; fsel "$F/beta.txt"; puppet key cmd+x; sleep 0.8; fopen /Volumes/PROBEVOL; puppet key cmd+v; sleep 2; ls1 "$F"; ls /Volumes/PROBEVOL
echo "-- a plain cut and paste, and the same with Perch gone in between"
fset; fclose; fopen "$F"; fsel "$F/beta.txt"; puppet key cmd+x; sleep 0.8; fopen "$F/box"; puppet key cmd+v; sleep 1.2; ls1 "$F"
fset; fclose; fopen "$F"; fsel "$F/beta.txt"; puppet key cmd+x; sleep 0.8; quit; fopen "$F/box"; puppet key cmd+v; sleep 1.2; ls1 "$F"; start; closewin

section "3 move to, copy to, invert, paste as a file, reopen"
goto() { sleep 1.5; shot "$2"; puppet key cmd+shift+g; sleep 1; puppet type "$1"; sleep 0.8; puppet key return; sleep 1.2; puppet key return; sleep 1.8; }
fset; fclose; fopen "$F"; fsel "$F/beta.txt"; puppet key ctrl+opt+shift+m; goto "$F/box" move-panel; ls1 "$F"
echo "-- to the folder it is in"
fopen "$F"; fsel "$F/gamma.txt"; puppet key ctrl+opt+shift+m; goto "$F" move-same; ls1 "$F"
echo "-- a folder copied into itself"
fopen "$F"; fsel "$F/inner"; puppet key ctrl+opt+shift+c; goto "$F/inner" copy-inside; sleep 3; find "$F/inner" | wc -l; find "$F/inner" | tail -2 | cut -c1-300; shot copy-inside-after
echo "-- a name with a line break"
fset; printf 'one' > "$F/gam"; printf 'two' > "$F/gam
ma"; fopen "$F"; osascript -e "tell application \"Finder\" to select (every item of (POSIX file \"$F\" as alias) whose name contains return or name contains linefeed)" >/dev/null 2>&1; sleep 0.4; puppet key ctrl+opt+shift+m; goto "$F/box" move-break; ls "$F" "$F/box" | cat -v
echo "-- invert"
fset; fclose; fopen "$F"; fsel "$F/beta.txt"; puppet key ctrl+opt+cmd+a; sleep 1.2; fdo "return name of (selection as list)"; fdo "return count of (selection as list)"
echo "-- text and ⌘V"
printf 'hello there' | pbcopy; puppet key cmd+v; sleep 1.8; ls1 "$F"; puppet key esc; sleep 0.5
echo "-- text and ⌘V in a name"
fopen "$F"; fsel "$F/beta.txt"; puppet key f2; sleep 0.7; puppet key cmd+a; puppet key cmd+v; sleep 0.4; puppet key return; sleep 0.8; ls1 "$F"
echo "-- a closed window comes back"
fclose; fopen "$F/box"; sleep 1.5; puppet key cmd+w; sleep 1.5; fdo "return count of Finder windows"; puppet key cmd+shift+t; sleep 1.5; fdo "return count of Finder windows"; fwhere; puppet key cmd+q; sleep 1; fdo "return count of Finder windows"

section "4 New File"
pluginkit -m -i dev.perch.Perch.FinderSync; pane Finder 1; shot finder-pane; detail | tail -40; closewin
fset; fclose; fopen "$F" "icon view"; sleep 1; puppet rclick 1200 640; sleep 1.5; shot new-file-menu; AXAPP=Finder puppet find "New File" | head -3; puppet key esc
defaults read com.apple.finder FXICloudDriveDesktop 2>/dev/null
section "end"
cpu; crashes; head -30 "$OUT/perch-err.log"; quit
