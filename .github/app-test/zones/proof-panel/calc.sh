section "1 answers that refer to other lines"
J="$SUP/tally/sheets.json"
bounds() { puppet windows Perch | grep -F "\"Calculator" | head -1 | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/'; }
wshot() { local b; b=$(bounds); if [ -n "$b" ]; then shot "$1" $b; else echo "no Calculator window for $1"; shot "$1"; fi; }
opencalc() { local i; for i in 1 2 3; do puppet key ctrl+opt+cmd+k; sleep 1; [ -n "$(bounds)" ] && return 0; done; fail "the calculator does not open by its key"; W; }
paste() { printf '%s' "$1" | pbcopy; puppet key cmd+v; sleep 0.7; }
sheet() { puppet key cmd+n; sleep 0.6; paste "$1"; }
place() { B=($(bounds)); AX=$((B[0]+B[2]-60)); AY=$((B[1]+66)); TX=$(puppet find Sheet --role AXTextArea --exact | head -1 | sed -E 's/.*\[(-?[0-9]+),.*/\1/'); }
# lines : the sheet with its answers, without the total, spaces drawn together
lines() { puppet key shift+cmd+c; sleep 0.4; pbpaste | python3 -c "import sys; t = sys.stdin.read().split('\n\n')[0]; print('|'.join(' '.join(l.split()) for l in t.split('\n')))"; }
want() { is "$1" "$(lines)" "$2"; }
base() { sheet $'Rent $100\nFood $50\nEach: '; puppet key cmd+down; puppet key 'cmd+\'; sleep 0.6; puppet type " / 2"; sleep 1; }
BASE='Rent $100 $100.00|Food $50 $50.00|Each: $50.00 / 2 $25.00'
closewin; quit; defaults write $D tools.tallyKey -bool true; start; closewin; opencalc
base; want "made" "$BASE"; wshot ref-made; puppet key cmd+a cmd+c; sleep 0.4; is "other apps get" "$(pbpaste | tail -1)" 'Each: $50.00 / 2'
puppet key cmd+n; sleep 0.8; puppet key cmd+v; sleep 1.2; want "copied into a new sheet" "$BASE"; wshot ref-copied
puppet key cmd+up down cmd+right; puppet type 0; sleep 1; want "and the copy is alive: the line above changed" 'Rent $100 $100.00|Food $500 $500.00|Each: $500.00 / 2 $250.00'
base; puppet key cmd+a cmd+x; sleep 0.6; puppet key cmd+v; sleep 1.2; want "the whole sheet cut and pasted back" "$BASE"
puppet key cmd+a delete; sleep 0.6; puppet key cmd+z; sleep 1.2; want "all deleted, undone" "$BASE"; puppet key cmd+shift+z; sleep 0.6; puppet key cmd+z; sleep 1.2; want "redone and undone" "$BASE"
puppet key cmd+up down shift+down cmd+x; sleep 0.7; echo "   cut: $(lines)"; puppet key cmd+v; sleep 1.2; want "its line cut and pasted straight back" "$BASE"
puppet key cmd+up down cmd+left delete; sleep 0.8; echo "   joined: $(lines)"; puppet key cmd+z; sleep 1.2; want "two lines joined, undone" "$BASE"
puppet key cmd+up down cmd+left; puppet type $'Tea $5\n'; sleep 1; want "a line typed in front" 'Rent $100 $100.00|Tea $5 $5.00|Food $50 $50.00|Each: $50.00 / 2 $25.00'
base; puppet key cmd+up down shift+down delete; sleep 0.8; puppet key cmd+z; sleep 1.2; want "its line deleted, undone" "$BASE"
sheet $'Rent $100\nFood $50\nTea $5\nEach: '; puppet key cmd+down; place; puppet click $AX $AY 2; sleep 0.8; puppet type " / 2"; sleep 1
want "a double click on an answer" 'Rent $100 $100.00|Food $50 $50.00|Tea $5 $5.00|Each: $100.00 / 2 $50.00'; puppet key cmd+up shift+down cmd+x; sleep 0.6; puppet key down cmd+left cmd+v; sleep 1.2; want "its line one lower" 'Food $50 $50.00|Rent $100 $100.00|Tea $5 $5.00|Each: $100.00 / 2 $50.00'
section "2 lines and answers dragged"
sheet $'Rent $100\nFood $50\nEach: '; puppet key cmd+down 'cmd+\'; sleep 0.6; puppet type $' / 2\nTea $5'; sleep 1; echo "   $(lines)"; place; echo "text from $TX, answers at $AX $AY"
puppet key cmd+up down shift+down shift+down; sleep 0.3; wshot drag-before; puppet drag $((TX+40)) $((AY+29)) $((TX+2)) $((AY-4)) 1.2 0.6; sleep 1.2; wshot drag-lines; L=$(lines); echo "   $L"
echo "$L" | grep -qF 'Each: $50.00 / 2 $25.00' && pass "the dragged lines keep the figure" || fail "after the drag: $L"; puppet key cmd+z; sleep 1.2; want "the drag undone" 'Rent $100 $100.00|Food $50 $50.00|Each: $50.00 / 2 $25.00|Tea $5 $5.00'
sheet $'Rent $100\nFood $50\nMore: '; place; puppet drag $AX $AY $((TX+160)) $((AY+58)) 1.2 0.6; sleep 1; puppet type " / 4"; sleep 1; L=$(lines); echo "   $L"; wshot drag-answer; echo "$L" | grep -qF '$100.00' && echo "$L" | grep -qF '$25.00' && pass "an answer dragged into a later line is a reference" || fail "an answer dragged: $L"
section "3 what VoiceOver finds, and the light under the pointer"
sheet $'$10\n$20\nA word\n$30\n$40'; sleep 0.8; puppet ax $D 16 | grep 'desc=".*, line [0-9]' | sed -E 's/^ +/   /; s/Name:/ /g' | cut -c1-170
is "answers in the tree" "$(puppet ax $D 16 | grep -oE 'desc="[^"]*, line [0-9]+"' | sort -u | tr '\n' ' ' | xargs)" 'desc=$10.00, line 1 desc=$20.00, line 2 desc=$30.00, line 4 desc=$40.00, line 5'
printf nothing | pbcopy; puppet axpress '$20.00, line 2' --exact; sleep 0.4; is "press copies it" "$(pbpaste)" 20.00
puppet key cmd+down; puppet type $'\nHalf: '; sleep 0.5; nt custom '$20.00, line 2' "Insert Reference"; sleep 0.6; puppet type " / 2"; sleep 1; lines | grep -qF 'Half: $20.00 / 2 $10.00' && pass "Insert Reference works from there" || fail "Insert Reference: $(lines)"
place; puppet key cmd+up; col() { guard 12 screencapture -x -R$((AX-90)),$((AY-16)),140,200 "$OUT/$1.png"; }
puppet move $((B[0]-60)) $((B[1]+200)); sleep 0.8; col light-none; puppet move $AX $((AY+29)); sleep 0.5; col light-row2; echo "   pointer on row 2: $(nt same "$OUT/light-none.png" "$OUT/light-row2.png")"
puppet move $AX $AY 6; puppet move $AX $((AY+58)) 3; puppet move $AX $((AY+87)) 3; sleep 0.5; col light-row4; echo "   on row 4 after passing the others: $(nt same "$OUT/light-none.png" "$OUT/light-row4.png")"
for i in 1 2 3; do puppet move $AX $((AY+29)) 3; puppet move $((B[0]-60)) $((B[1]+200)) 2; done; sleep 0.8; col light-out; echo "   out again: $(nt same "$OUT/light-none.png" "$OUT/light-out.png")"; nt same "$OUT/light-none.png" "$OUT/light-out.png" >/dev/null && pass "nothing stays lit" || fail "a row stays lit"
section "4 sheets that cannot be saved"
compact() { puppet click $(puppet windows Perch | grep 'layer 25' | head -1 | sed -E 's/.*\[([0-9]+),([0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \3/' | awk '{print int($1 + $2 / 2), 12}'); sleep 1; C Tools AXButton 0.6; C Scratchpad "" 1.2; }
says_() { puppet find "Perch cannot write your sheets"; }
sheet $'Kept?\n1 + 1'; sleep 1.5; chmod 500 "$SUP/tally"; puppet type $'\nimportant 300 + 3'; until_ 12 says_ && pass "the full window says it is not saved" || fail "nothing says that it is not saved"; wshot unsaved-full
closewin; compact; sleep 0.5; wshot unsaved-compact; yes_ "and the compact one" says_; puppet key cmd+down; puppet type $'\nin the small one 7 + 7'; sleep 0.6
chmod 700 "$SUP/tally"; gone_() { ! says_; }; until_ 16 gone_ && pass "the line goes once it can be saved" || fail "the line stays"; sleep 0.6; grep -q "important 300" "$J" && grep -q "7 + 7" "$J" && pass "and both texts are in the file" || fail "not in the file"
section "5 no rates yet"
sudo sh -c 'echo "127.0.0.1 open.er-api.com" >> /etc/hosts; dscacheutil -flushcache; killall -HUP mDNSResponder'; closewin; quit; for k in rates.values rates.time rates.fetched; do defaults delete $D $k 2>/dev/null; done
start; closewin; opencalc; sheet $'$100 in EUR\n$50\n€5 as % of $20\n€5 + $5'; sleep 2.5; wshot no-rates; echo "   $(lines)"; puppet find "rates yet" | sed 's/^/   /' | cut -c1-200; closewin; compact; sleep 0.8; wshot no-rates-compact; W 3
sudo sed -i '' '/open.er-api.com/d' /etc/hosts; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder; closewin; opencalc;
rated() { ! puppet find "rates yet" >/dev/null 2>&1; }; until_ 80 rated && pass "the answers fill in by themselves" || fail "still no rates after 80 s"; sleep 0.5; wshot rates-in; echo "   $(lines)"; puppet find "Rate as of" | head -3 | cut -c1-220 | sed 's/^/   /'; puppet find "Rate as of" >/dev/null && pass "the tooltip says the day of the rate" || fail "no 'Rate as of'"; closewin
