# Files moved from Finder: Move To, Copy To, cut and paste.
F="$HOME/FinderTest"; mkdir -p "$F"
fdo() { guard 20 osascript -e "tell application \"Finder\" to $1" 2>&1; }
fsel() { fdo "select (POSIX file \"$1\" as alias)" >/dev/null; sleep 0.4; }
fopen() { osascript -e 'tell application "Finder" to activate' -e "tell application \"Finder\" to open (POSIX file \"$1\" as alias)" -e 'tell application "Finder" to set bounds of front window to {300,120,1300,700}' -e "tell application \"Finder\" to set current view of front window to list view" >/dev/null 2>&1; sleep 1.2; }
fclose() { fdo "close every window" >/dev/null; sleep 0.4; }
fset() { rm -rf "$F"; mkdir -p "$F/box" "$F/inner/deep"; local n; for n in alpha beta gamma; do echo "$n" > "$F/$n.txt"; done; echo old > "$F/box/alpha.txt"; echo deep > "$F/inner/deep/d.txt"; fclose; fopen "$F"; }
ls1() { (cd "$1" && find . -mindepth 1 -not -name .DS_Store | sort | tr '\n' ' '); echo; }
chosen() { [ "$(fdo 'return (count of (selection as list))')" = "$1" ]; }
# the panel that chooses a folder is a window of Perch or of the service that draws it
panel() { puppet windows | grep -E '^(Perch|Open and Save|com.apple.appkit)' | grep -qE ' ([6-9][0-9][0-9]|1[01][0-9][0-9])x([4-7][0-9][0-9])\]'; }
# goto FOLDER NAME: chooses that folder in the panel. WENT is 11 when the panel was open and then closed, NOTE what Perch says after it
goto() { local i on=0 off=0; WENT=00; NOTE=""; for i in 1 2 3 4 5 6 7 8; do sleep 0.5; panel && { on=1; break; }; done; [ $on = 1 ] || { shot "$2-nopanel"; return; }
  sleep 0.8; printf '%s' "$1" | pbcopy; puppet key cmd+shift+g; sleep 1.3; puppet key cmd+a; puppet key cmd+v; sleep 1.1; puppet key return; sleep 1.3; shot "$2-there"; puppet key return
  for i in 1 2 3 4 5 6 7 8; do sleep 0.2; dump > "$T/say.txt"; NOTE=$(python3 $ZD/ui.py note 'Nothing was|Moved [0-9]|Copied [0-9]|already in|cannot go' < "$T/say.txt"); [ -n "$NOTE" ] && break; done
  shot "$2-after"; NOTE=$(grep AXStaticText "$T/say.txt" | grep -E 'Nothing was|Moved [0-9]|Copied [0-9]|already in|cannot go' | sed -E 's/.*value="//; s/"? \[.*//' | sort -u | tr '\n' ' '); echo "    says: $NOTE"; [ -n "$NOTE" ] && HEAR=1
  panel || off=1; WENT=$on$off; if [ $off = 0 ]; then echo "the panel is still open"; puppet key esc esc; fi; sleep 1.2; }
HEAR=0
words() { if [ $HEAR = 1 ]; then saw "$1" says "$2"; else echo "  the notices cannot be read here, see the picture: $1"; fi; }
MOVE=ctrl+opt+shift+m; COPY=ctrl+opt+shift+c

section "C1 Move To and Copy To"
on finder.moveCopy finder.cut; start; closewin
try "to another folder"; fset; fsel "$F/gamma.txt"; had "it is chosen" chosen 1; puppet key $MOVE; goto "$F/box" other; did "the panel took the folder" eq $WENT 11; ls1 "$F"; saw "it is there, and only there" eq "$(ls1 "$F")" "./alpha.txt ./beta.txt ./box ./box/alpha.txt ./box/gamma.txt ./inner ./inner/deep ./inner/deep/d.txt "
ALL="./alpha.txt ./beta.txt ./box ./box/alpha.txt ./gamma.txt ./inner ./inner/deep ./inner/deep/d.txt "
ln -sfn "$F" "$HOME/FinderLink"; CAPS="$HOME/FINDERTEST"
for w in "itself|$F" "through a link|$HOME/FinderLink" "in capitals|$CAPS"; do try "to the folder it is in, ${w%%|*}"; fset; fsel "$F/gamma.txt"; had "it is chosen" chosen 1; puppet key $MOVE; goto "${w#*|}" "same-${w%%[ |]*}"; did "the panel took the folder" eq $WENT 11; saw "nothing changed its name" eq "$(ls1 "$F")" "$ALL"; words "Perch says it is already there" 'already in|Nothing was moved'; done
for w in inner inner/deep; do try "a folder copied into $w"; fset; blob "$F/inner/a.bin" 3000000; fsel "$F/inner"; had "it is chosen" chosen 1; puppet key $COPY; goto "$F/$w" "into-$(basename $w)"; did "the panel took the folder" eq $WENT 11; sleep 1.5; saw "nothing was put inside it" eq "$(find "$F/inner" | wc -l | tr -d ' ')" 4; words "Perch says so" 'cannot go into itself|Nothing was copied'; done
try "a folder moved into itself"; fset; fsel "$F/inner"; had "it is chosen" chosen 1; puppet key $MOVE; goto "$F/inner/deep" into-move; did "the panel took the folder" eq $WENT 11; saw "it stays as it was" eq "$(ls1 "$F")" "$ALL"
try "a name with a line break"; fset; printf 'one' > "$F/gam"; printf 'two' > "$F/gam
ma"; sleep 0.5; fdo "select (every item of folder \"FinderTest\" of home whose name contains (ASCII character 10))" >/dev/null; sleep 0.5; had "it is chosen" chosen 1; puppet key $MOVE; goto "$F/box" break; did "the panel took the folder" eq $WENT 11
saw "that file moved, with its name" eq "$(cat "$F/box/gam
ma" 2>/dev/null)" two; saw "the file with half its name stays" eq "$(cat "$F/gam" 2>/dev/null)" one; saw "nothing else went" gone "$F/box/gam"
DISK=/Volumes/ProbeDisk; hdiutil create -size 3g -type SPARSE -fs APFS -volname ProbeDisk "$T/disk" >/dev/null 2>&1; hdiutil attach "$T/disk.sparseimage" -nobrowse >/dev/null 2>&1; mkdir -p $DISK/far
try "to another volume"; fset; blob "$F/far.bin" 5000000; S=$(md5 -q "$F/far.bin"); fsel "$F/far.bin"; had "it is chosen" chosen 1; had "the volume is there" is $DISK/far; puppet key $MOVE; goto $DISK/far far; did "the panel took the folder" eq $WENT 11; sleep 1; saw "it is there whole" eq "$(md5 -q $DISK/far/far.bin)" "$S"; saw "and no longer here" gone "$F/far.bin"

section "C2 cut and paste"
asking() { AXAPP=Finder puppet ax Finder 12 | grep -qE "already exists"; }
waitask() { local i; for i in 1 2 3 4 5 6 7 8; do asking && return 0; sleep 0.4; done; return 1; }
answer() { AXAPP=Finder puppet axpress "$1" --role AXButton; sleep 1.2; }
for t in 1 2; do
try "cut, Stop, paste again, Keep Both ($t)"; fset; fsel "$F/alpha.txt"; had "it is chosen" chosen 1; puppet key cmd+x; sleep 0.8; [ $t = 1 ] && shot cut-notice; fopen "$F/box"; puppet key cmd+v; did "Finder asks" waitask; answer Stop; did "it is still there after Stop" is "$F/alpha.txt"; puppet key cmd+v; did "Finder asks again" waitask; shot "again$t"; answer "Keep Both"; sleep 0.5; ls1 "$F"
did "a second one is in the folder" is "$F/box/alpha 2.txt"; saw "it is gone from the old folder" gone "$F/alpha.txt"; saw "its text is the same" eq "$(cat "$F/box/alpha 2.txt")" alpha; saw "the other stays" eq "$(cat "$F/box/alpha.txt")" old
try "the next paste copies ($t)"; fopen "$F/inner"; had "the moved file is there" is "$F/box/alpha 2.txt"; puppet key cmd+v; sleep 1.5; ls1 "$F"; saw "nothing was lost" is "$F/box/alpha 2.txt"
done
for t in 1 2; do try "paste pressed twice quickly ($t)"; fset; fsel "$F/beta.txt"; had "it is chosen" chosen 1; puppet key cmd+x; sleep 0.8; fopen "$F/inner"; puppet key cmd+v cmd+v; sleep 2; shot "twice$t"; asking && answer Stop; ls1 "$F"; did "it went to the folder" is "$F/inner/beta.txt"; saw "its text is the same" eq "$(cat "$F/inner/beta.txt")" beta; saw "it is there once" eq "$(find "$F" -name 'beta*' | wc -l | tr -d ' ')" 1; done
try "a second paste during a long move"; fset; { head -c 1000000 /dev/urandom; dd if=/dev/zero bs=1m count=1800 2>/dev/null; } > "$F/long.bin"; S=$(md5 -q "$F/long.bin"); fsel "$F/long.bin"; had "it is chosen" chosen 1; puppet key cmd+x; sleep 0.8; fopen $DISK/far; puppet key cmd+v; sleep 0.5; [ -e "$F/long.bin" ] && BUSY=1 || BUSY=0; puppet key cmd+v; shot during; did "the move was still going" eq $BUSY 1
for i in $(seq 1 40); do sleep 1; [ -e "$F/long.bin" ] || break; done; sleep 2; shot long-after; ls -la "$F" $DISK/far
H=$(for f in "$F/long.bin" $DISK/far/long.bin; do [ -f "$f" ] && md5 -q "$f"; done); saw "the file is whole in one place at least" has "$H" "$S"; AXAPP=Finder puppet ax Finder 12 | grep -E 'AXStaticText|AXButton "' | grep -iE "use|stop|ok|cancel|can’t" | head -5; for b in Stop OK Cancel; do AXAPP=Finder puppet axpress $b --role AXButton >/dev/null 2>&1; done

section "C3 cut in Documents asks nothing new"
SYS="/Library/Application Support/com.apple.TCC/TCC.db"; USR="$HOME/Library/Application Support/com.apple.TCC/TCC.db"
quit; sudo sqlite3 "$SYS" "DELETE FROM access WHERE client='dev.perch.Perch' AND service='kTCCServiceSystemPolicyAllFiles'"; sqlite3 "$USR" "DELETE FROM access WHERE client='dev.perch.Perch' AND service LIKE 'kTCCServiceSystemPolicy%'"; sudo killall tccd; killall tccd; sleep 1
questions() { puppet windows UserNotificationCenter | grep -c '#'; }
put "$HOME/Documents/ProbeCut/cut.txt" "cut me"; mkapp "$HOME/Applications/ProbeReader.app" com.probe.reader
start; closewin; sleep 2; shot docs-start; echo "questions on screen: $(questions)"
for i in 1 2 3; do [ "$(questions)" = 0 ] && break; AXAPP=UserNotificationCenter puppet axpress "Don’t Allow" --role AXButton; sleep 1; done
try "cut in Documents"; fclose; fopen "$HOME/Documents/ProbeCut"; fsel "$HOME/Documents/ProbeCut/cut.txt"; had "it is chosen" chosen 1; had "no question is on screen" eq "$(questions)" 0; puppet key cmd+x; sleep 2.5; shot docs-cut; Q=$(questions); fset; fopen "$F/box"; puppet key cmd+v; sleep 2; Q2=$(questions); shot docs-paste; did "the file moved" is "$F/box/cut.txt"
saw "macOS asked nothing after ⌘X" eq "$Q" 0; saw "nor after ⌘V" eq "$Q2" 0; saw "it is gone from Documents" gone "$HOME/Documents/ProbeCut/cut.txt"
try "for comparison, an app that looks into Documents"; rm -f "$T/read.txt"; open -g "$HOME/Applications/ProbeReader.app" --args --read "$HOME/Documents"; sleep 3; shot docs-reader; did "the app is still waiting for an answer" pgrep -f ProbeReader; saw "this Mac does ask" not eq "$(questions)" 0; AXAPP=UserNotificationCenter puppet axpress "Don’t Allow" --role AXButton; pkill -f ProbeReader
quit; for s in SystemPolicyAllFiles; do sudo sqlite3 "$SYS" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCService$s','dev.perch.Perch',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; done; sudo killall tccd; killall tccd

section "C4 what AirDrop brings"
off finder.moveCopy finder.cut; on files.airdropMove; mkdir -p "$HOME/Received"
drop() { put "$T/drop/$1" "a photo"; xattr -w com.apple.quarantine "0083;6770a000;sharingd;AB0C1D2E-0000-4000-8000-000000000001" "$T/drop/$1"; mv "$T/drop/$1" "$HOME/Downloads/$1"; sleep 4; }
defaults write $D files.airdropFolder "$HOME/Received"; start; closewin; sleep 1
try "to a folder of its own"; drop "one.jpg"; ls "$HOME/Downloads" "$HOME/Received"; saw "it is in that folder" is "$HOME/Received/one.jpg"; WORKS=$([ -e "$HOME/Received/one.jpg" ] && echo 1 || echo 0); quit
defaults write $D files.airdropFolder "$HOME/Downloads"; start; closewin; sleep 1
try "to Downloads, where it is"; had "arrivals are seen" eq $WORKS 1; drop "two.jpg"; sleep 2; ls "$HOME/Downloads"; saw "it keeps its name" is "$HOME/Downloads/two.jpg"; saw "there is no other" eq "$(ls "$HOME/Downloads" | grep -c two)" 1; quit; off files.airdropMove files.airdropFolder
fclose
