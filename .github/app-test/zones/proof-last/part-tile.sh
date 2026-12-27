# Temporary: a window that is tiled ends over the dock, and at the bottom when the dock hides.
section "tiling beside the dock"
cp "$SUP/shortcuts.json" "$W/shortcuts.kept" 2>/dev/null; echo '[{"id":"tmax","combo":{"code":46,"mods":6912},"action":{"kind":"feature","value":"tile.maximize"}}]' > "$SUP/shortcuts.json"; defaults write $D shortcuts.enabled -bool true
restart; closewin; doc; hand frame TextEdit 200 100 700 500; puppet key ctrl+opt+shift+cmd+m; sleep 1.2; FR=$(hand frame TextEdit); UP=$(echo "$FR" | awk '{print $(NF-2)+$NF}'); echo "  with the dock up: $FR"
quit; defaults write $D autohide -bool true; start; closewin; open -a TextEdit; hand frame TextEdit 200 100 700 500; puppet move 960 500; sleep 2; puppet key ctrl+opt+shift+cmd+m; sleep 1.2; FR=$(hand frame TextEdit); DOWN=$(echo "$FR" | awk '{print $(NF-2)+$NF}'); echo "  with a dock that hides: $FR"
judge "a tiled window ends over the dock, and at the bottom when the dock hides" "$(has "$FR" TextEdit)" "$(within "${UP:-0}" 650 1080)" "$(both "$(within "${UP:-0}" 940 1005)" "$(within "${DOWN:-0}" 1060 1080)")" "foot ${UP:-?} with the dock, ${DOWN:-?} with one that hides"
quit; defaults write $D autohide -bool false; rm -f "$SUP/shortcuts.json"; [ -f "$W/shortcuts.kept" ] && cp "$W/shortcuts.kept" "$SUP/shortcuts.json"; pkill -9 TextEdit; start; closewin
