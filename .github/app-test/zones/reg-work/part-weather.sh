# A city typed in Settings, and what the weather tile says.
H=1080; ICON=52
dump() { puppet ax 2>/dev/null > /tmp/ax.txt; }
R() { defaults export $D /tmp/d.plist; python3 -c "
import plistlib; v=plistlib.load(open('/tmp/d.plist','rb')).get('$1'); print(v.decode() if isinstance(v,bytes) else v)"; }
place() { R weather.place | python3 -c "
import json,sys
try: d=json.load(sys.stdin); print(d['name'], d.get('latitude'), d.get('longitude'))
except Exception: print('none')"; }
bring() { local i y; for i in $(seq 1 16); do y=$(puppet center "$1" --exact --role AXStaticText 2>/dev/null | cut -d' ' -f2); [ -n "$y" ] || { echo "no row $1"; return 1; }; if [ "$y" -gt 760 ]; then puppet scroll 1100 600 -160; elif [ "$y" -lt 330 ]; then puppet scroll 1100 600 90; else return 0; fi; sleep 0.4; done; return 1; }
city() { # TYPED WANTED-NAME WANTED-REGION-OR-COUNTRY
  local f was now row; was=$(place); dump; f=$(python3 "$Z/cardax.py" field City); [ -n "$f" ] && puppet click $f 3; sleep 0.2; puppet type "$1"; sleep 4.5; now=$(place); dump
  row=""; [ -n "$f" ] && row=$(python3 "$Z/cardax.py" near ${f#* }); judge "“$1” is $2, $3" "$(some "$f")" "$(both "$(no "$(is "$was" "$now")")" "$(has "$row" "$1")")" "$(both "$(has "$now" "$2")" "$(has "$row" "$2")" "$(has "$row" "$3")")" "$was -> $now | the row: $row"
}
section "weather: a city typed in Settings"
quit || force; [ -f "$SUP/layout.json" ] && cp "$SUP/layout.json" "$W/layout-before.json"; defaults delete $D weatherCity 2>/dev/null; defaults delete $D weather.place 2>/dev/null
python3 "$Z/tiles.py" "weather:w,date:m" 1920 $H $ICON; start; sleep 1; settings Widgets >/dev/null; bring City
city "HCMC" "Ho Chi Minh City" "Vietnam"; city "LA" "Los Angeles" "California"; shot weather-city; closewin; puppet move 960 500; sleep 2
X=$(awk '/^weather/ {print $2, $3}' /tmp/pos.txt); shot weather-tile 660 960 600 120; dump; S=$(grep -E '°' /tmp/ax.txt | head -4 | sed -E 's/^ *//; s/ \[.*//' | cut -c1-200 | tr '\n' ';'); G=$(hand read "$(ls -t "$OUT"/*-weather-tile.png | head -1)")
judge "the tile shows the weather there" "$(has "$(place)" "Los Angeles")" "$(both "$(some "$X")" "$(yes_ alive)")" "$(both "$(has "$S$G" "°")" "$(has "$S$G" "Los Angeles")")" "the tile: $S | macOS reads: $(printf %s "$G" | cut -c1-240)"
quit; if [ -f "$W/layout-before.json" ]; then cp "$W/layout-before.json" "$SUP/layout.json"; else rm -f "$SUP/layout.json"; fi; defaults delete $D weather.place 2>/dev/null; defaults delete $D weatherCity 2>/dev/null
