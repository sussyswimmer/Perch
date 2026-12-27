section "1 answers that refer to other lines"
J="$SUP/tally/sheets.json"
bounds() { puppet windows Perch | grep -F "\"Calculator" | head -1 | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/'; }
wshot() { local b; b=$(bounds); if [ -n "$b" ]; then shot "$1" $b; else echo "no Calculator window for $1"; shot "$1"; fi; }
opencalc() { local i; for i in 1 2 3; do puppet key ctrl+opt+cmd+k; sleep 1; [ -n "$(bounds)" ] && return 0; done; fail "the calculator does not open by its key"; W; }
paste() { printf '%s' "$1" | pbcopy; puppet key cmd+v; sleep 0.7; }
sheet() { puppet key cmd+n; sleep 0.6; paste "$1"; }
place() { B=($(bounds)); AX=$((B[0]+B[2]-60)); AY=$((B[1]+66)); TX=$(puppet find Sheet --role AXTextArea --exact | head -1 | sed -E 's/.*\[(-?[0-9]+),.*/\1/'); }
# lines : the sheet with its answers, without the total, spaces drawn together. "no key arrived" when nothing was copied.
raw() { printf 'no key arrived' | pbcopy; puppet key shift+cmd+c; sleep 0.4; pbpaste | python3 -c "import sys; t = sys.stdin.read().split('\n\n')[0]; print('|'.join(' '.join(l.split()) for l in t.split('\n')))"; }
lines() { puppet key cmd+down; sleep 0.15; raw; }
want() { is "$1" "$(lines)" "$2"; }
base() { sheet $'Rent $100\nFood $50\nEach: '; puppet key cmd+down; puppet key 'cmd+\'; sleep 0.6; puppet type " / 2"; sleep 1; }
BASE='Rent $100 $100.00|Food $50 $50.00|Each: $50.00 / 2 $25.00'
closewin; quit; defaults write $D tools.tallyKey -bool true; start; closewin
over() { puppet windows | grep -E '^(Perch .*"Calculator|TextEdit )' | head -1 | grep -q '^Perch'; }
echo "--- in front of the app in front"
textedit; opencalc; yes_ "opened by its key it lies over TextEdit" over; puppet windows | grep -E '"Calculator|^TextEdit' | head -3; shot calc-front; puppet key cmd+n; sleep 0.6; puppet type "1 + 1"; sleep 0.8; raw | grep -q '1 + 1 2' && pass "and the letters go into it" || fail "the letters: $(raw)"
T=($(puppet windows TextEdit | grep "layer 0" | head -1 | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2/')); puppet click $((T[0]+60)) $((T[1]+150)); sleep 0.8; no_ "a click in TextEdit brings it over the calculator" over; puppet key ctrl+opt+cmd+k; sleep 0.8; yes_ "the key brings it over TextEdit again" over; shot calc-front-again; puppet key ctrl+opt+cmd+k; sleep 0.8; [ -z "$(bounds)" ] && pass "once more closes it" || fail "it stays open"
puppet type " and on"; sleep 0.6; AXAPP=TextEdit puppet find " and on" --role AXTextArea >/dev/null && pass "the keys are TextEdit's again" || fail "TextEdit does not get the keys"; opencalc
echo "--- references"
base; want "made" "$BASE"
puppet key cmd+up down shift+down cmd+x; sleep 0.7; wshot ref-cut; puppet key cmd+v; sleep 1.2; want "its line cut and pasted straight back" "$BASE"
base; puppet key cmd+up down cmd+left delete; sleep 0.8; wshot ref-joined; puppet key cmd+z; sleep 1.2; want "two lines joined, undone" "$BASE"
base; puppet key cmd+up down cmd+left; puppet type $'Tea $5\n'; sleep 1; want "a line typed in front" 'Rent $100 $100.00|Tea $5 $5.00|Food $50 $50.00|Each: $50.00 / 2 $25.00'
base; puppet key cmd+up down shift+down delete; sleep 0.8; wshot ref-deleted; puppet key cmd+z; sleep 1.2; want "its line deleted, undone" "$BASE"
section "2 lines and answers dragged, then typed on"
MOVED='Food $50 $50.00|Each: $50.00 / 2 $25.00|Rent $100 $100.00|Tea $5 $5.00'; WAS='Rent $100 $100.00|Food $50 $50.00|Each: $50.00 / 2 $25.00|Tea $5 $5.00'
sheet $'Rent $100\nFood $50\nEach: '; puppet key cmd+down 'cmd+\'; sleep 0.6; puppet type $' / 2\nTea $5'; sleep 1; want "before the drag" "$WAS"; place; echo "text from $TX, answers at $AX $AY"
# after a drag, when no key arrives: does a click in the sheet give the keys back?
lost() { [ "$(raw)" = "no key arrived" ] || return 1; puppet windows | grep -E '"Calculator|^TextEdit' | head -2; puppet click $((TX+250)) $((AY+200)); sleep 0.5; echo "   no key arrived; after a click in the sheet: $(raw)"; }
puppet key cmd+up down shift+down shift+down; sleep 0.3; puppet drag $((TX+40)) $((AY+29)) $((TX+2)) $((AY-4)) 1.2 0.6; sleep 0.8; puppet key cmd+z; sleep 1.2; wshot drag-undone; want "Command-Z right after the drag" "$WAS"; lost
puppet key cmd+up down shift+down shift+down; sleep 0.3; puppet drag $((TX+40)) $((AY+29)) $((TX+2)) $((AY-4)) 1.2 0.6; sleep 1; want "two lines dragged to the top" "$MOVED"; wshot drag-lines; lost
sheet $'Rent $100\nFood $50\nMore: '; sleep 0.4; place; puppet drag $AX $AY $((TX+160)) $((AY+58)) 1.2 0.6; sleep 0.8; puppet type " / 4"; sleep 1; wshot drag-answer; want "an answer dragged into a line, typed on" 'Rent $100 $100.00|Food $50 $50.00|More: $100.00 / 4 $25.00'; lost; yes_ "it lies over TextEdit all the while" over
echo "--- the same drag in a window that is not Perch's"; closewin
swiftc -O $Z/dragkeys.swift -o bin/dragkeys 2>&1 | grep -A4 error:
for m in none make anew late; do back; bin/dragkeys $m > /tmp/dk-$m.txt 2>&1 & DK=$!; sleep 1.5; R=($(puppet windows dragkeys | head -1 | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2/')); puppet key cmd+up; puppet type 1; puppet key cmd+up shift+down; sleep 0.2
  [ $m = none ] && shot dragkeys; puppet drag $((R[0]+30)) $((R[1]+42)) $((R[0]+8)) $((R[1]+88)) 1 0.5; sleep 1; puppet type X; sleep 0.4; puppet click $((R[0]+200)) $((R[1]+200)); sleep 0.4; puppet type Y; sleep 0.4; kill $DK; wait $DK 2>/dev/null; echo "   [$m]"; sed 's/^/     /' /tmp/dk-$m.txt | head -24; done
back; opencalc
section "3 what VoiceOver finds"
sheet $'$10\n$20\nA word\n$30\n$40'; sleep 0.8; puppet ax $D 16 | grep 'desc=".*, line [0-9]' | sed -E 's/^ +/   /; s/Name:/ /g' | cut -c1-170
is "answers in the tree" "$(puppet ax $D 16 | grep -oE 'desc="[^"]*, line [0-9]+"' | sort -u | tr '\n' ' ' | xargs)" 'desc=$10.00, line 1 desc=$20.00, line 2 desc=$30.00, line 4 desc=$40.00, line 5'
printf nothing | pbcopy; puppet axpress '$20.00, line 2' --exact; sleep 0.4; is "press copies it" "$(pbpaste)" 20.00
puppet key cmd+down; puppet type $'\nHalf: '; sleep 0.5; nt custom '$20.00, line 2' "Insert Reference"; sleep 0.6; puppet type " / 2"; sleep 1; wshot insert-reference; lines | grep -qF 'Half: $20.00 / 2 $10.00' && pass "Insert Reference works from there" || fail "Insert Reference: $(lines)"
section "4 sheets that cannot be saved"
compact() { opencalc; puppet axpress "Open as Scratchpad" --exact --role AXButton >/dev/null || echo "no button Open as Scratchpad"; sleep 1.2; puppet windows Perch | grep -F '"Calculator'; }
says_() { puppet find "Perch cannot write your sheets"; }
sheet $'Kept?\n1 + 1'; sleep 1.5; chmod 500 "$SUP/tally"; puppet type $'\nimportant 300 + 3'; until_ 12 says_ && pass "the full window says it is not saved" || fail "nothing says that it is not saved"; wshot unsaved-full
closewin; compact; sleep 0.5; wshot unsaved-compact; yes_ "and the compact one" says_; puppet key cmd+down; puppet type $'\nin the small one 7 + 7'; sleep 0.6
chmod 700 "$SUP/tally"; gone_() { ! says_; }; until_ 16 gone_ && pass "the line goes once it can be saved" || fail "the line stays"; sleep 0.6; grep -q "important 300" "$J" && grep -q "7 + 7" "$J" && pass "and both texts are in the file" || { fail "not in the file"; grep -o "important 300\|7 + 7" "$J" | head; wshot not-in-file; }
closewin
