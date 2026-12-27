# app: 63ba95f44e8dc1eb24821de6bbba0d441d6f9b75
# os: macos-15
# minutes: 25
source .github/app-test/zones/proof-reach/helpers.sh
for k in launcher.enabled launcher.guideShown snippets.enabled shortcuts.enabled clips.enabled; do defaults write $D $k -bool true; done
SN="$SUP/snippets.json"; NO="$SUP/notes.json"; SC="$SUP/shortcuts.json"; mkdir -p "$SUP"
fresh() { pkill -9 TextEdit; sleep 0.4; rm -rf ~/Library/Saved\ Application\ State/com.apple.TextEdit.savedState; te "$1"; }
slow() { python3 - "$1" <<'PY'
import subprocess,sys,time
for c in sys.argv[1]:
    subprocess.run(["bin/puppet","type",c]); time.sleep(.06)
PY
}
val() { puppet value Note --role AXTextArea; }
texts() { python3 -c 'import json,sys;print([n["text"][:80] for n in json.load(open(sys.argv[1]))])' "$NO"; }
noteup() { puppet windows Perch | grep -c "layer 3 .*360x420"; }
one() { fresh ""; slow "$1"; sleep "${2:-0.9}"; tt; }
say_() { echo "  $1: $(printf %s "$2" | python3 -c 'import sys;print(repr(sys.stdin.read()[:400]))')"; }
win() { puppet windows Perch | grep 'Perch Settings' | grep -o '\[[0-9,]* ' | tr -d '[ ' | head -1; }
settingsup() { puppet windows Perch | grep -c 'Perch Settings'; }

section "notes: undo stays in its note"
start; closewin; go "Create Note" 1; puppet type "alpha one"; sleep 1; puppet key cmd+n; sleep 0.7; puppet type "beta two"; sleep 1; echo "  file: $(texts)"
go "Search Notes" 0.7; puppet type "alpha"; sleep 0.4; puppet key return; sleep 0.8; same "the first note shows" "$(val)" "alpha one"
puppet key cmd+z; sleep 0.8; puppet key cmd+z; sleep 0.8; same "cmd+z twice after a switch leaves the note whole" "$(val)" "alpha one"; same "and the file" "$(texts)" "['beta two', 'alpha one']"
puppet key cmd+down; puppet type " more"; sleep 0.5; same "typed on" "$(val)" "alpha one more"; puppet key cmd+z; sleep 0.8; same "cmd+z takes only the new letters" "$(val)" "alpha one"
puppet clickon "Choose a note" | head -1; sleep 0.7; puppet key down down return; sleep 0.8; B=$(val); puppet key cmd+z; sleep 0.8; same "cmd+z after a switch with the menu (${B})" "$(val)" "$B"; echo "  file: $(texts)"
section "notes: the bin asks"
puppet axpress "Delete This Note"; sleep 1; shot bin-asks; puppet find "cannot be brought back" >/dev/null && pass "the bin asks for a note with words" || fail "the bin asks for a note with words"; puppet axpress Cancel --exact; sleep 0.7; echo "  after Cancel: $(texts)"
puppet axpress "Delete This Note"; sleep 0.9; puppet key esc; sleep 0.7; echo "  after Esc: $(texts)"; puppet axpress "Delete This Note"; sleep 0.9; puppet axpress Delete --exact --role AXButton; sleep 1.2; echo "  after Delete: $(texts), shows $(val)"
puppet axpress "New Note" | head -1; sleep 0.8; puppet axpress "Delete This Note"; sleep 0.9; puppet find "cannot be brought back" >/dev/null && fail "no question for an empty note" || pass "no question for an empty note"; echo "  left: $(texts)"
puppet key cmd+n; sleep 0.5; puppet type "gamma three"; sleep 1; go "Search Notes" 0.7; puppet type "gamma"; sleep 0.4; puppet key cmd+k; sleep 0.4; puppet type "delete"; sleep 0.3; puppet key return; sleep 1; shot launcher-delete-asks; puppet find "cannot be brought back" >/dev/null && pass "Delete Note in the launcher asks" || fail "Delete Note in the launcher asks"; puppet axpress Cancel --exact; sleep 0.8; echo "  after Cancel: $(texts), launcher $(eye shown && echo open || echo shut)"
eye shown || { go "Search Notes" 0.7; puppet type "gamma"; sleep 0.4; }; puppet key cmd+k; sleep 0.4; puppet type "delete"; sleep 0.3; puppet key return; sleep 1; puppet axpress Delete --exact --role AXButton; sleep 1.2; echo "  after Delete: $(texts)"; lclose
section "notes: cmd+w, quit, a kill, long notes"
fresh ""; [ "$(noteup)" = 1 ] || go "Floating Notes" 1; puppet clickon Note --role AXTextArea >/dev/null; sleep 0.4; puppet key cmd+down; puppet type " typed over TextEdit"; echo "  in front: $(puppet front), notes windows $(noteup)"; puppet key cmd+w; sleep 0.7; same "cmd+w closes the notes" "$(noteup)" 0; puppet type "zxc"; sleep 0.6; say_ "TextEdit has" "$(tt)"; echo "  file: $(texts)"
go "Floating Notes" 1; puppet key cmd+down; puppet type " LASTWORDS"; quit; grep -q LASTWORDS "$NO" && pass "quit right after typing keeps the words" || fail "quit right after typing keeps the words"; start; closewin; go "Floating Notes" 1; say_ "after the restart" "$(val)"
puppet key cmd+down; python3 - <<'PY' &
import subprocess,time
t=time.time(); f=open("typed.txt","w")
while time.time()-t<13:
    n=int((time.time()-t)*10); subprocess.run(["bin/puppet","type"," t%03d"%n]); f.write("%d\n"%n); f.flush(); time.sleep(.12)
PY
sleep 11.5; LT=$(tail -1 typed.txt); force; echo "  typing without a pause, killed; numbers are tenths of a second: last typed $LT, last in the file: $(python3 -c 'import json,sys;print([n["text"][-30:] for n in json.load(open(sys.argv[1]))])' "$NO")"; wait
start; closewin; python3 -c 'print("k"*249992+"THEEND",end="")' > "$W/big.txt"; eye put "$W/big.txt"; go "Create Note" 1; puppet key cmd+v; sleep 2.5; quit; python3 -c 'import json,sys;print("  lengths:",[(len(n["text"]),n["text"][-6:]) for n in json.load(open(sys.argv[1]))])' "$NO"

section "damaged files"
python3 - "$SN" "$SC" "$NO" "$W" <<'PY'
import json,sys
s=[(";em","me@example.com"),(";cl","[{clipboard}]"),(";ml","line one\nline two {clipboard}\n"),(";aa","aaa"),(";zz","last one")]
json.dump([{"id":str(i),"trigger":t,"text":x} for i,(t,x) in enumerate(s)],open(sys.argv[1],"w"))
m=6144; W=sys.argv[4]
b=[(18,"app","/System/Applications/TextEdit.app"),(19,"file",W),(20,"script","echo ran >> %s/ran.txt"%W),(23,"command","dark"),(26,"script","echo last")]
json.dump([{"id":"k%d"%i,"combo":{"code":c,"mods":m},"action":{"kind":k,"value":v}} for i,(c,k,v) in enumerate(b)],open(sys.argv[2],"w"))
json.dump([{"id":"n%d"%i,"text":t,"date":820062385.7} for i,t in enumerate(["precious one","precious two","cut three"])],open(sys.argv[3],"w"))
for i,p in enumerate(sys.argv[1:4]):
    s=open(p).read()[:-4]; open(p,"w").write(s); open("%s/cut%d.json"%(W,i),"w").write(s)
PY
count() { python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(len(d),[x.get("trigger") or (x.get("action") or {}).get("value","")[-12:] or x.get("text","")[:20] for x in d])' "$1"; }
start; sleep 1; for f in "$SN" "$SC" "$NO"; do echo "  $(basename "$f") after the start: $(count "$f")"; done; ls -l "$SUP" | grep unreadable | cut -c1-120
i=0; for n in snippets shortcuts notes; do cmp "$SUP"/$n-unreadable-*.json "$W/cut$i.json" && pass "$n: the damaged file is kept as it was" || fail "$n: the damaged file is kept as it was"; i=$((i+1)); done
pane Launcher; puppet axpress "Add a Snippet"; sleep 1; puppet find "was damaged"; puppet axaction AXScrollToVisible "was damaged"; sleep 0.5; shot damaged-snippets; echo "  after one more: $(count "$SN")"
pane Shortcuts; puppet axpress "Add a Shortcut"; sleep 1; puppet find "was damaged"; puppet axaction AXScrollToVisible "was damaged"; sleep 0.5; shot damaged-shortcuts; echo "  after one more: $(count "$SC")"; closewin
fresh ""; puppet key ctrl+opt+3; sleep 0.8; same "a shortcut from the damaged file runs" "$(cat "$W/ran.txt" 2>&1)" ran
quit; python3 - "$SC" <<'PY'
import json,sys
d=json.load(open(sys.argv[1])); d=[x for x in d if x["action"]["value"]]; d.insert(1,{"id":"new","combo":{"code":40,"mods":6144},"action":{"kind":"later","value":"x"}}); json.dump(d,open(sys.argv[1],"w"))
PY
start; closewin; echo "  with an entry of a later Perch: $(count "$SC")"; ls "$SUP" | grep -c "shortcuts-unreadable"

section "the copied text in snippets"
eye say "COPIED two"; say_ ";ml" "$(one ";ml" 1.3)"; eye types; same "{clipboard} after a snippet of several lines" "$(one ";cl")" "[COPIED two]"
go "Make Copied Text Uppercase" 0.8; same "Copied Text tools after a snippet" "$(eye get)" "COPIED TWO"
eye say "COPIED three"; one ";ml" 1.3 >/dev/null; restart; closewin; same "{clipboard} after a restart" "$(one ";cl")" "[COPIED three]"
printf 'hidden word' > "$W/s.txt"; eye put "$W/s.txt" org.nspasteboard.ConcealedType; same "a copy marked as secret is not read" "$(one ";cl")" "[]"; say_ ";ml with it" "$(one ";ml" 1.3)"; echo "  clipboard: $(eye get)"; eye types; same "and not after a snippet of several lines" "$(one ";cl")" "[]"
go "Make Copied Text Uppercase" 0.8; echo "  after Uppercase the clipboard holds: $(eye get)"

section "recorders"
keys() { python3 -c 'import json,sys;print([(b["combo"]["code"],b["combo"]["mods"],b["action"]["value"][-9:]) for b in json.load(open(sys.argv[1])) if b.get("combo")])' "$SC"; }
waits() { puppet count "Esc cancels" 2>/dev/null; }
pane Shortcuts; echo "  $(keys)"; puppet axpress "Shortcut ⌃⌥1" | cut -c1-90; sleep 0.4; echo "  waiting: $(waits)"; puppet axpress "Shortcut ⌃⌥2" | cut -c1-90; sleep 0.4; same "only one recorder waits" "$(waits)" 1; shot two-recorders; puppet key ctrl+opt+l; sleep 0.9; echo "  $(keys)"; echo "  waiting: $(waits)"
K=$(keys); puppet axpress "Shortcut ⌃⌥5" | cut -c1-90; sleep 0.4; puppet key cmd+w; sleep 0.8; same "cmd+w closes Settings while a recorder waits" "$(settingsup)" 0; same "and is not recorded" "$(keys)" "$K"
echo x > "$W/ran.txt"; puppet key ctrl+opt+3; sleep 0.8; same "keys work after that" "$(tail -1 "$W/ran.txt")" ran
pane Shortcuts; puppet axpress "Shortcut ⌃⌥5" | cut -c1-90; sleep 0.4; W1=$(win); puppet click $((${W1%,*}+22)) $((${W1#*,}+26)); sleep 0.8; echo "  Settings windows: $(settingsup)"; puppet key alt+space; sleep 0.7; eye shown && pass "first press of the launcher key after the red button" || fail "first press of the launcher key after the red button"; lclose; same "no shortcut changed" "$(keys)" "$K"
pane Shortcuts; puppet axpress "Shortcut ⌃⌥5" | cut -c1-90; sleep 0.4; open -a TextEdit; sleep 1; echo x > "$W/ran.txt"; puppet key ctrl+opt+3; sleep 0.8; same "keys work with another app in front" "$(tail -1 "$W/ran.txt")" ran; puppet key alt+space; sleep 0.6; eye shown && pass "and the launcher" || fail "and the launcher"; lclose; same "still no shortcut changed" "$(keys)" "$K"
ring() { defaults export $D - | python3 -c 'import plistlib,sys;d=plistlib.loads(sys.stdin.buffer.read()).get("ring.keys");print(d.decode() if d else "standard keys")'; }
pane Windows; puppet find "Press to record" 2>/dev/null | head -2; puppet axpress "Keys F" --exact | cut -c1-110; sleep 0.4; echo "  waiting: $(waits)"; puppet axpress "Keys C" --exact | cut -c1-110; sleep 0.4; same "only one ring recorder waits" "$(waits)" 1; puppet axaction AXScrollToVisible "Keys C" --exact >/dev/null; shot ring-recorders; puppet key j; sleep 0.7; echo "  $(ring)"; echo "  waiting: $(waits)"
R=$(ring); puppet axpress "Keys M" --exact | cut -c1-110; sleep 0.4; W1=$(win); puppet click $((${W1%,*}+22)) $((${W1#*,}+26)); sleep 0.7; puppet key alt+space; sleep 0.6; puppet type "mm"; sleep 0.4; same "the launcher gets the letters after the red button" "$(eye field)" mm; lclose; same "no ring key changed" "$(ring)" "$R"
pane Windows; puppet axpress "Keys M" --exact | cut -c1-110; sleep 0.4; puppet key cmd+w; sleep 0.7; echo "  cmd+w while a ring recorder waits: Settings windows $(settingsup), $(ring)"; puppet key esc; closewin; defaults delete $D ring.keys 2>/dev/null

section "AI answers: Stop"
quit; ( cd "$W"
openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.pem -days 300 -subj "/CN=Test CA" -sha256 -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign" 2>&1 | grep -i error
openssl req -newkey rsa:2048 -nodes -keyout s.key -out s.csr -subj "/CN=api.anthropic.com" 2>&1 | grep -i error
printf 'subjectAltName=DNS:api.anthropic.com\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:FALSE\n' > s.ext
openssl x509 -req -in s.csr -CA ca.pem -CAkey ca.key -CAcreateserial -out s.pem -days 300 -sha256 -extfile s.ext 2>&1 | grep -i error )
sudo security authorizationdb write com.apple.trust-settings.admin allow 2>&1 | tail -1; guard 20 sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain "$W/ca.pem"; echo "  trust: $?"
echo "127.0.0.1 api.anthropic.com" | sudo tee -a /etc/hosts >/dev/null; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder
AIL="$OUT/ai-requests.txt"; : > "$AIL"; sudo "$(which python3)" $ZD/ai.py "$W/s.pem" "$W/s.key" "$AIL" "$W" > "$OUT/ai-server.txt" 2>&1 & sleep 1.5; cat "$AIL"
defaults write $D launcher.disabled -array ai.asks; start; pane Launcher; W1=$(win); puppet click $((${W1%,*}+480)) $((${W1#*,}+445)); sleep 0.3; puppet type "sk-ant-made-up-0000"; sleep 0.4; puppet axpress "Save" --exact | head -1; sleep 1; puppet find "Saved in the Keychain" || shot ai-key; closewin
bar() { echo "  bar: $(for t in Stop "Paste Answer" Ask Copy "Continue in Chat"; do puppet find "$t" --exact --role AXButton >/dev/null 2>&1 && printf '%s, ' "$t"; done)"; }
ask() { q "?$1" 0.4 1; puppet key return; }
stop() { puppet axpress Stop --exact --role AXButton | cut -c1-60; }
lines() { [ -f "$W/$1.txt" ] && tr '\n' ' ' < "$W/$1.txt" || echo none; }
gone() { local i; for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -x osascript >/dev/null || { echo "  osascript gone after about $((i-1)) tenths of a second"; return 0; }; sleep 0.1; done; fail "osascript still runs a second after Stop"; ps -axo pid,ppid,etime,command | grep "[o]sascript"; }
ask answer; sleep 0.4; bar; sleep 3; bar; shot ai-answer; puppet find "Paste Answer" --exact >/dev/null && ! puppet find Stop --exact --role AXButton >/dev/null 2>&1 && pass "the bar offers the answer when it is whole" || fail "the bar offers the answer when it is whole"; tail -2 "$AIL"; lclose
ask five; sleep 5; echo "  without Stop these ran: $(lines five)"; bar; shot ai-five; tail -3 "$AIL"; lclose
ask slowfirst; for i in $(seq 1 60); do pgrep -f "delay 30" >/dev/null && break; sleep 0.1; done; sleep 0.5; bar; stop; gone; L0=$(wc -l < "$AIL"); sleep 5; same "nothing further ran after Stop" "$(lines slowfirst)" "1 "; same "nothing further was asked" "$(wc -l < "$AIL")" "$L0"; bar; shot ai-stopped; lclose
for n in 1 2 3; do ask begin$n; for i in $(seq 1 100); do grep -q "answered begin$n" "$AIL" && break; sleep 0.03; done; sleep 0.$((n * 2)); stop; A=$(lines begin$n); sleep 3; echo "  Stop $((n * 2)) tenths after the answer: ran $A, three seconds later $(lines begin$n)"; [ "$A" = "$(lines begin$n)" ] && pass "Stop just as a script begins, $n" || fail "Stop just as a script begins, $n"; lclose; done
ask stream; sleep 2; bar; stop; sleep 0.5; bar; shot ai-stream-stopped; tail -1 "$AIL"; lclose
quit; defaults delete $D launcher.disabled; start; closewin; ask asks; sleep 2; shot ai-asks; puppet find "Run this AppleScript" | head -1; echo "  before an answer to the question: $(lines asks)"; puppet key esc; sleep 0.8; for i in 1 2 3 4; do puppet key esc; sleep 0.5; done; sleep 1; echo "  after five times no: $(lines asks)"; tail -2 "$AIL"; lclose
sudo sed -i '' '/api.anthropic.com/d' /etc/hosts; sudo pkill -f ai.py; crashes

section "a hot key on a row"
rm -f "$SC"; restart; closewin
rk() { lclose; q "textedit" 0.4 1 >/dev/null; puppet key cmd+k; sleep 0.4; puppet type "hot key"; sleep 0.3; puppet key return; sleep 0.4; puppet key "$1"; sleep 0.6; puppet find "Hot key" --role AXStaticText | sed -E 's/.*value=/  /'; shot "hotkey-$2" 500 200 920 700; }
rk cmd+c copy; rk cmd+shift+p longest; rk cmd+l browsers; rk ctrl+opt+t plain; rk cmd+c copy-again; lclose
pane Launcher; puppet axpress "Shortcut ⌘C" | cut -c1-90; sleep 0.4; puppet key cmd+x; sleep 0.8; puppet find "no longer" | cut -c1-160; puppet axaction AXScrollToVisible "no longer" >/dev/null; sleep 0.3; shot hotkey-settings; closewin; quit; defaults delete $D launcher.hotkeys

section "text tools"
start; closewin
tool() { printf "$2" > "$W/in.txt"; eye put "$W/in.txt"; go "$1" 0.7; same "$1" "$(eye get; echo .)" "$(printf "$3"; echo .)"; }
tool "Format Copied JSON" '{"b": 1.10, "a": 1e3, "c":[],"d":[1,{"x":"a,b: {}"}]}' '{\n  "b": 1.10,\n  "a": 1e3,\n  "c": [],\n  "d": [\n    1,\n    {\n      "x": "a,b: {}"\n    }\n  ]\n}'
tool "Format Copied JSON" '5' '5'; alive && pass "a bare number leaves Perch running" || fail "a bare number leaves Perch running"
tool "Make Copied Text Title Case" "the iPhone of o'neil costs 5 dollars" "The iPhone Of O'neil Costs 5 Dollars"; tool "Make Copied Text Title Case" "ALL IN CAPITALS" "All In Capitals"
tool "Sort Lines of Copied Text" 'pear\napple 10\napple 9\n' 'apple 9\napple 10\npear\n'; tool "Clean Up Copied Text" '  a   b  \r\n\r\n\r\nc  d ' 'a b\r\n\r\nc d'
tool "Decode Base64 in Copied Text" 'Zm9vPz8_YmFy' 'foo???bar'; printf 'one two\nthree\n' > "$W/in.txt"; eye put "$W/in.txt"; go "Count Copied Text" 0.7; eye said; puppet find lines | head -3
python3 -c 'print("some words of a long text "*40000,end="")' > "$W/in.txt"; eye put "$W/in.txt"; q "Make Copied Text Title Case" 0.45 1 >/dev/null; T0=$(date +%s); puppet key return; for i in $(seq 1 60); do [ "$(eye get | head -c 4)" = Some ] && break; sleep 0.2; done; echo "  title case of a million letters: about $(( $(date +%s) - T0 )) s, $(eye get | wc -c) letters"

section "slips, order, twice, wifi, days, timer"
for t in saffari safair calender calculater "text edit" luck flash mutt restarts; do q "$t" 0.5 8; done; q saffari 0.5 1 >/dev/null; shot slip-app; q luck 0.5 1 >/dev/null; shot slip-command
for t in saf te calc clipboard awake term wifi; do q "$t" 0.4 9; done; for t in safari saffari calculater "quarterly report from last year"; do lag "$t"; done
for t in "days until dec 25" "days until dec 25 2020" "days until feb 29" "days until jan 1" "time in são paulo" "time in new delhi" "time in california" "5pm in tokyo"; do q "$t" 0.5 2; done
go textedti 2.5; echo "  Return on textedti: in front $(puppet front)"; go luck 5; echo "  Return on luck: in front $(puppet front), locked: $(ioreg -n Root -d1 -a | grep -A1 CGSSessionScreenIsLocked | grep -c true)"; pkill -x Safari
defaults write $D countdown.minutes -float 25; restart; closewin; go "timer 10s" 1; shot timer-runs 640 0 640 120; for i in $(seq 1 14); do sleep 1; eye said | grep -q Timer && { echo "  the notice came $((i+1)) to $((i+3)) s after Return"; break; }; done; shot timer-done 640 0 640 120; sleep 2; echo "  minutes kept: $(defaults read $D countdown.minutes)"; restart; closewin; echo "  after a restart: $(defaults read $D countdown.minutes)"
section "ports"
IP=$(ipconfig getifaddr en0); python3 -m http.server 8201 --bind 127.0.0.1 >/dev/null 2>&1 & S1=$!; python3 -m http.server 8202 --bind "$IP" >/dev/null 2>&1 & S2=$!; python3 -m http.server 8203 >/dev/null 2>&1 & S3=$!; sleep 1.5; echo "  address $IP"; go "Ports" 2; shot ports; puppet ax | grep -A3 'value="820[123]"' | grep -o 'value="[^"]*"' | tr '\n' ' '; echo; puppet key esc; lclose; kill $S1 $S2 $S3
section "import of a long snippet"
quit; python3 -c 'import json;json.dump([{"id":"L","trigger":";long","text":"0123456789"*3000+"THEEND"}],open("/tmp/long.json","w"))'; echo '[]' > "$SN"; start; pane Launcher; puppet axpress "Import…" --exact; sleep 1.5; puppet key cmd+shift+g; sleep 0.8; puppet type "/tmp/long.json"; sleep 0.8; puppet key return; sleep 1; puppet key return; sleep 1.5; python3 -c 'import json,sys;print("  after the import:",[(x["trigger"],len(x["text"]),x["text"][-6:]) for x in json.load(open(sys.argv[1]))])' "$SN"; puppet find "Added" | head -1; shot imported; closewin
section "a note of a million letters"
quit; python3 - "$NO" <<'PY'
import json,sys
json.dump([{"id":"big","text":"a line of an old and very long note\n"*28000,"date":820062385.7},{"id":"b","text":"small","date":820062380.7}],open(sys.argv[1],"w"))
PY
start; closewin; go "Floating Notes" 2; puppet key cmd+down; sleep 1; T0=$(python3 -c 'import time;print(time.time())'); puppet type "typing goes on here "; for i in $(seq 1 60); do [[ "$(val | tail -c 21)" == *"goes on here"* ]] && break; sleep 0.1; done; python3 -c "import time;print('  20 letters typed (0.5 s) and shown after %.1f s'%(time.time()-$T0))"; cpu; sleep 1.5; cpu
crashes; tail -20 "$OUT/perch-err.log"; echo "FAILS $FAILS"
# run 1798378644
