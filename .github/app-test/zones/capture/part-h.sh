# Temporary: a page in Safari, and in Chrome for comparison, through the volume of its app. Runs after the devices of part-c are there.
section "sound: a page in Safari and in Chrome"
mkdir -p "$HOME/web"
python3 - "$HOME/web/a.wav" <<'PY'
import wave, struct, math, sys
w = wave.open(sys.argv[1], "wb"); w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000)
w.writeframes(b"".join(struct.pack("<hh", *(2 * [int(8000 * math.sin(i * 2 * math.pi * 440 / 48000))])) for i in range(48000 * 5))); w.close()
PY
echo '<!doctype html><title>Loud page</title><audio id=a src=a.wav loop></audio><button style="width:900px;height:600px;background:#fc0" onclick="a.play()">Play the tone</button>' > "$HOME/web/i.html"
( cd "$HOME/web" && exec python3 -m http.server 8123 > "$OUT/web.txt" 2>&1 ) & WEB=$!; sleep 1; curl -s -m 5 -o /dev/null -w 'the page answers %{http_code}\n' http://127.0.0.1:8123/i.html
levels "{}"
page() { # APP BUNDLE-PATH
  local slug="${1// /-}" q fx fy fw fh
  if [ "$1" = Safari ]; then open -a Safari http://127.0.0.1:8123/i.html; else open -a "$1" --args --no-first-run --no-default-browser-check http://127.0.0.1:8123/i.html; fi
  for i in $(seq 1 12); do sleep 3; grep -q "GET /i.html" "$OUT/web.txt" && break; done; sleep 6
  q=$(puppet windows "$1" | grep "layer 0" | head -1); read -r fx fy fw fh <<< "$(echo "$q" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\]/\1 \2 \3 \4/')"; echo "$1 window: $q"
  puppet click $((fx + 300)) $((fy + 350)); sleep 2; shot "page-$slug"; echo "$1 without Perch:"; sound rms LoopIn 2
  ps -axo pid,ppid,command | grep -i "WebKit.GPU\|audio.mojom.AudioService" | grep -v grep | cut -c1-220
  levels "{\"$2\":0.2}"; start; closewin; sleep 5; echo "$1 with its level at 20 %:"; sound rms LoopIn 4; panel; shot "mixer-$slug"; puppet key esc; quit; levels "{}"; pkill -x "$1"; sleep 2
}
quit; SAF=/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app
page Safari "$SAF"; [ -d "/Applications/Google Chrome.app" ] && page "Google Chrome" "/Applications/Google Chrome.app"
kill $WEB; defaults write $D sound.mixer -bool false; sound list; crashes
