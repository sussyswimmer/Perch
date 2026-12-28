# The volume of Safari, whose pages are heard through a service of macOS: in the mixer, by its slider, and after Perch was opened again.
section "Safari's volume: a page that plays"
SAF=/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app; mkdir -p "$HOME/loud"
python3 -c 'import wave,struct,math,sys
w=wave.open(sys.argv[1],"wb"); w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000); w.writeframes(b"".join(struct.pack("<hh",*(2*[int(8000*math.sin(i*2*math.pi*660/48000))])) for i in range(48000*5))); w.close()' "$HOME/loud/a.wav"
echo '<!doctype html><title>Loud page</title><body style="margin:0"><audio id=a src=a.wav loop></audio><button aria-label="Play the tone" style="width:900px;height:600px;background:#fc0;font-size:40px" onclick="a.play();this.style.background=`#6c6`">Play the tone</button>' > "$HOME/loud/i.html"
( cd "$HOME/loud" && exec python3 -m http.server 8123 > "$OUT/loud.txt" 2>&1 ) & WEB=$!
quit || force; pkill -x Tone; defaults write $D sound.mixer -bool true; defaults delete $D sound.levels 2>/dev/null; QUIET=$(mid "$(hear 1)")
open -a Safari http://127.0.0.1:8123/i.html; upto 25 grep -q "GET /i.html" "$OUT/loud.txt"; sleep 4; hand frame Safari 60 60 1050 800 | cut -c1-120; puppet click 450 500; sleep 2; BASE=$(mid "$(hear 2)"); shot safari-plays
echo "silence $QUIET, the page without Perch $BASE"; LOUD=$(both "$(within "$QUIET" 0 0.003)" "$(within "$BASE" 0.12 0.3)")
kept() { defaults export $D - | python3 -c 'import plistlib,sys,json; d=plistlib.loads(sys.stdin.buffer.read()).get("sound.levels"); print({k.split("/")[-1]:round(v,2) for k,v in json.loads(d or b"{}").items()})'; }
start; closewin; sleep 2; ONE=$(mid "$(hear 2)"); mixer Safari; shot mixer-safari; R=$(puppet find "Volume of Safari" --role AXSlider 2>/dev/null | head -1); echo "  $R"
judge "Safari is in the mixer while a page plays" "$LOUD" "$MIXER" "$(some "$R")" "in it: $(puppet find "Volume of" --role AXSlider 2>/dev/null | grep -o 'Volume of [^"]*' | sort -u | tr '\n' ',')"
judge "with nothing set Safari is as loud as without Perch" "$LOUD" "$(yes_ alive)" "$(within "$ONE" "$(calc "$BASE*0.9")" "$(calc "$BASE*1.1+0.002")")" "$ONE of $BASE"
read -r x y w h <<< "$(echo "$R" | grep -oE '\[-?[0-9]+,-?[0-9]+ [0-9]+x[0-9]+\]' | head -1 | tr -d '[]' | tr ',x' '  ')"; [ -n "$w" ] && puppet click $((x + 8 + (w - 16) / 10)) $((y + h / 2)); sleep 1.5; shot mixer-safari-low; K=$(kept); LOW=$(echo "$K" | grep -oE "Safari.app': [0-9.]+" | grep -oE '[0-9.]+$'); closepanel; sleep 1; H=$(mid "$(hear 3)")
SET=$(within "${LOW:-9}" 0.05 0.45); judge "Safari is quieter after its slider was moved" "$LOUD" "$SET" "$(within "$H" "$(calc "$BASE*${LOW:-1}*0.75")" "$(calc "$BASE*${LOW:-1}*1.25+0.002")")" "kept $K, heard $H of $BASE"
quit && Q=1 || Q=0; sleep 1; B=$(mid "$(hear 2)"); start; closewin; sleep 2; H=$(mid "$(hear 3)")
judge "Safari is that quiet again after Perch was opened again" "$(both "$LOUD" "$SET")" "$(both $Q "$(within "$B" "$(calc "$BASE*0.8")" 0.4)" "$(yes_ alive)")" "$(within "$H" "$(calc "$BASE*${LOW:-1}*0.75")" "$(calc "$BASE*${LOW:-1}*1.25+0.002")")" "without Perch in between $B, then $H of $BASE"
osascript -e 'tell application "Safari" to quit' >/dev/null 2>&1; sleep 1; pkill -x Safari; kill $WEB; quit; defaults delete $D sound.levels 2>/dev/null; defaults write $D sound.mixer -bool false
