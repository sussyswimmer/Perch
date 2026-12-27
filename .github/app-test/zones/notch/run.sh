# app: 0.19.0
# os: macos-26
# minutes: 40
source .github/app-test/zones/notch/common.sh
sudo systemsetup -settimezone America/New_York 2>/dev/null; date
start; closewin; textedit

section "P convert and archive, all kinds of names"
T=~/Test; rm -rf $T; mkdir -p $T/one $T/two "$T/A folder/inside"; echo deep > "$T/A folder/inside/deep.txt"; echo first > $T/one/same.txt; echo second > $T/two/same.txt; echo text > $T/notes.txt
nt image "$T/turned.jpg" 600 400 6 gps -; nt image "$T/clear.png" 300 300 1 - clear; nt image "$T/it's a \"bird\" 🐦 é.png" 300 200 1 gps -; nt image "$T/turned.heic" 600 400 8 gps -; nt image "$T/turned.tiff" 600 400 3 gps -
L=$(python3 -c "print('n'*220)"); cp $T/clear.png "$T/$L.png"; M=$(python3 -c "print('m'*250)"); cp $T/clear.png "$T/$M.png"; ls $T | cut -c1-40
O="$SUP/Shelf Output"
put() { quit; python3 - "$@" <<'PY'
import plistlib, subprocess, sys
d = plistlib.loads(subprocess.run(["defaults", "export", "dev.perch.Perch", "-"], capture_output=True).stdout); d["shelf"] = sys.argv[1:]
subprocess.run(["defaults", "import", "dev.perch.Perch", "-"], input=plistlib.dumps(d))
PY
start >/dev/null; closewin; textedit >/dev/null; hoverpill; tab Shelf; }
press() { puppet clickon "$1" --role AXButton --exact >/dev/null || echo "no button $1"; }
for f in PNG JPEG HEIC TIFF; do rm -rf "$O"; put "$T/turned.jpg" "$T/clear.png" "$T/it's a \"bird\" 🐦 é.png" "$T/turned.heic" "$T/turned.tiff" "$T/$L.png" "$T/$M.png"; press Convert; sleep 0.7; nt menu "Convert to $f"; puppet move 1200 60; sleep 1.8; panel "all-$f"; echo "--- $f"; ls "$O" | cut -c1-50; nt info "$O"/*; mkdir -p "$OUT/made"; cp "$O"/turned* "$O"/clear* "$OUT/made/"; done
rm -rf "$O"; put "$T/turned.jpg"; for i in 1 2; do hoverpill; tab Shelf; press Convert; sleep 0.7; nt menu "Convert to PNG" >/dev/null; sleep 1.5; done; ls "$O"
rm -rf "$O"; put "$T/A folder" "$T/it's a \"bird\" 🐦 é.png" "$T/notes.txt" "$T/$L.png"; press Archive; sleep 2; panel zip-many; ls "$O"; rm -rf /tmp/un; mkdir /tmp/un; ditto -xk "$O"/*.zip /tmp/un; (cd /tmp/un; find . | cut -c1-60)
rm -rf "$O"; put "$T/one/same.txt" "$T/two/same.txt"; press Archive; sleep 1.5; panel zip-same-again; ls "$O" | wc -l; away

section "Q to and fro over the pill"
for i in 1 2 3 4 5; do puppet move 500 60 4; puppet move 500 14 4; nt brush 500 1300 14 0.25; nt brush 1300 500 14 0.25; nt brush 500 1300 14 0.25; puppet move 1500 14 3; sleep 0.6; isopen && { echo "OPENED"; panel fro-$i; } || echo "stayed shut"; puppet move 1500 600 4; sleep 0.8; done
for i in 1 2 3 4; do puppet move 600 14; puppet move 1320 14 14; sleep 0.5; isopen && echo "as in run 1: opened" || echo "as in run 1: shut"; done; away

section "R again: link, long text, damage"
B=$(pid); os -e 'open location "perch://spotify?a=1"' ; sleep 2; echo "one link: $B now $(pid)"; open 'perch://spotify?a=1&a=2'; sleep 3; echo "two of one name: $B now $(pid)"; crashes
start; closewin; python3 -c "print('\n'.join('line %06d of a long document' % i for i in range(3000)))" > /tmp/long-doc.txt; wc -m /tmp/long-doc.txt
os -e 'tell application "TextEdit" to close every window saving no'; open -e /tmp/long-doc.txt; sleep 2.5; back
hoverpill; tab Clipboard; puppet clickon "Keep Clipboard History" --role AXButton; sleep 1; away; back; puppet key cmd+a cmd+c; sleep 2; nt length; clips 2; nt text "something else"; sleep 1.5
hoverpill; tab Clipboard; puppet clickon "line 000000" --role AXButton > /dev/null; sleep 0.6; panel long-copied; away; nt length; pbpaste | tail -1; echo; puppet windows Perch | head -4
for i in 1 2 3; do nt text "keep me $i"; sleep 1.1; done; quit
python3 - "$IDX" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["clips"][1]["pinned"] = True; d["clips"][2]["kind"] = "video"; json.dump(d, open(sys.argv[1], "w")); print("before:", len(d["clips"]), "clips, one starred, one of a kind this version does not know")
PY
start; closewin; back; nt text "a copy after that"; sleep 1.5; clips 5; ls "$SUP/Clips"

section "S hooks again"
mkdir -p ~/.claude ~/dotfiles; echo '{ "model": "opus", "env": { "NAME": "value" } }' > ~/dotfiles/claude.json; chmod 600 ~/dotfiles/claude.json; rm -f ~/.claude/settings.json; ln -s ~/dotfiles/claude.json ~/.claude/settings.json; ls -la ~/.claude
settings Panel; puppet axpress "Add the Hooks" --role AXButton; sleep 1; ls -la ~/.claude; cat ~/dotfiles/claude.json
H="$SUP/claude-hook.sh"; printf '{"session_id":"s-1","cwd":"/tmp/project"}' | "$H" working; sleep 1.2; panel mark-working
puppet axpress "Remove the Hooks" --role AXButton; sleep 1; closewin; away; sleep 8; panel mark-after-removing; hoverpill; tab Now; panel now-after-removing; away; ls -la ~/.claude; ls "$SUP/Claude"
quit; start; closewin; back; panel mark-after-restart; rm -f "$SUP/Claude"/*

section "T colours of the song"
say -o /tmp/song.aiff "This is a made up song about a bird on a branch. It goes on for a little while, so that there is time to press the buttons. The bird sat on the branch and sang."; afconvert -f m4af -d aac /tmp/song.aiff /tmp/song.m4a; python3 - <<'PY'
import struct, zlib
w = h = 400; row = b"\0" + bytes((250, 200, 40)) * w; raw = row * h
def c(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
open("/tmp/cover.png", "wb").write(b"\x89PNG\r\n\x1a\n" + c(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + c(b"IDAT", zlib.compress(raw)) + c(b"IEND", b""))
PY
quit; defaults write $D music.songTheme -bool true; start; closewin; back; shot theme-before
guard 60 osascript -e 'tell application "Music" to activate'; sleep 7; AXAPP=Music puppet clickon "Start Listening" --role AXButton; sleep 3
os -e 'tell application "Music"' -e 'set t to add POSIX file "/tmp/song.m4a"' -e 'delay 1' -e 'set name of t to "Branch Song"' -e 'set artist of t to "The Test Birds"' -e 'end tell'
os -e 'tell application "Music" to set data of artwork 1 of track 1 of library playlist 1 to (read (POSIX file "/tmp/cover.png") as picture)'; os -e 'tell application "Music" to play track 1 of library playlist 1'
sleep 5; back; shot theme-playing; os -e 'tell application "Music" to quit'; sleep 8; shot theme-after-quit; hoverpill; tab Widgets; panel theme-panel; away; sleep 5; shot theme-after-quit-2
crashes; tail -5 "$OUT/perch-err.log"; echo "FAILS $FAILS"
