# app: 0.19.0
# os: macos-26
# minutes: 40
source .github/app-test/zones/launcher/helpers.sh
for k in launcher.enabled launcher.guideShown clips.enabled; do defaults write $D $k -bool true; done
DK() { defaults read -g AppleInterfaceStyle 2>/dev/null || echo Light; }
vis() { eye apps; }
mini() { eye wins TextEdit | tr '\n' ';'; }
trashed() { ls -A ~/.Trash 2>&1 | grep -vc DS_Store; }
diff_() { [ "$2" != "$3" ] && pass "$1 ($2 -> $3)" || fail "$1 (stays $2)"; }
SN="$SUP/snippets.json"; NO="$SUP/notes.json"; SC="$SUP/shortcuts.json"
fresh() { pkill -9 TextEdit; sleep 0.4; rm -rf ~/Library/Saved\ Application\ State/com.apple.TextEdit.savedState; te "$1"; }
slow() { python3 - "$1" <<'PY'
import subprocess,sys,time
for c in sys.argv[1]:
    subprocess.run(["bin/puppet","type",c]); time.sleep(.06)
PY
}
noteup() { puppet windows Perch | grep -c "layer 3 .*360x420"; }
opennote() { [ "$(noteup)" = 1 ] || go "Floating Notes" 1; echo "  note window open: $(noteup)"; }
win() { puppet windows Perch | grep 'Perch Settings' | grep -o '\[[0-9,]* ' | tr -d '[ '; }
section "repeat: last letters"
quit; for k in snippets.enabled shortcuts.enabled; do defaults write $D $k -bool true; done; defaults delete $D ai.claudeModel 2>/dev/null
start; closewin
A=0; B=0; for i in $(seq 1 20); do for t in emoji volume; do lclose; lopen; puppet type $t; sleep 0.8; [ "$(eye field)" = $t ] || { A=$((A+1)); echo "  ends right away: $(eye field)"; }; lclose; lopen; eye keys $t 0.8; [ "$(eye field)" = $t ] || { B=$((B+1)); echo "  stays alive: $(eye field)"; }; done; done; echo "  of 40 words each, short: $A when the typing tool ends right away, $B when it stays alive"; lclose
fresh ""; C=0; for i in $(seq 1 20); do puppet type "emoji "; done; sleep 1; echo "  TextEdit: $(tt | grep -o 'emoji ' | wc -l) of 20 whole"
section "repeat: snippets in Settings"
rm -f "$SN"; restart; pane Launcher; puppet axpress "Add a Snippet" --exact | head -1; sleep 0.7; for i in 1 2 3 4 5 6; do puppet scroll 1000 600 -400; done; sleep 0.8; shot snippet-new
puppet clickon "Trigger" --role AXTextField; puppet type ";em"; puppet key tab; puppet type "me@example.com"; sleep 0.8; cat "$SN"; ls -l "$SN"; puppet axpress "Add a Snippet" --exact | head -1; sleep 0.6; puppet clickon "Trigger" --role AXTextField --n 1; puppet type ";emx"; puppet key tab; puppet type "never"; sleep 0.8; for i in 1 2 3; do puppet scroll 1000 600 -400; done; sleep 0.5; shot snippet-warning; puppet find "expands first"; closewin; sleep 4.5
fresh "start "; slow "hi ;em"; sleep 0.8; same "a snippet made in Settings expands" "$(tt)" "start hi me@example.com"
pane Launcher; puppet axpress "Remove ;emx" | head -1; sleep 0.6; echo "  snippets left: $(grep -c trigger "$SN")"; closewin
section "repeat: damaged snippets file"
quit; python3 -c 'import json,sys;json.dump([{"id":str(i),"trigger":";t%d"%i,"text":"text %d"%i} for i in range(12)],open(sys.argv[1],"w"))' "$SN"; python3 -c 'import sys;p=sys.argv[1];s=open(p).read();open(p,"w").write(s[:-3])' "$SN"
echo "  before: $(grep -o trigger "$SN" | wc -l) triggers"; start; pane Launcher; puppet axpress "Add a Snippet" --exact | head -1; sleep 1; echo "  after Add a Snippet: $(grep -o trigger "$SN" | wc -l) triggers"; cat "$SN"; ls "$SUP" | grep -i snip; closewin
section "repeat: a snippet with the copied text, twice"
quit; echo '[{"id":"1","trigger":";ml","text":"Dear {clipboard},\nthank you."}]' > "$SN"; start; closewin; sleep 1; eye say "Ann"; fresh ""; slow ";ml"; sleep 1.2; puppet key return; slow ";ml"; sleep 1.2; echo "  $(tt | tr '\n' '/')"; echo "  the clipboard: $(eye get)"
section "repeat: notes"
quit; rm -f "$NO"; start; closewin; go "Create Note" 1; echo "  open: $(noteup)"; puppet type "first words"; sleep 1.2; puppet key cmd+w; sleep 0.8; echo "  open after cmd+w: $(noteup)"; opennote
puppet key cmd+down; puppet type " LASTWORDS"; quit; echo "  quit right after typing, kept: $(grep -c LASTWORDS "$NO")"; cat "$NO"; start; closewin; opennote; puppet value Note --role AXTextArea; echo; puppet key cmd+down; puppet type " SECONDTRY"; sleep 0.15; quit; echo "  again: $(grep -c SECONDTRY "$NO")"
start; closewin; opennote; puppet key cmd+down; puppet type " THIRDTRY"; sleep 0.9; quit; echo "  quit after 0.9 s: $(grep -c THIRDTRY "$NO")"
rm -f "$NO"; start; closewin; go "Create Note" 1; puppet type "milk eggs bread"; sleep 1; puppet key cmd+n; sleep 0.7; puppet type "call the bank today"; sleep 1; puppet clickon "Choose a note" | head -1; sleep 0.7; shot note-menu; puppet key down down return; sleep 0.8; echo "  shows: $(puppet value Note --role AXTextArea)"; puppet key cmd+z; sleep 1; echo "  after cmd+z: $(puppet value Note --role AXTextArea)"; python3 -c 'import json,sys;print("  file:",[n["text"] for n in json.load(open(sys.argv[1]))])' "$NO"; puppet key cmd+shift+z; sleep 1; echo "  after redo: $(puppet value Note --role AXTextArea)"
section "repeat: a recorder is open and Settings closes"
keys() { python3 -c 'import json,sys;print("   ",[((b.get("combo") or {}).get("code"),(b.get("combo") or {}).get("mods"),b["action"]["value"][-14:]) for b in json.load(open(sys.argv[1]))])' "$SC"; }
quit; rm -f "$W/ran.txt"; touch "$W/ran.txt"; python3 - "$SC" "$W" <<'PY'
import json,sys
W=sys.argv[2]; m=4096+2048
b=[(18,"app","/System/Applications/TextEdit.app"),(20,"script","echo ran >> %s/ran.txt"%W),(23,"command","dark"),(26,"url","http://127.0.0.1:8126/plain"),(22,"url","http://127.0.0.1:8126/with space?a=b c")]
json.dump([{"id":"k%d"%i,"combo":{"code":c,"mods":m},"action":{"kind":k,"value":v}} for i,(c,k,v) in enumerate(b)],open(sys.argv[1],"w"))
PY
python3 -u -m http.server 8126 --bind 127.0.0.1 > "$W/web.txt" 2>&1 &
start; closewin; puppet key ctrl+opt+3; sleep 1; echo "  script ran $(wc -l < "$W/ran.txt") times"; keys
for way in button app; do pane Shortcuts; puppet key esc; puppet clickon "Shortcut ⌃⌥5" --role AXButton | head -1; sleep 0.5; shot "recorder-$way"; if [ $way = button ]; then P0=$(win); puppet click $((${P0%,*}+22)) $((${P0#*,}+26)); else open -a Calculator; fi; sleep 1; echo "way: $way, Settings open: $(puppet windows Perch | grep -c 'Perch Settings'), front $(puppet front)"
N=$(wc -l < "$W/ran.txt"); puppet key ctrl+opt+3; sleep 1; echo "  first press ran the script: $(($(wc -l < "$W/ran.txt")-N))"; keys; N=$(wc -l < "$W/ran.txt"); puppet key ctrl+opt+3; sleep 1; echo "  second press: $(($(wc -l < "$W/ran.txt")-N))"; sleep 3; N=$(wc -l < "$W/ran.txt"); puppet key ctrl+opt+3; sleep 1; echo "  third press: $(($(wc -l < "$W/ran.txt")-N))"; keys; pane Shortcuts; puppet key esc; sleep 0.3; closewin; done; pkill -x Calculator
puppet key ctrl+opt+7; sleep 12; puppet key ctrl+opt+6; sleep 5; cat "$W/web.txt"; pkill -x Safari; rm -f "$SC"
section "repeat: a made-up AI key"
pane Launcher; P0=$(win); puppet click $((${P0%,*}+480)) $((${P0#*,}+445)); sleep 0.3; puppet type "sk-ant-made-up-0000"; sleep 0.4; shot ai-key-typed; puppet axpress "Save" --exact | head -1; sleep 1; shot ai-key-saved; puppet find "Keychain"; closewin
security find-generic-password -s dev.perch.Perch.ai -a claude 2>&1 | grep -E "svce|acct|keychain:"
defaults export $D - | grep -c "made-up"; grep -rlF "sk-ant-made-up" "$SUP" ~/Library/Preferences ~/Library/Caches ~/Library/Logs 2>/dev/null | head; echo "  (files that hold the key are listed above)"
q "?what is two and two" 0.4 2; puppet key return; sleep 0.3; shot ai-waiting; sleep 6; shot ai-wrongkey; eye rows 12; lclose
q "?again" 0.4 1; puppet key return; sleep 0.15; puppet key esc; sleep 0.5; eye rows 3; lclose
echo "127.0.0.1 api.anthropic.com" | sudo tee -a /etc/hosts >/dev/null; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder; sleep 1; q "?offline" 0.4 1; puppet key return; sleep 6; eye rows 8; shot ai-offline; lclose; sudo sed -i '' '/api.anthropic.com/d' /etc/hosts
pane Launcher; sleep 0.4; puppet clickon "Remove" --role AXButton --exact | head -1; sleep 1; security find-generic-password -s dev.perch.Perch.ai -a claude 2>&1 | head -1; closewin; crashes; alive && pass "runs on" || fail "runs on"
go "wifi" 1.2; echo "  Return on wifi: "; eye said; restart; closewin
section "appearance"
A=$(DK); go "Toggle Dark Mode" 1.6; B=$(DK); diff_ "dark mode" "$A" "$B"; eye said; go "Toggle Dark Mode" 1.4; same "and back" "$(DK)" "$A"
section "trash and its question"
guard 15 osascript -e 'tell application "Finder" to empty trash' >/dev/null 2>&1; for i in 1 2 3; do echo x > "$W/t$i.txt"; guard 15 osascript -e "tell application \"Finder\" to delete POSIX file \"$W/t$i.txt\"" >/dev/null; done; echo "in the trash: $(trashed)"
go "Empty Trash" 1.2; shot trash-question; puppet key return; sleep 1.2; echo "after Return: $(trashed)"; puppet key esc; sleep 0.8; echo "after Esc: $(trashed)"; puppet windows Perch | head -3
go "Empty Trash" 1.2; puppet axpress "Empty Trash" --exact | head -2; sleep 2.5; same "the button empties it" "$(trashed)" 0; eye said
section "hidden files"
H() { defaults read com.apple.finder AppleShowAllFiles 2>/dev/null || echo unset; }
A=$(H); go "Show or Hide Hidden Files" 2.5; B=$(H); diff_ "hidden files" "$A" "$B"; eye said; pgrep -x Finder >/dev/null && pass "Finder is back" || fail "Finder is back"; go "Show or Hide Hidden Files" 2.5; echo "again: $(H)"; eye said
defaults write com.apple.finder AppleShowAllFiles YES; killall Finder; sleep 2; echo "set to the text YES, then the command:"; go "Show or Hide Hidden Files" 2.5; echo "  now $(H)"; eye said; defaults delete com.apple.finder AppleShowAllFiles; killall Finder; sleep 1.5
section "keep awake"
as() { pmset -g assertions | grep -i perch | cut -c1-140; }
echo "before: $(as)"; go "Keep Awake" 1; echo "on: $(as)"; eye said; q "Keep Awake" 0.4 5; lclose; go "Keep Awake" 1; echo "off: $(as)"; eye said
section "sound"
V() { guard 15 osascript -e 'get volume settings'; }
V; go "Set Volume to 50%" 1; V; go "Turn Volume Up" 1; V; go "Turn Volume Down" 1; V; go "Toggle Mute" 1; V; go "Toggle Mute" 1; V; go "Set Volume to 0%" 1; V; eye said
section "drives"
hdiutil create -size 8m -fs HFS+ -volname ZoneDisk "$W/z.dmg" >/dev/null; hdiutil attach "$W/z.dmg" >/dev/null; ls /Volumes
exec 9>/Volumes/ZoneDisk/open.txt; go "Eject All Drives" 3; ls /Volumes; eye said; shot eject-busy; exec 9>&-; go "Eject All Drives" 3; [ -d /Volumes/ZoneDisk ] && fail "ejects" || pass "ejects"; eye said; go "Eject All Drives" 1; eye said
section "network"
go "Toggle Wi-Fi" 1.2; eye said; go "Toggle Bluetooth" 1.2; eye said; go "Toggle Bluetooth" 1.2; eye said; go "Flush DNS Cache" 1.5; shot dns; eye said; puppet key esc; sleep 0.5; guard 15 osascript -e 'tell application "System Events" to get name of every process whose name contains "Security"'
section "apps and windows"
printf a > "$W/w1.txt"; printf b > "$W/w2.txt"; open -a Calculator; open -a TextEdit "$W/w1.txt" "$W/w2.txt"; sleep 2.5; echo "visible: $(vis)"
go "Hide All Apps Except Frontmost" 1.2; echo "  hide others: $(vis)"; go "Unhide All Hidden Apps" 1.2; echo "  unhide: $(vis)"
go "Minimize All Except Front" 2; echo "  minimize except front: $(mini)"; go "Unminimize All Windows" 2; echo "  unminimize: $(mini)"
open -a TextEdit; sleep 0.7; go "Minimize Other Windows of This App" 2; echo "  others of this app: $(mini)"; go "Unminimize All Windows" 2; go "Minimize All Windows" 2; echo "  all: $(mini)"; go "Unminimize All Windows" 2; echo "  back: $(mini)"
open -a TextEdit; sleep 0.7; go "Isolate Window" 1.5; echo "  isolate: $(vis) / $(mini)"; shot isolated; go "Unhide All Hidden Apps" 1; go "Unminimize All Windows" 1.5
go "Hide All Apps" 1.2; echo "  hide all: $(vis)"; go "Unhide All Hidden Apps" 1.2
go "Show Desktop" 1.6; shot show-desktop; go "Show Desktop" 1.2
section "window places"
open -a TextEdit; sleep 0.8; box() { eye wins TextEdit | head -1; }
for t in "Left Half" "Right Half" "Top Right Quarter" "Center Third" "Maximize" "Size Before" "Center" "Larger" "Minimize"; do go "$t" 1; echo "  $t: $(box)"; done; go "Unminimize All Windows" 1.2
section "system switches"
rd() { defaults read "$1" "$2" 2>/dev/null || echo unset; }
A=$(rd NSGlobalDomain _HIHideMenuBar); go "Turn Hide the Menu Bar On or Off" 1.6; echo "  menu bar: $A -> $(rd NSGlobalDomain _HIHideMenuBar)"; eye said; shot menubar; go "Turn Hide the Menu Bar On or Off" 1.4; echo "  back: $(rd NSGlobalDomain _HIHideMenuBar)"
A=$(rd NSGlobalDomain com.apple.keyboard.fnState); go "Turn Standard Function Keys On or Off" 1.6; echo "  fn: $A -> $(rd NSGlobalDomain com.apple.keyboard.fnState)"; go "Turn Standard Function Keys On or Off" 1.2
A=$(rd com.apple.WindowManager StandardHideWidgets); go "Turn Desktop Widgets On or Off" 1.6; echo "  widgets: $A -> $(rd com.apple.WindowManager StandardHideWidgets)"; go "Turn Desktop Widgets On or Off" 1.2
for t in "Turn Night Shift On or Off" "Turn True Tone On or Off" "Turn Grayscale On or Off" "Turn Hot Corners On or Off"; do go "$t" 1.6; echo "  $t:"; eye said; done; shot switches; go "Turn Grayscale On or Off" 1.2; defaults read com.apple.dock | grep wvous
section "small commands"
eye say "gone soon"; go "Clear Clipboard" 0.8; same "the clipboard is empty" "$(eye get)" ""; eye said
go "Center the Pointer" 0.6; puppet at; go "Clear Notifications" 1.5; eye said; go "Click Top Notification" 1.5; eye said; go "Show Now Playing" 1.5; eye said; shot nowplaying; puppet key esc
for t in "Show Passwords" "Show Weather" "VPN and Filters Settings" "Hide My Email Settings" "Copy Mail Message Link" "Copy Notes Link"; do go "$t" 2; echo "  front: $(puppet front)"; eye said; done; shot settings-panes; pkill -x "System Settings"
section "Finder commands"
mkdir -p "$W/src" "$W/dst"; for i in 1 2 3; do echo $i > "$W/src/f$i.txt"; done; open "$W/src"; sleep 1.5; puppet key cmd+a; sleep 0.3; guard 15 osascript -e "tell application \"Finder\" to select POSIX file \"$W/src/f1.txt\"" >/dev/null
sel() { guard 15 osascript -e 'tell application "Finder" to get name of (get selection as alias list)' 2>&1; }; echo "  selected: $(guard 15 osascript -e 'tell application "Finder" to get name of every item of (selection as list)' 2>&1)"; go "Invert Selection in Finder" 1.5; echo "  inverted: $(guard 15 osascript -e 'tell application "Finder" to get name of every item of (selection as list)' 2>&1)"; eye said
go "Copy Finder Selection To…" 1.8; shot copy-to; puppet key esc; sleep 0.8; go "Fit Finder Columns" 1.2; eye said; guard 15 osascript -e 'tell application "Finder" to close every window'; sleep 0.6; go "Reopen Closed Finder Window" 1.5; guard 15 osascript -e 'tell application "Finder" to get name of every window'; eye said
section "tools"
printf '{\\rtf1\\b\\fs48 big\\b0  plain}' > "$W/r.rtf"; textutil -convert html "$W/r.rtf" -output "$W/r.html"; guard 15 osascript -e 'set the clipboard to (read (POSIX file "'"$W"'/r.rtf") as «class RTF »)'; eye types; open -a TextEdit "$W/r.rtf"; sleep 1.5; puppet key cmd+down; go "Paste as Plain Text" 1.6; shot paste-plain; tt; echo; echo "  the clipboard still has its styles:"; eye types
clean() { eye say "$1"; go "Clean the Copied Link" 0.9; echo "  $1 -> $(eye get)"; }
clean "https://example.com/a?utm_source=x&id=5&fbclid=abc#part"; clean "https://www.youtube.com/watch?v=abc&si=zz&t=10"; clean "https://example.com/?q=a%20b%2Bc&gclid=1"; clean "not a link"; eye said; clean "https://example.com/?ref=5&si=1"
cat > "$W/s.swift" <<'S'
import Foundation
sleep(900)
S
swiftc "$W/s.swift" -o "$W/zsleeper" && ("$W/zsleeper" & ) ; IP=$(ipconfig getifaddr en0); python3 -m http.server 8131 --bind 127.0.0.1 >/dev/null 2>&1 & python3 -m http.server 8132 --bind "$IP" >/dev/null 2>&1 & python3 -m http.server 8133 >/dev/null 2>&1 & sleep 1
go "Processes" 1.8; shot processes; puppet clickon "Find a process" ; puppet type "zsleeper"; sleep 0.6; shot process-found; puppet clickon "Stop zsleeper"; sleep 0.7; shot process-menu; puppet clickon "Quit" --role AXMenuItem --exact || puppet key down return; sleep 1.4; pgrep -x zsleeper >/dev/null && fail "the process is stopped" || pass "the process is stopped"; shot process-stopped; puppet key esc
go "Ports" 1.8; shot ports; lsof -nP -iTCP -sTCP:LISTEN | grep 81; puppet axpress "on port 8131" | head -1; sleep 1.5; lsof -nP -iTCP:8131 -sTCP:LISTEN | grep -q 8131 && fail "the port is free" || pass "the port is free"; puppet key esc
mkdir -p "$W/img/Zone Thing.app/Contents/MacOS"; cp "$W/zsleeper" "$W/img/Zone Thing.app/Contents/MacOS/Zone Thing"; plutil -create xml1 "$W/img/Zone Thing.app/Contents/Info.plist"; plutil -insert CFBundleExecutable -string "Zone Thing" "$W/img/Zone Thing.app/Contents/Info.plist"; plutil -insert CFBundleIdentifier -string com.example.zonething "$W/img/Zone Thing.app/Contents/Info.plist"; mkdir -p ~/Downloads; hdiutil create -srcfolder "$W/img" -volname "Zone Thing" ~/Downloads/zone-thing.dmg >/dev/null
go "Disk Images" 1.8; shot images; puppet axpress "Install zone-thing.dmg" | head -1; sleep 7; ls /Applications | grep Zone; ls /Volumes; shot image-installed; puppet key esc
python3 - "$W" <<'PY'
import struct,zlib,os,sys
w,h=1600,1200
raw=b"".join(b"\0"+os.urandom(w*3) for _ in range(h))
c=lambda t,d: struct.pack(">I",len(d))+t+d+struct.pack(">I",zlib.crc32(t+d)&0xffffffff)
open(sys.argv[1]+"/big.png","wb").write(b"\x89PNG\r\n\x1a\n"+c(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+c(b"IDAT",zlib.compress(raw,1))+c(b"IEND",b""))
PY
go "Compress Media" 1.5; puppet clickon "Choose pictures or videos"; sleep 1.8; puppet key cmd+shift+g; sleep 0.9; puppet type "$W/big.png"; sleep 0.4; puppet key return; sleep 1; puppet key return; sleep 4; ls -l "$W" | grep big; shot media; puppet key esc
go "Colors" 1.5; shot colors; puppet key esc; go "Pick a Color" 1.3; shot picker; puppet click 700 500; sleep 1; echo "  picked: $(eye get), on screen: $(puppet color 700 500)"; puppet key esc
for t in "Uninstall an App" "App Updates" "Perch Cleaner" "Window Layout" "Scratchpad" "Camera Mirror" "Mute the Microphone" "Next Sound Output" "Dictation"; do go "$t" 2; echo "  $t: $(puppet windows Perch | head -2 | tr '\n' ' ')"; eye said | head -3; shot "tool-${t// /-}"; puppet key esc; closewin; done
section "quicklinks"
cat > "$W/log.py" <<'PYEOF'
import http.server,sys,datetime
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(s):
        if "favicon" not in s.path and "apple-touch" not in s.path: open(sys.argv[1],"a").write(s.path+"\n")
        s.send_response(200); s.send_header("Content-Type","text/html"); s.end_headers(); s.wfile.write(b"ok")
    def log_message(s,*a): pass
http.server.ThreadingHTTPServer(("127.0.0.1",8125),H).serve_forever()
PYEOF
python3 "$W/log.py" "$W/links.txt" & sleep 0.5
quit; python3 - $D <<'PYEOF'
import json,subprocess,sys
w=[{"id":"z","keyword":"zz","name":"Zone","url":"http://127.0.0.1:8125/q?x={query}"},{"id":"c","keyword":"cc","name":"Copied","url":"http://127.0.0.1:8125/c?x={clipboard}"},{"id":"p","keyword":"pp","name":"Zone Path","url":"~/zone"},{"id":"b","keyword":"bb","name":"Bad","url":"javascript:alert(1)"}]
subprocess.run(["defaults","write",sys.argv[1],"launcher.web","-data",json.dumps(w).encode().hex()])
PYEOF
start; closewin; B4=$(ls ~ "$W" /tmp | md5)
seen() { python3 -c 'import sys,urllib.parse as u,os; p=sys.argv[1]; L=open(p).read().splitlines() if os.path.exists(p) else []; print("  arrived:", repr(u.parse_qs(L[-1].split("?",1)[1],keep_blank_values=True)["x"][0]) if L else "nothing", "of", len(L)); print("  raw:", L[-1] if L else "")' "$W/links.txt"; }
for t in 'plain words' 'a & b # c + d = 100%' "it's \"quoted\"" '$(touch made1) `touch made2`; touch made3' 'café 日本 👍🏽' '../..//x?y' '%41 {clipboard} {query}'; do echo "typed: zz $t"; go "zz $t" 2; seen; done
eye say 'copied "x" & $(touch made4) `touch made5` ; é'; go "Copied" 2; seen; go "Zone Path" 1.5; guard 15 osascript -e 'tell application "Finder" to get name of front window'
AFT=$(ls ~ "$W" /tmp | md5); find ~ /tmp -maxdepth 2 -name 'made[0-9]' 2>/dev/null; echo "  (nothing named made is listed above when all is well)"; q "bb" 0.4 3; q "Bad" 0.4 3
eye say "https://example.org/copied?q=1"; go "Create Quicklink" 0.8; shot quicklink-form; eye rows 20; puppet type "My Form Link"; puppet key tab tab; puppet type "ff"; puppet key return; sleep 0.8; eye rows 3; shot quicklink-saved; q "ff" 0.5 3; q "my form" 0.4 3; lclose
section "one key for two rows, alias"
q "textedit" 0.4 1; puppet key cmd+k; sleep 0.4; puppet type "alias"; sleep 0.3; puppet key return; sleep 0.4; puppet type "zed"; puppet key return; sleep 0.6; q "zed" 0.4 2; lclose
pkill -x Safari
section "clipboard page"
lclose; for t in "clip alpha" "clip beta" "https://example.com/zone" "#FF8800"; do eye say "$t"; sleep 1; done; guard 15 osascript -e 'set the clipboard to (read (POSIX file "'"$W"'/big.png") as «class PNGf»)'; sleep 1.5
fresh_te() { pkill -9 TextEdit; sleep 0.4; rm -rf ~/Library/Saved\ Application\ State/com.apple.TextEdit.savedState; te ""; }
fresh_te; go "Clipboard History" 0.8; eye rows 9; shot clips; puppet type "alpha"; sleep 0.4; eye rows 3; puppet key return; sleep 0.9; same "Return pastes the entry" "$(tt)" "clip alpha"
go "Clipboard History" 0.7; puppet type "beta"; sleep 0.3; puppet key cmd+shift+p; sleep 0.4; shot clip-pinned; puppet key ctrl+x; sleep 0.4; eye rows 4; lclose; go "Clipboard History" 0.7; eye rows 8; puppet key ctrl+shift+x; sleep 0.8; shot clips-clear; puppet key esc; lclose
q "clip alpha" 0.5 5
section "menus, windows, files"
fresh_te; puppet type "select me"; go "Search Menu Items" 1.4; eye rows 4; puppet type "select all"; sleep 0.4; eye rows 3; puppet key return; sleep 0.9; puppet key cmd+c; sleep 0.3; same "a menu item runs" "$(eye get)" "select me"
open -a Calculator; sleep 1.2; go "Switch Windows" 0.9; eye rows 6; puppet type "doc"; sleep 0.4; puppet key return; sleep 0.9; same "a window comes forward" "$(puppet front)" TextEdit
go "Search Files" 1; eye rows 6; puppet type "w1.txt"; sleep 1.5; eye rows 3; lclose
section "recents"
lclose; lopen; eye rows 12; shot root; lclose; restart; closewin; lopen; eye rows 12; lclose
section "questions that end the session, only opened"
for t in "Restart" "Shut Down" "Log Out" "Quit All Applications" "Quit All Except Front"; do go "$t" 1.2; eye rows 1; puppet windows Perch | head -2; shot "ask-${t// /-}"; puppet key esc; sleep 0.6; done
section "the rest: screen saver, displays, lock"
go "Start Screen Saver" 2.5; pgrep -fl ScreenSaverEngine; shot saver; puppet move 500 500; puppet key esc; sleep 1.5
go "Quit All Applications" 1.2; puppet axpress "Quit All" --exact | head -1; sleep 2.5; echo "  open: $(vis)"
go "Sleep Displays" 3; ioreg -n IODisplayWrangler -r 2>/dev/null | grep -i powerstate | head -2; pmset -g log | grep -i "display is turned" | tail -2; puppet move 600 600; caffeinate -u -t 2; sleep 1; shot after-displays
crashes; alive && pass "still running" || fail "still running"; tail -15 "$OUT/perch-err.log"
go "Lock Screen" 3; shot locked; python3 -c 'import Quartz' 2>/dev/null; ioreg -n Root -d1 -a | grep -A1 CGSSessionScreenIsLocked
