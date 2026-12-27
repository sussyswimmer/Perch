# Temporary: small helpers for the launcher zone.
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8
ZD=.github/app-test/zones/launcher
swiftc $ZD/eye.swift -o bin/eye 2>&1 | grep -A4 error:
[ -x bin/eye ] || { echo "eye was not built"; exit 1; }
W="$HOME/zone"; mkdir -p "$W"
KEY=alt+space
lopen() { eye shown || { puppet key $KEY; sleep 0.45; }; }
lclose() { local i; for i in 1 2 3; do eye shown || return 0; puppet key $KEY; sleep 0.3; done; }
# q TEXT [wait] [rows]: a fresh launcher, the text typed, the rows
q() { lclose; lopen; puppet type "$1"; sleep "${2:-0.5}"; echo "Q «$1»"; eye rows "${3:-7}"; }
# go TEXT [wait]: the first row is run with Return
go() { q "$1" 0.45 2; puppet key return; sleep "${2:-0.9}"; }
# te: a fresh TextEdit document in front; tt: its text
te() { printf '%s' "${1:-}" > "$W/doc$RANDOM.txt"; local f; f=$(ls -t "$W"/doc*.txt | head -1); open -a TextEdit "$f"; sleep 1.4; [ "$(puppet front)" = TextEdit ] || { open -a TextEdit; sleep 0.8; }; [ "$(puppet front)" = TextEdit ] || echo "  (in front: $(puppet front))"; puppet key cmd+down; sleep 0.2; }
tt() { osascript -e 'tell application "TextEdit" to get text of front document' 2>&1; }
tclear() { puppet key cmd+a delete; sleep 0.2; }
same() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1"; echo "    want: $(printf %s "$3" | head -c 300 | python3 -c 'import sys;print(repr(sys.stdin.read()))')"; echo "    got:  $(printf %s "$2" | head -c 300 | python3 -c 'import sys;print(repr(sys.stdin.read()))')"; fi; }
# pane NAME: Settings on a pane, pressed only once the window is there
pane() { local i; open -a /Applications/Perch.app; for i in 1 2 3 4 5 6 7 8; do sleep 0.6; puppet axpress "$1" --exact --role AXButton 2>/dev/null && break; done; sleep 0.8; }
