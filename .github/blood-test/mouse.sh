# Temporary: read by app.sh. The pointer comes to the bar while another app is in front: the icon under
# it grows, and its name is over it. Twice, as the bar turns away in between. With the first layout, as
# the one of features.sh has no tile of Finder's own.
section "the pointer on the bar"
stop || true; rm -f "$L"; open -a Finder; sleep 1; puppet move 400 300
# A Mac without a screen can be asked for less motion, and then nothing grows. Here the usual motion is what counts.
WAS=$(less_motion); echo "less motion before: $WAS"; [ "$WAS" = false ] || calm false
"$APP/Contents/MacOS/Perch" $HANDED >/dev/null 2>&1 &
sleep 6; P=$(where Finder --exact); read -r X Y <<<"${P:-960 1034}"; A=$(icon_width "$X" "$Y")
for n in 1 2; do
  puppet move $((X+70)) "$Y"; sleep 0.3; puppet move "$X" "$Y"; sleep 1; B=$(icon_width "$X" "$Y"); shot "pointer-$n"
  wider "$A" "$B" 1.3 && pass "the icon under the pointer grows, time $n" || fail "the icon under the pointer grows, time $n"
  puppet move 400 300; sleep 0.7; B=$(icon_width "$X" "$Y")
  wider "$A" "$B" 1 && pass "it goes back when the pointer leaves, time $n" || fail "it goes back when the pointer leaves, time $n"
done
stop || true; [ "$WAS" != true ] || calm true
