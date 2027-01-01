# Temporary: read by app.sh. Which mouse events reach the bar while another app is in front.
section "mouse moves"
clang -dynamiclib -fobjc-arc -framework AppKit -o bin/trace.dylib .github/blood-test/mouse_trace.m 2>&1 | grep -A4 error: || true
open -a Finder; sleep 1
for v in 0 1 2 3; do
  stop || true; puppet move 400 300
  PERCH_TRACE="$PWD/out/trace-$v.txt" PERCH_TRACE_VARIANT=$v DYLD_INSERT_LIBRARIES="$PWD/bin/trace.dylib" "$APP/Contents/MacOS/Perch" >/dev/null 2>&1 &
  sleep 6; P=$(where Finder --exact); read -r X Y <<<"${P:-960 1034}"
  still="$((X-10)),$((Y-40)),20,12"; screencapture -x -R "$still" "out/still-$v.png"
  puppet move $((X+70)) "$Y"; sleep 0.3; puppet move "$X" "$Y"; sleep 1; screencapture -x -R "$still" "out/grown-$v.png"; shot "moves-$v"
  cmp -s "out/still-$v.png" "out/grown-$v.png" && echo "variant $v: nothing grew" || echo "variant $v: the icon grew"
  puppet move 400 300; sleep 0.5
  awk '$2=="type"{n[$3" on "$5" "$6]++} END{for(k in n) print "  type " k ": " n[k]}' "out/trace-$v.txt" | sort; grep -v 'type 5 ' "out/trace-$v.txt" | tail -12
done
stop || true
