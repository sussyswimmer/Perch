# app: 0.19.0
# os: macos-26
# minutes: 35
. .github/app-test/zones/calculator/lib.sh
T="$SUP/tally"
puppet mode 1920 1080
defaults write $D tools.tallyKey -bool true
defaults write $D launcher.enabled -bool true
typed() { python3 - "$J" "$1" <<'P'
import json,sys
try: d=json.load(open(sys.argv[1]))
except Exception as e: print("    unreadable:",e); sys.exit()
t="\n".join(l["text"] for s in d for l in s["lines"]); print("    in the file:",sys.argv[2] in t, "| last 60:",repr(t[-60:]))
P
}
start; closewin
. .github/app-test/zones/calculator/part-a.sh
. .github/app-test/zones/calculator/part-e.sh

section "1 quit right after typing"
opencalc; puppet key cmd+n; sleep 0.5
puppet type $'Quit test\n100 + 1'; quit; echo "quit"; typed "100 + 1"
start; closewin; opencalc; sleep 0.5; wshot after-quit; answers

section "2 kill -9 one second after typing, and while typing"
puppet key cmd+n; sleep 0.5; puppet type $'Kill test\n200 + 2'; sleep 1; force; typed "200 + 2"
start; closewin; opencalc; puppet key cmd+n; sleep 0.4
( puppet type "Long typing $(for i in $(seq 1 90); do printf '%s + ' $i; done) end" ) & TP=$!; sleep 9; force; wait $TP; echo "killed 9 s into typing"; typed "Long typing"
ls -la "$T"
start; closewin; opencalc; sleep 0.5; wshot after-kill; sheets; puppet key cmd+w; sleep 0.3

section "3 a save that fails once"
quit; cp "$J" "$OUT/before-fail.json"; start; closewin; opencalc
puppet key cmd+n; sleep 0.5; puppet type $'Save fails\n'; sleep 1.5; typed "Save fails"
chmod 555 "$T"; puppet type 'important 300 + 3'; sleep 2; echo "folder read only:"; typed "300 + 3"; wshot save-failed
chmod 755 "$T"; echo "folder writable again, 6 s"; sleep 6; typed "300 + 3"
quit; echo "after quit"; typed "300 + 3"
start; closewin; opencalc; sleep 0.5; wshot after-failed-save; sheets; grep -i "calculator\|sheets" "$OUT/perch-err.log" | tail -5

section "4 a damaged file"
quit; cp "$J" "$OUT/good.json"; printf '[{"lines": [{"text": "half a fi' > "$J"; start; closewin; opencalc; sleep 0.5; wshot damaged; shot damaged-full; ls -la "$T"; puppet windows Perch
puppet type "new text after damage 1 + 1"; sleep 1.5; sheets; quit; ls -la "$T"
python3 - "$OUT/good.json" "$J" <<'P'
import json,sys
d=json.load(open(sys.argv[1])); d[0]["pinned"]="yes"; json.dump(d,open(sys.argv[2],"w")); print("one of",len(d),"sheets damaged:",d[0]["lines"][0]["text"])
P
rm -f "$T"/sheets-unreadable*; start; closewin; opencalc; sleep 0.5; wshot half-damaged; ls -la "$T"; sheets
quit; rm -f "$T"/sheets-unreadable*; printf 'garbage' > "$J"; chmod 555 "$T"; start; closewin; opencalc; sleep 0.4; wshot blocked; puppet type 'typed while blocked 400 + 4'; sleep 1.5; chmod 755 "$T"; sleep 1; puppet type ' + 1'; sleep 1.5; quit; echo "blocked case, after quit:"; cat "$J" | head -c 200; echo; ls -la "$T"
chmod 755 "$T"; rm -f "$T"/sheets-unreadable*; cp "$OUT/good.json" "$J"

section "5 no network for the rates"
sudo sh -c 'echo "127.0.0.1 open.er-api.com" >> /etc/hosts; dscacheutil -flushcache; killall -HUP mDNSResponder'
for k in rates.values rates.time rates.fetched; do defaults delete $D $k 2>/dev/null; done
start; closewin; opencalc; newsheet $'Rates\n$100 in EUR\n£20 in $\n$50\ntotal'; sleep 12; wshot no-rates; answers
"$P" --calc '$100 in EUR'; echo "exit $?"
sudo sed -i '' '/open.er-api.com/d' /etc/hosts; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder; echo "network back"; sleep 65; wshot rates-back-untouched; answers
puppet key cmd+down; puppet type ' '; sleep 4; wshot rates-back-edited; answers; defaults read $D rates.time
echo "old rates"; quit; sudo sh -c 'echo "127.0.0.1 open.er-api.com" >> /etc/hosts; dscacheutil -flushcache; killall -HUP mDNSResponder'
python3 - <<'P'
import subprocess,time
D="dev.perch.Perch"; t=time.time()-90*86400
subprocess.run(["defaults","write",D,"rates.time","-float",str(t)]); subprocess.run(["defaults","write",D,"rates.fetched","-float",str(t)])
P
start; closewin; opencalc; sleep 3; wshot rates-90-days-old; puppet ax $D 14 | grep -i "rate\|EUR\|€" | cut -c1-200 | head
sudo sed -i '' '/open.er-api.com/d' /etc/hosts; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder

section "6 definition sheet, menu toggles, dock tile"
newsheet $'My units\n1 sprint = 2 weeks\nrate = $80'; sleep 0.8
menuitem() { puppet clickon "Sheet Options" --role AXButton >/dev/null; sleep 0.6; puppet type "$1"; sleep 0.3; puppet key return; sleep 0.8; }
menuitem "Def"; sheets | grep -i "my units"
newsheet $'Uses them\n3 sprints in days\nrate x 10\n1,234,567 + 0\ntotal'; sleep 0.8; answers; wshot uses-definitions
menuitem "Show on"; sleep 1.5; shot dock-tile-pinned; sheets | grep pinned
python3 - "$SUP/layout.json" <<'P'
import json,sys
d=json.load(open(sys.argv[1])); print([t.get("kind") for t in d["spaces"][d["current"]].get("tiles",d["spaces"][d["current"]].get("items",[]))]) if True else None; print(list(d["spaces"][0].keys()))
P
quit
python3 - "$SUP/layout.json" <<'P'
import json,sys,uuid
p=sys.argv[1]; d=json.load(open(p))
for s in d["spaces"]:
    for k,v in s.items():
        if isinstance(v,list) and v and isinstance(v[0],dict) and "kind" in v[0]:
            for size in ("compact","medium","wide"): v.insert(0,{"id":str(uuid.uuid4()),"kind":"tally","size":size})
            print("added to",k); break
json.dump(d,open(p,"w"))
P
start; closewin; sleep 2; shot tiles; puppet find "Uses them" ; opencalc; puppet key cmd+down; puppet type $'\nextra $7'; sleep 2; shot tiles-after-edit; puppet find "Uses them"

section "7 delete, small window, numbers"
menuitem "Del"; wshot delete-asks; puppet key esc; sleep 0.6; sheets | head -1; menuitem "Del"; puppet clickon "Delete" --role AXButton --exact; sleep 1; sheets | head -1; wshot after-delete; shot tiles-after-delete
puppet axpress "Open as Scratchpad" --exact; sleep 1; wshot small; puppet key cmd+1; sleep 0.5; wshot small-1; puppet key cmd+2; sleep 0.5; wshot small-2; puppet windows Perch | grep -i calc
puppet axpress "Open in Full Window" --exact; sleep 1; wshot full-again

section "8 the launcher"
closewin
for l in "1/2 cup in ml" "5 dl in ml" "100 km / 50 km/h" "2 fortnights in days" "5 km in 30 min" "sqrt(16) * 2" "1 1/2 + 1" "2h45m in min" "hours until 11pm" "3 sprints in days" "June 20 + 1 month 3 days" "5+5+5+5+5+5+5+5+5+5+5+5+5+5+5+5+5+5+5+5+5+5+5+5+5+5+5+5+5+5"; do
  puppet key alt+space; sleep 0.7; puppet type "$l"; sleep 0.9; echo "LAUNCHER $l"; puppet ax $D 12 | grep -i "AXStaticText\|AXRow\|AXButton" | grep -v "dock\|Finder" | head -8 | cut -c1-160; shot "launch-$(echo "$l" | tr -c 'a-z0-9' '_' | cut -c1-20)"; puppet key esc esc; sleep 0.4
done
section "9 time zone changed while open"
opencalc; newsheet $'Zone\n9:30am + 1 hour\nnow\n3pm London in Tokyo'; answers
sudo systemsetup -settimezone Asia/Ho_Chi_Minh 2>&1 | tail -1; sleep 3; date; puppet key cmd+down; puppet type ' '; sleep 1; echo "after the change, line edited"; answers; wshot zone; puppet key cmd+n; sleep 0.4; puppet type $'Zone new\n9:30am + 1 hour\nnow'; sleep 1; answers
restart; closewin; opencalc; sleep 0.6; echo "after a restart"; answers
sudo systemsetup -settimezone GMT 2>&1 | tail -1
section "10 how to use, off switch"
settings Calculator; sleep 0.5; shot settings-calculator; puppet scroll 700 500 -900 2>/dev/null; sleep 0.6; shot settings-calculator-2; puppet axpress "Open This Sheet in Calculator" --exact; sleep 1.2; wshot how-to-opened; answers
section "end"; cp "$J" "$OUT/sheets-2.json"; cpu; quit; crashes; tail -30 "$OUT/perch-err.log"
