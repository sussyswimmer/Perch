# The names VoiceOver has for the switches, the calculator that cannot save, and every notice.
SW="Quit an app when its last window closes"
# tree PANE : the switches of a pane, and what is missing in them
tree() { local f="$OUT/switches-$(echo $1 | tr -d ' ').txt" a b c d e; settings "$1" | cut -c1-110; sleep 1; eyes switches > "$f"; eyes tree > "${f/switches-/tree-}"; shot "pane-$1"
  a=$(wc -l < "$f" | tr -d ' '); b=$(grep -c 'name=""' "$f"); c=$(grep -vcE 'value="[01]"' "$f"); d=$(grep -vc AXPress "$f"); e=$(grep -cE '\[-?[0-9]+ -?[0-9]+ ([0-9] |[0-9]+ [0-9]\])' "$f"); head -4 "$f" | sed 's/^/    /';   [ "$a" -gt 0 ] && [ "$b$c$d$e" = 0000 ] && pass "$1: all $a switches have a name, say on or off, can be pressed and are where one sees them" || fail "$1: $a switches, $b without a name, $c without on or off, $d that cannot be pressed, $e with a place of a few points"; }
trees() { up; fresh_ui; local a b f; for p in Tools General Screenshots; do tree "$p"; done; settings Tools >/dev/null; sleep 1
  a=$(defaults read $D windows.quitOnClose 2>/dev/null || echo 0); f=$(eyes flip "$SW"); sleep 0.5; b=$(defaults read $D windows.quitOnClose 2>/dev/null || echo 0); echo "    pressed as VoiceOver does: $f, stored $a then $b"
  [ "$f" = "answer 0 was $a is $b" ] && [ "$a" != "$b" ] && pass "pressing it turns the setting, and the new value is said" || { fail "pressing it: $f, stored $a then $b"; return; }
  eyes flip "$SW" >/dev/null; sleep 0.5; [ "$(defaults read $D windows.quitOnClose 2>/dev/null || echo 0)" = "$a" ] && pass "and back" || fail "not back"; }
ways() { local w; up --pane-switches; sleep 2; fresh_ui; puppet key cmd+w; sleep 0.6; puppet windows Perch | grep -q '"Ways"' || { void "the window with the ways did not come"; return; }; eyes switches Way > "$OUT/ways.txt"; eyes switches Panel >> "$OUT/ways.txt"; eyes tree > "$OUT/ways-tree.txt"; shot ways 880 40 640 960; sed 's/^/    /' "$OUT/ways.txt"
  for w in 0 1 2 3 4 5 6 7; do echo "WAY $w: $(grep -c "\"[^\"]*Way $w" "$OUT/ways.txt") of 4 found | press $(eyes flip "Way $w plain" 2>&1) | $(eyes flip "Way $w noted" 2>&1) | dead $(eyes flip "Way $w dead" 2>&1)"; done; echo "PANEL $(eyes flip "Panel plain" 2>&1) | dead $(eyes flip "Panel dead" 2>&1)"; grep "PP way" "$LOG" | paste -sd'|' - ; }

bounds() { puppet windows Perch | grep -F '"Calculator' | head -1 | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/'; }
opencalc() { local i; for i in 1 2 3; do [ -n "$(bounds)" ] && return 0; puppet key ctrl+opt+cmd+k; sleep 1.2; done; return 1; }
line_() { eyes found "$TEXT"; }
noline_() { ! line_; }
# least : the calculator as small as it gets, drawn in at its corner
least() { local b; b=($(bounds)); puppet drag $((b[0]+b[2]-2)) $((b[1]+b[3]-2)) $((b[0]+90)) $((b[1]+90)) 0.8; sleep 0.8; }
# held NAME : with the line there, the window as it was and the words whole in the picture
held() { local now said; now=$(bounds); shot "calc-$1" $now; said=$(eyes read "$(ls "$OUT"/*-"calc-$1".png | tail -1)"); [ "$now" = "$WAS" ] && pass "$1: the window keeps its size, $now" || fail "$1: the window was $WAS and is $now"
  python3 - "$TEXT" "$said" "$1" <<'P'
import re, sys
plain = lambda s: re.sub(r"[^a-z]", "", s.lower())
want, said, name = plain(sys.argv[1]), plain(sys.argv[2]), sys.argv[3]
print(("PASS %s: the words are whole" if want in said else "FAIL %s: the words are not whole") % name)
if want not in said: print("    read:", sys.argv[2][:300])
P
}
calc() { local s; up; defaults write $D tools.tallyKey -bool true; up; fresh_ui; puppet key cmd+w; opencalc || { void "the calculator does not open by its key"; return; }
  puppet key cmd+n; sleep 0.5; puppet type "Rent 100"; sleep 2; [ -f "$SUP/tally/sheets.json" ] || { void "no file of sheets"; return; }
  TEXT="Not saved. Perch cannot write your sheets to the disk and keeps trying."
  for s in full compact; do
    [ $s = compact ] && { puppet axpress "Open as Scratchpad" --exact --role AXButton | cut -c1-90; sleep 1.2; }
    for size in own small; do
      [ $size = small ] && least
      WAS=$(bounds); echo "- $s, $size, before: [$WAS]"; case "$size $s $WAS" in own*|"small full "*" 460 280"|"small compact "*" 280 200") ;; *) fail "$s: its corner can be drawn in to [$WAS]"; continue ;; esac; [ $size = own ] || pass "$s: it stops at its smallest size"; line_ && { void "$s $size: the line is there before anything is wrong"; continue; }
      chmod 500 "$SUP/tally"; puppet key cmd+down; puppet type $'\n2 + 2'; until_ 14 line_ && sleep 1 && held "$s-$size" || { void "$s $size: nothing says that it is not saved"; shot "calc-nothing-$s-$size"; chmod 700 "$SUP/tally"; sleep 11; continue; }
      chmod 700 "$SUP/tally"; until_ 16 noline_ && pass "$s-$size: the line goes" || fail "$s-$size: the line stays"; sleep 0.6; [ "$(bounds)" = "$WAS" ] && pass "$s-$size: the same size afterwards" || fail "$s-$size: was $WAS, afterwards $(bounds)"
    done
  done
  TEXT="Your saved sheets cannot be read right now, so nothing is saved. Perch keeps trying."; SAID=""; quit; chmod 000 "$SUP/tally/sheets.json"; chmod 500 "$SUP/tally"; up; fresh_ui; puppet key cmd+w; opencalc; sleep 1
  for s in compact full; do
    b=($(bounds)); [ $s = compact ] && [ "${b[2]:-0}" -ge 460 ] && puppet axpress "Open as Scratchpad" --exact --role AXButton | cut -c1-90; [ $s = full ] && [ "${b[2]:-0}" -lt 460 ] && puppet axpress "Open in Full Window" --exact --role AXButton | cut -c1-90; sleep 1.2
    least; WAS=$(bounds); echo "- $s, second line: [$WAS]"; case "$s $WAS" in "compact "*" 280 200"|"full "*" 460 280") ;; *) fail "$s: with this line the window does not go to its smallest size" ;; esac
    until_ 12 line_ && { SAID=1; held "$s-unread"; } || { void "$s: nothing says that the sheets cannot be read"; shot "calc-unread-$s"; }
  done
  chmod 700 "$SUP/tally"; chmod 600 "$SUP/tally/sheets.json"; [ "$SAID" ] || return; until_ 20 noline_ && pass "the second line goes" || fail "the second line stays"; }

# smallest : how far the calculator's corner can be drawn in, in both forms
smallest() { local s; defaults write $D tools.tallyKey -bool true; up; fresh_ui; puppet key cmd+w; opencalc || { void "the calculator does not open by its key"; return; }
  for s in full compact; do [ $s = compact ] && { puppet axpress "Open as Scratchpad" --exact --role AXButton | cut -c1-90; sleep 1.2; }; least; echo "DO $WHO, $s: drawn in to [$(bounds)]"; done; }

# every notice in the app's own view: too wide only where a name is cut
notices() { quit || force; "$P" --pane-notices "$Z/notices.tsv" "$OUT" 2>/dev/null | tail -2; [ -s "$OUT/notices.txt" ] || { void "no notice was measured"; return; }; python3 $Z/words.py "$OUT/notices.txt"; ls "$OUT" | grep "^notices-"; }
