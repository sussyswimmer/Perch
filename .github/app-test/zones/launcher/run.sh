# app: 0.19.0
# os: macos-26
# minutes: 38
source .github/app-test/zones/launcher/helpers.sh
for k in launcher.enabled launcher.guideShown snippets.enabled shortcuts.enabled clips.enabled; do defaults write $D $k -bool true; done
SN="$SUP/snippets.json"; NO="$SUP/notes.json"; SC="$SUP/shortcuts.json"
fresh() { pkill -9 TextEdit; sleep 0.4; rm -rf ~/Library/Saved\ Application\ State/com.apple.TextEdit.savedState; te "$1"; }
slow() { python3 - "$1" <<'PY'
import subprocess,sys,time
for c in sys.argv[1]:
    subprocess.run(["bin/puppet","type",c]); time.sleep(.06)
PY
}
section "searches"
mkdir -p ~/Documents/zone; for f in "Quarterly Report zone.txt" "Café menu zone.txt" "Résumé zone.txt" "отчёт zone.txt" "報告書 zone.txt"; do echo a > ~/Documents/zone/"$f"; done; sudo mdutil -i on / >/dev/null; mdimport ~/Documents/zone
start; closewin
for t in saf Safri safair saffari tex te "text edit" "sys set" settings "system prefs" calc calculater "act mon" "disk util" термина term notes "find my" finder chrome wifi bluetooth displays keyboard "dark mode" volume wallpaper battery awake clipboard; do q "$t" 0.35 5; done
for t in "Café menu" "cafe menu" resume résumé отчёт отчет 報告書; do q "$t" 1.6 4; done
for t in "12*8.5" "15% of 230" "2+" "7" "1/0" "sqrt(2)" "0.1+0.2" "1,234.5*2" "12 x 8" "10 ÷ 4" "5 km to mi" "100 f to c" "3 cups in ml" "6'2\" in cm" "45 usd to eur" "\$20 in £" "100 yen in usd" "time in tokyo" "tokyo time" "time in new delhi" "time in são paulo" "time in sao paulo" "time in california" "time in dubai" "time in nyc" "time in brazil" "9am pst to cet" "5pm london in sf" "17:30 tokyo to nyc" "3 pm new york in london" "5pm in tokyo" "days until dec 25" "days until jan 1" "days until 1 march" "until friday" "in 10 days" "monday in 3 weeks" "10 days ago" "next friday" "dec 25" "2027-07-04" "define serendipity" "timer 10" "timer 90s" "5 min timer" "timer 3h" "port 3000"; do q "$t" 0.6 2; done
for t in "12*8.5" "0.1+0.2" "safari" "emoji" "quarterly report from last year" "12*8.5"; do lag "$t"; done; cpu
section "snippets made in Settings"
quit; start; pane Launcher; puppet clickon "Add a Snippet" --role AXButton; sleep 0.7
puppet find "Trigger" --role AXTextField; puppet clickon "Trigger" --role AXTextField; puppet type ";em"; puppet key tab; puppet type "me@example.com"; sleep 0.8; shot snippet-made; cat "$SN"; ls -l "$SN"
puppet clickon "Add a Snippet" --role AXButton; sleep 0.6; puppet clickon "Trigger" --role AXTextField --n 1; puppet type ";emx"; puppet key tab; puppet type "never"; sleep 0.8; shot snippet-warning; puppet find "expands first"
closewin; sleep 4.5
fresh "start "; slow "hi ;em"; sleep 0.8; echo "text: $(tt)"; same "a snippet made in Settings expands" "$(tt)" "start hi me@example.com"
pane Launcher; puppet clickon "Remove ;emx" --role AXButton; sleep 0.6; grep -c trigger "$SN"; closewin
section "snippets from a file"
quit; python3 - "$SN" <<'PY'
import json,sys
s=[(";em","me@example.com"),(";date","{date} | {time} | {day}"),(";cl","[{clipboard}]"),(";ml","line one\nline two {clipboard}\n"),(";lng","0123456789"*21),
(";uni","日本 👍🏽 é ﬁ"),(";a","short"),(";ab","longer"),("x;b","inner"),("ax;b","outer"),(";id","{uuid}"),(";brace","{unknown} {date}")]
json.dump([{"id":str(i),"trigger":t,"text":x} for i,(t,x) in enumerate(s)],open(sys.argv[1],"w"))
PY
start; closewin; sleep 1
one() { fresh ""; slow "$1"; sleep "${2:-0.9}"; echo "  $1 -> $(tt | python3 -c 'import sys;print(repr(sys.stdin.read()[:260]))')"; }
eye say "COPIED one"
one ";em"; one ";date"; date "+  now: %b %-d, %Y | %-I:%M %p | %A"; one ";cl"; one ";uni"; one ";lng"; one ";ab"; one "ax;b"; one ";id"; one ";brace"; one "word;em"
eye say "COPIED two"; one ";cl"; one ";ml" 1.2; echo "  clipboard after: $(eye get)"; eye types
one ";cl"; eye said
q "Make Copied Text Uppercase" 0.4 1; puppet key return; sleep 0.8; eye said; echo "  clipboard: $(eye get)"
eye say "COPIED three"; one ";cl"; q "Make Copied Text Uppercase" 0.4 1; puppet key return; sleep 0.8; echo "  clipboard: $(eye get)"
section "undo after an expansion"
fresh "base "; slow "abc ;em"; sleep 0.8; for i in 1 2 3; do echo "  $i: $(tt)"; puppet key cmd+z; sleep 0.4; done; echo "  end: $(tt)"
fresh "base "; slow "abc ;ml"; sleep 1.3; for i in 1 2 3; do echo "  $i: $(tt | tr '\n' '/')"; puppet key cmd+z; sleep 0.4; done; echo "  end: $(tt)"
section "typing on right after a trigger"
fresh ""; puppet type "one ;em two ;em three"; sleep 1.2; echo "  24 ms a key: $(tt)"
fresh ""; slow "one ;ml two"; sleep 1.2; echo "  80 ms a key, pasted: $(tt | tr '\n' '/')"
section "a field that hides what is typed"
osascript -e 'text returned of (display dialog "word" default answer "" with hidden answer)' > "$W/hidden.txt" 2>&1 & sleep 1.8; slow ";em"; sleep 0.6; shot hidden-field; puppet key return; sleep 1; echo "  hidden field got: $(cat "$W/hidden.txt")"
osascript -e 'text returned of (display dialog "word" default answer "")' > "$W/open.txt" 2>&1 & sleep 1.8; slow ";em"; sleep 0.6; puppet key return; sleep 1; echo "  open field got: $(cat "$W/open.txt")"
section "snippets file damaged and empty"
quit; cp "$SN" "$W/good.json"; python3 - "$SN" <<'PY'
import sys; p=sys.argv[1]; s=open(p).read(); open(p,"w").write(s[:-3])
PY
echo "  before: $(wc -c < "$SN") bytes, $(grep -o trigger "$SN" | wc -l) triggers"
start; sleep 1; echo "  after start: $(wc -c < "$SN") bytes"; pane Launcher; puppet clickon "Add a Snippet" --role AXButton; sleep 0.8; shot snippets-damaged
echo "  after one Add a Snippet: $(wc -c < "$SN") bytes, $(grep -o trigger "$SN" | wc -l) triggers"; ls -la "$SUP"; head -c 300 "$SN"; closewin
quit; : > "$SN"; start; closewin; alive && pass "starts with an empty snippets file" || fail "starts with an empty snippets file"
section "notes"
quit; cp "$W/good.json" "$SN"; rm -f "$NO"; start; closewin
go "Create Note" 1; puppet windows Perch | head -4; puppet type $'First note zzalpha\nsecond line é 日本'; sleep 1.2; shot note; cat "$NO"; ls -l "$NO"
puppet key cmd+w; sleep 0.5; puppet windows Perch | head -3; puppet type "x"; go "Floating Notes" 1; shot note-again; puppet find "zzalpha" | head -3
puppet key cmd+down; puppet type " LASTWORDS"; quit; echo "  quit at once: $(grep -c LASTWORDS "$NO")"; start; closewin; go "Floating Notes" 1; echo "  after the restart: $(puppet value Note --role AXTextArea | tr '\n' '/')"
puppet key cmd+down; puppet type " KEPTWORDS"; sleep 1.2; force; echo "  kill -9 after 1.2 s: $(grep -c KEPTWORDS "$NO")"; start; closewin
go "Floating Notes" 1; puppet key cmd+down; python3 - <<'PY' &
import subprocess,time
t=time.time(); i=0
while time.time()-t<7:
    subprocess.run(["bin/puppet","type"," w%d"%i]); i+=1; time.sleep(.15)
PY
sleep 6; T1=$(puppet value Note --role AXTextArea | tail -c 60); force; wait; echo "  typed without a pause for 6 s, then killed. On screen: $T1"; echo "  in the file: $(python3 -c 'import json,sys;print([n["text"][-60:] for n in json.load(open(sys.argv[1]))])' "$NO")"
section "notes: undo and delete"
rm -f "$NO"; start; closewin; go "Create Note" 1; puppet type "alpha one"; sleep 1; puppet key cmd+n; sleep 0.7; puppet type "beta two"; sleep 1
notes() { python3 -c 'import json,sys;print("  file:",[n["text"][:80] for n in json.load(open(sys.argv[1]))])' "$NO"; }; notes
q "Search Notes" 0.4 3; puppet key return; sleep 0.6; eye rows 6; puppet type "alpha"; sleep 0.4; eye rows 3; puppet key return; sleep 0.8; echo "  shows: $(puppet value Note --role AXTextArea)"
puppet key cmd+z; sleep 0.9; echo "  cmd+z once: $(puppet value Note --role AXTextArea)"; notes; puppet key cmd+z; sleep 0.9; echo "  cmd+z twice: $(puppet value Note --role AXTextArea)"; notes; shot notes-undo
puppet axpress "Delete This Note"; sleep 0.8; echo "  after delete, asked nothing? $(puppet windows Perch | grep -c 'layer 8')"; notes; puppet key cmd+z; sleep 0.8; notes; shot notes-deleted
python3 -c 'print("k"*250000+"THEEND",end="")' > "$W/big.txt"; eye put "$W/big.txt"; puppet key cmd+n; sleep 0.6; puppet key cmd+v; sleep 3; puppet axpress "New Note" | head -1; sleep 1; python3 -c 'import json,sys;print("  lengths:",[(len(n["text"]),n["text"][-6:]) for n in json.load(open(sys.argv[1]))])' "$NO"
section "notes file damaged and empty"
quit; echo '[{"id":"1","text":"precious' > "$NO"; start; closewin; sleep 1; ls "$SUP" | grep -i note; quit; : > "$NO"; start; closewin; ls -l "$SUP" | grep -i note; go "Floating Notes" 1; puppet type "after damage"; sleep 1; cat "$NO"; crashes
section "shortcuts"
quit; mkdir -p "$W/fold"; python3 - "$SC" "$W" <<'PY'
import json,sys
W=sys.argv[2]; m=4096+2048
b=[(18,"app","/System/Applications/TextEdit.app"),(19,"file",W+"/fold"),(20,"script","echo ran >> %s/ran.txt; echo \"$PATH\" > %s/path.txt; pwd > %s/pwd.txt"%(W,W,W)),(21,"feature","daylight.settings"),(23,"command","dark"),(22,"snippet",";em"),(26,"url","http://127.0.0.1:8124/from-key?a=b c"),(28,"app","/Applications/Gone.app"),(25,"script","exit 3"),(29,"script","sleep 6")]
json.dump([{"id":"k%d"%i,"combo":{"code":c,"mods":m},"action":{"kind":k,"value":v}} for i,(c,k,v) in enumerate(b)],open(sys.argv[1],"w"))
PY
python3 -u -m http.server 8124 --directory "$W/fold" > "$W/web.txt" 2>&1 &
pkill -9 TextEdit; start; closewin
puppet key ctrl+opt+1; sleep 2; pgrep -x TextEdit >/dev/null && pass "a key opens an app" || fail "a key opens an app"
puppet key ctrl+opt+2; sleep 1.5; osascript -e 'tell application "Finder" to get name of front window' | grep -q fold && pass "a key opens a folder" || fail "a key opens a folder"
puppet key ctrl+opt+3; sleep 1; [ "$(cat "$W/ran.txt" 2>/dev/null)" = ran ] && pass "a key runs a script" || fail "a key runs a script"; echo "  PATH $(cat "$W/path.txt") in $(cat "$W/pwd.txt"); login shell: $(zsh -lc 'echo $PATH')"
puppet key ctrl+opt+4; sleep 1.2; shot key-feature; puppet windows Perch | grep Settings; closewin
A=$(defaults read -g AppleInterfaceStyle 2>/dev/null); puppet key ctrl+opt+5; sleep 1.5; B=$(defaults read -g AppleInterfaceStyle 2>/dev/null); [ "$A" != "$B" ] && pass "a key runs a command" || fail "a key runs a command"; puppet key ctrl+opt+5; sleep 1
fresh ""; puppet key ctrl+opt+6; sleep 1; same "a key pastes a snippet" "$(tt)" "me@example.com"
puppet key ctrl+opt+8; sleep 0.7; eye said; puppet key ctrl+opt+9; sleep 1; eye said; puppet key ctrl+opt+0; sleep 0.5; puppet key ctrl+opt+0; sleep 0.6; eye said
puppet key ctrl+opt+7; sleep 5; cat "$W/web.txt"; pkill -x Safari
section "shortcuts pane: record, in use, delete, closed while recording"
pane Shortcuts; sleep 0.5; shot shortcuts-pane; puppet find "Shortcut ⌃⌥1"
rec() { puppet clickon "Shortcut ⌃⌥1" --role AXButton >/dev/null; sleep 0.4; puppet key "$1"; sleep 1.2; echo "  recorded $1:"; python3 -c 'import json,sys;print("   ",[(b.get("combo"),b["action"]["value"][-14:]) for b in json.load(open(sys.argv[1]))][:2])' "$SC"; }
rec alt+space; eye shown && fail "the launcher stays closed while keys are recorded" || pass "the launcher stays closed while keys are recorded"; shot recorded-launcher-key; puppet find "already uses"; puppet key esc; cp "$SC" "$OUT/shortcuts-after.json"
puppet clickon "Shortcut ⌥Space" --role AXButton >/dev/null; sleep 0.4; puppet key cmd+space; sleep 1; shot recorded-spotlight; puppet find "macOS uses"; puppet key esc; sleep 0.3
puppet clickon "Shortcut ⌘Space" --role AXButton >/dev/null; sleep 0.4; puppet key cmd+c; sleep 1.5; shot recorded-copy; puppet find "In most apps" | head -2
puppet clickon "Shortcut ⌘C" --role AXButton >/dev/null; sleep 0.4; puppet key ctrl+opt+3; sleep 1; echo "  ran while recording? $(wc -l < "$W/ran.txt") lines"; puppet find "already uses"; puppet find "The same keys"; shot recorded-twin
echo "one starts, then another"; puppet clickon "Shortcut ⌃⌥2" --role AXButton >/dev/null; sleep 0.4; puppet clickon "Shortcut ⌃⌥4" --role AXButton >/dev/null; sleep 0.4; shot two-recorders; puppet count "Type the keys"; puppet key ctrl+opt+l; sleep 0.8; shot two-recorders-after; echo "  still recording: $(puppet count 'Type the keys')"; puppet key cmd+w; sleep 0.8; echo "  Settings open after cmd+w? $(puppet windows Perch | grep -c 'Perch Settings')"; python3 -c 'import json,sys;print("   ",[(b.get("combo"),b["action"]["value"][-14:]) for b in json.load(open(sys.argv[1]))][:5])' "$SC"; shot two-recorders-end
puppet key esc; pane Shortcuts; echo "closed while recording"; puppet clickon "Shortcut ⌃⌥5" --role AXButton >/dev/null; sleep 0.4; W1=$(puppet windows Perch | grep 'Perch Settings' | grep -o '\[[0-9,]* ' | tr -d '[ '); X=${W1%,*}; Y=${W1#*,}; puppet click $((X+22)) $((Y+26)); sleep 1; echo "  Settings open: $(puppet windows Perch | grep -c 'Perch Settings')"
lclose; puppet key alt+space; sleep 0.8; eye shown && pass "keys work after Settings was closed while recording" || fail "keys work after Settings was closed while recording"; lclose; sleep 5; puppet key alt+space; sleep 0.8; eye shown && pass "and five seconds later" || fail "and five seconds later"; lclose; L0=$(wc -l < "$W/ran.txt"); puppet key ctrl+opt+3; sleep 1; echo "  script key: $L0 -> $(wc -l < "$W/ran.txt")"; shot after-closing
pane Shortcuts; puppet key esc; sleep 0.3; echo "another app in front while recording"; puppet clickon "Shortcut ⌃⌥6" --role AXButton >/dev/null; sleep 0.4; open -a TextEdit; sleep 1; L0=$(wc -l < "$W/ran.txt"); puppet key ctrl+opt+3; sleep 1; echo "  script key: $L0 -> $(wc -l < "$W/ran.txt")"; puppet key alt+space; sleep 0.7; eye shown && echo "  launcher opens" || echo "  launcher stays shut"; lclose
pane Shortcuts; puppet key esc; sleep 0.4; puppet axpress "Remove the shortcut Script: echo ran" | head -1; sleep 0.8; closewin; L0=$(wc -l < "$W/ran.txt"); puppet key ctrl+opt+3; sleep 1; echo "  after deleting it: $L0 -> $(wc -l < "$W/ran.txt")"; crashes
section "shortcuts file damaged"
quit; python3 - "$SC" <<'PY'
import sys; p=sys.argv[1]; s=open(p).read(); open(p,"w").write(s[:-4])
PY
echo "  before: $(grep -o '"kind"' "$SC" | wc -l) shortcuts"; start; pane Shortcuts; shot shortcuts-damaged; puppet clickon "Add a Shortcut" --role AXButton; sleep 0.8; echo "  after Add a Shortcut: $(grep -o '"kind"' "$SC" | wc -l) shortcuts"; ls "$SUP"; closewin
section "a hot key for a row"
rm -f "$SC"; restart; closewin; q "textedit" 0.4 1; puppet key cmd+k; sleep 0.4; puppet type "record"; sleep 0.3; puppet key return; sleep 0.4; shot row-record; puppet key cmd+c; sleep 0.7; eye rows 3; shot row-recorded; lclose
fresh "copy me"; eye say "old"; puppet key cmd+a cmd+c; sleep 0.8; echo "  cmd+c in TextEdit then gives: $(eye get)"; defaults read $D launcher.hotkeys | head -3; pane Launcher; puppet find "Shortcut ⌘C"; puppet find "In most apps" | head -2; closewin
crashes; cpu
section "AI answers without a key, with a made-up one"
quit; defaults delete $D launcher.hotkeys; start; closewin; q "?what is two and two" 0.4 3; puppet key return; sleep 0.8; shot ai-nokey; eye rows 12; puppet key esc; sleep 0.3; eye rows 2; lclose
pane Launcher; puppet clickon "Claude API key"; puppet type "sk-ant-made-up-0000"; sleep 0.3; shot ai-key-typed; puppet axpress "Save" --exact | head -1; sleep 1; shot ai-key-saved; closewin
security find-generic-password -s dev.perch.Perch.ai -a claude 2>&1 | grep -E "svce|acct|labl|keychain:"
defaults export $D - | grep -c "made-up"; grep -rlF "sk-ant-made-up" "$SUP" ~/Library/Preferences ~/Library/Caches ~/Library/Logs 2>/dev/null | head; echo "  (files that hold the key are listed above)"
q "?what is two and two" 0.4 2; puppet key return; sleep 0.3; shot ai-waiting; sleep 5; shot ai-wrongkey; eye rows 12; lclose
q "?again" 0.4 1; puppet key return; sleep 0.15; puppet key esc; sleep 0.5; eye rows 3; lclose; alive && pass "Esc while it asks" || fail "Esc while it asks"
echo "127.0.0.1 api.anthropic.com" | sudo tee -a /etc/hosts >/dev/null; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder; sleep 1; q "?offline" 0.4 1; puppet key return; sleep 4; eye rows 8; shot ai-offline; lclose; sudo sed -i '' '/api.anthropic.com/d' /etc/hosts
q "Fix Spelling" 0.4 3; q "selected" 0.4 9; lclose
crashes; tail -20 "$OUT/perch-err.log"
section "opening after a rest"
fresh "x"; for i in 1 2 3; do q ":pizza" 0.4 1; puppet key return; sleep 3; puppet key alt+space; sleep 0.6; eye shown && pass "opens after a paste $i" || fail "opens after a paste $i"; lclose; done
sleep 125; puppet key alt+space; sleep 0.05; puppet type "calcu"; sleep 0.8; eye rows 2; echo "  document: $(tt)"; lclose
q ":pizza" 0.4 1; puppet key return; sleep 125; puppet key alt+space; sleep 0.45; eye shown && pass "opens two minutes after a paste" || fail "opens two minutes after a paste"; puppet type "calcu"; sleep 0.8; eye rows 2; echo "  document: $(tt)"; shot after-rest
# run 1798366030
