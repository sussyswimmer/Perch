# Temporary: words that are spoken land where the cursor is, and on the clipboard when nothing takes text.
section "ready"
defaults write $D clips.enabled -bool true; defaults write $D launcher.enabled -bool true; defaults write $D launcher.guideShown -bool true
defaults write $D swoop.enabled -bool true; defaults write $D swoop.talk -bool false; defaults write $D dictation.enabled -bool true
[ -d "$RUNNER_TEMP/bh" ] || loopback
SAY="elephant piano garden coffee mountain bicycle camera umbrella jacket guitar rocket candle sugar island parrot hammer basil"
for w in $SAY; do say -o "$W/$w.aiff" "Please bring the $w tomorrow."; done; echo "sentences: $(ls "$W"/*.aiff | wc -l)"
MODEL="$HOME/speech/parakeet-ultra-1"
finder() { osascript -e "tell application \"Finder\"
$1
end tell"; }
chosen() { finder 'set o to ""
repeat with f in (get selection)
set o to o & name of f & ","
end repeat
o'; }

section "the speech model"
quit; guard 300 "$P" --speech-fetch "$HOME/speech" | tail -2; mkdir -p "$SUP/Speech"; cp -Rc "$MODEL" "$SUP/Speech/" || fail "no speech model, what follows says nothing"
mkdir -p "$HOME/Take" "$HOME/web"; for f in "alpha one" "beta two" "gamma three" "delta four" "epsilon five"; do echo "$f" > "$HOME/Take/$f.txt"; done; echo desk > "$HOME/Desktop/desk one.txt"; echo desk > "$HOME/Desktop/desk two.txt"; see pdf "$W/letter.pdf"
cat > "$HOME/web/f.html" <<'H'
<!doctype html><title>Fields</title><style>*{box-sizing:border-box}body{margin:0}#a,#b,#c{position:absolute;left:0;width:800px;height:120px;font-size:28px}#a{top:0}#b{top:130px}#c{top:260px;border:1px solid}</style>
<input id=a aria-label="fieldone"><textarea id=b aria-label="fieldtwo"></textarea><div id=c contenteditable role=textbox aria-label="fieldthree"></div>
<script>for (const e of [a,b,c]) e.oninput=()=>fetch('/v?'+e.id+'='+encodeURIComponent(e.value??e.innerText))</script>
H
( cd "$HOME/web" && exec python3 -m http.server 8124 > "$OUT/web.txt" 2>&1 ) & WEB=$!
start; closewin

# take WORD [SECONDS] : holds the key while the sentence is played. LISTEN, END (what the bubble said at last), CLIP (what is on the clipboard)
take() {
  local k; T=$(now); touch "$W/held"; see hold "$W/held" > "$W/held.txt" & k=$!
  LISTEN=0; waitev "$T" 2 "pill Listening" && LISTEN=1; sleep 0.15; afplay "$W/$1.aiff"; sleep 0.25; REL=$(now); rm -f "$W/held"; wait $k; DOWN=$(cat "$W/held.txt")
  waitev "$T" "${2:-25}" "pill (Done|Copied)|No words were heard"; sleep 0.55; [ -n "${SHOT:-}" ] && shot "$SHOT"; sleep 0.55
  END=$(since "$T" | grep -oE "pill (Done|Copied).*" | tail -1 | cut -c6-); [ -n "$END" ] || END=none; CLIP=$(eye get)
}
told() { since "$T" | grep -q "notch .*Copied your words" && echo 1 || echo 0; }
fits() { printf '%s' "$1" | grep -qE "$2" && echo 1 || echo 0; }
ended() { case "$1" in Done*|Copied*) echo 1 ;; *) echo 0 ;; esac; }
# typed NAME WORD WHAT-HAS-THE-KEYBOARD READ : the words land at the cursor, the clipboard is as before, no notice
typed() {
  local foc val in mark="mark $RANDOM$RANDOM"; foc=$(see focus); kit pbset "$mark"; take "$2"; val=$(eval "$4"); in=$(has "$(letters "$val")" "$2")
  judge "$1: the words are typed" "$(fits "$foc" "$3")" "$(either "$in" "$(ended "$END")")" "$(both "$in" "$(no "$(has "$END" Copied)")" "$(is "$CLIP" "$mark")" "$(no "$(told)")")" "keyboard [$foc] bubble [$END] listened $LISTEN there: “$(printf '%s' "$val" | tr '\n' '/' | tail -c 130)” clipboard “$(printf %s "$CLIP" | head -c 60)”"
  LANDED=$in; [ "$in" = 1 ] || shot "lost-$2"
}
# copied NAME WORD WHAT-HAS-THE-KEYBOARD : the words are on the clipboard, with a notice, and nothing else moved
copied() {
  local foc a b on mark="mark $RANDOM$RANDOM"; foc=$(see focus); a=$(chosen); kit pbset "$mark"; SHOT="copied-$2" take "$2"; b=$(chosen); on=$(has "$(letters "$CLIP")" "$2")
  judge "$1: the words are on the clipboard" "$(fits "$foc" "$3")" "$(either "$on" "$(ended "$END")")" "$(both "$on" "$(is "$END" Copied)" "$(told)" "$(is "$a" "$b")")" "keyboard [$foc] bubble [$END] listened $LISTEN notice $(told) clipboard “$(printf %s "$CLIP" | head -c 80)” chosen “${a}” then “${b}”"
}
doc() { pkill -9 TextEdit; sleep 0.4; rm -rf ~/Library/Saved\ Application\ State/com.apple.TextEdit.savedState; printf '%s' "${1:-}" > "$W/doc$RANDOM.txt"; open -a TextEdit "$(ls -t "$W"/doc*.txt | head -1)"; sleep 1.6; }

section "the first words, while the model is made ready"
doc; take elephant 3; F=$T; UP=$([ -n "$DOWN" ] && [ $(( 0x$DOWN & 0x100000 )) = 0 ] && echo 1 || echo 0); WR=$(since "$REL" | awk -v r="$REL" '/ pill (Writing|Done|Copied)/ {printf "%.1f", $1-r; exit}')
judge "the first take ends when the key is let go" "$LISTEN" "$UP" "$(within "${WR:-99}" 0 3)" "macOS says these keys are down: $DOWN; it wrote after ${WR:-more than 4} s"
[ -n "$WR" ] || { see taps 2>/dev/null; taps; echo "  Perch is $(pid)"; guard 12 sample "$(pid)" 1 -file "$OUT/sample.txt" > /dev/null 2>&1; }
waitev "$F" 60 "pill (Done|Copied)|No words were heard"; sleep 0.8; since "$F" | grep pill | awk -v r="$REL" '{printf "  %.1f", $1-r; $1=""; print}'
judge "the first words land once the model is ready" "$LISTEN" "$UP" "$(has "$(letters "$(eye doc)")" elephant)" "TextEdit has “$(eye doc)”"
for i in 1 2 3; do [ "$(has "$(letters "$(eye doc)")" elephant)" = 1 ] && break; take elephant 40; echo "  once more: bubble [$END], TextEdit has “$(eye doc)”"; done
[ "$(has "$(letters "$(eye doc)")" elephant)" = 1 ] || { fail "no words at all, the rest of this part says nothing"; shot no-words; sound list; tail -5 "$OUT/perch-err.log"; }

section "TextEdit"
doc; typed "TextEdit" piano "front=TextEdit .*role=AXTextArea" "eye doc"; pkill -9 TextEdit

section "Finder, nothing takes text"
WM=com.apple.WindowManager; defaults read $WM 2>&1 | tr '\n' ' '; echo; defaults write $WM HasDisplayedShowDesktopEducation -bool true; killall WindowManager; sleep 2; echo "the hint about the desktop counts as seen: $(defaults read $WM HasDisplayedShowDesktopEducation)"
PICK="beta two.txt"
view() { finder "activate
close every window
open (POSIX file \"$HOME/Take\" as alias)
set bounds of front window to {200, 120, 1150, 720}"; sleep 1; puppet key "cmd+$1"; sleep 0.9; finder "try
select item \"$PICK\" of (target of front Finder window)
on error
select (POSIX file \"$HOME/Take/$PICK\" as alias)
end try"; sleep 0.4; [ "$(chosen)" = "$PICK," ] || echo "  NOT CHOSEN: $PICK but $(chosen)"; }
view 2; copied "Finder as a list" coffee "front=Finder owner=Finder .*takes=0"
finder 'activate
close every window'; sleep 0.8; copied "the bare desktop" umbrella "front=Finder"
view 2; puppet click 1500 560; sleep 1.5; copied "the desktop after a click beside a window" jacket "front=Finder"; puppet click 1500 560; sleep 1.2
finder "activate
close every window
open information window of (POSIX file \"$HOME/Take/gamma three.txt\" as alias)"; sleep 1.5; shot get-info; copied "a Get Info window" bicycle "front=Finder owner=Finder role=AXWindow .*takes=0"
see fields com.apple.finder | cut -c1-160; C=$(see fields com.apple.finder | grep AXTextField | head -1); [ -n "$C" ] && puppet click $(echo "$C" | awk '{print $4, $5}') 2; sleep 0.6; typed "the name in Get Info" camera "front=Finder .*role=AXText" "see focus"; puppet key esc; sleep 0.3; puppet key cmd+w; sleep 0.4

section "Finder, text has the keyboard"
view 2; puppet key return; sleep 0.7; typed "a file name in a list" guitar "front=Finder .*role=AXTextField" "see focus"; puppet key esc; sleep 0.5
finder 'activate
close every window'; sleep 0.6; lclose; lopen; sleep 0.3; typed "the launcher over the desktop" sugar "front=Finder owner=Perch .*role=AXTextField" "eye field"; lclose
finder 'activate
close every window'; sleep 0.5; puppet key cmd+space; sleep 1.2; typed "Spotlight over the desktop" candle "owner=Spotlight" "see focus"; puppet key esc esc; sleep 0.5

section "Preview"
open -a Preview "$W/letter.pdf"; sleep 4; hand frame Preview 200 60 1100 900; puppet key opt+cmd+2; sleep 1.2; shot preview; puppet click 290 290; sleep 0.6; copied "Preview with its thumbnails clicked" island "front=Preview owner=Preview .*takes=0"
puppet key cmd+f; sleep 1; typed "Preview's search field" parrot "front=Preview .*role=AXTextField" "see focus"; puppet key esc; sleep 0.5
see fields com.apple.Preview | cut -c1-200; F=$(see fields com.apple.Preview | grep -v AXSearchField | awk '{split($7,s,"x"); if (s[1]>200) print $4, $5}' | head -1); echo "  the field on the page: ${F:-not named}"
[ -n "$F" ] && puppet click $F; sleep 0.8; typed "a field to fill in, in a PDF" hammer "front=Preview .*role=AXText" "see focus"; shot preview-form
puppet key esc; puppet click 800 800; sleep 0.6; copied "Preview with its page clicked" mountain "front=Preview owner=Preview .*takes=0"; pkill -x Preview; sleep 0.6
python3 - "$W/flower.png" <<'Y'
import zlib,struct,sys
w,h=600,400; raw=b"".join(b"\0"+b"\x40\x90\x60"*w for _ in range(h)); c=lambda k,d: struct.pack(">I",len(d))+k+d+struct.pack(">I",zlib.crc32(k+d))
open(sys.argv[1],"wb").write(b"\x89PNG\r\n\x1a\n"+c(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+c(b"IDAT",zlib.compress(raw))+c(b"IEND",b""))
Y
open -a Preview "$W/flower.png"; sleep 3; copied "Preview with a picture open" basil "front=Preview owner=Preview"; pkill -x Preview

kill $WEB 2>/dev/null
