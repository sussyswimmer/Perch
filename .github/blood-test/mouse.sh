# Temporary: read by app.sh. The pointer comes to the bar while another app is in front: the icon under
# it grows, and its name is over it. Twice, as the bar turns away in between. With the first layout, as
# the one of features.sh has no tile of Finder's own.
section "the pointer on the bar"
stop || true; rm -f "$L"; open -a Finder; sleep 1; puppet move 400 300
"$APP/Contents/MacOS/Perch" $HANDED >/dev/null 2>&1 &
sleep 6; P=$(where Finder --exact); read -r X Y <<<"${P:-960 1034}"
still="$((X-10)),$((Y-40)),20,12"; screencapture -x -R "$still" out/still.png
for n in 1 2; do
  puppet move $((X+70)) "$Y"; sleep 0.3; puppet move "$X" "$Y"; sleep 1
  screencapture -x -R "$still" "out/grown-$n.png"; shot "pointer-$n"
  [ -s "out/grown-$n.png" ] && ! cmp -s out/still.png "out/grown-$n.png" && echo "PASS the icon under the pointer grows, time $n" || echo "FAIL the icon under the pointer grows, time $n"
  puppet move 400 300; sleep 0.7; screencapture -x -R "$still" "out/shrunk-$n.png"
  cmp -s out/still.png "out/shrunk-$n.png" && echo "PASS it goes back when the pointer leaves, time $n" || echo "FAIL it goes back when the pointer leaves, time $n"
done
stop || true
