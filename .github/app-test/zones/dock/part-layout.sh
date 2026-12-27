section "the layout survives"
setdock - - -; start; quit; python3 -c "
import json,os; d=json.load(open(os.path.expanduser('~/Library/Application Support/Perch/layout.json'))); json.dump(d['spaces'][0]['look'], open('$Z/look.json','w')); print(d['spaces'][0]['look'])"
F="$SUP/layout.json"; put() { quit 2>/dev/null; python3 $Z/layouts.py "$1" "$F"; }
files() { ls -la "$SUP" | grep -i layout; }
bar() { puppet windows Perch | grep "layer 20" | grep -v "layer 27"; }
rows() { puppet ax $D 6 | sed -n '/layer/d;p' | grep -E 'AX(Button|Image|StaticText|Group)' | grep -v "Perch panel" | head -${1:-30} | sed 's/^ */    /' | cut -c1-90; }
put mine; lay; start; rows; lay; quit; lay; cp "$F" "$OUT/mine-after-quit.json"
note "an edit, then kill -9 at once and after a second"
start; closewin; pane "$SPACES"; puppet axpress "Duplicate" --exact; kill -9 "$(pid)"; sleep 1; lay; start; pane "$SPACES"; puppet axpress "Duplicate" --exact; sleep 0.9; kill -9 "$(pid)"; sleep 1; lay
note "an edit, then quit at once"
put mine; start; pane "$SPACES"; puppet axpress "New" --exact; quit; lay
for k in newer newer2 nolook badlook newlook; do note "layout: $k"; put $k; lay; start; lay; files; [ $k = nolook ] && shot nolook; quit; lay; done
ls "$SUP"; python3 -c "
import json,glob,os
for f in glob.glob(os.path.expanduser('~/Library/Application Support/Perch/layout*')): print(os.path.basename(f), [[t['kind'] for t in s.get('tiles',[])] for s in json.load(open(f))['spaces']])"
note "layout: half a file"; put mine; head -c 700 "$F" > "$F.x"; mv "$F.x" "$F"; start; lay; files; shot half; quit
note "layout: empty"; quit; : > "$F"; start; lay; files; quit
note "layout: no spaces"; echo '{"version":1,"current":0,"spaces":[]}' > "$F"; start; lay; files; quit
note "layout: current is 9"; put mine; sed -i '' 's/"current": 0/"current": 9/' "$F"; start; lay; quit
note "layout: gone"; rm -f "$F"; start; lay; quit
note "layout: cannot be read"; rm -f "$SUP"/layout-*; put mine; chmod 000 "$F"; start; pane "$SPACES"; puppet axpress "New" --exact; sleep 1; ls -la "$F"; lay; files; quit; lay; files
note "layout: a folder that cannot be written"; put mine; chmod 555 "$SUP"; start; pane "$SPACES"; puppet axpress "New" --exact; sleep 1; shot readonly; puppet windows Perch; quit; lay; start; lay; quit; chmod 755 "$SUP"; tail -5 ~/Library/Logs/Perch.log
note "layout: a link to another place"; put mine; mkdir -p ~/synced; mv "$F" ~/synced/layout.json; ln -s ~/synced/layout.json "$F"; start; pane "$SPACES"; puppet axpress "New" --exact; sleep 1; ls -la "$F" ~/synced; quit; rm -f "$F"
