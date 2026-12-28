# The volume of Safari, whose pages are heard through a service of macOS: in the mixer, by its slider, and after Perch was opened again. Three times.
section "Safari's volume: a page that plays"
mkdir -p "$HOME/loud"
python3 -c 'import wave,struct,math,sys
w=wave.open(sys.argv[1],"wb"); w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000); w.writeframes(b"".join(struct.pack("<hh",*(2*[int(8000*math.sin(i*2*math.pi*660/48000))])) for i in range(48000*5))); w.close()' "$HOME/loud/a.wav"
# The page says twice a second whether it plays, where in the sound it is and how loud it is set.
echo '<!doctype html><title>Loud page</title><body style="margin:0"><audio id=a src=a.wav loop></audio><button aria-label="Play the tone" style="width:900px;height:600px;background:#fc0;font-size:40px" onclick="a.play();this.style.background=`#6c6`">Play the tone</button><script>setInterval(()=>fetch(`/t?`+(a.paused?`stands`:`plays`)+`,at,`+a.currentTime.toFixed(1)+`,volume,`+(a.muted?0:a.volume)).catch(()=>0),500)</script>' > "$HOME/loud/i.html"
( cd "$HOME/loud" && exec python3 -m http.server 8123 > "$OUT/loud.txt" 2>&1 ) & WEB=$!
says_() { grep -o '/t?[^ ]*' "$OUT/loud.txt" | tail -3 | sed 's/^...//' | tr '\n' ' '; }
# playing : the page says that it plays, and its place in the sound moves on
playing() { local x; x=$(grep -o '/t?[^ ]*' "$OUT/loud.txt" | tail -3); [ "$(echo "$x" | grep -c 'plays')" = 3 ] && [ "$(echo "$x" | sort -u | grep -c .)" -ge 2 ]; }
kept() { defaults export $D - | python3 -c 'import plistlib,sys,json; d=plistlib.loads(sys.stdin.buffer.read()).get("sound.levels"); print({k.split("/")[-1]:round(v,2) for k,v in json.loads(d or b"{}").items()})'; }
quit || force; pkill -x Tone; defaults write $D sound.mixer -bool true; defaults delete $D sound.levels 2>/dev/null; QUIET=$(mid "$(hear 1)")
open -a Safari http://127.0.0.1:8123/i.html; upto 25 grep -q "GET /i.html" "$OUT/loud.txt"; sleep 4; hand frame Safari 60 60 1050 800 | cut -c1-120
# round NAME : one time from the full volume to the slider, Perch closed and opened again
round() {
  local base loud one r x y w h k low set h1 h2 q b h3
  puppet click 450 500; sleep 2; base=$(mid "$(hear 2)"); shot "safari-plays-$1"; echo "silence $QUIET, the page without Perch $base; the page says: $(says_)"; loud=$(both "$(within "$QUIET" 0 0.003)" "$(within "$base" 0.12 0.3)" "$(yes_ playing)")
  start; closewin; sleep 2; one=$(mid "$(hear 2)"); mixer Safari; shot "mixer-safari-$1"; r=$(puppet find "Volume of Safari" --role AXSlider 2>/dev/null | head -1); echo "  $r"
  judge "$1: Safari is in the mixer while a page plays" "$loud" "$MIXER" "$(some "$r")" "in it: $(puppet find "Volume of" --role AXSlider 2>/dev/null | grep -o 'Volume of [^"]*' | sort -u | tr '\n' ',')"
  judge "$1: with nothing set Safari is as loud as without Perch" "$loud" "$(yes_ alive)" "$(within "$one" "$(calc "$base*0.9")" "$(calc "$base*1.1+0.002")")" "$one of $base"
  read -r x y w h <<< "$(echo "$r" | grep -oE '\[-?[0-9]+,-?[0-9]+ [0-9]+x[0-9]+\]' | head -1 | tr -d '[]' | tr ',x' '  ')"; [ -n "$w" ] && puppet click $((x + 8 + (w - 16) / 10)) $((y + h / 2)); sleep 1.5; shot "mixer-safari-low-$1"
  k=$(kept); low=$(echo "$k" | grep -oE "Safari.app': [0-9.]+" | grep -oE '[0-9.]+$'); set=$(within "${low:-9}" 0.05 0.45); h1=$(mid "$(hear 2)"); echo "  with the mixer still open: $h1; the page says: $(says_); open sounds: $(sound plays)"; closepanel; sleep 1; h2=$(mid "$(hear 3)"); echo "  with the mixer closed: $h2; the page says: $(says_); open sounds: $(sound plays)"
  judge "$1: Safari is quieter after its slider was moved" "$loud" "$set" "$(within "$h2" "$(calc "$base*${low:-1}*0.75")" "$(calc "$base*${low:-1}*1.25+0.002")")" "kept $k, heard $h2 of $base, the page itself plays: $(yes_ playing)"
  quit && q=1 || q=0; sleep 1; b=$(mid "$(hear 2)"); echo "  Perch closed: $b; the page says: $(says_); open sounds: $(sound plays)"
  judge "$1: with Perch closed Safari is as loud as before" "$loud" "$(both $q "$(no "$(yes_ alive)")")" "$(within "$b" "$(calc "$base*0.9")" "$(calc "$base*1.1+0.002")")" "$b of $base, the page itself plays: $(yes_ playing)"
  [ "$(within "$b" 0 0.003)" = 1 ] && { shot "safari-silent-$1"; afplay "$W/elephant.aiff" & h3=$(top "$(hear 3)"); echo "  another program is heard now: $h3; $(sound list | grep PUT | tr '\n' ' ')"; [ -s "$OUT/sound-service.txt" ] || guard 30 log show --last 1m --style compact --predicate 'process == "coreaudiod" || process CONTAINS "WebKit.GPU"' 2>/dev/null | tail -400 > "$OUT/sound-service.txt"; }
  start; closewin; sleep 2; h=$(mid "$(hear 3)"); judge "$1: Safari is that quiet again after Perch was opened again" "$(both "$loud" "$set" "$(within "$b" "$(calc "$base*0.8")" 0.4)")" "$(yes_ alive)" "$(within "$h" "$(calc "$base*${low:-1}*0.75")" "$(calc "$base*${low:-1}*1.25+0.002")")" "without Perch in between $b, then $h of $base"
  quit || force; defaults delete $D sound.levels 2>/dev/null; sleep 0.5
}
round first; room 50 "Safari's volume a second time" && round second; room 50 "Safari's volume a third time" && round third
pkill -x Safari; kill $WEB; defaults delete $D sound.levels 2>/dev/null; defaults write $D sound.mixer -bool false
