section "A undo of typed text, with TextEdit as a control"
opencalc
und() { puppet key cmd+z; sleep 0.7; echo "  $1"; answers; }
puppet key cmd+n; sleep 0.6; puppet type 'one 1 + 1'; sleep 1.5; und "typed, 1.5 s, undo once"; und "undo twice"; puppet key cmd+shift+z; sleep 0.7; echo "  redo"; answers
puppet key cmd+a; puppet key delete; sleep 0.5; puppet type 'two 2 + 2'; und "typed, undo at once"; und "undo twice"; und "undo three times"
puppet key cmd+a; puppet key delete; sleep 0.5; paste 'three 3 + 3'; sleep 1; und "pasted, undo once"
puppet key cmd+n; sleep 0.6; puppet key a b c space 1 = 2; sleep 1.2; answers; und "real key codes, undo once"
puppet key cmd+a; puppet key delete; sleep 0.4; puppet type $'four 4\nfive 5'; sleep 1.2; puppet key delete; sleep 0.8; answers; und "one delete, undo once"; und "undo twice"; wshot undo-end
printf 'start' > "$HOME/u.txt"; open -a TextEdit "$HOME/u.txt"; sleep 3; puppet key cmd+down; puppet type ' one 1 + 1'; sleep 1.5; puppet key cmd+z; sleep 0.7
echo "TextEdit after one undo: $(osascript -e 'tell application "TextEdit" to get text of front document' 2>&1)"; osascript -e 'tell application "TextEdit" to quit saving no' >/dev/null 2>&1; sleep 1

section "B references by the backslash key; cut, moved and taken to another sheet"
opencalc
puppet key cmd+n; sleep 0.6; paste $'$100\n$50\nEach: '; puppet key cmd+down; puppet key 'cmd+\'; sleep 0.7; puppet type " / 2"; sleep 1; answers; sheets | tail -1; wshot ref-made
puppet key cmd+a; puppet key cmd+x; sleep 0.8; puppet type $'Moved\n'; sleep 0.3; puppet key cmd+v; sleep 1.2; echo "whole sheet cut and pasted under a new first line"; answers; sheets | tail -1; wshot ref-cut-paste
puppet key cmd+a; puppet key cmd+c; sleep 0.3; puppet pasteboard | cut -c1-300; puppet key cmd+n; sleep 0.8; puppet type $'Copy of it\n'; puppet key cmd+v; sleep 1.2; echo "copied into another sheet"; answers; sheets | tail -1

section "C pointer over the answers"
puppet key cmd+n; sleep 0.6; paste $'$10\n$20\n$30\n$40\n$50\n$60'; sleep 1; B=($(bounds)); AX=$((B[0]+B[2]-60)); AY=$((B[1]+66))
puppet move $((AX-300)) $AY; for y in $(seq $AY 4 $((AY+160))); do puppet move $AX $y; done; sleep 0.4; wshot hover-slow
puppet move $((B[0]-60)) $((B[1]+200)); sleep 0.6; wshot hover-pointer-away; echo "at an answer: $(puppet at $AX $AY)"
puppet click $AX $AY 2 opt; sleep 0.3; wshot option-double; echo "copied: $(pbpaste)"
puppet rclick $AX $((AY+29)); sleep 0.6; shot answer-menu; puppet key esc; sleep 0.4

section "D export"
puppet key cmd+n; sleep 0.6; paste $'# Trip & <budget>\nFlights: $1,240\nnights = 4\nhotel nights x $180\nsubtotal\n+ 8% tax\n---\n2 x 3\n6 km #run'; sleep 1
expo() { puppet clickon "Sheet Options" --role AXButton >/dev/null; sleep 0.8; puppet type "Exp"; sleep 0.3; puppet key right; sleep 0.4; [ "$1" = 1 ] || puppet key $(printf 'down %.0s' $(seq 2 $1)); sleep 0.2; puppet key return; sleep 8; [ "$1" = 1 ] && wshot save-sheet; puppet key return; sleep 3; }
expo 1; expo 2; expo 3; ls -la "$HOME/Documents"; for f in "$HOME/Documents"/*; do [ -f "$f" ] && cp "$f" "$OUT/export-$(basename "$f" | tr -c 'A-Za-z0-9.\n' '_')"; done; wshot after-exports
puppet clickon "Sheet Options" --role AXButton >/dev/null; sleep 0.8; puppet type "Copy as"; sleep 0.3; puppet key return; sleep 1; puppet pasteboard | head -2; osascript -e 'set f to open for access POSIX file "'"$OUT"'/copied.png" with write permission' -e 'write (the clipboard as «class PNGf») to f' -e 'close access f' 2>&1
