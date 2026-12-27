# What the first run could not judge: a file kept beside another of its name, shared folders of apps that are gone, and Documents.
F="$HOME/FinderTest"; mkdir -p "$F"
fdo() { guard 20 osascript -e "tell application \"Finder\" to $1" 2>&1; }
fsel() { fdo "select (POSIX file \"$1\" as alias)" >/dev/null; sleep 0.4; }
fopen() { osascript -e 'tell application "Finder" to activate' -e "tell application \"Finder\" to open (POSIX file \"$1\" as alias)" -e 'tell application "Finder" to set bounds of front window to {300,120,1300,700}' -e "tell application \"Finder\" to set current view of front window to list view" >/dev/null 2>&1; sleep 1.2; }
fclose() { fdo "close every window" >/dev/null; sleep 0.4; }
fset() { rm -rf "$F"; mkdir -p "$F/box" "$F/inner/deep"; local n; for n in alpha beta gamma; do echo "$n" > "$F/$n.txt"; done; echo old > "$F/box/alpha.txt"; echo deep > "$F/inner/deep/d.txt"; fclose; fopen "$F"; }
ls1() { (cd "$1" && find . -mindepth 1 -not -name .DS_Store | sort | tr '\n' ' '); echo; }
chosen() { [ "$(fdo 'return (count of (selection as list))')" = "$1" ]; }
section "F1 cut, Stop, paste again, Keep Both"
asking() { AXAPP=Finder puppet ax Finder 12 | grep -qE "already exists"; }
waitask() { local i; for i in 1 2 3 4 5 6 7 8; do asking && return 0; sleep 0.4; done; return 1; }
answer() { AXAPP=Finder puppet axpress "$1" --role AXButton; sleep 1.2; }
second() { find "$1" -maxdepth 1 -name 'alpha*' -not -name alpha.txt | head -1; } # Finder names it "alpha copy" or "alpha 2"
on finder.moveCopy finder.cut; start; shut
for t in 1 2; do
try "cut, Stop, paste again, Keep Both ($t)"; fset; fsel "$F/alpha.txt"; had "it is chosen" chosen 1; had "there is no second one" eq "$(second "$F/box")" ""; puppet key cmd+x; sleep 0.8; fopen "$F/box"; puppet key cmd+v; did "Finder asks" waitask; answer Stop; did "it is still there after Stop" is "$F/alpha.txt"; puppet key cmd+v; did "Finder asks again" waitask; answer "Keep Both"; sleep 0.5; ls1 "$F"; S=$(second "$F/box")
did "a second one is in the folder" test -n "$S"; saw "it is gone from the old folder" gone "$F/alpha.txt"; saw "its text is the same" eq "$(cat "$S")" alpha; saw "the other stays" eq "$(cat "$F/box/alpha.txt")" old
try "the next paste copies ($t)"; fopen "$F/inner"; had "the moved file is there" test -n "$S"; had "none is in the third folder" eq "$(ls "$F/inner" | grep -c alpha)" 0; puppet key cmd+v; sleep 1.5; ls1 "$F"; did "a copy is there" eq "$(ls "$F/inner" | grep -c alpha)" 1; saw "the moved one stays" eq "$(cat "$S")" alpha; saw "the copy has its text" eq "$(cat "$F/inner/"alpha*)" alpha
done
fclose
section "F2 leftovers of removed apps"
A=/Applications; G="$HOME/Library/Group Containers"; AS="$HOME/Library/Application Support"
mkapp $A/ProbeSigned.app com.probe.signed 1.0 "" group.com.vanished.vault
for n in vault plain locker; do put "$G/group.com.vanished.$n/x" "$n"; done; put "$AS/com.departed.gone/x"; put "$AS/com.probe.comeback/x" "of one that comes back"
# an app for iPhone or iPad lies one folder deeper, and only its signature names the folder it shares
TB="$A/ProbeTablet.app"; mkdir -p "$TB/Wrapper/ProbeTablet.app"; cp "$T/probe" "$TB/Wrapper/ProbeTablet.app/ProbeTablet"; ln -sfn Wrapper/ProbeTablet.app "$TB/WrappedBundle"
echo "$HEAD<dict><key>CFBundleIdentifier</key><string>com.tablet.reader</string><key>CFBundleExecutable</key><string>ProbeTablet</string><key>CFBundleName</key><string>ProbeTablet</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>LSRequiresIPhoneOS</key><true/></dict></plist>" > "$T/tablet-info.plist"; cp "$T/tablet-info.plist" "$TB/Wrapper/ProbeTablet.app/Info.plist"
echo "$HEAD<dict><key>com.apple.security.application-groups</key><array><string>group.com.vanished.tablet</string></array></dict></plist>" > "$T/tablet.plist"; codesign --force --sign - --entitlements "$T/tablet.plist" "$TB/Wrapper/ProbeTablet.app"; NAMES=$(codesign -d --entitlements - --xml "$TB/Wrapper/ProbeTablet.app" 2>/dev/null)
put "$G/group.com.vanished.tablet/x" tablet; put "$AS/com.tablet.reader/x" tablet; touch -t 202601011200 "$AS/com.tablet.reader" "$AS/com.tablet.reader/x"
find "$G"/group.com.vanished.* "$AS/com.departed.gone" "$AS/com.probe.comeback" -exec touch -t 202601011200 {} +; ls -ldT "$G"/group.com.vanished.*
only() { local i; for i in 1 2 3; do dump | grep -q 'desc="Search settings"' || return 0; osascript -e "tell application \"System Events\" to tell (first process whose bundle identifier is \"$D\") to click (first button of (first window whose name is \"Perch Settings\") whose subrole is \"AXCloseButton\")" >/dev/null 2>&1; sleep 0.8; done; echo "Settings is still open"; }
rowsnow() { dump | python3 $ZD/ui.py rows; }
old() { find "$G"/group.com.vanished.* "$AS/com.departed.gone" "$AS/com.probe.comeback" "$AS/com.tablet.reader" -exec touch -t 202601011200 {} +; }
for i in 1 2 3; do old; if [ $i = 1 ]; then restart; cleaner; only; apps_open; else apps_rescan; fi; tap 'AXButton desc="Leftovers' 1 2; waitfor 'com.departed.gone' 40; rowsnow > "$OUT/orphans-rows.txt"; LISTED=$(cat "$OUT/orphans-rows.txt"); has "$LISTED" 'vanished.plain' && break; echo "look $i: a folder is missing"; ls -laT "$G"/group.com.vanished.plain; done; shot orphans; echo "$LISTED" | sed 's/^/    /'
try "a shared folder that only a signature names"; had "the folder" is "$G/group.com.vanished.vault/x"; did "the list has one that no app names" has "$LISTED" 'vanished.plain'; saw "it is not in the list" not has "$LISTED" 'vanished.vault'
try "an app for iPad, one folder deeper"; had "its signature names the folder" has "$NAMES" 'group.com.vanished.tablet'; had "both folders" test -e "$G/group.com.vanished.tablet/x" -a -e "$AS/com.tablet.reader/x"; did "the list has one that no app names" has "$LISTED" 'vanished.plain'; saw "what it shares is not in the list" not has "$LISTED" 'vanished.tablet'; saw "nor its data" not has "$LISTED" 'com.tablet'
try "apps installed after the list was made"; had "all three are in the list" eq "$(echo "$LISTED" | grep -cE 'vanished.locker|departed|comeback')" 3
mkapp $A/ProbeLater.app com.probe.later 1.0 "" group.com.vanished.locker; mkapp $A/ProbeBack.app com.probe.comeback
# the box in front of each path: ticked by hand, whatever stands above it
box() { dump | grep -E 'AXCheckBox|AXStaticText' | awk -v t="$1" '/AXCheckBox/{b=$0} index($0,t){print b; exit}' | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk '{print int($1+$3/2), int($2+$4/2)}'; }
for w in com.departed.gone com.probe.comeback group.com.vanished.locker; do rowsnow | grep -q "^1|.*$w" && continue; BX=$(box "/$w"); echo "box of $w at [$BX]"; [ -n "$BX" ] && puppet click $BX; sleep 0.7; done
rowsnow | tee "$OUT/ticks-rows.txt" | sed 's/^/    /'; had "all three are ticked" eq "$(grep -cE '^1\|.*(vanished.locker|departed|comeback)' "$OUT/ticks-rows.txt")" 3; had "the one no app names is not" not grep -qE '^1\|.*vanished.plain' "$OUT/ticks-rows.txt"
tap 'AXButton desc="Move to Trash…"' 1 1.5; dump | python3 $ZD/ui.py sheet | tee "$OUT/orphans-sheet.txt" | sed 's/^/    | /'; had "the question" grep -q 'to the Trash?' "$OUT/orphans-sheet.txt"; shot orphans-sheet; tap 'AXButton desc="Move to Trash"' 1 5; shot orphans-after; dump 2>/dev/null | python3 $ZD/ui.py note 'could not|to the Trash' | sed 's/^/    says: /'
did "the folder of the app that is gone went" gone "$AS/com.departed.gone"; saw "the shared folder of the later app stays" is "$G/group.com.vanished.locker/x"; saw "the data of the app that came back stays" is "$AS/com.probe.comeback/x"; saw "the one that was not ticked stays" is "$G/group.com.vanished.plain/x"
quit; rm -rf $A/ProbeTablet.app $A/ProbeSigned.app $A/ProbeLater.app $A/ProbeBack.app
section "F2b the same in a made-up home"
FH="$HOME/made-up/home"; FR="$HOME/made-up/root"; rm -rf "$HOME/made-up"; mkdir -p "$FR/Applications"; mkapp "$FR/Applications/ProbeSigned.app" com.probe.signed 1.0 "" group.com.vanished.vault
TB="$FR/Applications/ProbeTablet.app"; mkdir -p "$TB/Wrapper/ProbeTablet.app"; cp "$T/probe" "$TB/Wrapper/ProbeTablet.app/ProbeTablet"; cp "$T/tablet-info.plist" "$TB/Wrapper/ProbeTablet.app/Info.plist"; codesign --force --sign - --entitlements "$T/tablet.plist" "$TB/Wrapper/ProbeTablet.app"; ln -sfn Wrapper/ProbeTablet.app "$TB/WrappedBundle"
for n in vault plain tablet; do put "$FH/Library/Group Containers/group.com.vanished.$n/x" "$n"; done; put "$FH/Library/Application Support/com.tablet.reader/x" tablet; find "$FH/Library" -exec touch -t 202601011200 {} +
offers() { guard 60 "$P" --cleanup-dry-run --home "$FH" --root "$FR" 2>"$OUT/made-up-$1.err" > "$OUT/made-up-$1.txt"; grep -oE '"path":"[^"]*(vanished|com.tablet)[^"]*"' "$OUT/made-up-$1.txt" | sed "s#$HOME#~#; s/^/    $1: /"; }
try "made-up home: what installed apps share"; offers with; W1=$(cat "$OUT/made-up-with.txt"); did "one that no app names is offered" has "$W1" 'vanished.plain'; saw "not the one a signature names" not has "$W1" 'vanished.vault'; saw "not the one the app for iPad names" not has "$W1" 'vanished.tablet'; saw "nor its data" not has "$W1" 'com.tablet.reader'
try "for comparison, the app for iPad is gone"; mv "$TB" "$HOME/made-up/"; offers without; W2=$(cat "$OUT/made-up-without.txt"); did "one that no app names is offered" has "$W2" 'vanished.plain'; saw "now what it shared is offered too" has "$W2" 'vanished.tablet'; saw "and its data" has "$W2" 'com.tablet.reader'
section "F3 cut in Documents"
SYS="/Library/Application Support/com.apple.TCC/TCC.db"; USR="$HOME/Library/Application Support/com.apple.TCC/TCC.db"
sudo sqlite3 "$SYS" "DELETE FROM access WHERE client='dev.perch.Perch' AND service='kTCCServiceSystemPolicyAllFiles'"; sqlite3 "$USR" "DELETE FROM access WHERE client='dev.perch.Perch' AND service LIKE 'kTCCServiceSystemPolicy%'"; sudo killall tccd; killall tccd; sleep 1
# asked WHO SECONDS : what the permission service of macOS was asked for by that program in that time
asked() { guard 60 log show --last "$2s" --style compact --info --debug --predicate 'subsystem == "com.apple.TCC"' 2>/dev/null | grep -F "$1" | grep -oE 'kTCCService(SystemPolicy[A-Za-z]+|Paste[A-Za-z]*)' | sort | uniq -c; }
put "$HOME/Documents/ProbeCut/cut.txt" "cut me"; mkapp "$HOME/Applications/ProbeReader.app" com.probe.reader; start; shut; sleep 3
try "an app that looks into Documents, for comparison"; rm -f "$T/read.txt"; S=$(date +%s); open -g "$HOME/Applications/ProbeReader.app" --args --read "$HOME/Documents"; sleep 4; shot reader; R=$(asked com.probe.reader $(($(date +%s)-S+1))); echo "    read: $(head -c 200 "$T/read.txt" 2>/dev/null)"; echo "    asked: $R"; did "it ran" test -s "$T/read.txt" -o -n "$(pgrep -f ProbeReader)"; saw "this Mac shows that it asked for Documents" has "$R" DocumentsFolder; pkill -f ProbeReader
try "cut in Documents"; fclose; fopen "$HOME/Documents/ProbeCut"; fsel "$HOME/Documents/ProbeCut/cut.txt"; had "it is chosen" chosen 1; sleep 3; S=$(date +%s); puppet key cmd+x; sleep 2.5; fset; fopen "$F/box"; puppet key cmd+v; sleep 2.5; R=$(asked dev.perch.Perch $(($(date +%s)-S+1))); echo "    asked: $R"; did "the file moved" is "$F/box/cut.txt"; saw "Perch did not ask for Documents" not has "$R" DocumentsFolder; saw "nor for the pasteboard" not has "$R" Paste; saw "it is gone from Documents" gone "$HOME/Documents/ProbeCut/cut.txt"
quit; fclose
sudo sqlite3 "$SYS" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCServiceSystemPolicyAllFiles','dev.perch.Perch',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; sudo killall tccd; killall tccd
