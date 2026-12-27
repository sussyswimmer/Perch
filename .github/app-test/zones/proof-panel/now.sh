section "6 the Now tab, a color in the launcher, the search"
closewin; quit; defaults write $D launcher.enabled -bool true; defaults write $D launcher.guideShown -bool true; defaults write $D clips.enabled -bool true; mkdir -p "$SUP/Claude"
printf '{"state":"permission","cwd":"/Users/x/a-folder-with-a-long-name-in-it","time":%s,"terminal":"Apple_Terminal"}\n' "$(date +%s)" > "$SUP/Claude/one.json"
printf '{"state":"working","cwd":"/Users/x/bird-project","time":%s,"terminal":"Apple_Terminal"}\n' "$(($(date +%s)-5))" > "$SUP/Claude/two.json"
start; closewin; textedit; hoverpill; tab Now; sleep 0.5; panel now-permission; puppet find "Needs permission" | head -2; away; rm -f "$SUP"/Claude/{one,two}.json
printf 'rgb(255, 128, 0)' | pbcopy; sleep 1.5; printf 'some plain words' | pbcopy; sleep 1.5; clips 3
puppet key alt+space; sleep 1; puppet type "clipboard history"; sleep 0.8; puppet key return; sleep 1; shot launcher-color 480 150 960 700; puppet find "rgb(255, 128, 0)" | head -2; puppet key esc esc; sleep 0.5
settings General; puppet key cmd+f; puppet type gap; sleep 0.4; puppet key delete delete delete; puppet type spacing; sleep 0.6; puppet find spacing --role AXTextField | head -1; puppet find spacing --role AXTextField >/dev/null && pass "typed right after Backspace emptied it: spacing" || fail "typed after Backspace"
while IFS='|' read -r q pane; do puppet key cmd+f; sleep 0.15; puppet key cmd+a; puppet type "$q"; sleep 0.6; puppet key return; sleep 0.6; H=$(puppet ax $D 14 | grep AXHeading | head -1); echo "$H" | grep -qF "\"$pane\"" && puppet find "$q" | grep -v "AXTextField\|AXButton" | grep -q . && pass "search [$q] opens $pane, and the words are there" || fail "search [$q]: $H"; done <<'T'
Green button|Tools
My Schedule|Launcher
T
shot search-green
settings Calculator; puppet axpress "Open Calculator" --exact --role AXButton >/dev/null; sleep 1; puppet windows Perch | grep -E '"Calculator|"Perch Settings|"Settings' | head -2; puppet windows Perch | grep "layer 0" | head -1 | grep -q '"Calculator' && pass "Open Calculator in Settings brings it over Settings" || fail "it is behind Settings"; puppet key cmd+n; sleep 0.5; puppet type "2 + 3"; sleep 0.7; raw | grep -q '2 + 3 5' && pass "and the letters go into it" || fail "the letters: $(raw)"; shot calc-settings; closewin
