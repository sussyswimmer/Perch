# app: 0.19.0
# os: macos-26
# minutes: 42
source .github/app-test/zones/notch/common.sh
sudo systemsetup -settimezone America/New_York 2>/dev/null; date
start; closewin; puppet windows Perch; textedit

section "A shelf: a drag from Finder"
T=~/Test; rm -rf $T; mkdir -p $T "$T/A folder/inside"; echo deep > "$T/A folder/inside/deep.txt"; ln -s inside "$T/A folder/link"
nt image "$T/turned.jpg" 600 400 6 gps -; nt image "$T/plain photo.jpg" 600 400 1 gps -; nt image "$T/clear.png" 300 300 1 - clear; nt image "$T/it's a \"bird\" 🐦 é.png" 300 200 1 - -
nt image "$T/turned.heic" 600 400 8 gps -; nt image "$T/person turned.jpg" 800 600 6 gps person; nt image "$T/person.jpg" 600 800 1 - person
L=$(python3 -c "print('n'*246)"); nt image "$T/$L.png" 100 100 1 - -; echo "text" > "$T/notes.txt"
mkdir -p $T/one $T/two; echo "first" > $T/one/same.txt; echo "second" > $T/two/same.txt; cp "$T/turned.jpg" "$T/no ending"; cp /System/Library/CoreServices/DefaultDesktop.heic "$T/desk.heic" 2>/dev/null
nt info "$T"/*.jpg "$T"/*.png "$T"/*.heic
os -e 'tell application "Finder"' -e 'close every window' -e 'open (POSIX file "'$T'" as alias)' -e 'set bounds of window 1 to {200, 320, 1100, 900}' -e 'set current view of window 1 to list view' -e 'activate' -e 'end tell'; sleep 2; shot finder
read -r X Y < <(AXAPP=Finder puppet center "plain photo.jpg"); echo "file at $X $Y"
nt via $X $Y 960 16 1.0 1150 110; sleep 0.8; shot drag-in; defaults read $D shelf
away; read -r X Y < <(AXAPP=Finder puppet center "notes.txt"); nt via $X $Y 960 16 1.0 1150 110; sleep 0.8; panel shelf-two; defaults read $D shelf
echo "--- out again"
mkdir -p ~/Out; os -e 'tell application "Finder"' -e 'open (POSIX file "'$HOME'/Out" as alias)' -e 'set bounds of window 1 to {200, 320, 1100, 900}' -e 'activate' -e 'end tell'; sleep 1.5
hoverpill; tab Shelf; read -r X Y < <(puppet center "notes.txt" --role AXImage); echo "thumb at $X $Y"; nt via $X $Y 700 500 0.5 700 620; sleep 1.5; shot drag-out; ls -la ~/Out $T | head -30; defaults read $D shelf
away

section "B convert"
quit; rm -rf "$SUP/Shelf Output"
put() { quit; defaults write $D shelf -array "$@"; start >/dev/null; closewin; textedit >/dev/null; hoverpill; tab Shelf; }
O="$SUP/Shelf Output"
put "$T/turned.jpg" "$T/plain photo.jpg" "$T/clear.png" "$T/it's a \"bird\" 🐦 é.png" "$T/turned.heic" "$T/notes.txt" "$T/$L.png"
panel shelf-many; puppet ax Perch 7 | grep -i "image" | head -12
for f in PNG JPEG HEIC TIFF; do [ $f = PNG ] || put "$T/turned.jpg" "$T/plain photo.jpg" "$T/clear.png" "$T/it's a \"bird\" 🐦 é.png" "$T/turned.heic" "$T/notes.txt" "$T/$L.png"
puppet clickon "Convert" --role AXButton --exact >/dev/null; sleep 0.7; [ $f = PNG ] && shot convert-menu; nt menu "Convert to $f"; puppet move 1200 60; sleep 2.5; panel "converted-$f"; echo "--- $f"; ls "$O" | cut -c1-70; nt info "$O"/*; mkdir -p "$OUT/$f"; for q in "$O"/turned* "$O"/clear*; do cp "$q" "$OUT/$f/"; done; rm -rf "$O"; done
md5 -q "$T/turned.jpg"
put "$T/notes.txt"; puppet clickon "Convert" --role AXButton --exact > /dev/null; sleep 0.5; panel convert-text
put "$T/no ending"; puppet clickon "Convert" --role AXButton --exact > /dev/null; sleep 0.5; panel convert-noending; puppet key esc

section "C remove background"
rm -rf "$O"; put "$T/person.jpg" "$T/person turned.jpg"; puppet clickon "Remove BG" --role AXButton --exact >/dev/null; sleep 1; panel bg-busy; sleep 12; panel bg-done; ls -la "$O"; nt info "$O"/* "$T/person.jpg" "$T/person turned.jpg"; mkdir -p "$OUT/bg"; cp "$O"/*.png "$OUT/bg/"

section "D archive"
rm -rf "$O"; put "$T/A folder"; puppet clickon "Archive" --role AXButton --exact >/dev/null; sleep 2.5; panel zip-folder; ls "$O"; for z in "$O"/*.zip; do unzip -l "$z" | tail -12; done
rm -rf "$O"; put "$T/A folder" "$T/it's a \"bird\" 🐦 é.png" "$T/notes.txt" "$T/$L.png"; puppet clickon "Archive" --role AXButton --exact >/dev/null; sleep 2.5; panel zip-many; ls "$O"; mkdir -p /tmp/un; ditto -xk "$O"/*.zip /tmp/un && ls -R /tmp/un | cut -c1-80
rm -rf "$O"; put "$T/one/same.txt" "$T/two/same.txt"; puppet clickon "Archive" --role AXButton --exact >/dev/null; sleep 1.5; panel zip-same; ls "$O"; hoverpill; tab Shelf; puppet clickon "Archive" --role AXButton --exact >/dev/null; sleep 1; panel zip-same2; ls "$O" | wc -l
rm -rf "$O"; put "$T/notes.txt" "$T/gone.txt"; panel shelf-gone; puppet clickon "Archive" --role AXButton --exact >/dev/null; sleep 1.5; panel zip-gone; ls "$O"
ls $TMPDIR | grep perch
put "$T/clear.png" "$T/notes.txt"; puppet clickon "notes.txt" --role AXImage; sleep 0.4; panel shelf-picked; puppet clickon "Archive" --role AXButton --exact >/dev/null; sleep 1.5; ls "$O"
puppet rclickon "clear.png" --role AXImage; sleep 0.7; shot shelf-menu; nt menu "Remove from Shelf"; sleep 0.6; defaults read $D shelf
puppet clickon "Grab Text" --role AXButton --exact; sleep 1; shot grab; puppet key esc
away

section "E hooks"
mkdir -p ~/.claude; cp -p ~/.claude/settings.json /tmp/runner-settings.json 2>/dev/null
cat > ~/.claude/settings.json <<'J'
{
  "model": "opus",
  "zeta": 0.1,
  "big": 12345678901234567890,
  "permissions": { "allow": ["Bash(ls:*)"], "deny": [] },
  "hooks": {
    "Stop": [ { "matcher": "", "hooks": [ { "type": "command", "command": "afplay /tmp/done.aiff" } ] } ],
    "PreToolUse": [ { "matcher": "Bash", "hooks": [ { "type": "command", "command": "echo \"é/slash\"", "timeout": 5 } ] } ]
  },
  "alpha": "last"
}
J
chmod 600 ~/.claude/settings.json; cp -p ~/.claude/settings.json /tmp/before.json
settings Panel; for i in 1 2 3; do puppet scroll 1100 700 -900; sleep 0.2; done; shot pane-hooks; puppet axpress "Add the Hooks" --role AXButton; sleep 1; shot hooks-added
cat ~/.claude/settings.json; ls -la ~/.claude; perms "$SUP/claude-hook.sh"; cmp ~/.claude/settings.json.before-perch /tmp/before.json && pass "copy of the file as it was" || fail "copy differs"
H="$SUP/claude-hook.sh"; j() { printf '{"session_id":"%s","cwd":"%s","message":"%s","hook_event_name":"x"}' "$1" "$2" "$3"; }
j aaa-1 "/Users/me/My Project" "" | TERM_PROGRAM=Apple_Terminal "$H" working; j bbb-2 '/tmp/q\"uote' "Claude needs your permission to use Bash" | "$H" notify; j ccc-3 /tmp/three "" | "$H" done; j ../../evil /tmp/x "" | "$H" working; j ddd-4 '/tmp/tab\there' "" | "$H" working
ls -la "$SUP/Claude"; cat "$SUP/Claude"/*.json; closewin; textedit; away; panel hooks-pill; hoverpill; tab Now; panel hooks-now; away
j bbb-2 /tmp/x "Claude is waiting for your input" | "$H" notify; cat "$SUP/Claude/bbb-2.json"
settings Panel; puppet axpress "Remove the Hooks" --role AXButton; sleep 1; shot hooks-removed
python3 - <<'PY'
import json, os
h = os.path.expanduser("~/.claude/")
a, b, c = json.load(open("/tmp/before.json")), json.load(open(h + "settings.json")), json.load(open(h + "settings.json.before-perch"))
print("the same content after adding and removing:", a == b); print("before-perch is the file from before Perch:", a == c, "holds Perch's hooks:", "claude-hook" in json.dumps(c))
for k in a: print(k, a[k] == b.get(k), "" if a[k] == b.get(k) else (a[k], b.get(k)))
PY
ls -la ~/.claude; diff /tmp/before.json ~/.claude/settings.json | head -40
echo "--- through a link"; mkdir -p ~/dotfiles; mv ~/.claude/settings.json ~/dotfiles/claude.json; ln -s ~/dotfiles/claude.json ~/.claude/settings.json; closewin
settings Panel; puppet axpress "Add the Hooks" --role AXButton; sleep 1; ls -la ~/.claude ~/dotfiles; grep -c claude-hook ~/dotfiles/claude.json ~/.claude/settings.json
puppet axpress "Remove the Hooks" --role AXButton; sleep 0.8
echo "--- not valid"; rm ~/.claude/settings.json; echo '{ "a": 1, // note' > ~/.claude/settings.json; closewin; settings Panel; puppet axpress "Add the Hooks" --role AXButton; sleep 0.8; shot hooks-invalid; cat ~/.claude/settings.json
echo "--- none"; rm -rf ~/.claude; closewin; settings Panel; puppet axpress "Add the Hooks" --role AXButton; sleep 0.8; cat ~/.claude/settings.json; puppet axpress "Remove the Hooks" --role AXButton; sleep 0.8; ls -la ~/.claude; cat ~/.claude/settings.json
closewin; rm -rf "$SUP/Claude"/*

section "F brush, Escape, notices"
away; for t in 0.10 0.15 0.20 0.30 0.35; do for r in 1 2 3; do puppet move 500 60 4; puppet move 500 14 4; nt brush 500 1500 14 $t; sleep 0.45; isopen && { echo "OPENED at pace $t"; panel brush-$t-$r; } || echo "stayed shut"; puppet move 1500 500 4; sleep 0.6; done; done
away; back; hoverpill; isopen && echo "open by hover, front $(puppet front)"; puppet key esc; sleep 0.9; isopen && fail "Escape does not close it" || pass "Escape closes it"; panel escape-again
away; puppet click 960 14; sleep 0.8; puppet key esc; sleep 0.9; isopen && fail "Escape after a click on the pill" || pass "Escape after a click on the pill"; away
defaults write $D notch.noticeDownloads -bool true; quit; start; closewin; textedit; os -e 'tell application "Finder" to close every window'
: > ~/Downloads/browser.dmg; : > ~/Downloads/browser.dmg.part; sleep 0.8; panel notice-empty-file; sleep 4.5; head -c 900000 /dev/urandom > ~/Downloads/browser.dmg.part; mv ~/Downloads/browser.dmg.part ~/Downloads/browser.dmg; sleep 0.8; panel notice-when-done
sleep 4; head -c 900000 /dev/urandom > ~/Downloads/x.crdownload; sleep 0.8; panel notice-chrome-under-way; mv ~/Downloads/x.crdownload ~/Downloads/x.zip; sleep 0.8; panel notice-chrome-done; puppet move 960 40; sleep 0.5; puppet click 960 40; sleep 1; panel notice-click-again; echo "Finder windows $(os -e 'tell application "Finder" to count windows')"
away; quit; defaults write $D countdown.minutes -float 0.1; start; closewin; textedit; hoverpill; tab Timer; puppet clickon "Start timer" >/dev/null; away; sleep 4.6; for i in 1 2 3; do panel timer-end-$i; sleep 0.7; done; hoverpill; tab Timer; panel timer-after-end; away

section "G clipboard again"
hoverpill; tab Clipboard; puppet clickon "Keep Clipboard History"; sleep 1; away; back
for i in $(seq 1 25); do printf 'pbcopy %s.' $i | pbcopy; sleep 0.95; done; sleep 1.5
python3 - "$IDX" <<'PY'
import json, sys
t = [c.get("text") for c in json.load(open(sys.argv[1]))["clips"]]; print("25 copies with pbcopy, missing:", [i for i in range(1, 26) if f"pbcopy {i}." not in t])
PY
for i in 1 2 3; do nt text "timing $i" t; sleep 0.95; done
seq -f 'row number %g of the document' 1 20 > /tmp/rows.txt; os -e 'tell application "TextEdit" to close every window saving no'; open -e /tmp/rows.txt; sleep 2; back; puppet key cmd+up
for i in $(seq 1 20); do puppet key cmd+left shift+cmd+right cmd+c down; sleep 0.95; done; sleep 1.5
python3 - "$IDX" <<'PY'
import json, sys
t = [c.get("text") for c in json.load(open(sys.argv[1]))["clips"]]; print("20 copies in TextEdit, missing:", [i for i in range(1, 21) if f"row number {i} of the document" not in t])
PY
nt picture png 1000 800; sleep 4; clips 1; nt picture png 2000 1400; sleep 5; clips 1; nt picture tiff 1900 1500; sleep 5; clips 1; nt picture tiff 2100 1600; sleep 5; clips 1; nt picture png 2300 1800; sleep 5; clips 1
nt text 'rgb(255, 128, 0)'; sleep 1.2; nt files ~/Test/notes.txt "$HOME/Test/plain photo.jpg"; sleep 1.2; nt text "third card"; sleep 1.2; nt text "second card"; sleep 1.2; nt text "first card"; clips 6
hoverpill; tab Clipboard; read -r X Y < <(puppet center "second card" --role AXButton); echo "card at $X $Y"; puppet move $X $((Y+20)); sleep 0.4; panel card-buttons; puppet click $((X - 6 )) $((Y - 19)); sleep 0.5; panel starred
puppet clickon "Add Folder" --role AXButton >/dev/null; sleep 0.8; puppet type "Robotics"; puppet key return; sleep 0.8; hoverpill; tab Clipboard
puppet rclickon "third card" --role AXButton >/dev/null; sleep 0.8; shot card-menu; nt menu "Put in" hover; sleep 0.8; nt submenu "Robotics"; sleep 0.6; clips 6
hoverpill; tab Clipboard; puppet clickon "Robotics" --role AXButton >/dev/null; sleep 0.6; panel folder-open; puppet clickon "Recent" --role AXButton --exact >/dev/null; sleep 0.5
read -r X Y < <(puppet center "first card" --role AXButton); puppet move $X $((Y+20)); sleep 0.4; puppet click $((X + 62)) $((Y - 19)); sleep 0.6; panel first-binned; away; clips 6
hoverpill; tab Clipboard; puppet clickon "third card" --role AXButton >/dev/null; sleep 0.5; echo "pasteboard: $(pbpaste)"; away; back; nt text "just before the kill"; sleep 1.4; force; start; closewin; back; clips 4
nt text "right before quitting"; sleep 0.8; quit; clips 2; start; closewin; back
hoverpill; tab Clipboard; puppet clickon "Clear all" --role AXButton >/dev/null; sleep 1.2; panel cleared; clips 6; ls "$SUP/Clips"; away

section "H a damaged history"
back; for i in 1 2 3 4 5; do nt text "worth keeping $i"; sleep 1; done; nt picture png 300 200; sleep 2.5; clips 9; quit; cp "$IDX" /tmp/good.json
python3 -I - "$IDX" <<'PY'
import sys
b = open(sys.argv[1], "rb").read(); open(sys.argv[1], "wb").write(b[:-40])
PY
start; closewin; textedit; hoverpill; tab Clipboard; panel damaged; away; back; nt text "first after the damage"; sleep 1; clips 9; ls -la "$SUP/Clips"; find "$SUP" -newer /tmp/good.json -type f | sed "s|$HOME|~|"
hoverpill; tab Clipboard; puppet clickon "Clear all" --role AXButton >/dev/null; sleep 1.2; clips; ls "$SUP/Clips"; away
ls -la "$TMPDIR" | grep -i perch | head; crashes; tail -5 "$OUT/perch-err.log"; echo "FAILS $FAILS"
