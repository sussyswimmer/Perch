# app: 0.19.0
# os: macos-26
# minutes: 25
source .github/app-test/zones/launcher/helpers.sh
for k in launcher.enabled launcher.guideShown shortcuts.enabled snippets.enabled clips.enabled; do defaults write $D $k -bool true; done
SN="$SUP/snippets.json"; NO="$SUP/notes.json"; SC="$SUP/shortcuts.json"
fresh() { pkill -9 TextEdit; sleep 0.4; rm -rf ~/Library/Saved\ Application\ State/com.apple.TextEdit.savedState; te "$1"; }
noteup() { puppet windows Perch | grep -c "layer 3 .*360x420"; }
texts() { python3 -c 'import json,sys;print("  file:",[n["text"] for n in json.load(open(sys.argv[1]))])' "$NO"; }
val() { puppet value Note --role AXTextArea; }
section "servers"
python3 -u -m http.server 8131 --bind 127.0.0.1 > "$W/s1.txt" 2>&1 & python3 -u -m http.server 8132 --bind "$(ipconfig getifaddr en0)" > "$W/s2.txt" 2>&1 & python3 -u -m http.server 8133 > "$W/s3.txt" 2>&1 & sleep 3; lsof -nP -iTCP -sTCP:LISTEN | grep ':81'; tail -2 "$W"/s[123].txt
start; closewin
section "notes: undo after another note was shown"
two() { quit; rm -f "$NO"; start; closewin; go "Create Note" 1; puppet type "$1"; sleep 1; puppet key cmd+n; sleep 0.7; puppet type "$2"; sleep 1; }
bysearch() { q "Search Notes" 0.4 1; puppet key return; sleep 0.6; puppet type "$1"; sleep 0.4; puppet key return; sleep 0.8; }
bymenu() { puppet clickon "Choose a note" >/dev/null; sleep 0.7; puppet key down down return; sleep 0.8; }
two "alpha one long" "beta two"; bysearch alpha; echo "  1 by search, first is longer, shows: $(val)"; puppet key cmd+z; sleep 1; echo "  after cmd+z: $(val)"; texts; shot undo-1; puppet key cmd+shift+z; sleep 1; echo "  after redo: $(val)"; texts
two "alpha one long" "beta two"; bymenu; echo "  2 by the menu, first is longer, shows: $(val)"; puppet key cmd+z; sleep 1; echo "  after cmd+z: $(val)"; texts; shot undo-2
two "alpha" "beta two is longer"; bysearch alpha; echo "  3 by search, first is shorter, shows: $(val)"; puppet key cmd+z; sleep 1; echo "  after cmd+z: $(val)"; texts; alive && echo "  runs"
two "alpha one long" "beta two"; echo "  4 no other note between, shows: $(val)"; puppet key cmd+z; sleep 1; echo "  after cmd+z: $(val)"; texts
puppet key cmd+w; sleep 0.6; echo "  open after cmd+w: $(noteup)"; go "Floating Notes" 0.8; echo "  open after the command: $(noteup)"
section "a recorder waits and another app comes forward"
rm -f "$W/ran.txt"; touch "$W/ran.txt"; quit; python3 - "$SC" "$W" <<'PY'
import json,sys
W=sys.argv[2]; m=4096+2048
b=[(20,"script","echo ran >> %s/ran.txt"%W),(23,"command","dark"),(18,"app","/System/Applications/TextEdit.app")]
json.dump([{"id":"k%d"%i,"combo":{"code":c,"mods":m},"action":{"kind":k,"value":v}} for i,(c,k,v) in enumerate(b)],open(sys.argv[1],"w"))
PY
keys() { python3 -c 'import json,sys;print("   ",[((b.get("combo") or {}).get("code"),b["action"]["value"][-14:]) for b in json.load(open(sys.argv[1]))])' "$SC"; }
start; pane Shortcuts; puppet clickon "Shortcut ⌃⌥5" --role AXButton | head -1; sleep 0.5; open -a Calculator; sleep 1.5; echo "  front: $(puppet front)"; shot recorder-behind
for i in 1 2 3; do N=$(wc -l < "$W/ran.txt"); puppet key ctrl+opt+3; sleep 1; echo "  press $i ran the script: $(($(wc -l < "$W/ran.txt")-N))"; done; puppet key alt+space; sleep 0.8; eye shown && echo "  the launcher opens" || echo "  the launcher stays shut"; lclose; keys
open -a /Applications/Perch.app; sleep 1; puppet key esc; sleep 0.5; N=$(wc -l < "$W/ran.txt"); puppet key ctrl+opt+3; sleep 1; echo "  back in Settings and Esc, then the key: $(($(wc -l < "$W/ran.txt")-N))"; keys; closewin; pkill -x Calculator
section "minimized windows"
fresh "one"; printf a > "$W/w1.txt"; printf b > "$W/w2.txt"; open -a TextEdit "$W/w1.txt" "$W/w2.txt"; sleep 1.5; open -a Calculator; sleep 1.2
st() { eye wins TextEdit | awk '{printf "%s%s; ", $1, ($NF=="minimized")?" MIN":""}'; echo; }
sub() { eye subs TextEdit; }
echo "  before: $(st)"; sub
for front in Calculator TextEdit; do open -a $front; sleep 0.8; go "Minimize All Windows" 2.5; echo "  front $front, all minimized: $(st)"; sub; go "Unminimize All Windows" 1; echo "  1 s: $(st)"; sleep 2; echo "  3 s: $(st)"; sleep 4; echo "  7 s: $(st)"; go "Unminimize All Windows" 3; echo "  second time: $(st)"; shot "unmin-$front"; open -a TextEdit; sleep 1; echo "  TextEdit opened: $(st)"; go "Unminimize All Windows" 3; echo "  with one window showing: $(st)"; done; pkill -x Calculator
section "ports and processes"
go "Ports" 2; shot ports; puppet key esc; sleep 0.4; go "port 8132" 0.2; sleep 0.5; puppet key esc; sleep 0.3; lsof -nP -iTCP -sTCP:LISTEN | grep ':81'
sleep 900 & SL=$!; cp /bin/sleep "$W/zsleeper"; codesign -fs - "$W/zsleeper" 2>/dev/null; "$W/zsleeper" 800 & sleep 0.5; pgrep -x zsleeper
go "Processes" 2; puppet click 1660 98; sleep 0.4; puppet type "zsleeper"; sleep 1; shot process-found; puppet click 1811 150; sleep 0.8; shot process-menu; puppet key down return; sleep 1.5; pgrep -x zsleeper >/dev/null && fail "the process is stopped" || pass "the process is stopped"; shot process-stopped; puppet key esc; kill $SL
section "quicklinks, every address"
cat > "$W/log.py" <<'PYEOF'
import http.server,sys
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(s):
        if "favicon" not in s.path and "apple-touch" not in s.path: open(sys.argv[1],"a").write(s.path+"\n")
        s.send_response(200); s.send_header("Content-Type","text/html"); s.end_headers(); s.wfile.write(b"ok")
    def log_message(s,*a): pass
http.server.ThreadingHTTPServer(("127.0.0.1",8125),H).serve_forever()
PYEOF
python3 "$W/log.py" "$W/links.txt" & sleep 0.5; quit; python3 - $D <<'PYEOF'
import json,subprocess,sys
w=[{"id":"z","keyword":"zz","name":"Zone","url":"http://127.0.0.1:8125/q?x={query}"}]
subprocess.run(["defaults","write",sys.argv[1],"launcher.web","-data",json.dumps(w).encode().hex()])
PYEOF
open -a Safari; sleep 8; start; closewin
for t in 'plain words' 'a & b # c + d = 100%' "it's \"quoted\"" '$(touch made1) `touch made2`; touch made3'; do go "zz $t" 2.5; done; sleep 2
python3 -c 'import sys,urllib.parse as u;[print("  ",l.strip(),"->",repr(u.parse_qs(l.strip().split("?",1)[1])["x"][0])) for l in open(sys.argv[1])]' "$W/links.txt"; find ~ /tmp "$PWD" -maxdepth 2 -name 'made[0-9]' 2>/dev/null; pkill -x Safari
eye say "https://example.org/copied?q=1"; go "Create Quicklink" 0.8; puppet type "My Form Link"; puppet key tab tab; puppet type "ff"; sleep 0.3; shot form; puppet key cmd+return; sleep 0.8; lclose; q "ff" 0.5 3; q "my form" 0.4 3; lclose
section "AI bar"
pane Launcher; P0=$(puppet windows Perch | grep 'Perch Settings' | grep -o '\[[0-9,]* ' | tr -d '[ '); puppet click $((${P0%,*}+480)) $((${P0#*,}+445)); sleep 0.3; puppet type "sk-ant-made-up-0000"; sleep 0.4; puppet axpress "Save" --exact | head -1; sleep 1; puppet find "Keychain" | head -1; closewin
echo "127.0.0.1 api.anthropic.com" | sudo tee -a /etc/hosts >/dev/null; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder; restart; closewin
q "?offline" 0.4 1; puppet key return; sleep 8; eye rows 8; shot ai-offline; puppet type "a"; sleep 0.5; echo "  after one more letter:"; eye rows 8 | grep -n "Stop\|Ask\|↩"; shot ai-letter; lclose
sudo sed -i '' '/api.anthropic.com/d' /etc/hosts; security delete-generic-password -s dev.perch.Perch.ai -a claude >/dev/null
section "paging and other pages"
q "te" 0.4 9; for k in pagedown end home pageup; do puppet key $k; sleep 0.3; echo "  $k: $(eye rows 9 | grep '\*')"; done; lclose
for t in "My Schedule" "Search Snippets" "AI Chat" "Search Emoji"; do go "$t" 1; echo "  $t:"; eye rows 5; shot "page-${t// /-}"; puppet key esc esc; lclose; done
pane Launcher; puppet axpress "Hand Over ⌘ Space…" | head -1; sleep 1.2; shot handover; puppet windows Perch | head -3; puppet key esc; sleep 0.4; closewin
crashes; alive && pass "still running" || fail "still running"; cpu; tail -8 "$OUT/perch-err.log"
# run 1798376906
