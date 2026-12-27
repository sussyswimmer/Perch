E=EnableTilingByEdgeDrag; TE=EnableTopTilingByEdgeDrag; WM=com.apple.WindowManager
section "edge tiling of macOS, with a window dragged to the edge"
quit; defaults delete $WM $E 2>/dev/null; defaults delete $WM $TE 2>/dev/null; defaults delete $D tiling.turnedOffSystem 2>/dev/null; defaults write $D tiling.drag -bool true
two() { echo "$(defaults read $WM $E 2>/dev/null || echo unset)/$(defaults read $WM $TE 2>/dev/null || echo unset)"; }
drag_() { back; puppet drag 660 220 0 500 0.8 1; sleep 1.5; fr WinA "Alpha one"; }
V1=$(two); A1=$(drag_); echo "before Perch, $V1: $A1"
start >/dev/null; settings Windows >/dev/null; sleep 1; puppet axpress "Turn It Off for Me" --exact >/dev/null || echo "no button"; sleep 1.2; closewin; V2=$(two); A2=$(drag_); echo "turned off by Perch, $V2: $A2"; shot tiled-perch
quit; sleep 0.8; V3=$(two); A3=$(drag_); echo "after quitting, $V3: $A3"; shot tiled-mac
[ "$V1" = unset/unset ] && [ "$V2" = 0/0 ] && [ "$V3" = unset/unset ] && pass "the settings: $V1, $V2, $V3" || fail "the settings: $V1, $V2, $V3"
[ "$A1" != "$W0" ] && [ "$A3" = "$A1" ] && [ "$A2" != "$A1" ] && [ "$A2" = "0 25 960 976" ] && pass "macOS tiles before and after, Perch in between" || fail "tiling: [$A1] [$A2] [$A3]"
defaults delete $D tiling.turnedOffSystem 2>/dev/null; defaults write $WM $E -bool false; defaults write $WM $TE -bool false; back
section "a Space without a look and with a tile that is no more"
looks; put mine >/dev/null; rm -f "$SUP"/layout-*; python3 - "$F" <<'P'
import json,sys
d=json.load(open(sys.argv[1])); s=d["spaces"][0]; s.pop("look",None); s["tiles"].append({"id":"11111111-1111-4111-8111-111111111111","kind":"teleporter","size":"compact"}); json.dump(d,open(sys.argv[1],"w"))
P
cp "$F" /tmp/was.json; lay | cut -c1-260; start >/dev/null; quit || force; lay | cut -c1-260; python3 - /tmp/was.json "$F" <<'P'
import json,sys,glob,os
a,b=[json.load(open(p)) for p in sys.argv[1:3]]; bad=[]
if len(a["spaces"])!=len(b["spaces"]): bad.append("spaces")
for i,(x,y) in enumerate(zip(a["spaces"],b["spaces"])):
    l=[t["id"] for t in x["tiles"] if t["kind"]!="teleporter"]; r=[t["id"] for t in y["tiles"]]
    if [t for t in l if t not in r]: bad.append("tiles of space %d"%(i+1))
    if i and x.get("look")!=y.get("look"): bad.append("look of space %d"%(i+1))
if (b["spaces"][0].get("look") or {}).get("palette")!="Dark": bad.append("the look is %s"%b["spaces"][0].get("look"))
c=[f for f in glob.glob(os.path.dirname(sys.argv[2])+"/layout-with-retired-tiles*") if open(f,"rb").read()==open(sys.argv[1],"rb").read()]
if not c: bad.append("no copy of the file as it was")
print(("FAIL "+"; ".join(bad)) if bad else "PASS every Space and tile is there, the look is dark, the file as it was is in "+os.path.basename(c[0]))
P
rm -f "$F" "$SUP"/layout-*
