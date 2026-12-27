# app: 0.19.0
# os: macos-26
# minutes: 30
source .github/app-test/zones/launcher/helpers.sh
sudo mdutil -i on / 2>&1 | head -3; mdutil -s / 2>&1 | head -3
mkdir -p ~/Documents/zone; cd ~/Documents/zone && { echo "a" > "Quarterly Report zone.txt"; echo b > "Café menu zone.txt"; echo c > "Résumé zone.txt"; echo d > "отчёт zone.txt"; echo e > "報告書 zone.txt"; echo f > "it's \"odd\" \$(x) zone.txt"; mkdir -p "Zone Folder"; }; cd - >/dev/null
mdimport ~/Documents/zone 2>&1 | head -2
section "launcher off: the magnifying glass in the panel"
start; closewin
puppet key alt+space; sleep 0.5; eye shown && fail "opens with its switch off" || pass "stays closed while off"
puppet move 700 300; puppet move 960 14; sleep 1; shot notch-open 480 0 960 420
puppet clickon "Launcher" --exact --role AXButton || puppet find Launcher; sleep 0.8
eye shown && pass "the magnifying glass opens it" || fail "the magnifying glass opens it"
puppet type "calc"; sleep 0.5; eye rows 6; shot magnifier
puppet key esc; sleep 0.3; eye rows 3; puppet key esc; sleep 0.4; eye shown && fail "Esc twice closes" || pass "Esc twice closes"
section "switch on in Settings"
pane Launcher; shot settings-launcher
puppet find "Use the launcher"; puppet ax $D 9 | grep -A1 "Use the launcher" | head -4
read -r sx sy < <(puppet center "Use the launcher"); puppet ax $D 9 | grep -m1 -A1 'value="Use the launcher"' | tail -1
SW=$(puppet ax $D 9 | grep -A1 'value="Use the launcher"' | grep -o '\[[0-9]*,[0-9]* [0-9]*x[0-9]*\]' | tail -1 | tr -d '[]' | tr ',x' '  '); set -- ${SW:-960 400 0 0}; echo "switch at $*"; puppet click $(( $1 + $3/2 )) $(( $2 + $4/2 )); sleep 1.5
shot guide; puppet windows Perch | head -6
defaults read $D launcher.enabled
puppet axpress "Later" --exact; sleep 0.6; shot settings-launcher-on; closewin
puppet key alt+space; sleep 0.7; eye shown && pass "opens on its key" || fail "opens on its key"; shot open-empty; eye rows 40
puppet key alt+space; sleep 0.4; eye shown && fail "the key closes it" || pass "the key closes it"
eye shown || { defaults write $D launcher.enabled -bool true; }
section "cold: the first letters"
restart; closewin; puppet key alt+space; puppet type "textedit"; sleep 0.8; eye rows 3; lclose
section "apps"
for t in saf safari Safri safair tex te "text edit" "sys set" settings "system prefs" calc "act mon" activity "disk util" термина term SAFARI "  safari" "app store" notes music "photo booth" "find my" finder xcode chrome zzzqqq; do q "$t" 0.35 4; done
section "words for settings"
for t in wifi bluetooth displays keyboard "dark mode" volume wallpaper battery; do q "$t" 0.35 4; done
section "files"
for t in quarterly "quarterly report" "Café menu" "cafe menu" $'Cafe\u0301'  resume résumé отчёт отчет 報告書 "it's" "zone folder"; do q "$t" 1.6 6; done; shot files
section "sums, units, money, time"
for t in "12*8.5" "15% of 230" "2+" "7" "1/0" "sqrt(2)" "2^10" "0.1+0.2" "1,234.5*2" "(3+4)*5" "12 x 8" "10 ÷ 4" "5 km to mi" "100 f to c" "180 lbs in kg" "3 cups in ml" "6'2\" in cm" "1 gb in mb" "45 usd to eur" "\$20 in £" "100 yen in usd" "1000000 vnd to usd" "time in tokyo" "tokyo time" "time in new delhi" "time in são paulo" "time in sao paulo" "time in california" "time in dubai" "time in sydney" "time in nyc" "time in germany" "time in brazil" "9am pst to cet" "5pm london in sf" "17:30 tokyo to nyc" "3 pm new york in london" "5pm in tokyo" "days until dec 25" "days until jan 1" "days until 1 march" "until friday" "in 10 days" "monday in 3 weeks" "3 weeks from now" "10 days ago" "next friday" "dec 25" "2027-07-04" "define serendipity" "define zzzqqq" "timer 10" "timer 90s" "5 min timer" "timer 3h" "timer 0" "port 3000"; do q "$t" 0.35 3; done
q "45 usd to eur" 4 3; q "1000000 vnd to usd" 2 3; shot currency
section "an answer is copied"
eye say before; q "12*8.5" 0.4 2; puppet key return; sleep 0.8; eye said; same "Return copies the answer" "$(eye get)" 102
q "1234.5*1000" 0.4 2; puppet key return; sleep 0.6; echo "copied: $(eye get)"
section "emoji"
te ""; for t in ":smile" ":heart" ":thumbs" ":flag fra" ":france" ":pizza" ":tada" ":café" ":zzzz" "emoji"; do q "$t" 0.4 5; done
q ":pizza" 0.4 2; puppet key return; sleep 0.9; same "the emoji lands in TextEdit" "$(tt)" "🍕"
q "emoji" 0.4 2; puppet key return; sleep 0.8; shot emoji-page; eye rows 12; puppet type "rocket"; sleep 0.5; eye rows 4; puppet key return; sleep 0.9; echo "text: $(tt)"
go "emoji" 0.8; puppet key down right right; sleep 0.3; shot emoji-moved; puppet key esc; sleep 0.3; eye rows 3; lclose
section "keys: arrows, actions, esc, reopening"
q "s" 0.4 12; puppet key down down; sleep 0.2; eye rows 6; puppet key up up up; sleep 0.2; eye rows 14; shot arrows-wrap
q "safari" 0.4 3; puppet key cmd+k; sleep 0.5; shot actions; eye rows 60; puppet type "copy"; sleep 0.4; shot actions-filter; puppet key esc; sleep 0.3; eye rows 4; puppet key esc; sleep 0.3; eye rows 4
q "safari" 0.4 2; puppet key shift+cmd+c; sleep 0.6; echo "copied: $(eye get)"
q "textedit" 0.4 2; puppet key shift+cmd+f; sleep 0.5; eye said; lclose; lopen; eye rows 5; shot favorite
q "hello there"; lclose; lopen; sleep 0.2; echo "after closing and opening:"; eye rows 3
puppet key cmd+3; sleep 0.6; echo "cmd+3:"; eye rows 3; puppet key delete; sleep 0.4; echo "delete on empty:"; eye rows 3; lclose
q "safari" 0.4 1; puppet click 300 900; sleep 0.5; eye shown && fail "a click elsewhere closes it" || pass "a click elsewhere closes it"
q "aé日本👍🏽b" 0.4 1; puppet key cmd+a; puppet type "x"; sleep 0.3; eye rows 1; lclose
crashes; cpu
section "text tools"
export T="$W/t"; mkdir -p $T
python3 - <<'PY'
import os
t=os.environ["T"]
w=lambda n,s: open(f"{t}/{n}","w",newline="").write(s)
w("plain","The quick brown fox, café 日本 👍🏽 <a&b> 100% \"q\" 'x' $(id) `id` ; a+b=c/d?e#f")
w("lines","pear\nApple\nbanana\n10\n9\n")
w("crlf","pear\r\nApple\r\nbanana")
w("messy","  a   b  \n\n\n\tc\t\td  \r\n\r\nend  ")
w("names","iPhone and NASA by McDonald, it's o'neill")
w("json",'{"b":1.10,"a":12345678901234567890123,"id":9007199254740993,"u":"\\u00e9","e":1e3,"n":null,"l":[],"s":"a/b"}')
w("badjson","{'a':1}")
w("b64std","SGVsbG8sIHfDtnJsZCE=")
w("b64nopad","SGVsbG8sIHfDtnJsZCE")
w("b64url","Pz8_Pj4-YWJj")
w("b64wrap","VGhlIHF1aWNrIGJyb3duIGZveCBqdW1wcyBvdmVyIHRoZSBsYXp5IGRvZyBhbmQgcnVucyBhd2F5\nIGZyb20gaXQ=\n")
w("urlenc","caf%C3%A9+a%2Bb%26c%3D1%25")
w("urlbad","100% sure")
w("empty","")
PY
tool() { eye put "$T/$2"; q "$1" 0.4 1; puppet key return; sleep 0.8; eye said | cut -c1-200; echo "  [$1] $2 -> $(eye get | python3 -c 'import sys;print(repr(sys.stdin.read())[:420])')"; }
tool "Make Copied Text Uppercase" plain; same "uppercase" "$(eye get)" "$(python3 -c 'import os;print(open(os.environ["T"]+"/plain").read().upper(),end="")')"
tool "Make Copied Text Lowercase" plain; same "lowercase" "$(eye get)" "$(python3 -c 'import os;print(open(os.environ["T"]+"/plain").read().lower(),end="")')"
tool "Make Copied Text Title Case" names
tool "Clean Up Copied Text" messy; tool "Clean Up Copied Text" crlf
tool "Sort Lines of Copied Text" lines; tool "Sort Lines of Copied Text" crlf
tool "Format Copied JSON" json; eye get > "$OUT/json-after.txt"; tool "Format Copied JSON" badjson
tool "Encode Copied Text as Base64" plain; same "base64 as the base64 tool" "$(eye get)" "$(base64 -i "$T/plain" | tr -d '\n')"
tool "Decode Base64 in Copied Text" b64std; same "decode" "$(eye get)" "Hello, wörld!"
for n in b64nopad b64url b64wrap plain; do tool "Decode Base64 in Copied Text" $n; done
python3 -c "import base64;print('python b64url:',base64.urlsafe_b64decode('Pz8_Pj4-YWJj'))"
tool "URL-Encode Copied Text" plain; same "url encode as python" "$(eye get)" "$(python3 -c 'import os,urllib.parse as u;print(u.quote(open(os.environ["T"]+"/plain").read(),safe="-._~"),end="")')"
tool "URL-Decode Copied Text" urlenc; tool "URL-Decode Copied Text" urlbad
for n in plain lines crlf empty; do tool "Count Copied Text" $n; echo "  wc: $(wc -w < $T/$n) words, $(python3 -c 'import sys;print(len(open(sys.argv[1],newline="").read()))' $T/$n) code points, $(wc -l < $T/$n) newlines"; done
for i in 1 2 3; do go "Generate Password" 0.7; P1=$(eye get); echo "password $P1 length ${#P1}"; done; eye types; eye said
for i in 1 2; do go "Generate UUID" 0.7; echo "uuid $(eye get)"; done
go "Copy IP Address" 0.7; echo "ip $(eye get) want $(ipconfig getifaddr en0)"
section "timer and ports"
go "timer 10s" 1.2; eye said; shot timer 480 0 960 300; sleep 10.5; eye said; shot timer-done 480 0 960 300; defaults read $D countdown.minutes
python3 -m http.server 8123 >/dev/null 2>&1 & HS=$!; sleep 1
q "port 8123" 2.2 5; puppet key return; sleep 1; shot port-ask; puppet axpress "Quit" --role AXButton | head -2; sleep 1.5; kill -0 $HS 2>/dev/null && fail "the server on the port was ended" || pass "the server on the port was ended"; eye said
crashes
