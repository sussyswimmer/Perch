# Temporary: helpers for a zone script. Sourced by the workflow before run.sh.
export PATH="$PWD/bin:$PATH"
P=/Applications/Perch.app/Contents/MacOS/Perch
SUP="$HOME/Library/Application Support/Perch"
D=dev.perch.Perch
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS+1)); }
note() { echo "NOTE $*"; }
# check "what" command...: PASS when the command succeeds
check() { local what="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$what"; else fail "$what"; fi; }
section() { echo; echo "=== $* ($(date +%T))"; }
guard() { local s="$1"; shift; perl -e 'alarm shift; exec @ARGV' "$s" "$@"; }
N=0
# shot NAME: a picture of the whole display. shot NAME x y w h: a part of it (points, from the top left).
shot() {
  N=$((N+1)); local f; f="$OUT/$(printf %03d $N)-$1.png"
  if [ $# -ge 5 ]; then guard 12 screencapture -x -R"$2,$3,$4,$5" "$f"; else guard 12 screencapture -x "$f"; fi
  [ -f "$f" ] && echo "shot $(basename "$f")" || echo "NO PICTURE $1"
}
pid() { pgrep -x Perch | head -1; }
alive() { [ -n "$(pid)" ]; }
# start [args]: opens the installed Perch as Finder would. By default it is not a first run.
# start --fresh: as on a new Mac (the film, then the first steps).
start() {
  if [ "${1:-}" = --fresh ]; then shift; else defaults write $D didFirstRun -bool true; fi
  open -a /Applications/Perch.app --stdout "$OUT/perch-out.log" --stderr "$OUT/perch-err.log" ${1:+--args "$@"}
  local i; for i in $(seq 1 40); do alive && break; sleep 0.25; done
  sleep 3; if alive; then echo "Perch runs, pid $(pid)"; else fail "Perch did not start"; fi
}
quit() { osascript -e "tell application id \"$D\" to quit" >/dev/null 2>&1; local i; for i in $(seq 1 40); do alive || return 0; sleep 0.25; done; echo "still running after quit"; return 1; }
force() { kill -9 "$(pid)" 2>/dev/null; sleep 1; }
restart() { quit || force; start "$@"; }
# wipe: Perch forgets everything. The old folder is kept under another name.
wipe() { quit || force; mv "$SUP" "$SUP.old.$(date +%s)" 2>/dev/null; defaults delete $D 2>/dev/null; killall cfprefsd 2>/dev/null; sleep 0.5; }
closewin() { puppet key cmd+w; sleep 0.4; }
cpu() { ps -o %cpu=,rss= -p "$(pid)"; }
# settings PANE-TITLE: brings up Settings and clicks a pane in the sidebar
# (General, Features, Cleaner, Behavior, Appearance, Apps, Icons, Widgets, Spaces, Panel, Notices, Clipboard, Now Playing, Focus, Daylight,
# Windows, Launcher, Dictation, Swoop, Screenshots, Finder, Shortcuts, Mouse & Keyboard, Sound, Apps & System, Menu Bar, Tools, Calculator,
# Wheel, Carrier, Portal, Permissions)
settings() { open -a /Applications/Perch.app; sleep 1.2; puppet axpress "$1" --exact --role AXButton || puppet clickon "$1" --role AXButton; sleep 0.8; }
crashes() {
  local f found=0
  for f in "$HOME"/Library/Logs/DiagnosticReports/Perch*.ips /Library/Logs/DiagnosticReports/Perch*.ips; do
    [ -f "$f" ] || continue
    found=1; cp "$f" "$OUT/"; python3 .github/app-test/stack.py "$f"
  done
  [ $found = 0 ] && echo "no crash reports"
  return 0
}
