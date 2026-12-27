# Words that were spoken: into the text field, or on the clipboard where there is none. Nothing is lost.
# On the test build the words come by the test line instead of the microphone; from there on it is the same code.
section "words: ready"
mkdir -p "$HOME/web"; echo desk > "$HOME/Desktop/desk one.txt"
cat > "$HOME/web/n.html" <<'H'
<!doctype html><title>Reading</title><body style="margin:0;font-size:30px"><p>A page to read.</p><p><a href="#x">A link</a></p><script>onkeydown=e=>fetch('/v?key='+e.key)</script>
H
cat > "$HOME/web/b.html" <<'H'
<!doctype html><title>Writing in a page</title><body contenteditable style="margin:0;font-size:30px;height:100vh"><p>Start</p><script>document.body.oninput=()=>fetch('/v?b='+encodeURIComponent(document.body.innerText)); setTimeout(()=>document.body.focus(),500)</script>
H
cat > "$HOME/web/d.html" <<'H'
<!doctype html><title>Design mode</title><body style="margin:0;font-size:30px"><p>Start</p><script>document.designMode='on'; document.addEventListener('input',()=>fetch('/v?d='+encodeURIComponent(document.body.innerText)))</script>
H
python3 - "$HOME/web/f.html" <<'P'
import sys
rows = "".join('<tr><td><label for=i%d>Line %d</label><td><input id=i%d><td><input type=checkbox><td><button type=button>More</button>' % (i, i, i) for i in range(1, 160))
open(sys.argv[1], "w").write('<!doctype html><title>Form</title><style>body{margin:0}#a{width:900px;height:90px;font-size:28px;display:block}</style><form action="/v"><input id=a aria-label="fieldone"><table>' + rows + '</table><p>Total $20.00</p><button>Pay now</button></form><script>a.oninput=()=>fetch("/v?a="+encodeURIComponent(a.value))</script>')
P
( cd "$HOME/web" && exec python3 -m http.server 8124 >> "$OUT/web.txt" 2>&1 ) & WEB=$!
finder() { osascript -e "tell application \"Finder\"
$1
end tell"; }
web() { grep "/v?$1=" "$OUT/web.txt" | tail -1; }
field() { see fields "$1" 2>/dev/null | grep -i "$WORD" | head -1 | cut -c1-160; }
WORDS="elephant piano garden coffee mountain bicycle camera dolphin umbrella kitchen guitar winter orange rocket pencil window sugar tiger helmet candle ticket blanket carpet engine island parrot"
# words NAME copied|written|kept FRONT READ [SECONDS] : kept is "in the field or on the clipboard, wherever they belong"
words() {
  local f how clip val mark t in on; WORD=${WORDS%% *}; WORDS=${WORDS#* }; mark="mark $RANDOM$RANDOM"; kit pbset "$mark"
  f=$(puppet front); ask " say " 6 "say please bring the $WORD"; how=$(echo "$A" | awk '{print $2}'); waitm "$ASKED" " after " 3; f="before front=$f ; ${A#after }"; sleep "${5:-1.4}"; clip=$(eye get); val=$(eval "$4"); in=$(has "$val" "$WORD"); on=$(has "$clip" "$WORD")
  local ok; case "$2" in copied) ok=$(both "$(is "$how" copied)" "$on" "$(no "$in")") ;; written) ok=$(both "$(is "$how" written)" "$in" "$(is "$clip" "$mark")") ;; *) ok=$([ "$how" = copied ] && echo "$on" || echo "$in") ;; esac
  judge "$1: $2" "$(has "$f" "before front=$3 ;")" "$(either "$(is "$how" copied)" "$(is "$how" written)")" "$ok" "$how; clipboard “$(printf %s "$clip" | head -c 50)”, there “$(printf %s "$val" | tail -c 120)” | $f"
}
start; closewin
section "words: Finder and the desktop"
WM=com.apple.WindowManager; defaults write $WM HasDisplayedShowDesktopEducation -bool true; killall WindowManager; sleep 2
finder 'activate
close every window'; sleep 0.8; words "the bare desktop" copied Finder true
puppet click 1500 560; sleep 1.2; words "the desktop after a click on it" copied Finder true; shot desk-click
finder 'activate
select file "desk one.txt" of desktop'; sleep 0.8; words "a file chosen on the desktop" copied Finder true; puppet key return; sleep 0.8; words "a file name on the desktop" written Finder 'field com.apple.finder'; puppet key esc; sleep 0.4
C=$(AXAPP=com.apple.finder puppet center "desk one.txt" 2>/dev/null); echo "  the file is at ${C:-?}"; finder 'activate
close every window'; sleep 0.8; [ -n "$C" ] && { puppet click $C; sleep 0.8; words "a file on the desktop that was clicked" copied Finder true; shot desk-file; }
puppet key cmd+space; sleep 1.2; words "Spotlight over the desktop" written Finder 'field com.apple.Spotlight'; shot spotlight; puppet key esc esc; sleep 0.5
section "words: TextEdit, Terminal"
rm -rf ~/Library/Saved\ Application\ State/com.apple.TextEdit.savedState; : > "$W/doc.txt"; open -a TextEdit "$W/doc.txt"; sleep 2; words "TextEdit" written TextEdit "eye doc"; pkill -9 TextEdit
open -a Terminal; sleep 3; words "Terminal" written Terminal 'AXAPP=com.apple.Terminal puppet ax | grep -o "please bring the $WORD" | head -1'; pkill -x Terminal; sleep 0.4
section "words: apps to look and listen in"
player() { # PICTURE BUNDLE WAIT PLACE NAME
  open -b "$2"; sleep "$3"; local n=$5; words "$n as it opens" kept "$n" "field $2"; shot "app-$1"; for b in "Start Listening" Continue "Get Started" "Not Now"; do AXAPP=$2 puppet clickon "$b" --role AXButton 2>/dev/null | cut -c1-80 && sleep 2; done
  shot "app-$1-2"; F=$(see fields "$2" | grep -v AXSecure | head -1); echo "  its field: $F"
  [ -n "$F" ] && { puppet click $(echo "$F" | awk '{for(i=1;i<=NF;i++) if($i=="at"){print $(i+1),$(i+2); exit}}'); sleep 0.8; words "$n, its search field" written "$n" "field $2"; }
  hand frame "$2" 200 60 1200 850 | cut -c1-120; puppet click ${4:-1000 840}; sleep 0.6; words "$n after a click in its window" kept "$n" "field $2"; osascript -e "tell application id \"$2\" to quit" >/dev/null 2>&1; pkill -x "$n"; sleep 0.8
}
player settings com.apple.systempreferences 5 "760 840" "System Settings"; player music com.apple.Music 9 "1000 840" Music; player photos com.apple.Photos 9 "1000 840" Photos; player store com.apple.AppStore 8 "1000 840" "App Store"
section "words: Safari"
page() { : > "$OUT/web.txt"; open -a Safari "http://127.0.0.1:8124/$1"; local i; for i in $(seq 1 15); do sleep 1; grep -q "GET /$1" "$OUT/web.txt" && break; done; sleep "${2:-2.5}"; hand frame Safari 100 60 1200 850 | cut -c1-120; }
page f.html 6; puppet click 400 190; sleep 0.8; words "a line in a form, before Safari was asked anything" written Safari 'web a'; shot page-cold
osascript -e 'tell application "Safari" to quit' >/dev/null 2>&1; sleep 2; page n.html 6; puppet click 700 700; sleep 0.6; words "a page to read" copied Safari 'web key'; shot page-read; puppet key cmd+l; sleep 0.7; words "Safari's address line" written Safari 'field com.apple.Safari'; puppet key esc esc
page b.html; puppet click 700 500; sleep 0.6; words "a page one writes in" written Safari 'web b'; shot page-write
page d.html; puppet click 700 500; sleep 0.6; words "a page in design mode" written Safari 'web d'
page f.html; C=$(AXAPP=com.apple.Safari puppet center fieldone); puppet click ${C:-300 200}; sleep 0.6; words "a line in a form" written Safari 'web a'; shot page-form
section "Swoop in a form"
E0=$(wc -l < $M); ask "hand END" 20 hand; tail -n +$((E0+1)) $M | grep " hand " | cut -d' ' -f2- | sed 's/^/  /'
took() { tail -n +$((E0+1)) $M | grep " hand $1 " | awk '{print $4}' | sort -n | tail -1; }; SP=$(took space); RT=$(took return); NO=$(took none)
judge "Swoop does not look around the form before a space" "$(both "$(has "$(tail -n +$((E0+1)) $M | grep ' hand space ')" "role=AXTextField")" "$(has "$(tail -n +$((E0+1)) $M | grep ' hand return ')" "form=yes")")" "$([ -n "$SP" ] && echo 1 || echo 0)" "$(both "$(no "$(has "$(tail -n +$((E0+1)) $M | grep ' hand space ')" "form=yes")")" "$(within "${SP:-9}" 0 "$(calc "${NO:-0}+0.08")")")" "longest: without a key ${NO:-?} s, a space ${SP:-?} s, Return ${RT:-?} s"
pkill -x Safari; kill $WEB 2>/dev/null
