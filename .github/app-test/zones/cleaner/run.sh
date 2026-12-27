# app: 0.19.0
# os: macos-15
# minutes: 20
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
goto() { sleep 1.8; shot "$2"; printf '%s' "$1" | pbcopy; puppet key cmd+shift+g; sleep 1.5; puppet key cmd+a; puppet key cmd+v; sleep 1.2; shot "$2-path"; puppet key return; sleep 1.5; shot "$2-there"; puppet key return; sleep 2.5; shot "$2-after"; if dump | grep -qE 'AXButton desc="?(Move|Copy) Here'; then echo "the panel is still open"; puppet key esc esc; sleep 1; fi; }
nwin() { echo "$1: $(fdo "return count of Finder windows") windows"; }

cat > "$T/w.applescript" <<'X'
tell application "Finder"
    set out to ""
    repeat with one in (every Finder window)
        try
            set out to out & (id of one) & tab & (POSIX path of (target of one as alias)) & linefeed
        end try
    end repeat
    return out
end tell
X
cat > "$T/w2.applescript" <<'X'
tell application "Finder"
    set out to ""
    repeat with one in (every Finder window)
        try
            set out to out & (id of one) & tab & (POSIX path of (target of one as alias)) & linefeed
        on error e number n
            set out to out & "ERROR " & n & " " & e & linefeed
        end try
    end repeat
    return out
end tell
X
section "1 what the window script says"
fset; fclose; fopen "$F"; fopen "$F/box"; sleep 1; for f in w w2; do echo "$f:"; osascript "$T/$f.applescript" | cat -A; done
section "2 reopen, the option set before Perch opens"
on finder.reopenTab; start; closewin
for t in 1 2; do fclose; sleep 2; fopen "$F"; sleep 3; fopen "$F/box"; sleep 3; nwin two; puppet key cmd+w; sleep 3; nwin "after ⌘W"; puppet key cmd+shift+t; sleep 2; shot reopen; nwin "after ⇧⌘T"; done
section "3 reopen, the option switched on in Settings"
quit; off finder.reopenTab; start; pane Finder 1; p=$(reach 'value="⇧⌘T reopens a closed window"'); echo "the row is at $p"; [ -n "$p" ] && puppet click 1302 ${p#* }; sleep 1; echo "option: $(defaults read $D finder.reopenTab)"; closewin
fclose; sleep 2; fopen "$F"; sleep 3; fopen "$F/box"; sleep 3; puppet click 700 640; sleep 2; puppet key cmd+w; sleep 3; nwin "after ⌘W"; puppet key cmd+shift+t; sleep 2; shot reopen-switch; nwin "after ⇧⌘T"
quit; off finder.reopenTab
section "4 New File, clicked"
start; pane Finder 1; p=$(reach "value=\"Add New File to Finder's menu\""); [ -n "$p" ] && puppet click 1302 ${p#* }; sleep 3; pluginkit -m -i dev.perch.Perch.FinderSync; closewin; killall Finder; sleep 4
fset; fclose; fopen "$F" "icon view"; sleep 2
for t in 1 2; do puppet rclick 900 500; sleep 2; puppet click 961 725; sleep 1.5; shot kinds; puppet move 1030 725; sleep 0.3; puppet move 1090 727; sleep 0.5; puppet click 1090 727; sleep 2; shot made; ls1 "$F"; puppet key esc esc; sleep 0.5; done
quit; puppet rclick 900 500; sleep 2; shot menu-without-perch; puppet key esc
section "5 a name with a line break, once more"
on finder.moveCopy; start; closewin; fset; fclose; printf 'one' > "$F/gam"; printf 'two' > "$F/gam
ma"; fopen "$F"; fdo "select (every item of folder \"FinderTest\" of home whose name contains (ASCII character 10))" >/dev/null; puppet key ctrl+opt+shift+m; goto "$F/box" break; ls "$F/box" | cat -v; cat "$F/box/gam" 2>/dev/null; echo
quit; section "end"; crashes
