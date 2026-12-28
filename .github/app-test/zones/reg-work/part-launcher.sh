# The launcher: an app, a file, a sum, the weather app, a key for a row with the long sentence about it.
section "launcher: apps and sums"
chosen() { rows 8 | grep '^  \*' | head -1; }
quit || force; defaults delete $D launcher.hotkeys 2>/dev/null; start; closewin
osascript -e 'tell application "TextEdit" to close every window saving no' >/dev/null 2>&1; osascript -e 'tell application "TextEdit" to quit' >/dev/null 2>&1; upto 5 eval '! pgrep -x TextEdit'; sleep 0.5
R=$(no "$(yes_ pgrep -x TextEdit)"); q "textedit"; S=$(chosen); F=$(eye field); shot launcher-app 500 200 920 700; puppet key return; upto 10 eval '[ "$(front)" = TextEdit ]'
judge "an app is found by its name and opened with Return" "$(both "$R" "$(yes_ alive)")" "$(is "$F" textedit)" "$(both "$(has "$S" "* TextEdit")" "$(is "$(front)" TextEdit)" "$(no "$(yes_ eye shown)")")" "chosen:$S; in front $(front)"
for p in "12*34=408" "15% of 80=12"; do
  s="${p%=*}"; a="${p#*=}"; pbcopy <<< "mark"; q "$s"; S=$(chosen); [ "$s" = "12*34" ] && shot launcher-sum 500 200 920 700; puppet key return; sleep 0.8
  judge "the sum $s" "$(some "$S")" "$(no "$(yes_ eye shown)")" "$(both "$(has "$S" " is $a")" "$(is "$(pbpaste)" "$a")")" "chosen:$S; copied “$(pbpaste)”"
done
q "weather"; S=$(chosen); F=$(eye field); puppet key return; upto 12 eval '[ "$(front)" = Weather ]'; judge "the weather app is found and opened" "$(yes_ test -d /System/Applications/Weather.app)" "$(is "$F" weather)" "$(both "$(has "$S" "* Weather")" "$(is "$(front)" Weather)")" "chosen:$S; in front $(front)"
sleep 1; osascript -e 'tell application "Weather" to quit' >/dev/null 2>&1; sleep 0.5; pkill -x Weather
section "launcher: files"
DOCF="$HOME/Documents/Garden/Quillwort plan.txt"; WAS=$(mdutil -s / 2>/dev/null | tail -1); echo "  Spotlight before: $WAS"
case "$WAS" in *disabled*) sudo mdutil -a -i on >/dev/null 2>&1; sleep 3 ;; esac; touch "$DOCF"; guard 20 mdimport "$DOCF" 2>&1 | tail -2
found() { mdfind -onlyin "$HOME" 'kMDItemDisplayName == "*quillwort*"cd' 2>/dev/null | grep -q Quillwort; }
upto 35 found; R=$(yes_ found); q "quillwort" 1.6; S=$(chosen); F=$(eye field); rows 6; shot launcher-file 500 200 920 700; puppet key return; upto 8 eval '[ "$(docs)" = "tulips by the wall" ]'
judge "a file is found by its name and opened with Return" "$R" "$(is "$F" quillwort)" "$(both "$(has "$S" "Quillwort plan")" "$(is "$(docs)" "tulips by the wall")")" "Spotlight has it: $R; chosen:$S; TextEdit shows “$(docs | head -c 60)”"
case "$WAS" in *disabled*) sudo mdutil -a -i off >/dev/null 2>&1 ;; esac
section "launcher: a key for a row, the whole sentence"
q "textedit"; puppet key cmd+k; sleep 0.5; puppet type "hot key"; sleep 0.4; puppet key return; sleep 0.6; R=$(yes_ puppet find "Press the hot key for"); puppet key cmd+shift+p; sleep 0.8
L=$(puppet find "Hot key" --role AXStaticText 2>/dev/null | sed -E 's/.*value="([^"]*)".*/\1/' | head -1); shot launcher-key 500 200 920 700; G=$(hand read "$(ls -t "$OUT"/*-launcher-key.png | head -1)")
WHOLE="set. In other apps it is no longer the command palette or Page Setup"
judge "the long sentence about the key is whole on the screen" "$R" "$(has "$L" "Hot key")" "$(both "$(has "$L" "$WHOLE")" "$(has "$(letters "$G")" "$(letters "$WHOLE")")" "$(no "$(has "$G" "…")")")" "it says “$L”; macOS reads: $(printf %s "$G" | tail -c 420)"
sleep 6.2; shot launcher-key-after 500 200 920 700; lclose
osascript -e 'tell application "Finder" to activate' >/dev/null 2>&1; sleep 1; R=$(both "$(is "$(front)" Finder)" "$(yes_ defaults read $D launcher.hotkeys)"); puppet key cmd+shift+p; upto 6 eval '[ "$(front)" = TextEdit ]'
judge "the key opens the app from everywhere" "$R" 1 "$(is "$(front)" TextEdit)" "in front $(front)"
quit; defaults delete $D launcher.hotkeys 2>/dev/null
