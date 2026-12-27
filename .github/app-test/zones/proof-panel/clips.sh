section "6 pictures, colors and cards"
closewin; quit; rm -rf "$SUP/Clips"; defaults write $D clips.enabled -bool true; start; closewin; back; away
n() { python3 -c "import json,sys; print(sum(c['kind'] == 'image' for c in json.load(open(sys.argv[1]))['clips']))" "$IDX" 2>/dev/null || echo 0; }
kept() { [ "$(n)" = "$1" ]; }
nt photo png 5120 2880; until_ 25 kept 1 && pass "a 5K screenshot is kept" || fail "a 5K screenshot is not in the history"
nt photo tiff 5120 2880; until_ 25 kept 2 && pass "a large TIFF is kept" || fail "a large TIFF is not in the history"
nt texts 13 > /tmp/big.txt & B=$!; nt picture png 3600 3600; wait $B; cat /tmp/big.txt; grep -q "Picture not in the history" /tmp/big.txt && pass "over 30 MB: Perch says so" || fail "over 30 MB: nothing is said"; is "pictures kept" "$(n)" 2; ls -la "$SUP/Clips"; clips 4
hoverpill; tab Clipboard; C "Picture" AXButton 1.5; away; is "the picture on the pasteboard after a click on its card" "$(nt boardimage | cut -d' ' -f1)" 5120x2880
back; nt text 'rgb(255, 128, 0)'; sleep 1.2; nt text '#f80'; sleep 1.2
nt text "A long text that goes on over several lines so that the badge with the age has to stay clear of its words, which it did not do before, and here are some more words to fill the card."; sleep 1.2
nt text $'func greet(_ name: String) -> String {\n    let word = "Hello"\n    return word + ", " + name\n}\nprint(greet("bird"))\nprint(1)'; sleep 1.2; nt text "https://www.example.com/a/long/address/that/goes/on/and/on/for/a/while/and/longer.html"; sleep 1.2
mkdir -p ~/Test; echo x > ~/Test/"Minutes of the meeting about the new branch in the garden, final version 12.txt"; nt files ~/Test/Minutes*; sleep 1.5; clips 8
hoverpill; tab Clipboard; panel cards; puppet clickon "Add Folder" --role AXButton >/dev/null; sleep 0.8; puppet type "Robotics"; puppet key return; sleep 0.8; hoverpill; tab Clipboard; panel cards-folder
python3 - <<'P'
import subprocess, re
def x(w): return [int(m) for m in re.findall(r"\[(\d+),", subprocess.run(["puppet", "find", w, "--role", "AXButton", "--exact"], capture_output=True, text=True).stdout)]
r, f, s = x("Recent"), x("Robotics"), x("Code"); print("Recent at", r, "Robotics at", f, "Code at", s); print("PASS" if r and f and s and r[0] < f[0] < s[0] else "FAIL", "the folder comes right after Recent")
P
C "#FF8000" AXButton 0.6; away; is "a color pastes as it was copied" "$(pbpaste)" "rgb(255, 128, 0)"
back; os -e 'tell application "TextEdit" to set text of document 1 to ""' >/dev/null; puppet key cmd+a cmd+v; sleep 0.6; is "and in TextEdit" "$(os -e 'tell application "TextEdit" to get text of document 1' | xargs -0 printf '%s' | head -1)" "rgb(255, 128, 0)"
