# app: b7149534eba12b89666be5152e5d1ae636558447
# os: macos-15 macos-26
# minutes: 20
source .github/app-test/zones/proof-reopen/tools.sh
sdef /System/Library/CoreServices/Finder.app > "$OUT/finder-sdef.txt" 2>/dev/null; wc -c "$OUT/finder-sdef.txt"; grep -niE 'name="tabs?"|"linefeed"|name="out"|name="one"' "$OUT/finder-sdef.txt"
vis() { cat -e -t -v; }
section "1 the script line by line, without Perch"
fset; fclose; fopen one 300 120; fopen two 420 200; echo "windows: $(count)"; wins
cat > /tmp/orig.applescript <<'A'
        tell application "Finder"
            set out to ""
            repeat with one in (every Finder window)
                try
                    set out to out & (id of one) & tab & (POSIX path of (target of one as alias)) & linefeed
                end try
            end repeat
            return out
        end tell
A
step "Perch's script"; osascript /tmp/orig.applescript 2>&1 | vis
step "the same without its try"; grep -v ' try$' /tmp/orig.applescript | osascript - 2>&1 | vis
say1() { echo "$1 => $(guard 20 osascript -e "tell application \"Finder\" to $1" 2>&1 | vis)"; }
say1 'return every Finder window'; say1 'return id of every Finder window'; say1 'return target of front Finder window'; say1 'return target of front Finder window as alias'
say1 'return (target of front Finder window) as alias'; say1 'return POSIX path of (target of front Finder window as alias)'; say1 'return "a" & tab & "b"'; say1 'return "a" & linefeed & "b"'; say1 'return class of tab'; say1 'return "a" & (id of front Finder window) & "b"'
say1 'return url of target of front Finder window'
for w in 'set out to "x" & (id of one)' 'set out to "x" & (id of (contents of one))' 'set out to POSIX path of (target of one as alias)' 'set out to POSIX path of ((target of one) as alias)' 'set out to (target of one) as text' 'set out to url of (target of one)'; do
  printf '%s => ' "$w"; osascript -e 'tell application "Finder"' -e 'repeat with one in (every Finder window)' -e "$w" -e 'return out' -e 'end repeat' -e 'end tell' 2>&1 | vis
done
bin/eye list more
section "2 Perch opens while two windows are open"
bin/eye watch > "$OUT/eye.txt" 2>&1 & EYE=$!
defaults write $D finder.reopenTab -bool true; defaults write $D finder.fitColumns -bool false
step start; start; sleep 2; echo "front: $(puppet front)"; wins
osascript -e 'tell application "Finder" to activate'; sleep 1; echo "front: $(puppet front)"
try() { step "⇧⌘T"; puppet key cmd+shift+t; sleep 2.2; shot "$1"; wins; }
step "⌘W"; puppet key cmd+w; sleep 2; wins; try open-before
section "3 windows opened while Perch runs"
fclose; sleep 1; fopen one 300 120; fopen two 420 200; fopen three 540 280; wins; bin/eye list
step "⌘W"; puppet key cmd+w; sleep 2; wins; try key-w
step "the red button of the front window"; fclose; fopen one 300 120; fopen two 420 200; red 420 200; sleep 1.5; wins; try red-front
step "the red button of a window behind"; fclose; fopen one 300 120; fopen two 700 500; red 300 120; sleep 1.5; wins; try red-behind
step "the last one"; fclose; fopen four 300 120; puppet key cmd+w; sleep 2; wins; try last
step "⌘⇧W"; fclose; fopen one 300 120; fopen two 420 200; puppet key cmd+shift+w; sleep 2; wins; step "⌥⌘W"; fclose; fopen one 300 120; fopen two 420 200; puppet key cmd+opt+w; sleep 2; wins
section "4 a window that goes to another folder"
fclose; fopen one 300 120; step "goes"; fdo "set target of front Finder window to (POSIX file \"$F/two\" as alias)" >/dev/null; sleep 1.5; wins; step "⌘W"; puppet key cmd+w; sleep 2; try went
section "5 windows without a folder"
each() { step "$1"; fclose; puppet key "$2"; sleep "${3:-2.5}"; wins; say1 'return target of front Finder window'; say1 'return properties of front Finder window' | cut -c1-900; say1 'return url of target of front Finder window'; bin/eye list; shot "$4"; }
osascript -e 'tell application "Finder" to activate'; sleep 1
each Recents cmd+shift+f 3 recents; each AirDrop cmd+shift+r 3 airdrop; each Computer cmd+shift+c 2 computer; each Network cmd+shift+k 2 network; each iCloud cmd+shift+i 2 icloud
step "the Trash"; fclose; fdo 'open trash' >/dev/null; sleep 2; wins; say1 'return target of front Finder window'; bin/eye list
step "a search in a folder"; fclose; fopen one 300 120; wins; puppet key cmd+f; sleep 1.5; puppet type one; sleep 2.5; wins; say1 'return target of front Finder window'; bin/eye list; shot search; step "⌘W"; puppet key cmd+w; sleep 1.5; wins
section "6 tabs"
fclose; fopen one 300 120; step "⌘T"; puppet key cmd+t; sleep 1.5; fdo "set target of front Finder window to (POSIX file \"$F/two\" as alias)" >/dev/null; sleep 1; step "⌘T"; puppet key cmd+t; sleep 1.5; fdo "set target of front Finder window to (POSIX file \"$F/three\" as alias)" >/dev/null; sleep 1.5
wins; bin/eye list; shot tabs; step "the tab before (⌃⇧⇥)"; puppet key ctrl+shift+tab; sleep 1.5; wins; bin/eye list
step "⌘W closes a tab"; puppet key cmd+w; sleep 2; wins; bin/eye list; try tab-closed; bin/eye list
step "⌘⇧W closes the window with its tabs"; puppet key cmd+shift+w; sleep 2; wins; shot tabs-closed; try tabs-closed
section "7 into the Dock, hidden, another app in front"
fclose; fopen one 300 120; fopen two 420 200; step "⌘M"; puppet key cmd+m; sleep 2; wins; bin/eye list; step "back"; fdo 'set collapsed of every Finder window to false' >/dev/null; sleep 1.5; wins
step "another app in front, a window closed from a script"; open -a Calculator; sleep 2.5; echo "front: $(puppet front)"; fdo 'close last Finder window' >/dev/null; sleep 2; wins; echo "front: $(puppet front)"
step "and by its red button with ⌘"; fopen one 300 120; open -a Calculator; sleep 1.5; echo "front: $(puppet front)"; red 300 120 cmd; sleep 1.5; wins; echo "front: $(puppet front)"; killall Calculator; sleep 1
section "8 Finder starts again"
fclose; fopen one 300 120; fopen two 420 200; wins; pgrep -x Finder; killall Finder; sleep 4; pgrep -x Finder; wins; osascript -e 'tell application "Finder" to activate'; sleep 2; wins; bin/eye list; fopen three 540 280; puppet key cmd+w; sleep 2; wins; try after-finder
section "9 a folder with another name"
bin/eye mark "$F/five" "$F/fifth"; read -r a b <<< "$(bin/eye spot "$F/five")"; echo "$a $b"; mv "$F/five" "$F/fifth"; bin/eye follow "$a" "$b"; mv "$F/fifth" "$HOME/.Trash/" 2>&1; bin/eye follow "$a" "$b"; rm -rf "$HOME/.Trash/fifth"; bin/eye follow "$a" "$b"
section "10 Finder may not be scripted"
quit; sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" "UPDATE access SET auth_value=0 WHERE service='kTCCServiceAppleEvents' AND client='dev.perch.Perch' AND indirect_object_identifier='com.apple.finder'"; killall tccd; sleep 1
cp "$OUT/perch-err.log" "$OUT/perch-first.log"; fclose; fopen one 300 120; start; fopen two 420 200; puppet key cmd+w; sleep 2; wins; try not-allowed
section "end"
kill $EYE; quit; crashes; for f in perch-first perch-err; do echo "$f"; grep -c REOPEN "$OUT/$f.log"; done; grep REOPEN "$OUT/perch-first.log" | head -70
