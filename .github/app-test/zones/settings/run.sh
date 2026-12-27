# app: 0.19.0
# os: macos-26
# minutes: 40
Z=.github/app-test/zones/settings
export OUT
swiftc -O $Z/walk.swift -o bin/walk 2>&1 | grep -A4 error:
walk() { guard "${LIMIT:-600}" bin/walk "$@"; }
dockstate() { for k in autohide autohide-delay orientation; do echo "  Dock $k: $(defaults read com.apple.dock $k 2>&1 | tail -1 | cut -c1-70)"; done; echo "  Perch: $(defaults read $D 2>/dev/null | tr -d '\n' | tr -s ' ' | cut -c1-1500)"; }
wins() { puppet windows Perch | sed 's/^/  /'; }
section "a new Mac: the film"
dockstate
open -a /Applications/Perch.app --stdout "$OUT/perch-out.log" --stderr "$OUT/perch-err.log"
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do sleep 0.8; shot film-$i; done
wins
for i in $(seq 1 30); do puppet windows Perch | grep -q Welcome && break; sleep 1; done; echo "steps after $i more seconds"
section "the first steps"
sleep 1; shot step1; puppet ax $D 12 | grep -v AXMenu | head -80
puppet clickon "Deep Work" --role AXButton; sleep 1; shot step1-deep
puppet clickon Continue --role AXButton; sleep 1.5; shot step2
echo "tiles after the choice: $(python3 -c "import json;d=json.load(open('$SUP/layout.json'));print(str(d)[:600])" 2>&1)"
puppet clickon Back --role AXButton; sleep 1.2; shot step1-back
puppet clickon "As it is" --role AXButton; sleep 0.8; puppet clickon Continue --role AXButton; sleep 1.2; shot step2-asitis
puppet clickon "Hide it until" --role AXButton; sleep 1; echo "autohide now: $(defaults read $D autohide 2>&1 | tail -1)"; shot step2-hide
puppet clickon "Always show" --role AXButton; sleep 1; echo "autohide now: $(defaults read $D autohide 2>&1 | tail -1)"
puppet key return; sleep 1.2; shot step3-by-return
puppet clickon "Open Settings" --role AXButton; sleep 1.8; shot after-open-settings; wins
dockstate
section "after a restart"
restart; sleep 1; wins; shot second-launch; dockstate
section "closed in the middle"
wipe; killall Dock 2>/dev/null; sleep 1; dockstate
open -a /Applications/Perch.app --stdout "$OUT/perch-out2.log" --stderr "$OUT/perch-err2.log"; sleep 3
for i in $(seq 1 40); do puppet windows Perch | grep -q Welcome && break; sleep 1; done
puppet clickon Continue --role AXButton; sleep 1; wins; closewin; sleep 0.5; echo "after cmd+w:"; wins
W=$(puppet windows Perch | grep Welcome); [ -n "$W" ] && { puppet click 666 175; sleep 1; echo "after the red button:"; wins; }
shot closed-midway; dockstate
puppet clickon Finder --role AXButton; sleep 1.5; puppet front
puppet rclick 960 1000; sleep 1; shot dock-menu; puppet key esc
restart; sleep 1; echo "next launch:"; wins
section "quit during the film"
wipe; open -a /Applications/Perch.app; sleep 2.5; wins; shot film-again; puppet key esc; sleep 1.2; echo "after esc:"; wins; shot film-esc
quit && echo quit; sleep 1; dockstate; start; echo "next launch:"; wins; closewin
section "every pane"
LIMIT=700 walk pictures
crashes
section "keys"
settings General; puppet click 1000 60; sleep 0.3
head_of() { puppet ax $D 14 | grep AXHeading | head -1 | sed 's/^ *//'; }
for n in 1 2 3 4 5 6 7 8 9; do puppet key cmd+$n; sleep 0.5; echo "cmd+$n: $(head_of)"; done
puppet key "cmd+["; sleep 0.5; echo "cmd+[: $(head_of)"; puppet key "cmd+]"; sleep 0.5; echo "cmd+]: $(head_of)"
puppet key cmd+f; sleep 0.3; puppet type "gap"; sleep 0.8; shot search-gap; puppet ax $D 16 | grep -n "Gap\|result" | head
puppet key return; sleep 0.6; echo "return on gap: $(head_of)"; shot search-gap-return
puppet key esc; sleep 0.4; shot search-esc; echo "after esc: $(puppet ax $D 14 | grep -c 'AXTextField.*value="gap"')"
wins | grep Settings
puppet key cmd+q; sleep 1; alive && echo "cmd+q: still runs"; puppet front; wins | grep Settings
puppet key cmd+m; sleep 1; wins | grep Settings; open -a Perch; sleep 1; wins | grep Settings
puppet key cmd+w; sleep 0.8; echo "cmd+w:"; wins | grep Settings
section "search for every name on the panes"
python3 - <<'P' > "$OUT/names.txt"
import re,glob,os
seen=set()
for f in sorted(glob.glob(os.environ['OUT']+'/pane-*.txt')):
    pane=os.path.basename(f)[5:-4].replace('_',' ')
    for l in open(f):
        m=re.match(r'(AXCheckBox|AXSwitch|AXSlider|AXPopUpButton|AXStaticText)\S* (.*?) \[',l)
        if not m: continue
        t=re.search(r'^"([^"]*)"',m[2]) or re.search(r'desc="([^"]*)"',m[2]) or (re.search(r'value="([^"]*)"',m[2]) if m[1]=='AXStaticText' else None)
        if t and 2<len(t[1])<70: 
            k=(pane,m[1],t[1].split('⏎')[0])
            if k not in seen: seen.add(k); print('\t'.join(k))
P
wc -l "$OUT/names.txt"
settings General
for q in "Keep clipboard history" "Notch panel" "Height" "Magnify" "update" "Updates" "license" "What's New" "film" "restart" "Snap" "sound" "weather" "zzzz" "wallpaper" "dictate" "smooth" "keep awake"; do puppet key cmd+f; sleep 0.15; puppet key cmd+a; puppet type "$q"; sleep 0.55; echo "search [$q]: $(puppet ax $D 16 | grep -E 'AXButton' | grep -v 'Perch panel' | awk -F'"' '{print $2}' | head -14 | tr '\n' ';')"; done; shot search-last
puppet key cmd+f; puppet key cmd+a; puppet key delete; sleep 0.4
section "arrows and Tab"
walk tabs 45 tab
puppet click 660 208; sleep 0.3; for i in 1 2 3; do puppet key down; sleep 0.3; echo "down: $(head_of)"; done
section "hidden pictures"
mkdir -p "$OUT/wn" "$OUT/snap"; guard 90 "$P" --whats-new-shot "$OUT/wn" 2>&1 | tail -3; ls "$OUT/wn" | head -40
guard 60 "$P" --license-status 2>&1 | tail; guard 60 "$P" --license-shot "$OUT/lic" 2>&1 | tail -2; ls "$OUT/lic"
section "end"
alive || start; dockstate; quit && pass quits || fail quits; dockstate; crashes; head -40 "$OUT/perch-err.log"
