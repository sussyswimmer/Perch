# Temporary: read by app.sh. The launcher window: its hot key, typing, rows that act, a question that Return
# does not confirm, a clip that lands in the app in front, and the program of a row that is stopped.
panel() { puppet windows Perch | grep -v 'layer 20 \|layer 101' | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk '$3 > 500 && $3 < 1000 && $4 > 50 && $2 > 60' | head -1; }
opened() { local i; for i in $(seq 1 20); do [ -n "$(panel)" ] && return 0; sleep 0.2; done; return 1; }
gone() { local i; for i in $(seq 1 20); do [ -z "$(panel)" ] && return 0; sleep 0.2; done; return 1; }
# ask TEXT: opens the launcher with its hot key and types
ask() { [ -n "$(panel)" ] || { puppet key opt+space; opened; }; sleep 0.5; puppet type "$1"; sleep 1.5; }
in_text() { AXAPP=com.apple.TextEdit puppet find "$1" --role AXTextArea >/dev/null 2>&1; }
choose_clip() { open -a TextEdit; sleep 1; ask "clipboard history"; puppet key return; sleep 1.5; puppet type "$1"; sleep 1; }
says() { puppet ax $D 20 | grep -q "$1"; }

section "the launcher"
stop || true; rm -f "$L"; puppet move 400 700
mkdir -p "$HOME/probe"; : > "$HOME/probe/launcher.txt"; open -a TextEdit "$HOME/probe/launcher.txt"; sleep 2
defaults write $D launcher.enabled -bool true; defaults write $D clips.enabled -bool true
start "runs with the launcher"; rest "the launcher closed, at rest" 4
echo "windows before:"; puppet windows Perch; open -a TextEdit; sleep 1
puppet key opt+space
if opened; then
  pass "Option-Space opens the launcher"; echo "window: $(panel), in front: $(puppet front)"; puppet windows Perch; shot launcher-home
  [ "$(puppet front)" = TextEdit ] && pass "the app in front stays in front" || fail "the app in front stays in front: $(puppet front)"
  puppet type "calculator"; sleep 1.5; shot launcher-typed; tree 120
  says Calculator && pass "typing at once filters the list" || fail "typing at once filters the list"
  [ ! -s "$HOME/probe/launcher.txt" ] && pass "nothing was typed into the app below" || fail "nothing was typed into the app below"
  puppet key esc; sleep 0.3; [ -n "$(panel)" ] && puppet key esc
  gone && pass "Escape closes the launcher" || fail "Escape closes the launcher: $(panel)"
  ask "12*12"; shot launcher-sum; says 144 && pass "a sum has its answer" || { fail "a sum has its answer"; tree 60; }
  puppet click 200 760; gone && pass "a click elsewhere closes the launcher" || fail "a click elsewhere closes the launcher: $(panel)"
  puppet key opt+space; opened; rest "the open launcher at rest" 10; puppet key opt+space; gone && pass "the hot key closes it again" || { fail "the hot key closes it again"; puppet key esc esc; }

  osascript -e 'tell application "Calculator" to quit' >/dev/null 2>&1
  ask calculator; puppet key return; for i in $(seq 1 20); do pgrep -x Calculator >/dev/null && break; sleep 0.5; done
  check "Return opens the app of the first row" pgrep -x Calculator; gone && pass "the launcher closes as it opens an app" || fail "the launcher closes as it opens an app"
  osascript -e 'tell application "Calculator" to quit' >/dev/null 2>&1

  # A question stands before what cannot be undone, and Return does not say yes.
  touch "$HOME/.Trash/keep-me.txt"; [ -e "$HOME/.Trash/keep-me.txt" ] || fail "a file for the Trash"; ask "empty trash"; shot launcher-trash; puppet key return; sleep 1.5; shot launcher-question; puppet windows Perch
  says "Empty the Trash" && pass "Empty Trash asks first" || { fail "Empty Trash asks first"; tree 80; }
  puppet key return; sleep 2; [ -e "$HOME/.Trash/keep-me.txt" ] && pass "Return does not empty the Trash" || fail "Return does not empty the Trash"
  puppet key esc; sleep 1; shot launcher-after-question; rm -f "$HOME/.Trash/keep-me.txt"; [ -n "$(panel)" ] && puppet key esc esc; gone

  # A clip goes into the app that is in front. Without Accessibility it stays on the clipboard, and Perch says so.
  echo -n "first clip" | pbcopy; sleep 1.5; echo -n "second clip" | pbcopy; sleep 1.5
  choose_clip first; shot launcher-clips; puppet key return; sleep 2; shot launcher-copied
  [ "$(pbpaste)" = "first clip" ] && pass "a chosen clip is on the clipboard" || fail "a chosen clip is on the clipboard: $(pbpaste)"
  in_text "first clip" && fail "nothing is typed without Accessibility" || pass "nothing is typed without Accessibility"
  [ -n "$(panel)" ] && puppet key esc esc; gone

  sleep 1000 & victim=$!; disown; ask processes; puppet key return; sleep 2
  puppet windows Perch | grep -q 'layer 101 ' && pass "Processes opens its page in the panel of the menu bar" || { fail "Processes opens its page in the panel of the menu bar"; puppet windows Perch; }
  puppet clickon "Find a process by name or number"; sleep 0.5; puppet type "$victim"; sleep 1.5; shot launcher-processes
  P=$(where "Stop sleep" --exact); echo "Stop sleep at ${P:-nowhere}"; if [ -n "$P" ]; then puppet click $P; sleep 1; shot launcher-stop-menu; puppet key down return; sleep 2; else tree 70; fi; shot launcher-stopped
  kill -0 $victim 2>/dev/null && { fail "Quit in the menu of a process stops it"; kill $victim; } || pass "Quit in the menu of a process stops it"
  puppet key esc; sleep 0.5
  [ -n "$(panel)" ] && puppet key esc esc; gone
  for word in "switch windows" "emoji" "ports" "disk images"; do ask "$word"; puppet key return; sleep 2; shot "launcher-${word/ /-}"; puppet key esc esc; gone || puppet key esc; done
  puppet key opt+space; opened; puppet key cmd+k; sleep 1; shot launcher-actions; puppet key esc; sleep 0.4
  [ -n "$(panel)" ] && pass "Escape closes only the actions" || fail "Escape closes only the actions"
  # Quitting with the window open.
  stop && pass "quits with the launcher open" || fail "quits with the launcher open"
else fail "Option-Space opens the launcher"; puppet windows Perch; shot launcher-none; fi
allow kTCCServiceAccessibility; start "runs with Accessibility"
echo -n "third clip" | pbcopy; sleep 1.5; echo -n "fourth clip" | pbcopy; sleep 1.5
choose_clip third; puppet key return; sleep 2; shot launcher-pasted
in_text "third clip" && pass "a chosen clip is pasted into the app in front" || { fail "a chosen clip is pasted into the app in front"; AXAPP=com.apple.TextEdit puppet find clip; puppet windows Perch; }
gone; puppet key opt+space; opened && puppet clickon "Launcher Settings" --exact; sleep 2; shot launcher-settings
puppet windows Perch | grep -q 'layer 0 ' && pass "the button opens the settings of the launcher" || { fail "the button opens the settings of the launcher"; puppet windows Perch; }
stop || fail "quits after the launcher"
osascript -e 'tell application "TextEdit" to quit saving no' >/dev/null 2>&1
defaults delete $D launcher.enabled; defaults delete $D clips.enabled
