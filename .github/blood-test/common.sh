# Temporary: what app.sh, more.sh and last.sh share, read by each before anything else. Each of them runs on a throwaway
# GitHub Mac of its own and sees nothing of the others, so a part brings about by itself what its sections need.
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "only for a GitHub Mac"; exit 1; }
export PATH="$PWD/bin:$PATH"
mkdir -p out bin; OUT=$PWD/out
APP="$PWD/Blood/build/Perch.app"; SUP="$HOME/Library/Application Support/Perch"; L="$SUP/layout.json"; D=dev.perch.Perch
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; }
check() { local what="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$what"; else fail "$what"; fi; }
# section NAME: a question of macOS that nobody answered lies over what is clicked next, so each section begins by naming it
section() { echo; echo "=== $* ($(date +%T))"; [ ! -x bin/puppet ] || questions | sed 's/^/macOS asks something: /'; }
shot() { perl -e 'alarm 15; exec @ARGV' screencapture -x "out/$1.png" && sips -Z 1600 "out/$1.png" >/dev/null; }
pid() { pgrep -x Perch | head -1; }
# launch [ARGUMENT...]: opens Perch as a person does. Such a start opens the settings too
launch() { open -a "$APP" --stdout out/log.txt --stderr out/err.txt --args "$@"; }
# start WHAT [ARGUMENT...]: opens it as an update does, and then no window of its own lies over what is clicked next.
# macOS gives no program this number, so there is no older copy to wait for
HANDED="--after-update 99999"; TRIED=""
start() {
  local what="${1:-runs}"; shift || true; launch $HANDED "$@"; sleep 5
  # When a start after an update is what fails, the sections still get their answers from a plain one.
  if [ -z "$TRIED" ] && [ -z "$(puppet windows Perch)" ]; then
    fail "a start after an update shows the dock"; pkill -9 -x Perch; sleep 1; HANDED=""; launch "$@"; sleep 5
  fi; TRIED=yes
  check "$what" pgrep -x Perch
  case " $* " in *settings*) ;; *) listed '"Perch Settings" layer 0 ' && { echo "the settings came by themselves, and are closed"; puppet key cmd+w; sleep 1; };; esac; true
}
# stop: asks Perch to quit. False when it did not run, as it then ended before by itself, and when it does not go. Then it is
# killed, so that the next section does not meet the old one: what it did last is in out/hung.txt
stop() {
  local i; pgrep -x Perch >/dev/null || { echo "Perch does not run, so it cannot quit"; return 1; }
  within 20 osascript -e 'tell application id "dev.perch.Perch" to quit'; for i in $(seq 1 20); do pgrep -x Perch >/dev/null || return 0; sleep 0.25; done
  within 20 sample Perch 1 -file out/hung.txt >/dev/null 2>&1; echo "Perch does not quit, so it is killed"; pkill -9 -x Perch; sleep 1; return 1
}
dockkeys() { for k in autohide autohide-delay orientation; do echo "$k=$(defaults read com.apple.dock $k 2>/dev/null || echo unset)"; done | tr '\n' ' '; }
# until_same SECONDS WHAT: waits until the system Dock has its old values again
until_same() { local i; for i in $(seq 1 "$1"); do [ "$(dockkeys)" = "$BEFORE" ] && { pass "$2 (after ${i}s)"; return; }; sleep 1; done; fail "$2: $(dockkeys)"; }
# allow SERVICE: gives Perch a permission of macOS. This Mac is thrown away after the run.
allow() {
  sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service, client, client_type, auth_value, auth_reason, auth_version, indirect_object_identifier, flags) VALUES ('$1', 'dev.perch.Perch', 0, 2, 4, 1, 'UNUSED', 0);" && echo "allowed: $1" || echo "not allowed: $1"
}
at() { puppet center "$1" --role AXButton; }

# What is on the screen and in the app
count_windows() { puppet windows Perch | grep -c . ; }
where() { puppet center "$@" 2>/dev/null || true; }
seen() { puppet find "$@" >/dev/null 2>&1; }
# box LINE: the window's left, top, width and height
box() { sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' <<<"$1"; }
# less_motion: whether macOS is asked for less motion, as a program that starts now hears it. Then nothing grows
less_motion() { swift -e 'import AppKit; print(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)' 2>&1 | tail -1 | cut -c1-120; }
# calm true|false: asks macOS for less motion, or for the usual, and says what came of it. Perch has to start after it
calm() {
  defaults write com.apple.universalaccess reduceMotion -bool "$1" 2>&1 | head -2; sleep 1
  if [ "$(less_motion)" != "$1" ]; then
    plutil -replace reduceMotion -bool "$1" "$HOME/Library/Preferences/com.apple.universalaccess.plist" 2>&1 | head -2; killall cfprefsd 2>/dev/null; sleep 2
  fi
  echo "less motion: $(less_motion), asked for: $1"
}
# icon_width X Y: how wide the icon is whose middle is there, in points. 34 to each side there is only the bar, also when it grew
icon_width() { screencapture -x -R "$(($1-34)),$(($2-2)),68,4" out/icon-width.png; python3 .github/blood-test/pixels.py width out/icon-width.png 68; }
# wider BEFORE AFTER FACTOR: whether a width became that many times as large, give or take 6 percent
wider() { python3 -c 'import sys; a, b, f = map(float, sys.argv[1:]); print(f"the icon: {a:.1f} points, then {b:.1f}; right is {a * f:.1f}"); sys.exit(0 if a > 20 and abs(b / a - f) <= 0.06 * f else 1)' "${1:-0}" "${2:-0}" "$3"; }
# rest WHAT LIMIT: how much of one core Perch takes in 20 seconds, in percent
rest() {
  local a b p; p=$(pid); [ -n "$p" ] || { fail "$1: Perch does not run"; return 1; }
  a=$(ps -o time= -p "$p"); sleep 20; b=$(ps -o time= -p "$p"); [ -n "$b" ] || { fail "$1: Perch ended by itself"; return 1; }
  python3 - "$a" "$b" "$1" "$2" "$(ps -o rss= -p "$p")" <<'P'
import sys
s = lambda t: sum(float(x) * 60**i for i, x in enumerate(reversed(t.strip().split(":"))))
used = (s(sys.argv[2]) - s(sys.argv[1])) / 20 * 100
print("PASS" if used <= float(sys.argv[4]) else "FAIL", f"{sys.argv[3]}: {used:.1f} % of a core, at most {sys.argv[4]}; {int(sys.argv[5]) // 1024} MB")
P
}
tree() { puppet ax $D 14 | cut -c1-170 | grep -v '^ *$' | head -"${1:-220}"; }
panel() { puppet windows Perch | grep -v 'layer 20 \|layer 101' | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk '$3 > 500 && $3 < 1000 && $4 > 50 && $2 > 60' | head -1; }
opened() { local i; for i in $(seq 1 20); do [ -n "$(panel)" ] && return 0; sleep 0.2; done; return 1; }
gone() { local i; for i in $(seq 1 20); do [ -z "$(panel)" ] && return 0; sleep 0.2; done; return 1; }
# ask TEXT: opens the launcher with its hot key and types
ask() { [ -n "$(panel)" ] || { puppet key opt+space; opened; }; sleep 0.5; puppet type "$1"; sleep 1.5; }
in_text() { AXAPP=com.apple.TextEdit puppet find "$1" --role AXTextArea >/dev/null 2>&1; }
# A writer with more to say dies when grep -q leaves at the first match, and with pipefail the answer is no although the
# line was there. So lines are counted wherever more than one may come.
says() { [ "$(puppet ax $D 20 | grep -c "$1")" -gt 0 ]; }
# listed PATTERN: puppet has such a window of Perch
listed() { [ "$(puppet windows Perch | grep -cE "$1")" -gt 0 ]; }

# Other apps, without AppleScript: nobody gave this shell leave to control TextEdit, Preview or Calculator, and a call
# that wants to know or set something there waits two minutes for an answer. Finder and Perch may be told.
# within SECONDS COMMAND...: ends a program that takes longer
within() { perl -e 'alarm shift; exec @ARGV' "$@"; }
# front_of APP: its front window as puppet lists it. title_of APP: the title of that window
front_of() { puppet windows "$1" 2>/dev/null | grep '" layer 0 ' | head -1; }
title_of() { front_of "$1" | sed -E 's/^[^"]*"(.*)" layer 0 .*/\1/'; }
# near A B: no more than three points apart
near() { local d=$((${1:-9999} - $2)); [ "${d#-}" -le 3 ]; }
# place APP X Y WIDTH HEIGHT: puts its front window there. A window that does not go is a FAIL, as what follows counts on it
place() {
  local app="$1" said i x y w h; shift; said=$(setframe "$app" "$@" "$(title_of "$app")" 2>&1)
  for i in $(seq 1 12); do
    read -r x y w h <<<"$(box "$(front_of "$app")")"
    near "$x" "$1" && near "$y" "$2" && near "$w" "$3" && near "$h" "$4" && { echo "placed: $(front_of "$app")"; return 0; }
    sleep 0.25
  done
  fail "a window of $app can be put at $*: it is at ${x:-nowhere} $y $w $h ($said)"; return 1
}
# page FILE WORDS [X Y WIDTH HEIGHT]: writes the words into the file, opens it in TextEdit in front of all, and places its window
page() {
  local file="$1" name="${1##*/}" i; printf '%s' "$2" > "$file"; shift 2
  for i in $(seq 1 40); do
    [ $((i % 20)) = 1 ] && open -a TextEdit "$file"
    sleep 0.25; case "$(title_of TextEdit)" in "$name"*) sleep 0.5; [ $# = 0 ] || place TextEdit "$@"; return;; esac
  done
  fail "TextEdit opens $name: its windows are $(puppet windows TextEdit | tr '\n' ' ')"; return 1
}
# shut APP...: ends apps with all their windows. No question about changes, and nothing of it comes back at the next start
shut() {
  local a i
  for a in "$@"; do
    pkill -x "$a"; for i in $(seq 1 12); do pgrep -x "$a" >/dev/null || break; sleep 0.25; done
    pgrep -x "$a" >/dev/null && { pkill -9 -x "$a"; sleep 1; pgrep -x "$a" >/dev/null && echo "$a does not end"; }
    [ "$a" = TextEdit ] || continue
    within 10 defaults write com.apple.TextEdit NSQuitAlwaysKeepsWindows -bool false; within 10 defaults write com.apple.TextEdit ApplePersistenceIgnoreState -bool true
    rm -rf "$HOME/Library/Saved Application State/com.apple.TextEdit.savedState"
  done; sleep 0.5
}
close_folders() { within 20 osascript -e 'tell application "Finder" to close windows' >/dev/null 2>&1 || echo "Finder keeps its windows: $(puppet windows Finder | grep -c '" layer 0 ')"; }

# The questions of macOS. They lie over the apps, and a program of macOS puts them there. Which one asks about the screen
# no log has said so far, so a window of an unknown owner counts as a question too when it is as large as one.
# above: the windows over the apps that are about as large as a question, without Perch
above() { puppet windows 2>/dev/null | perl -ne 'print if !/^Perch #/ && / layer (\d+) alpha (\S+) \[-?\d+,-?\d+ (\d+)x(\d+)\]$/ && $1 > 0 && $2 > 0 && $3 >= 200 && $3 <= 700 && $4 >= 120 && $4 <= 700'; }
# questions: those that stand on the screen now, as puppet lists them
KNOWN='Window Server|WindowManager|Dock|Finder|Spotlight|Control Cent(er|re)|Notification Cent(er|re)|SystemUIServer|TextInputMenuAgent|OSDUIHelper|loginwindow|TextEdit|Preview|Calculator|Safari|System Settings'
questions() { above | grep -vE "^($KNOWN) #"; }
# others: the windows of all other programs, large and small and in every layer. A question that is not seen as one shows here
others() { puppet windows | grep -vE "^($KNOWN|Perch) #" | tr '\n' ';' | cut -c1-600; }
# asker LINE: the app of such a line, as puppet finds it. words LINE: what the question says
asker() { case "$1" in UserNotificationCenter*) echo com.apple.UserNotificationCenter;; *) echo "${1%% #*}";; esac; }
words() { puppet ax "$(asker "$1")" 20 2>/dev/null | grep -oE '"[^"]+"' | tr '\n' ' ' | cut -c1-400; }
# allow_screen SECONDS: macOS may ask whether Perch may go on seeing the screen. Waits so long for the question, clicks
# Allow as a person would, and sees it go. No question is fine. One that stays is a FAIL, as it lies over what follows.
allow_screen() {
  local i q last="" said c x y w h n=0
  for i in $(seq 1 $((${1:-1} * 4))); do q=$(questions | head -1); [ -n "$q" ] && break; sleep 0.25; done
  [ -n "$q" ] || { echo "macOS asks nothing; windows of other programs: $(others)"; return 0; }
  while [ -n "$q" ] && [ $n -lt 5 ]; do
    n=$((n + 1))
    if [ "$q" = "$last" ]; then echo "the click did nothing, so a press"; AXAPP="$(asker "$q")" puppet axpress Allow --exact --role AXButton
    else
      said=$(words "$q"); echo "macOS asks: $q ${said:-(its words cannot be read)}"
      # Without its words the shape tells it: the question about the screen is some 260 points wide and 330 high.
      read -r x y w h <<<"$(box "$q")"
      if [ -n "$said" ]; then case "$said" in *[Ss]creen*) ;; *) fail "macOS asks only about the screen"; return 1;; esac
      else near $(((w - 260) / 10)) 0 && near $(((h - 330) / 15)) 0 || { fail "macOS asks only about the screen"; return 1; }; fi
      c=$(AXAPP="$(asker "$q")" puppet center Allow --exact --role AXButton 2>/dev/null)
      # Without a tree: Allow is the upper of two buttons, one above the other, at the foot of the question.
      [ -n "$c" ] && echo "Allow is at $c" || { c="$((x + w / 2)) $((y + h - 63))"; echo "no button Allow in its tree, so a click at $c"; }
      puppet click $c
    fi
    last=$q; for i in $(seq 1 12); do [ "$(questions | head -1)" = "$q" ] || break; sleep 0.25; done; q=$(questions | head -1)
  done
  [ -z "$q" ] && echo "no question is left, after $n" || { fail "the question about the screen goes away with Allow: $q"; puppet ax "$(asker "$q")" 20 2>&1 | head -12; return 1; }
}

# paid [over]: puts a license for this Mac in place, or one that has run out, and takes the mark of an older lock away
paid() {
  bin/seat write "$HOME/seat" "$SUP/license.json" "$@"; defaults delete $D license.locked >/dev/null 2>&1
  [ -s "$SUP/license.json" ] || fail "a license for this Mac is in place"
}
# settled: the first run, the film and the page about what is new are behind this Mac, and the daily look for an update
settled() {
  defaults write $D didFirstRun -bool true; defaults write $D whatsNew.film -bool false; defaults write $D updates.checkedAt -int "$(date +%s)"
  defaults write $D whatsNew.seen -string "$(defaults read "$APP/Contents/Info" CFBundleShortVersionString)"
}

# finish: the last lines of a part. What Perch wrote, how long it took, and its crashes
finish() {
  local f; section "the end"; echo "after $((SECONDS / 60)) minutes"
  cat out/log.txt out/err.txt 2>/dev/null | tail -40
  git show FETCH_HEAD:.github/app-test/stack.py > out/stack.py
  for f in "$HOME"/Library/Logs/DiagnosticReports/Perch*.ips; do [ -f "$f" ] && { fail crash; cp "$f" out/; python3 out/stack.py "$f"; }; done
  true
}

section tools
git fetch -q --depth 1 origin claude/kind-brahmagupta-osi2jq && git show FETCH_HEAD:.github/app-test/puppet.swift > out/puppet.swift
# An arrow key of a keyboard carries two flags of its own, and macOS gives a hot key with an arrow only then.
sed -i '' 's/e?.flags = f; e?.post/e?.flags = (123...126).contains(code) ? f.union([.maskSecondaryFn, .maskNumericPad]) : f; e?.post/' out/puppet.swift; grep -q maskNumericPad out/puppet.swift || echo 'FAIL the arrow keys have their flags'
# The right Option key of a keyboard also says which of the two it is, and the window ring looks only at that.
sed -i '' 's/"ropt": \.maskAlternate,/"ropt": CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | 0x40),/' out/puppet.swift; grep -q 'rawValue | 0x40' out/puppet.swift || echo 'FAIL the right Option key says which of the two it is'
swiftc -O out/puppet.swift -o bin/puppet 2>&1 | grep -A4 error:; rm -f out/puppet.swift
swiftc -O .github/blood-test/setframe.swift -o bin/setframe 2>&1 | grep -A4 error:; [ -x bin/setframe ] || echo 'FAIL the tool that places windows is built'
puppet mode 1920 1080 || puppet mode 1440 900; sleep 1; puppet screens
BEFORE=$(dockkeys)
# arrive.sh takes both away for a while, and puts them back.
paid; settled
