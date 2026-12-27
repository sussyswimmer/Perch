# Words that were spoken: into the text field, or on the clipboard where there is none. Nothing is lost.
# On the test build the words come by the test line instead of the microphone; from there on it is the same code.
section "words: ready"
mkdir -p "$HOME/web"; echo desk > "$HOME/Desktop/desk one.txt"
top_='<!doctype html><meta charset=utf-8><title>'; css='<style>body{margin:0;font-size:30px}</style>'
echo "${top_}Reading</title>$css<p>A page to read.</p><p><a href='#x'>A link</a></p><script>onkeydown=e=>fetch('/v?key='+encodeURIComponent(e.key))</script>" > "$HOME/web/n.html"
echo "${top_}Writing in a page</title>$css<body contenteditable style='height:100vh'><p>Start</p><script>document.body.oninput=()=>fetch('/v?b='+encodeURIComponent(document.body.innerText)); setTimeout(()=>document.body.focus(),500)</script>" > "$HOME/web/b.html"
echo "${top_}Design mode</title>$css<p>Start</p><script>document.designMode='on'; document.addEventListener('input',()=>fetch('/v?d='+encodeURIComponent(document.body.innerText)))</script>" > "$HOME/web/d.html"
echo "${top_}A page in a page</title>$css<iframe id=i style='width:1100px;height:700px;border:0'></iframe><script>let d=i.contentDocument; d.open(); d.write('<body style=\"font-size:30px;height:600px\">Start'); d.close(); d.designMode='on'; d.addEventListener('input',()=>fetch('/v?i='+encodeURIComponent(d.body.innerText)))</script>" > "$HOME/web/i.html"
echo "${top_}A box to write in</title>$css<div contenteditable role=textbox id=x style='height:600px'>Start</div><script>x.oninput=()=>fetch('/v?x='+encodeURIComponent(x.innerText))</script>" > "$HOME/web/x.html"
echo "${top_}Cells</title>$css<div role=grid><div role=row><div role=gridcell tabindex=0 id=c style='height:600px'>A cell that takes keys</div></div></div><script>c.onkeydown=e=>fetch('/v?c='+encodeURIComponent(e.key))</script>" > "$HOME/web/c.html"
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
WORDS="elephant piano garden coffee mountain bicycle camera dolphin umbrella kitchen guitar winter orange rocket pencil window sugar tiger helmet candle ticket blanket carpet engine island parrot lemon tunnel violin bridge castle pepper hammer salmon button mirror ladder pillow basket saddle"
# words NAME copied|written|kept|look FRONT READ : kept is "in the field or on the clipboard, wherever they belong"; look only tells.
# GAP seconds before the words the key to speak goes down, which asks Safari; GAP= leaves that out, as it was before the repair.
GAP=1.2
words() {
  local f how clip val mark in on; WORD=${WORDS%% *}; WORDS=${WORDS#* }; mark="mark $RANDOM$RANDOM"; kit pbset "$mark"
  f=$(puppet front); [ -n "$GAP" ] && { ask " start in " 3 start; sleep "$GAP"; }; ask " say " 6 "say please bring the $WORD"; how=$(echo "$A" | awk '{print $2}'); waitm "$ASKED" " after " 3; f="before front=$f ; ${A#after }"; sleep 1.4; clip=$(eye get); val=$(eval "$4"); in=$(has "$val" "$WORD"); on=$(has "$clip" "$WORD")
  local ok say="$how; clipboard “$(printf %s "$clip" | head -c 50)”, there “$(printf %s "$val" | tail -c 120)” | $f"
  case "$2" in look) echo "  LOOK $1: $say"; HOW=$how; IN=$in; ON=$on; return ;; copied) ok=$(both "$(is "$how" copied)" "$on" "$(no "$in")") ;; written) ok=$(both "$(is "$how" written)" "$in" "$(is "$clip" "$mark")") ;; *) ok=$([ "$how" = copied ] && echo "$on" || echo "$in") ;; esac
  judge "$1: $2" "$(has "$f" "before front=$3 ;")" "$(either "$(is "$how" copied)" "$(is "$how" written)")" "$ok" "$say"
}
page() { : > "$OUT/web.txt"; open -a Safari "http://127.0.0.1:8124/$1"; local i; for i in $(seq 1 15); do sleep 1; grep -q "GET /$1" "$OUT/web.txt" && break; done; sleep "${2:-2.5}"; hand frame Safari 100 60 1200 850 | cut -c1-120; }
cold() { osascript -e 'tell application "Safari" to quit' >/dev/null 2>&1; sleep 1.5; pkill -x Safari; sleep 0.8; page "$1" 5; puppet click 700 600; sleep 0.8; }
start; closewin
section "words: Safari, each time just opened"
page n.html 8; shot safari-first; LOST=0; KEPT=0
for i in 1 2 3; do cold n.html; GAP=; words "a page to read, not asked before, try $i" look Safari 'web key'; [ "$IN" = 1 ] && [ "$ON" = 0 ] && LOST=$((LOST+1)); GAP=1.2; done
echo "  without the question the words were lost $LOST of 3 times"
for i in 1.2 0.5 1.2; do GAP=$i; cold n.html; words "a page to read, key down $i s before the words" copied Safari 'web key'; done; GAP=1.2; shot page-read
cold f.html; puppet click 400 190; sleep 0.6; words "a line in a form" written Safari 'web a'
cold b.html; words "a page one writes in" written Safari 'web b'; shot page-write
cold d.html; words "a page in design mode" written Safari 'web d'; cold i.html; words "a page in a page one writes in" written Safari 'web i'; shot page-inner
cold x.html; words "a box to write in" written Safari 'web x'
section "words: Safari, open for a while"
page c.html; puppet click 700 500; sleep 0.6; words "a cell that takes keys" kept Safari 'web c'
page n.html; puppet click 700 600; sleep 0.6; words "a page to read again" copied Safari 'web key'; puppet key cmd+l; sleep 0.7; words "Safari's address line" written Safari 'field com.apple.Safari'; puppet key esc esc
page n.html; puppet click 700 600; puppet key cmd+f; sleep 1; words "the find line of Safari" written Safari 'field com.apple.Safari'; shot page-find; puppet key esc
puppet key cmd+n; sleep 2; words "a new window of Safari" written Safari 'field com.apple.Safari'; shot safari-new
osascript -e 'tell application "Safari" to quit' >/dev/null 2>&1; sleep 1; pkill -x Safari; kill $WEB 2>/dev/null
