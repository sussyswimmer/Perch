# app: 0.19.0
# os: macos-26
# minutes: 25
. .github/app-test/zones/calculator/lib.sh
puppet mode 1920 1080; date; echo "zone: $(readlink /etc/localtime)"
section "the command line"
"$P" --calc-check --all > "$OUT/calc-check.txt" 2>&1; echo "exit $?"; tail -25 "$OUT/calc-check.txt"
while IFS='|' read -r line want; do
  got=$("$P" --calc "$line" 2>&1 | grep -v '^20' | tail -1); printf 'CALC %-62s -> %-28s right: %s\n' "$(echo "$line" | cut -c1-62)" "$got" "$want"
done < .github/app-test/zones/calculator/calc-lines.txt
now=$(date +%H:%M); echo "now $now"; for l in "hours until 11pm" "hours since 1am" "11pm - now" "now"; do echo "CALC $l -> $("$P" --calc "$l" 2>&1 | tail -1)"; done

section "first opening"
defaults write $D tools.tallyKey -bool true
start; closewin
opencalc; wshot opened; sheets
puppet type $'# Trip to Da Nang\nFlights: $1,240\nnights = 4\nhotel nights x $180\nfood $60 x nights\nsubtotal\n+ 8% tax\n---\nbeach run 5 km in miles\nJune 20 + 3 weeks\n9:30am + 2h 45m\n$100 in EUR\n$20 lunch #food\n$30 dinner #food\ntotal of #food\naverage of #food'
sleep 2; wshot typed; answers; sheets
section "accessibility of the answers"
puppet ax $D 14 > "$OUT/ax-calculator.txt"; grep -n "720.00\|Total\|AXPopUp\|AXTextArea\|New Sheet\|Sheet Options\|Scratchpad" "$OUT/ax-calculator.txt" | cut -c1-200 | head -30

section "undo and redo"
puppet key cmd+n; sleep 0.6
puppet type $'alpha 1 + 1\n'; sleep 0.5; puppet type $'beta 2 + 2\n'; sleep 0.5; puppet type 'gamma 3 + 3'; sleep 1; answers
puppet key right; puppet key cmd+z; sleep 0.8; echo "after one undo"; answers
puppet key right; puppet key cmd+shift+z; sleep 0.8; echo "after redo"; answers
puppet key right; puppet key cmd+t; sleep 0.8; echo "after cmd+T"; answers
puppet key right; puppet key cmd+z; sleep 0.8; echo "cmd+T undone"; answers; wshot undo

section "a second sheet, its name, its order"
newsheet $'Groceries\neggs 2 x $3.20\ncoffee 1.5 lb in kg\noat milk 3 x $2.79'
sheets; wshot three-sheets
puppet find "Trip to Da Nang" --role AXButton
puppet clickon "Trip to Da Nang" --role AXButton; sleep 0.8; wshot chosen-first
echo "order of the list before an edit"; puppet find ", " --role AXButton | grep -i line | cut -c1-120
puppet key cmd+up; puppet key cmd+right; puppet type " and Hue"; sleep 1.2; wshot renamed
echo "order after an edit"; puppet find ", " --role AXButton | grep -i line | cut -c1-120; sheets

section "double click on an answer"
newsheet $'Flights: $1,240\n4 nights x $180\nEach: '
B=($(bounds)); echo "bounds ${B[*]}"
puppet key cmd+down; sleep 0.3; wshot before-ref
C=$(puppet center '$720.00' --role AXButton 2>&1); echo "720 at $C"
if [[ "$C" =~ ^[0-9] ]]; then puppet click $C 2; else echo "no such element; by coordinates"; puppet click $((B[0]+B[2]-60)) $((B[1]+92)) 2; fi
sleep 0.8; puppet type " / 2"; sleep 1.2; wshot ref; answers; sheets
puppet key cmd+up; puppet key down cmd+right; puppet type " x 2"; sleep 1; echo "the line it points at changed"; answers; wshot ref-changed
echo "a click right of the text, option double click copies"
C=$(puppet center '$1,240.00' --role AXButton 2>&1); printf 'x' | pbcopy; [[ "$C" =~ ^[0-9] ]] && { puppet click $C 2 opt; sleep 0.3; wshot copied; pbpaste; echo; }
puppet key cmd+down; puppet type $'\n'; puppet key cmd+'\\'; sleep 0.8; puppet type " + 1"; sleep 0.8; echo "cmd+backslash"; answers; sheets

section "references cut, moved and taken to another sheet"
newsheet $'$100\n$50\nEach: '; puppet key cmd+down; puppet key cmd+'\\'; sleep 0.5; puppet type " / 2"; sleep 1; answers; sheets
puppet key shift+cmd+left; puppet key cmd+c; sleep 0.3; puppet pasteboard; puppet key cmd+down; puppet type $'\n'; puppet key cmd+v; sleep 1; echo "the line pasted again below"; answers; sheets
puppet key cmd+a; puppet key cmd+x; sleep 0.8; puppet type $'Moved\n'; sleep 0.3; puppet key cmd+v; sleep 1.2; echo "the whole sheet cut and pasted back under a new first line"; answers; sheets; wshot cut-paste
puppet key cmd+a; puppet key cmd+c; sleep 0.3; puppet pasteboard | cut -c1-300
newsheet $'$100\n$50\nEach: '; puppet key cmd+down; puppet key cmd+'\\'; sleep 0.4; puppet type " / 2"; sleep 1
puppet key cmd+a; puppet key cmd+c; sleep 0.3; puppet key cmd+n; sleep 0.8; puppet type $'Copy of it\n'; puppet key cmd+v; sleep 1.2; echo "copied into another sheet"; answers; sheets; wshot other-sheet

section "the foot"
newsheet $'$10\n$20\n$60\n5 km'
B=($(bounds)); FX=$((B[0]+B[2]-80)); FY=$((B[1]+B[3]-20))
puppet click $FX $FY; sleep 0.6; wshot foot-menu; shot foot-menu-full; puppet key down down return; sleep 0.6; wshot foot-average; sheets | tail -1
puppet click $FX $FY; sleep 0.5; puppet key down down down return; sleep 0.6; wshot foot-third
puppet click $FX $FY; sleep 0.5; puppet key down down down down return; sleep 0.6; wshot foot-fourth; sheets | tail -1

section "sheet options: export"
puppet find "Sheet Options"; puppet clickon "Sheet Options" --role AXButton; sleep 0.8; shot options-menu
puppet type "Exp"; sleep 0.3; puppet key right; sleep 0.4; shot export-menu; puppet key return; sleep 1.5; shot save-panel; puppet windows Perch
puppet key return; sleep 1.5; shot after-save
find "$HOME/Documents" "$HOME/Desktop" "$HOME/Downloads" -newer "$OUT/calc-check.txt" -type f 2>/dev/null
section "end of run"
wshot last; sheets; cp "$J" "$OUT/sheets-1.json"; cpu; quit; crashes; tail -20 "$OUT/perch-err.log"
