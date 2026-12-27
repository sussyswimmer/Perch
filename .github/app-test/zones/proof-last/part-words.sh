# Temporary: words that are spoken land where the cursor is, and on the clipboard when nothing takes text.
section "ready"
defaults write $D clips.enabled -bool true; defaults write $D launcher.enabled -bool true; defaults write $D launcher.guideShown -bool true
defaults write $D swoop.enabled -bool true; defaults write $D swoop.talk -bool false; defaults write $D dictation.enabled -bool true
[ -d "$RUNNER_TEMP/bh" ] || loopback
SAY="elephant piano garden coffee mountain bicycle camera dolphin umbrella kitchen guitar winter orange rocket pencil window sugar tiger helmet candle ticket blanket carpet engine island parrot hammer ladder basket button rabbit lantern pumpkin saddle trumpet violin jacket basil marble"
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

section "no speech model yet"
start; closewin; open -a TextEdit; sleep 2; T=$(now); kit mod 54 100010 1.5 & sleep 0.2; notice model "$T" "Speech model missing" "Download it in Settings, Dictation" 5; shot no-model; wait $!; sleep 1.5; closewin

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
  local k; T=$(now); touch "$W/held"; see hold "$W/held" & k=$!
  LISTEN=0; waitev "$T" 2 "pill Listening" && LISTEN=1; sleep 0.15; afplay "$W/$1.aiff"; sleep 0.25; rm -f "$W/held"; wait $k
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
doc; for i in 1 2 3; do take elephant 40; echo "  try $i: listened $LISTEN, bubble [$END], TextEdit has “$(eye doc)”"; [ "$(has "$(letters "$(eye doc)")" elephant)" = 1 ] && break; done; since 0 | head -20 | cut -c1-200
[ "$(has "$(letters "$(eye doc)")" elephant)" = 1 ] || { fail "no words at all, the rest of this part says nothing"; shot no-words; sound list; ps -axo pid,comm | grep -i perch; tail -5 "$OUT/perch-err.log"; }

section "TextEdit"
doc; typed "TextEdit" piano "front=TextEdit .*role=AXTextArea" "eye doc"; doc "Dear Anna,"; puppet key cmd+down; typed "TextEdit after a comma" garden "front=TextEdit .*role=AXTextArea" "eye doc"; echo "  a space in front: “$(eye doc)”"
pkill -9 TextEdit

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
view 2; echo "  chosen: $(chosen)"; copied "Finder as a list" coffee "front=Finder owner=Finder .*takes=0"
doc; puppet key cmd+v; sleep 0.8; judge "the copied words, pasted in TextEdit" "$(is "$(puppet front)" TextEdit)" "$(has "$(letters "$CLIP")" coffee)" "$(is "$(eye doc)" "$CLIP")" "TextEdit has “$(eye doc)”"; pkill -9 TextEdit; sleep 0.4
view 1; copied "Finder with icons" mountain "front=Finder owner=Finder .*takes=0"
view 3; copied "Finder in columns" bicycle "front=Finder owner=Finder .*takes=0"
view 4; copied "Finder as a gallery" camera "front=Finder owner=Finder .*takes=0"
view 2; AXAPP=com.apple.finder puppet clickon Desktop --exact --role AXStaticText | tail -1 | cut -c1-120; sleep 0.8; copied "Finder with the sidebar clicked" dolphin "front=Finder owner=Finder .*takes=0"
finder 'activate
close every window'; sleep 0.8; copied "the bare desktop" umbrella "front=Finder"
puppet click 1500 560; sleep 1.2; copied "the desktop after a click on it" kitchen "front=Finder"
view 2; puppet click 1500 560; sleep 1.5; copied "the desktop after a click beside a window" jacket "front=Finder"; puppet click 1500 560; sleep 1.2; echo "  clicked again: $(see focus)"
finder 'activate
select file "desk one.txt" of desktop'; sleep 0.6; copied "a file chosen on the desktop" violin "front=Finder"
ls "$HOME/Take" "$HOME/Desktop" | tr '\n' ',' ; echo

section "Finder, text has the keyboard"
view 2; puppet key return; sleep 0.7; typed "a file name in a list" guitar "front=Finder .*role=AXTextField" "see focus"; puppet key return; sleep 0.8; echo "  files: $(ls "$HOME/Take" | tr '\n' ',')"; judge "the file has the spoken name" "$LANDED" 1 "$(ls "$HOME/Take" | grep -ci guitar)" "and its text is “$(cat "$HOME/Take/"*uitar* 2>/dev/null)”"; PICK="delta four.txt"
view 1; puppet key return; sleep 0.7; typed "a file name under an icon" winter "front=Finder .*role=AXText" "see focus"; puppet key return; sleep 0.8; echo "  files: $(ls "$HOME/Take" | tr '\n' ',')"; PICK="epsilon five.txt"
finder 'activate
close every window
select file "desk two.txt" of desktop'; sleep 0.6; puppet key return; sleep 0.7; typed "a file name on the desktop" orange "front=Finder .*role=AXText" "see focus"; puppet key return; sleep 0.8; echo "  desktop: $(ls "$HOME/Desktop" | tr '\n' ',')"
view 2; puppet key cmd+f; sleep 1.2; typed "Finder's search field" rocket "front=Finder .*role=AXTextField" "see focus"; puppet key esc esc; sleep 0.5
view 2; puppet key cmd+shift+g; sleep 1.2; typed "Go to Folder" pencil "front=Finder .*role=AXTextField" "see focus"; puppet key esc; sleep 0.5
finder "activate
open information window of (POSIX file \"$HOME/Take/gamma three.txt\" as alias)"; sleep 1.5; C=$(see fields com.apple.finder | grep AXTextArea | head -1); echo "  $C"; [ -n "$C" ] && puppet click $(echo "$C" | awk '{print $4, $5}'); sleep 0.5; typed "the comments in Get Info" window "front=Finder .*role=AXTextArea" "see focus"; puppet key cmd+w

section "over Finder: the launcher, a note, Swoop, Spotlight"
finder 'activate
close every window'; sleep 0.6; lclose; lopen; sleep 0.3; typed "the launcher over the desktop" sugar "front=Finder owner=Perch .*role=AXTextField" "eye field"; lclose
view 2; go "Create Note" 1.2; typed "a floating note over a Finder list" tiger "front=Finder owner=Perch .*role=AXTextArea" "see focus"; puppet key cmd+w; sleep 0.6
view 2; puppet key ctrl+opt+s; sleep 1; hand box; typed "the line of Swoop over a Finder list" helmet "front=Finder owner=Perch" "see focus"; puppet key esc; sleep 0.5
finder 'activate
close every window'; sleep 0.5; puppet key cmd+space; sleep 1.2; FOC=$(see focus); echo "  Spotlight: $FOC"; typed "Spotlight over the desktop" candle "owner=Spotlight" "see focus"; shot spotlight; puppet key esc esc; sleep 0.5

section "Terminal and Safari"
open -a Terminal; sleep 3; typed "Terminal" ticket "front=Terminal .*role=AXTextArea" "see focus"; puppet key ctrl+c; pkill -x Terminal; sleep 0.5
open -a Safari http://127.0.0.1:8124/f.html; for i in $(seq 1 15); do sleep 2; grep -q "GET /f.html" "$OUT/web.txt" && break; done; sleep 5; hand frame Safari 200 60 1300 900
web() { AXAPP=com.apple.Safari puppet clickon "$1" | tail -1 | cut -c1-140; sleep 0.6; }
web fieldone; typed "a line on a page in Safari" blanket "front=Safari .*role=AXTextField" 'grep "/v?a=" "$OUT/web.txt" | tail -1'
web fieldtwo; typed "a text box on a page in Safari" carpet "front=Safari .*role=AXTextArea" 'grep "/v?b=" "$OUT/web.txt" | tail -1'
web fieldthree; typed "text on a page in Safari that can be written in" engine "front=Safari .*role=AXText" 'grep "/v?c=" "$OUT/web.txt" | tail -1'
shot safari-fields; pkill -x Safari

section "Preview"
open -a Preview "$W/letter.pdf"; sleep 4; hand frame Preview 200 60 1100 900; puppet key opt+cmd+2; sleep 1.2; shot preview; puppet click 290 290; sleep 0.6; copied "Preview with its thumbnails clicked" island "front=Preview owner=Preview .*takes=0"
puppet key cmd+f; sleep 1; typed "Preview's search field" parrot "front=Preview .*role=AXTextField" "see focus"; puppet key esc; sleep 0.5
see fields com.apple.Preview | cut -c1-200; F=$(see fields com.apple.Preview | grep -v AXSearchField | awk '{split($7,s,"x"); if (s[1]>200) print $4, $5}' | head -1); echo "  the field on the page: ${F:-not named}"
[ -n "$F" ] && puppet click $F; sleep 0.8; typed "a field to fill in, in a PDF" hammer "front=Preview .*role=AXText" "see focus"; shot preview-form
puppet key esc; puppet click 800 800; sleep 0.6; copied "Preview with its page clicked" ladder "front=Preview owner=Preview .*takes=0"; pkill -x Preview; sleep 0.6
python3 - "$W/flower.png" <<'Y'
import zlib,struct,sys
w,h=600,400; raw=b"".join(b"\0"+b"\x40\x90\x60"*w for _ in range(h)); c=lambda k,d: struct.pack(">I",len(d))+k+d+struct.pack(">I",zlib.crc32(k+d))
open(sys.argv[1],"wb").write(b"\x89PNG\r\n\x1a\n"+c(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+c(b"IDAT",zlib.compress(raw))+c(b"IEND",b""))
Y
open -a Preview "$W/flower.png"; sleep 3; copied "Preview with a picture open" basil "front=Preview owner=Preview"; pkill -x Preview

section "the hint of macOS about the desktop"
defaults write $WM HasDisplayedShowDesktopEducation -bool false; killall WindowManager; sleep 2; view 2; puppet click 1500 560; sleep 1.5; shot hint; copied "the desktop while macOS explains the click" marble "front=Finder"; puppet windows | head -8 | cut -c1-110; defaults write $WM HasDisplayedShowDesktopEducation -bool true; killall WindowManager; sleep 2; pkill -x Finder; sleep 2
section "the history, and the notch panel switched off"
finder 'activate
close every window'; sleep 0.6; copied "the desktop, for the history" lantern "front=Finder"; sleep 1.6
H=$(python3 -c 'import json,sys; print(" | ".join((c.get("text") or "?")[:60] for c in json.load(open(sys.argv[1]))["clips"][:4]))' "$SUP/Clips/index.json" 2>&1); judge "the copied words are the newest in the history, what was copied before comes next" "$([ -f "$SUP/Clips/index.json" ] && echo 1 || echo 0)" "$(has "$CLIP" lantern)" "$(printf '%s' "$H" | grep -ciE '^please bring the lantern[^|]*\| mark ')" "$H"
quit; defaults write $D notch.enabled -bool false; start; closewin; finder 'activate
close every window'; sleep 0.6; FOC=$(see focus); kit pbset "mark off"; SHOT=copied-no-notch take basket 40; L=$(since "$T" | awk '/ pill Copied/ {a=$1; next} a && / pill / {printf "%.1f", $1-a; exit}')
judge "without the notch panel the bubble says it" 1 "$(ended "$END")" "$(both "$(has "$CLIP" basket)" "$(is "$END" Copied)" "$(no "$(told)")")" "keyboard [$FOC] bubble [$END] for ${L:-?} s, notice $(told), clipboard “${CLIP}”"
doc; typed "TextEdit after it" button "front=TextEdit .*role=AXTextArea" "eye doc"; judge "and the bubble names the app again" 1 "$LISTEN" "$(since "$T" | grep -c "pill Listening, into TextEdit" | sed 's/[1-9][0-9]*/1/')" "$(since "$T" | grep pill | cut -c16- | tr '\n' ';')"
quit; defaults write $D notch.enabled -bool true; pkill -9 TextEdit; start; closewin
