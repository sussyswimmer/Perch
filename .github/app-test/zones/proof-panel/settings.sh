section "6 Settings: search, keys, buttons"
closewin; settings General; head_of() { puppet ax $D 14 | grep AXHeading | head -1 | sed -E 's/^ *//; s/ \[.*//'; }
field() { puppet value "Search settings" --role AXTextField; }
i=0; while IFS='|' read -r q pane; do
  puppet key cmd+f; sleep 0.15; puppet key cmd+a; puppet type "$q"; sleep 0.6; H=$(puppet ax $D 16 | grep AXButton | grep -v "Perch panel" | awk -F'"' '{print $2}' | head -5 | tr '\n' ';' | cut -c1-150)
  if puppet find "No results" --exact >/dev/null 2>&1; then fail "search [$q]: No results"; else puppet key return; sleep 0.5; echo "$(head_of)" | grep -qF "\"$pane\"" && pass "search [$q] opens $pane" || fail "search [$q]: wanted $pane, it is $(head_of); $H"; fi
done <<'T'
license|General
What's New|General
wifi|Features
Lines for each notch|Mouse & Keyboard
My Schedule|Daylight
Green button|Windows
dark|Appearance
startup|General
auto hide|Behavior
Left Half|Windows
Apps that stay open|Apps & System
T
shot search; puppet key cmd+f; puppet key cmd+a; puppet type "zzzz"; sleep 0.6; yes_ "a word that is nowhere finds nothing" puppet find "No results" --exact
puppet key cmd+a; puppet type dock; sleep 0.4; puppet key esc; puppet type sound; sleep 0.5; is "typed right after Escape emptied the field" "$(field)" sound
puppet key cmd+a; puppet type gap; sleep 0.4; puppet key delete delete delete; puppet type spacing; sleep 0.5; is "typed right after Backspace emptied it" "$(field)" spacing; shot search-spacing
puppet key cmd+a delete; closewin; settings General; puppet key down; sleep 0.5; A=$(head_of); puppet key down; sleep 0.5; echo "   Down: $A, then $(head_of)"; [ "$A" != "$(head_of)" ] && pass "the arrows walk the list in a window just opened" || fail "Down does nothing"
n=0; for p in General Features Cleaner Behavior Appearance Apps Icons Widgets Spaces; do n=$((n+1)); puppet key cmd+$n; sleep 0.5; head_of | grep -qF "\"$p\"" && pass "cmd+$n: $p" || fail "cmd+$n: wanted $p, it is $(head_of)"; done
for p in Calculator General Cleaner Icons Sound Tools; do settings "$p"; R=$(puppet windows Perch | grep '"Perch Settings"\|"Settings"\|"General"\|layer 0' | head -1 | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/'); shot "pane-$p" $R; puppet scroll 1100 700 -900; sleep 0.4; shot "pane-$p-2" $R; done
echo "--- the keys of a window"
settings General; W 4; onscreen() { puppet windows Perch | grep -q "layer 0 "; }
puppet key cmd+h; sleep 0.9; onscreen && fail "cmd+H leaves the window" || pass "cmd+H hides the window"; alive && pass "Perch runs on, its dock stays: $(puppet windows Perch | grep -c 'layer 20')" || fail "gone"; echo "front $(puppet front)"; open -a /Applications/Perch.app; sleep 1.2; onscreen && pass "opening Perch brings it back" || fail "it does not come back"
puppet key cmd+m; sleep 1.2; onscreen && fail "cmd+M leaves the window" || pass "cmd+M puts it away"; open -a /Applications/Perch.app; sleep 1.5; onscreen && pass "and it comes back" || fail "it does not come back"
puppet key cmd+w; sleep 0.8; onscreen && fail "cmd+W leaves the window" || pass "cmd+W closes it"; alive && pass "Perch runs on" || fail "Perch is gone"
back; opencalc; puppet key cmd+q; sleep 1.2; alive && pass "cmd+Q over the calculator leaves Perch alone" || { fail "cmd+Q over the calculator ends Perch"; start; }; closewin
settings General; puppet key cmd+q; sleep 2; alive && fail "cmd+Q in Settings does nothing" || pass "cmd+Q in Settings quits Perch"; echo "   Dock autohide: $(defaults read com.apple.dock autohide 2>&1 | tail -1)"; alive || start; closewin
