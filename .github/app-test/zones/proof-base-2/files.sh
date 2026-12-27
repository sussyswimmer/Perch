section "the layout file"
tools
looks; see() { python3 - "$@" <<'P'
import json,sys,glob,os
mode,was,now=sys.argv[1:4]; d=os.path.expanduser("~/Library/Application Support/Perch/")
def load(p):
    try: return json.load(open(p))
    except Exception as e: return None
a,b=load(was),load(now); say=[]; bad=[]
if b is None: print("FAIL "+mode+": the new file cannot be read"); sys.exit()
copies=[os.path.basename(f) for f in glob.glob(d+"layout-*")]
same=[c for c in copies if open(d+c,"rb").read()==open(was,"rb").read()]
if a:
    known={"teleporter","hologram"}
    if len(a["spaces"])!=len(b["spaces"]): bad.append("%d spaces were %d"%(len(b["spaces"]),len(a["spaces"])))
    for i,(x,y) in enumerate(zip(a["spaces"],b["spaces"])):
        want=[t["id"] for t in x["tiles"] if t["kind"] not in known]; got=[t["id"] for t in y["tiles"]]
        if want!=got: bad.append("space %d: tiles differ, %d were %d"%(i+1,len(got),len(want)))
        lx,ly=x.get("look"),y.get("look")
        say.append("%d: %s -> %s"%(i+1,(lx or {}).get("palette"),(ly or {}).get("palette")))
        if i<2 and lx!=ly: bad.append("space %d: another look"%(i+1))
if mode in("newer","newer2","nolook","badlook") and not same: bad.append("no copy of the file as it was")
if mode=="mine" and copies: bad.append("a copy although nothing changed")
print(("FAIL " if bad else "PASS ")+"layout, "+mode+": "+("; ".join(bad) if bad else "all spaces and tiles are there")+" | looks "+", ".join(say)+" | copies "+str(copies)+" whole "+str(same))
P
}
for k in mine nolook badlook newer newer2 newlook; do rm -f "$SUP"/layout-*; put $k >/dev/null; cp "$F" /tmp/was.json; start >/dev/null; [ $k = nolook ] && { closewin; dk arrow right ctrl cmd; sleep 0.8; dk arrow right ctrl cmd; sleep 1.2; shot layout-nolook 0 900 1920 180; }; quit || force; see $k /tmp/was.json "$F"; [ $k != mine ] && lay; done
note "a file that is not whole, is empty, may not be read"
broken() { local was; rm -f "$SUP"/layout-*; was=$(shasum < "$F.keep" | cut -c1-12); start >/dev/null; [ "$1" = "may not be read" ] && shot unreadable 0 900 1920 180; quit || force; chmod 600 "$SUP"/layout-unreadable-* 2>/dev/null; local u; u=$(ls "$SUP" | grep layout-unreadable | head -1); [ -n "$u" ] && [ "$(shasum < "$SUP/$u" | cut -c1-12)" = "$was" ] && pass "layout $1: kept as $u" || fail "layout $1: $(ls "$SUP" | grep layout | tr '\n' ' ')"; lay | head -2; }
put mine >/dev/null; head -c 700 "$F" > "$F.keep"; cp "$F.keep" "$F"; broken "half"; : > "$F.keep"; cp "$F.keep" "$F"; broken "empty"; put mine >/dev/null; cp "$F" "$F.keep"; chmod 000 "$F"; broken "may not be read"
note "it can be neither read nor moved"; put mine >/dev/null; cp "$F" "$F.keep"; chmod 000 "$F"; chmod 555 "$SUP"; start >/dev/null; shot neither; puppet windows Perch | grep "layer 0"; quit || force; chmod 755 "$SUP"; chmod 600 "$F"; cmp "$F" "$F.keep" && pass "the file is untouched" || fail "the file was changed"; rm -f "$F.keep" "$SUP"/layout-*
section "half a picture as an icon"
P2="${RUNNER_TEMP:-/tmp}/mcp"; mkdir -p "$P2"; defaults write $D icons.enabled -bool true; defaults write $D icons.assistants -bool true
put text >/dev/null; start; closewin; guard 200 python3 $Z/icons.py; ls "$SUP/icons" | head
quit; put text >/dev/null; start >/dev/null; closewin; m "$(tp ^Calculator$)" "Customize Icon"; sleep 1.4; shot picker
file() { puppet clickon "Choose File" >/dev/null; sleep 1.5; puppet key cmd+shift+g; sleep 1; puppet type "$1"; sleep 0.5; puppet key return; sleep 1; puppet key return; sleep 2.5; }
ic() { defaults read $D customIcons 2>/dev/null | tr -d '\n' | tr -s ' ' | cut -c1-160; }
file "$P2/good.png"; A=$(ic); echo "chosen: $A"; shot icon-good; file "$P2/half.png"; shot icon-half; puppet ax $D 14 | grep -i "whole\|ends too early" | cut -c1-200; puppet ax $D 14 | grep -qi "not whole" && pass "half a PNG: the picker says so" || fail "half a PNG: no word in the picker"; [ "$(ic)" = "$A" ] && pass "the icon from before stays" || fail "the icon changed: $(ic)"
file "$P2/film.png"; shot icon-film; [ "$(ic)" != "$A" ] && pass "an animated PNG is taken" || fail "an animated PNG was not taken: $(ic)"; closewin; quit
