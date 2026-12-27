# app: 0.19.0
# os: macos-26
# minutes: 42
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

section "R again"
B=$(pid); os -e 'open location "perch://spotify?a=1"' ; sleep 2; echo "link A: $B now $(pid)"; open 'perch://spotify?a=1&a=2'; sleep 3; echo "link B: $B now $(pid)"; crashes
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

C() { puppet clickon "$1" --exact ${2:+--role $2} >/dev/null || echo "no button $1"; sleep ${3:-0.9}; }
section "U the small windows of the buttons"
quit; echo '[{"id":"m1","kind":"music","size":"wide"},{"id":"d1","kind":"date","size":"compact"}]' > "$SUP/notch.json"; start; closewin; textedit
for i in 1 2; do hoverpill; tab Timer; echo "before: $(puppet windows Perch | wc -l) windows"; C "Pomodoro settings" AXButton 0.6; shot pomo-$i-a; puppet windows Perch | head -5; sleep 3; shot pomo-$i-b; away; sleep 3; isopen && echo "panel still open 4 s after leaving" || echo "panel closed after leaving"; panel pomo-$i-left; puppet click 330 760; sleep 1.5; isopen && echo "and after a click beside it" ; puppet key esc; sleep 1; away; done

section "K music"
python3 - <<'PY'
import math, struct, wave
for n, f in ((1, 220), (2, 330), (3, 440)):
    r = 22050; one = b"".join(struct.pack("<h", int(6000 * math.sin(2 * math.pi * f * i / r))) for i in range(r)); w = wave.open("/tmp/s%d.wav" % n, "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(r); w.writeframes(one * 420); w.close()
PY
for i in 1 2 3; do afconvert -f m4af -d aac /tmp/s$i.wav /tmp/s$i.m4a; done; nt image /tmp/cover.png 600 600 1 - -
guard 60 osascript -e 'tell application "Music" to activate'; sleep 7; AXAPP=Music puppet clickon "Start Listening" --role AXButton; sleep 3; AXAPP=Music puppet clickon "Not Now" --role AXButton; sleep 2; shot music-ready
i=0; for name in "Branch Song" "Second Song" "A Third Song With A Really Long Title That Does Not Fit On Any Card At All"; do i=$((i+1)); os -e 'tell application "Music"' -e "set t to add POSIX file \"/tmp/s$i.m4a\"" -e 'delay 1' -e "set name of t to \"$name\"" -e 'set artist of t to "The Test Birds"' -e 'set album of t to "Branches"' -e 'end tell'; done
os -e 'tell application "Music" to get name of every track of library playlist 1'
for i in 1 2 3; do os -e "tell application \"Music\" to set data of artwork 1 of track $i of library playlist 1 to (read (POSIX file \"/tmp/cover.png\") as picture)"; done
os -e 'tell application "Music" to set song repeat to all'; os -e 'tell application "Music" to play library playlist 1'; sleep 2
M() { os -e 'tell application "Music" to get {name of current track, player state as string, player position, sound volume}'; }
M; back; away; panel music-pill; hoverpill; tab Widgets; sleep 1; panel music-widget
C "Next Track" AXButton 1.8; M; panel music-next; C "Next Track" AXButton 1.8; M; panel music-long; C "Previous Track" AXButton 1.8; M; C "Previous Track" AXButton 1.8; M
for how in playing paused; do hoverpill; tab Widgets; C Volume AXButton 0.6; shot volume-$how-a; puppet windows Perch | head -5; sleep 3; shot volume-$how-b; away; sleep 3; isopen && echo "$how: panel still open 4 s after leaving" || echo "$how: panel closed after leaving"; panel volume-$how-left; puppet click 330 760; sleep 1; puppet key esc; sleep 1; away; [ $how = playing ] && { os -e 'tell application "Music" to pause'; sleep 3; }; done; os -e 'tell application "Music" to play'; sleep 2
for s in fullArt artSide light vinyl sleeve glow; do quit; python3 - "$SUP/notch.json" $s <<'PY'
import json, sys
t = json.load(open(sys.argv[1])); [x.update(label=sys.argv[2]) for x in t if x["kind"] == "music"]; json.dump(t, open(sys.argv[1], "w"))
PY
start >/dev/null; closewin; back; sleep 1; hoverpill; tab Widgets; sleep 1; panel card-$s; C "Show Lyrics" AXButton 2.5; panel card-$s-lyrics; away; done

section "L players"
hoverpill; tab Widgets; puppet rclick 760 80; sleep 0.8; nt menu "Float on"; sleep 1.5; away; shot floating; puppet windows Perch | head -4; puppet drag 1776 120 1400 500 0.8; sleep 0.8; shot floating-moved
quit; start; closewin; back; sleep 2; puppet windows Perch | head -4; shot floating-restarted; puppet move 1400 520; sleep 0.6; C "Close the floating player" AXButton; puppet windows Perch | head -3
hoverpill; tab Widgets; C "Full-Screen Player" AXButton 2; shot full; puppet windows Perch | head -3; M; puppet key space; sleep 1.4; M; shot full-paused; puppet key space; sleep 1.4; M; puppet key right; sleep 1.8; M; puppet key left; sleep 1.8; M
C "Show Lyrics" AXButton 4; shot full-lyrics; C "Hide Lyrics" AXButton; C "This week's listening"; shot full-stats; C "This week's listening"; C Style "" 0.6; shot full-style-menu; puppet key esc; sleep 0.8; echo "after Escape in the menu:"; puppet windows Perch | head -2
C "Sleep timer" AXButton 0.6; shot full-sleep; puppet key esc; sleep 0.6; C "Sound output" AXButton 0.6; shot full-output; puppet key esc; sleep 0.6; puppet windows Perch | head -2
puppet key esc; sleep 1; shot full-closed; echo "front $(puppet front)"; puppet windows Perch | head -3
for s in fullArt particles glow; do quit; defaults write $D music.playerStyle $s; start >/dev/null; closewin; back; sleep 1; hoverpill; tab Widgets; C "Full-Screen Player" AXButton 2; shot full-$s; puppet key esc; sleep 0.8; puppet windows Perch | head -2; done

section "T colours of the song"
quit; os -e 'tell application "Music" to pause'; defaults write $D music.songTheme -bool true; start; closewin; back; shot theme-before; os -e 'tell application "Music" to play'; sleep 5; shot theme-playing
os -e 'tell application "Music" to quit'; sleep 8; shot theme-after-quit; panel gone-pill; hoverpill; tab Widgets; panel gone-widget; away; sleep 5; shot theme-after-quit-2
crashes; tail -5 "$OUT/perch-err.log"; echo "FAILS $FAILS"
