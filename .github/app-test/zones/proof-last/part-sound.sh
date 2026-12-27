# Temporary: the volume of Safari, whose pages are heard through a process of macOS.
section "sound: ready"
[ -d "$RUNNER_TEMP/bh" ] || loopback
mkdir -p "$HOME/web" "$HOME/Applications"
python3 - "$HOME/web" <<'P'
import wave, struct, math, sys
for name, hertz in (("a", 660), ("w", 880)):
    w = wave.open(f"{sys.argv[1]}/{name}.wav", "wb"); w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000)
    w.writeframes(b"".join(struct.pack("<hh", *(2 * [int(8000 * math.sin(i * 2 * math.pi * hertz / 48000))])) for i in range(48000 * 5))); w.close()
P
echo '<!doctype html><title>Loud page</title><body style="margin:0"><audio id=a src=a.wav loop></audio><button aria-label="Play the tone" style="width:900px;height:600px;background:#fc0;font-size:40px" onclick="a.play();this.style.background=`#6c6`">Play the tone</button>' > "$HOME/web/i.html"
echo '<!doctype html><title>Web</title><audio id=a src=w.wav loop autoplay></audio><script>a.play()</script>' > "$HOME/web/w.html"
( cd "$HOME/web" && exec python3 -m http.server 8123 > "$OUT/web.txt" 2>&1 ) & WEB=$!
make() { # NAME PROGRAM
  local b="$HOME/Applications/$1.app"; mkdir -p "$b/Contents/MacOS"; cp "bin/$2" "$b/Contents/MacOS/$1"
  printf '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.%s</string><key>CFBundleName</key><string>%s</string><key>CFBundleExecutable</key><string>%s</string><key>CFBundlePackageType</key><string>APPL</string><key>NSAppTransportSecurity</key><dict><key>NSAllowsArbitraryLoads</key><true/></dict></dict></plist>' "$1" "$1" "$1" > "$b/Contents/Info.plist"; codesign -fs - "$b" 2>&1 | tail -1
}
make Tone sound; make Web web; SAF=/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app
hear() { sound rms LoopIn "$1" | sed 's/.*: //'; }                                                   # the level of each half second
mid() { python3 -c 'import sys; a=sorted(map(float,sys.argv[1:])); print(a[len(a)//2] if a else 0)' $1; }
panel() { local x; x=$(puppet ax | grep "AXMenuBarItem" | grep -v "\[0,1080" | tail -1 | sed -E 's/.*\[([0-9-]+),.*/\1/'); [ -n "$x" ] && puppet click $((x + 12)) 14; sleep 1.2; puppet clickon "Volume Mixer" --role AXButton | tail -1 | cut -c1-90; sleep 0.9; }
kept() { defaults export $D - | python3 -c 'import plistlib,sys,json; d=plistlib.loads(sys.stdin.buffer.read()).get("sound.levels"); print({k.split("/")[-1]:round(v,2) for k,v in json.loads(d or b"{}").items()})'; }
row() { puppet find "Volume of $1" --exact --role AXSlider 2>/dev/null | head -1; }
closepanel() { puppet key esc; sleep 0.5; }
quit; defaults write $D sound.mixer -bool true; defaults delete $D sound.levels 2>/dev/null
echo "silence: $(hear 1)"; open "$HOME/Applications/Tone.app"; sleep 2.5; TONE=$(mid "$(hear 2)"); pkill -x Tone; sleep 1; open "$HOME/Applications/Web.app"; sleep 4; WEBL=$(mid "$(hear 2)"); shot web-app; pkill -x Web; sleep 1
echo "without Perch: the tone of an app $TONE, the page in an app $WEBL"
page() { # opens the page in Safari and starts its tone
  local i; : > "$OUT/web.txt"; open -a Safari http://127.0.0.1:8123/i.html; for i in $(seq 1 15); do sleep 1.5; grep -q "GET /i.html" "$OUT/web.txt" && break; done; sleep "${1:-3}"; hand frame Safari 60 60 1050 800
}
play() { puppet click 450 500; }
gpu() { pgrep -f "com.apple.WebKit.GPU" | tr '\n' ' '; }
page 6; play; sleep 2; BASE=$(mid "$(hear 2)"); shot safari-plays; echo "Safari alone, without Perch: $BASE; its sound process: $(gpu)"

section "sound: Safari in the list, and its slider"
start; sleep 2; ONE=$(mid "$(hear 2)"); see sounds > "$W/who.txt"; grep -E 'plays 1|Safari' "$W/who.txt" | cut -c1-420; SAFID=$(sed -n 's/.* at \(.*\), runs from.*/\1/p' "$W/who.txt" | head -1); [ -n "$SAFID" ] && SAF=$SAFID; panel; shot mixer-100; R=$(row Safari); echo "  $R"
judge "Safari is in the mixer while a page plays" "$(within "$BASE" 0.12 0.3)" 1 "$(both "$([ -n "$R" ] && echo 1 || echo 0)" "$(puppet find "Graphics and Media" >/dev/null 2>&1 && echo 0 || echo 1)")" "heard $BASE, with Perch $ONE; $(puppet find "Volume of" --role AXSlider 2>/dev/null | grep -o 'Volume of [^"]*' | sort -u | tr '\n' ',')"
judge "with nothing set Safari stays as loud as it was" "$(within "$BASE" 0.12 0.3)" 1 "$(within "$ONE" "$(calc "$BASE*0.9")" "$(calc "$BASE*1.1+0.002")")" "$BASE without Perch, $ONE with it"
read -r x y w h <<< "$(echo "$R" | grep -oE '\[-?[0-9]+,-?[0-9]+ [0-9]+x[0-9]+\]' | head -1 | tr -d '[]' | tr ',x' '  ')"; [ -n "$w" ] && puppet click $((x + 8 + (w - 16) / 10)) $((y + h / 2)); sleep 1.5; shot mixer-20; K=$(kept); P20=$(echo "$K" | grep -oE "Safari.app': [0-9.]+" | grep -oE '[0-9.]+$'); echo "  kept: $K"; closepanel
sleep 1; LOW=$(mid "$(hear 3)"); shot safari-quieter; judge "Safari is quieter after its slider was moved" "$(within "$BASE" 0.12 0.3)" "$(within "${P20:-9}" 0.05 0.45)" "$(within "$LOW" "$(calc "$BASE*${P20:-1}*0.75")" "$(calc "$BASE*${P20:-1}*1.25+0.002")")" "slider ${P20:-?}, heard $LOW, full $BASE"
SVC=$(sed -n 's/.* plays 1 \(.*\)\/Contents\/MacOS\/com.apple.WebKit.GPU FOR.*/\1/p' "$W/who.txt" | head -1); quit; defaults write $D sound.levels -data "$(data "{\"$SVC\":0.2}")"; K0=$(kept); start; sleep 4; LOW=$(mid "$(hear 3)"); K=$(kept)
judge "a level set under the old name goes on for Safari" "$(within "$BASE" 0.12 0.3)" "$(has "$K0" "WebKit.GPU.xpc': 0.2")" "$(both "$(within "$LOW" "$(calc "$BASE*0.14")" "$(calc "$BASE*0.27")")" "$(has "$K" "Safari.app': 0.2")" "$(no "$(has "$K" WebKit)")")" "$K0 then $K, heard $LOW of $BASE"
quit; defaults write $D sound.levels -data "$(data "{\"$SAF\":0.2}")"; start; sleep 4; LOW=$(mid "$(hear 3)"); judge "Safari at 20 % after Perch was opened again" "$(within "$BASE" 0.12 0.3)" "$(has "$(kept)" "Safari.app': 0.2")" "$(within "$LOW" "$(calc "$BASE*0.14")" "$(calc "$BASE*0.27")")" "heard $LOW of $BASE"

section "sound: other apps beside it"
open "$HOME/Applications/Tone.app"; sleep 4; BOTH=$(mid "$(hear 3)"); panel; shot mixer-two; A=$(puppet find "Volume of" --role AXSlider 2>/dev/null | cut -c1-120); closepanel; echo "$A"
judge "an app that plays a tone keeps its level" "$(both "$(within "$TONE" 0.12 0.3)" "$(within "$LOW" 0.01 0.08)")" "$(both "$(has "$A" "Volume of Tone")" "$(has "$A" 'Volume of Safari"')")" "$(within "$BOTH" "$(calc "$TONE*0.9")" "$(calc "$TONE*1.12")")" "the tone alone $TONE, with Safari at 20 % $BOTH"
pkill -x Tone; sleep 1; open "$HOME/Applications/Web.app"; sleep 6; BOTH=$(mid "$(hear 3)"); panel; shot mixer-web; A=$(puppet find "Volume of" --role AXSlider 2>/dev/null | cut -c1-120); closepanel; echo "$A"; ps -axo pid,command | grep "WebKit.GPU" | grep -v grep | cut -c1-60
judge "a page in another app keeps its level" "$(both "$(within "$WEBL" 0.12 0.3)" "$(within "$LOW" 0.01 0.08)")" "$(both "$(has "$A" "Volume of Web")" "$(has "$A" 'Volume of Safari"')")" "$(within "$BOTH" "$(calc "$WEBL*0.9")" "$(calc "$WEBL*1.12")")" "that page alone $WEBL, with Safari at 20 % $BOTH"
judge "Perch is not in its own list" "$(has "$A" 'Volume of Safari"')" 1 "$(no "$(has "$A" "Volume of Perch")")" ""; pkill -x Web; sleep 1.5

section "sound: a new sound process"
OLD=$(gpu); for p in $OLD; do kill -9 "$p"; done; sleep 2; echo "after the end of $OLD: $(hear 1)"
again() { # WHAT : the page is opened anew, listened to from before the first sound
  hear 10 > "$W/again.txt" & local k=$!; sleep 0.6; play; sleep 6; see sounds | grep 'plays 1' | cut -c1-420; wait $k; NEW=$(gpu); local all first top; all=$(cat "$W/again.txt"); first=$(python3 -c 'import sys; a=[float(x) for x in sys.argv[1:] if float(x)>0.004]; print(a[0] if a else 0, max(a) if a else 0, sorted(a)[len(a)//2] if a else 0, len(a))' $all); echo "  each half second: $all"
  read -r FIRST MAX MIDDLE HALVES <<< "$first"
  judge "$1: 20 % again" "$([ -n "$NEW" ] && [ "$NEW" != "$OLD" ] && echo 1 || echo 0)" "$([ "${HALVES:-0}" -ge 8 ] && echo 1 || echo 0)" "$(within "$MIDDLE" "$(calc "$BASE*0.14")" "$(calc "$BASE*0.27")")" "sound process $OLD then $NEW, heard $MIDDLE"
  judge "$1: quiet from the first sound" "$([ -n "$NEW" ] && [ "$NEW" != "$OLD" ] && echo 1 || echo 0)" "$([ "${HALVES:-0}" -ge 8 ] && echo 1 || echo 0)" "$(within "$MAX" 0.004 "$(calc "$BASE*0.33")")" "loudest half second $MAX, first $FIRST"
}
open -a Safari; sleep 1; puppet click 1000 760; puppet key cmd+r; sleep 5; again "Safari after its sound process was replaced"; shot safari-again
OLD=$(gpu); osascript -e 'tell application "Safari" to quit'; sleep 3; pkill -9 -f com.apple.WebKit.GPU; sleep 1; page 5; again "Safari opened again"
panel; shot mixer-back; puppet clickon "Set Safari back to 100%" | tail -1 | cut -c1-90; sleep 1; echo "  kept: $(kept)"; closepanel; sleep 1; FULL=$(mid "$(hear 3)"); judge "back to 100 % is as loud as without Perch" "$(within "$MIDDLE" 0.01 0.08)" "$(no "$(has "$(kept)" Safari)")" "$(within "$FULL" "$(calc "$BASE*0.88")" "$(calc "$BASE*1.12")")" "$FULL of $BASE"
pkill -x Safari; kill $WEB; quit; defaults write $D sound.mixer -bool false; defaults delete $D sound.levels 2>/dev/null
