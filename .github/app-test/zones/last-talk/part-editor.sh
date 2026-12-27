# Temporary: the screenshot editor. The words, Undo, Esc, Pixelate.
SH="$HOME/shots"; mkdir -p "$SH"
editorset() {
  local k; for k in 28 29 30 31 184; do defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add $k '<dict><key>enabled</key><false/></dict>'; done
  /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
  defaults write $D shots.enabled -bool true; defaults write $D shots.folder "$SH"; defaults write $D shortcuts.enabled -bool true; mkdir -p "$SUP"
  echo '[{"id":"latest","combo":{"code":32,"mods":6400},"action":{"kind":"feature","value":"tweak.latestShot"}}]' > "$SUP/shortcuts.json"
}
frame() { local l; l=$(puppet find "Screenshot with" 2>/dev/null | head -1); CH=""; read -r CX CY CW CH <<< "$(echo "$l" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/')"; [ -n "$CH" ] && ED=1 || { ED=0; CX=960 CY=700 CW=0 CH=0; echo "  NO EDITOR"; }; }
at() { echo $(( CX + $1 * CW / PW )) $(( CY + $2 * CH / PH )); }
tool() { puppet axpress "$1" --exact --role AXButton >/dev/null || echo "  no tool $1"; sleep 0.4; }
marks() { puppet find "Screenshot with" 2>/dev/null | head -1 | grep -o "with [0-9]* marks" | grep -o "[0-9]*"; }
editors() { puppet windows Perch | grep -c "Annotate Screenshot"; }
shutall() { local i; for i in 1 2 3 4; do [ "$(editors)" = 0 ] && return; puppet key esc; sleep 0.5; puppet axpress Close --exact --role AXButton >/dev/null 2>&1; sleep 0.5; done; echo "  editors stay open: $(editors)"; nt closeall >/dev/null; sleep 0.5; }
EN=10
# latest PICTURE W H : opens it in a fresh editor, and says in ED whether that worked
latest() { shutall; EN=$((EN+1)); PW=$2; PH=$3; local f="$SH/Screenshot 2030-01-01 at 00.00.$EN.png"; cp "$1" "$f"; touch -t 203001010000.$EN "$f"; puppet key ctrl+opt+cmd+u; local i; for i in $(seq 1 14); do sleep 0.3; [ "$(editors)" -ge 1 ] && break; done; sleep 0.9; touch -t 202001010000.$EN "$f"; frame; }
esave() { local b i f; b=$(ls "$SH" | wc -l); puppet key cmd+s; for i in $(seq 1 14); do [ "$(ls "$SH" | wc -l)" -gt "$b" ] && break; sleep 0.3; done; [ "$(ls "$SH" | wc -l)" -gt "$b" ] || { echo "  nothing saved for $1"; return 1; }; sleep 0.4; f=$(ls -t "$SH"/*.png | head -1); cp "$f" "$OUT/$1.png"; }
focus() { words focus | sed 's/.*keyboard at: //'; }
# near FILE WORDS X Y D : 1 when macOS reads the words there, D pixels off at most
near() { hand read "$1" | python3 -c "
import re,sys
w,x,y,d=sys.argv[1].replace(' ','').lower(),*map(int,sys.argv[2:5]); print(int(any(w in t.replace(' ','').lower() and abs(int(a)-x)<=d and abs(int(b)-y)<=d for t,a,b in re.findall(r'“(.*?)” at (-?\d+),(-?\d+)',sys.stdin.read()))))" "$2" "$3" "$4" "$5"; }
part_words() {
  section "the editor: the Text tool, macOS $(sw_vers -productVersion)"; kit text " " 40 1000 600 "$OUT/ed-white.png"; local m f s ok
  latest "$OUT/ed-white.png" 1000 600; tool Text; puppet click $(at 200 200); sleep 0.8; m=$(marks); f=$(focus); shot words-open; puppet type "Hello there"; sleep 0.5; s=$(focus); echo "  after the click: marks $m, keyboard at $f; after typing: $s"; shot words-typed; puppet key return; sleep 0.5; m=$(marks); ok=0; esave words-saved && ok=1
  [ $ok = 1 ] && hand read "$OUT/words-saved.png"
  judge "typed words are in the saved picture, at the place of the click" $ED $(is "$m" 1) $(( ok == 1 && $(near "$OUT/words-saved.png" "Hello there" 200 200 40) )) "marks $m, saved $ok, keyboard at $f"
  latest "$OUT/ed-white.png" 1000 600; tool Text; puppet click $(at 200 200); sleep 0.7; puppet type "Hello there"; sleep 0.4; f=$(focus); puppet click $(at 225 215); sleep 0.5; puppet type "XY"; sleep 0.4; s=$(focus); m=$(marks); shot words-inside
  judge "a click in the words stays in them, and typing goes on there" $(( ED == 1 && $(has "$f" "Hello there") )) 1 $(( $(has "$s" XY) && $(has "$(echo "$s" | sed 's/XY//')" "Hello there") && $(is "$m" 1) )) "before $f, after $s, marks $m"
  puppet click $(at 700 450); sleep 0.6; m=$(marks); s=$(focus); puppet type "zz"; sleep 0.3; shot words-beside; ok=0; esave words-beside-saved && ok=1; judge "a click beside the words ends them and makes nothing new" $(has "$f" "Hello there") $ok $(( $(is "$m" 1) && $(no $(has "$s" "Hello")) && $(no $(has "$(letters "$OUT/words-beside-saved.png")" zz)) && $(has "$(letters "$OUT/words-beside-saved.png")" XY) )) "marks $m, keyboard at $s, the file: $(hand read "$OUT/words-beside-saved.png")"
  latest "$OUT/ed-white.png" 1000 600; tool Text; puppet click $(at 100 300); sleep 0.7; m=$(marks); eye say "Pasted 42"; puppet key cmd+v; sleep 0.5; s=$(focus); puppet key return; sleep 0.4; ok=0; esave words-pasted && ok=1; judge "Command-V puts words in" $(( ED == 1 && $(is "$m" 1) )) $(is "$(eye get | tr -d '\n ' | grep -c Pasted42)" 1) $(( ok == 1 && $(near "$OUT/words-pasted.png" "Pasted 42" 100 300 40) )) "keyboard at $s, the file: $(hand read "$OUT/words-pasted.png" 2>/dev/null)"
  latest "$OUT/ed-white.png" 1000 600; tool Text; puppet click $(at 100 100); sleep 0.6; puppet type "First words"; puppet key return; sleep 0.4; puppet click $(at 100 300); sleep 0.6; m=$(marks); puppet type "Second words"; sleep 0.4; tool Arrow; s=$(focus); ok=0; esave words-two && ok=1; judge "two times words, the second ended by another tool" $(( ED == 1 && $(is "$m" 2) )) $ok $(( $(near "$OUT/words-two.png" "First words" 100 100 40) && $(near "$OUT/words-two.png" "Second words" 100 300 40) )) "marks $m, the file: $(hand read "$OUT/words-two.png" 2>/dev/null)"
  room 40 "words from the thumbnail" || return; shutall; sleep 0.5; puppet key cmd+shift+4; sleep 1; puppet drag 300 300 1300 900 0.5; sleep 1.2; puppet axpress Annotate --exact --role AXButton | tail -1 | cut -c1-80; sleep 1.6; PW=1000; PH=600; frame; tool Text; puppet click $(at 300 200); sleep 0.8; m=$(marks); puppet type "From above"; sleep 0.4; s=$(focus); shot words-thumb; puppet key return; sleep 0.3; ok=0; esave words-thumb-saved && ok=1; judge "words after a fresh screenshot and Annotate" $(( ED == 1 && $(is "$m" 1) )) $ok $(has "$(letters "$OUT/words-thumb-saved.png")" Fromabove) "keyboard at $s"
  room 30 "words on a very large picture" || return; kit text " " 40 7000 4200 "$OUT/ed-huge.png"; latest "$OUT/ed-huge.png" 7000 4200; tool Text; puppet click $(at 2000 2000); sleep 1; m=$(marks); puppet type "Small letters"; sleep 0.5; s=$(focus); shot words-huge; puppet key return; sleep 0.4; ok=0; esave words-huge-saved && ok=1; judge "words on a very large picture" $(( ED == 1 && $(is "$m" 1) )) $ok $(near "$OUT/words-huge-saved.png" "Small letters" 2000 2000 200) "keyboard at $s, the file: $(hand read "$OUT/words-huge-saved.png" 2>/dev/null)"; rm -f "$OUT/ed-huge.png" "$OUT/words-huge-saved.png"
}
size() { sips -g pixelWidth -g pixelHeight "$1" 2>/dev/null | awk '/pixel/{print $2}' | xargs; }
about() { local w h; read -r w h <<< "$1"; [ -n "$h" ] && [ $((w-$2)) -ge -3 ] && [ $((w-$2)) -le 3 ] && [ $((h-$3)) -ge -3 ] && [ $((h-$3)) -le 3 ] && echo 1 || echo 0; }
part_undo() {
  section "the editor: Undo and crop"; local a b c d e m0 m1 m2 m3 m4 g h dark ok px
  latest "$OUT/ed-white.png" 1000 600; tool Arrow; puppet drag $(at 100 100) $(at 300 180) 0.3; tool Box; puppet drag $(at 350 80) $(at 550 200) 0.3; m0=$(marks); tool Crop; puppet drag $(at 50 50) $(at 650 350) 0.4; sleep 0.4
  # a place outside the crop: white without a crop, dark with one
  read -r a b <<< "$(at 900 500)"; spot() { screencapture -x -R"$a,$b,4,4" "$PWD/spot.png"; kit px "$PWD/spot.png" 1 1 | cut -d' ' -f1 | grep -E '^[0-9]+$'; }
  dark=$(spot); shot undo-before; puppet key cmd+z; sleep 0.5; c=$(spot); m1=$(marks); shot undo-1; puppet key cmd+z; sleep 0.4; m2=$(marks); puppet key cmd+z; sleep 0.4; m3=$(marks); puppet key cmd+z; sleep 0.3; m4=$(marks)
  judge "arrow, box, crop, then Undo three times: crop, box, arrow" $(( ED == 1 && $(is "$m0" 2) )) $(( ${dark:-255} < 160 )) $(( ${c:-0} > 230 && $(is "$m1 $m2 $m3 $m4" "2 1 0 0") )) "outside the crop $dark, after one Undo $c; marks $m0, then $m1 $m2 $m3, once more $m4"
  latest "$OUT/ed-white.png" 1000 600; tool Crop; puppet drag $(at 50 50) $(at 650 350) 0.4; sleep 0.4; g=$(spot); puppet click $(at 800 450); sleep 0.5; h=$(spot); puppet key cmd+z; sleep 0.5; c=$(spot); ok=0; esave undo-crop && ok=1; judge "a crop taken away by a click comes back with Undo, also in the file" $(( ED == 1 && ${g:-255} < 160 )) $(( ${h:-0} > 230 )) $(( ${c:-255} < 160 && ok == 1 && $(about "$(size "$OUT/undo-crop.png")" 600 300) )) "outside: $g with it, $h after the click, $c after Undo; the file $(size "$OUT/undo-crop.png" 2>/dev/null)"
  latest "$OUT/ed-white.png" 1000 600; tool Box; puppet drag $(at 350 80) $(at 550 200) 0.3; tool Crop; puppet drag $(at 50 50) $(at 650 350) 0.4; sleep 0.3; g=$(spot); puppet key cmd+z; sleep 0.4; ok=0; m1=$(marks); esave undo-full && ok=1; judge "after Undo of the crop the whole picture is saved, with the box" $(( ED == 1 && ${g:-255} < 160 )) $ok $(( $(is "$(size "$OUT/undo-full.png")" "1000 600") && $(is "$m1" 1) )) "the file $(size "$OUT/undo-full.png" 2>/dev/null), marks $m1"
}
part_esc() {
  section "the editor: Esc"; local n m s q
  latest "$OUT/ed-white.png" 1000 600; n=$(editors); puppet key esc; sleep 0.7; judge "Esc closes an editor with nothing in it" $(is "$n" 1) 1 $(is "$(editors)" 0) "editors $n then $(editors)"
  latest "$OUT/ed-white.png" 1000 600; tool Text; puppet click $(at 200 200); sleep 0.7; puppet type "abc"; sleep 0.3; s=$(focus); puppet key esc; sleep 0.5; m=$(marks); q=$(focus); judge "Esc ends the words and keeps them" $(( ED == 1 && $(has "$s" abc) )) 1 $(( $(is "$(editors)" 1) && $(is "$m" 1) && $(no $(has "$q" abc)) )) "keyboard at $s, then $q; editors $(editors), marks $m"
  puppet key esc; sleep 0.8; q=$(puppet find "Close without saving?" 2>/dev/null | wc -l | tr -d ' '); shot esc-question; judge "Esc with a drawing asks first" $(is "$m" 1) 1 $(( q > 0 && $(is "$(editors)" 1) )) "lines with the question $q"
  puppet key esc; sleep 0.7; judge "Esc in the question is Cancel" $(( q > 0 )) 1 $(( $(is "$(editors)" 1) && $(is "$(marks)" 1) && $(is "$(puppet find "Close without saving?" 2>/dev/null | wc -l | tr -d ' ')" 0) )) "editors $(editors), marks $(marks)"
  puppet key esc; sleep 0.8; q=$(puppet find "Close without saving?" 2>/dev/null | wc -l | tr -d ' '); puppet key return; sleep 0.7; judge "Return in the question throws nothing away" $(( q > 0 )) 1 $(is "$(editors)" 1) "editors $(editors), question $(puppet find "Close without saving?" 2>/dev/null | wc -l | tr -d ' ')"
  [ "$(puppet find "Close without saving?" 2>/dev/null | wc -l | tr -d ' ')" = 0 ] && { puppet key esc; sleep 0.7; }; q=$(puppet find "Close without saving?" 2>/dev/null | wc -l | tr -d ' '); puppet axpress Close --exact --role AXButton | cut -c1-80; sleep 0.8; judge "Close in the question closes" $(( q > 0 )) 1 $(is "$(editors)" 0) "editors $(editors)"
  latest "$OUT/ed-white.png" 1000 600; tool Crop; puppet drag $(at 50 50) $(at 650 350) 0.4; sleep 0.3; puppet key esc; sleep 0.8; q=$(puppet find "Close without saving?" 2>/dev/null | wc -l | tr -d ' '); judge "Esc with only a crop asks too" $ED 1 $(( q > 0 && $(is "$(editors)" 1) )) "question $q, editors $(editors)"; puppet key esc; sleep 0.5; shutall
}
part_pixels() {
  section "the editor: Pixelate over letters of many sizes"; local s h t r0 r1 ok f
  cover() { # SIZE H TEXT WANTED
    s=$1; h=$2; t=$3; f="$OUT/ed-t$s.png"; kit text "$t" $s 1000 $h "$f"; r0=$(letters "$f"); latest "$f" 1000 $h; tool Pixelate; puppet drag $(at 4 4) $(at 996 $((h-4))) 0.5; sleep 0.5; shot pix-$s; local m; m=$(marks); ok=0; esave pix-$s && ok=1; r1=$(letters "$OUT/pix-$s.png" 2>/dev/null); local bad=0 w; for w in $4; do case "$r1" in *"$w"*) bad=1 ;; esac; done
    echo "  $s px before: $r0"; echo "  $s px after: $r1"; judge "letters of $s pixels cannot be read in the saved file" $(( ED == 1 && $(has "$r0" "${4%% *}") )) $(( ok == 1 && $(is "$m" 1) )) $(no $bad) "macOS reads: $r1"; }
  cover 26 120 "Card 4929 1234 5678 9012|Password hunter2 ok" "4929 1234 5678 9012 hunter2 Password"
  cover 60 260 "Card 4929 1234 5678 9012|Password hunter2 ok" "4929 1234 5678 9012 hunter2 Password"
  cover 110 340 "4929 1234 5678|hunter2" "4929 1234 5678 hunter2"
}
# near2 A B : 1 when both begin at the same place, one point off at most
near2() { python3 -c "
import sys
a,b=[[int(x) for x in s.split() if x.isdigit()] for s in sys.argv[1:3]]; print(int(len(a)==4 and len(b)==4 and abs(a[0]-b[0])<=1 and abs(a[2]-b[2])<=1))" "$1" "$2"; }
part_shift() {
  section "the editor: do words move when typing ends"; kit text " " 40 1000 600 "$OUT/ed-white.png"; local x y w a b; touch /tmp/fields; tmark "words in the editor"
  for w in 1000x600 2000x1200; do kit text " " 40 ${w%x*} ${w#*x} "$PWD/ed-$w.png"; latest "$PWD/ed-$w.png" ${w%x*} ${w#*x}; tool Text; read -r x y <<< "$(at 200 200)"; puppet click $x $y; sleep 0.8; puppet type "HIH there"; sleep 0.9; tmark "$w, typed at $x,$y"; shot "shift-$w-typing" $((x-40)) $((y-40)) 400 120; puppet key return; sleep 0.8; shot "shift-$w-drawn" $((x-40)) $((y-40)) 400 120
    a=$(nt ink "$OUT/$(printf %03d $((N-1)))-shift-$w-typing.png"); b=$(nt ink "$OUT/$(printf %03d $N)-shift-$w-drawn.png"); judge "$w: words stay where they are when typing ends" $(( $(echo "$a" | wc -w) == 4 )) $(( $(echo "$b" | wc -w) == 4 )) $(near2 "$a" "$b") "left right top bottom while typing: $a; when it is over: $b"; done
  rm -f /tmp/fields; since "words in the editor" | grep -E "FIELD|TEST" | awk '!s[$0]++' | cut -c1-600 | head -12; shutall
}
