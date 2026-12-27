# Helpers of this zone.
ZR=.github/app-test/zones/proof-reopen
[ -x bin/eye ] || swiftc -O $ZR/eye.swift -o bin/eye 2>&1 | grep -A6 error:
F="$HOME/ReopenTest"
now() { perl -MTime::HiRes=time -MPOSIX -e '$t=time; printf "%s.%03d", strftime("%H:%M:%S",localtime($t)), ($t-int($t))*1000'; }
step() { echo "-- $(now) $*"; }
fdo() { guard 20 osascript -e "tell application \"Finder\" to $1" 2>&1; }
fset() { rm -rf "$F"; mkdir -p "$F"/{one,two,three,four,five}/deep; local n; for n in one two three four five; do echo "$n" > "$F/$n/$n.txt"; done; }
# fopen NAME [x y]: a window of its own for that folder of the test, 700 by 420
fopen() { local x="${2:-300}" y="${3:-120}"; guard 20 osascript -e 'tell application "Finder"' -e "make new Finder window to (POSIX file \"$F/$1\" as alias)" -e "set bounds of front Finder window to {$x,$y,$((x+700)),$((y+420))}" -e 'activate' -e 'end tell' >/dev/null 2>&1; sleep "${FW:-1.6}"; }
fclose() { fdo "close every window" >/dev/null; sleep 0.6; }
# wins: the folders of Finder's windows, front to back, by osascript and without Perch
cat > /tmp/wins.applescript <<'A'
set gap to character id 9
set nl to character id 10
tell application "Finder"
    set out to ""
    repeat with w in (every Finder window)
        set p to "?"
        try
            set p to POSIX path of ((target of w) as alias)
        on error m number n
            set p to "no folder (" & n & ")"
        end try
        set out to out & (id of w) & gap & p & gap & (name of w) & nl
    end repeat
    return out
end tell
A
wins() { guard 20 osascript /tmp/wins.applescript 2>&1 | sed "s|$F|~T|" | grep . ; }
count() { fdo "return count of Finder windows"; }
# red X Y [keys]: clicks the red button of the window whose top left corner is there
red() { local p; p=$(bin/eye red "$1" "$2") || { echo "NO RED BUTTON at $1 $2"; return 1; }; puppet click $p 1 "${3:-}"; echo "clicked the red button at $p"; sleep 0.5; }
