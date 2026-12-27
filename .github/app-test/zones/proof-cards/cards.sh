# The cards: every spot takes the click, the globe names and zooms, and they look as before.
T="dotClock:m,date:m,weather:m,timeConverter:m,cpu:m,ram:c,network:c,disk:c,events:m,digitalClock:c,monthGrid:c,daysLeft:c,topCPU:m"
FOUR="Europe/Oslo|Oslo|59.92|10.75,Europe/London|London|51.50|-0.12,America/New_York|New York|40.75|-73.98,Asia/Tokyo|Tokyo|35.69|139.75"
defaults write $D weatherCity -string "Zürich"; defaults write $D world.cities -string "$FOUR"
section "looks, nothing behind"
lay "$T"; for k in dotClock:m date:m weather:m cpu:m; do over $k "look-${k%:*}"; done; dump; echo "system card: $(box 690 680 1130 1000 | cut -c1-300)"
section "a window of another program behind"
cards behind >> $LOG & BACK=$!; sleep 2; echo "front: $(puppet front)"; through "with no card open" 1200 700
over dotClock:m b-clock; echo "clock card, 326..930 x 709..1001"; cards map 318 701 942 1009 8 $CARD
over date:m b-date; echo "date card, 326..730 x 787..1001"; cards map 318 779 742 1009 8 $CARD
over weather:m; echo "weather card"; cards map 480 713 824 1009 8 $CARD | grep ' = '; took "weather, beside the name" 700 735; took "weather, between two fields" 591 850
over cpu:m; echo "system card"; cards map 690 675 1130 1009 8 $CARD | grep ' = '; took "system, left" 712 800; took "system, middle" 905 850; low b-system; took "system, the foot" 900 995
section "date card: the arrows and the empty places"
over date:m
for s in "glyph 705 811" "corner 698 804" "foot 706 818" "right 712 811"; do set -- $s; A=$(month); took "arrow, $1" $2 $3; B=$(month); [ -n "$B" ] && [ "$A" != "$B" ] && pass "arrow, $1: $A to $B" || fail "arrow, $1: $A stays '$B'"; done
for s in "head 500 811" "foot 430 960" "field 430 850" "edge 331 900" "between-days 559 892" "last-line 600 998"; do set -- $s; took "date card, $1" $2 $3; done; low b-date-after
clear_; puppet type "z"; sleep 0.3; echo "a letter after clicks on an empty card goes to: '$(got)' (front $(puppet front))"
section "clock card: Add city, the cross, clicks beside the card"
over dotClock:m; took "clock card, empty" 480 740; took "Add city, beside the words" 600 974; clear_; puppet type "kathmandu"; sleep 0.8; low b-typed; if [ -s $LOG ]; then fail "typed letters reach the window behind: $(got)"; else pass "typed letters stay in the card"; fi
puppet key return; sleep 0.9; [ "$(first)" = Kathmandu ] && pass "found: $(cities)" || fail "cities: $(cities)"
puppet find "Add city" --role AXTextField && pass "the search field has a name" || fail "the search field has no name"
over dotClock:m; puppet move 420 900 12; sleep 0.8; read -r X Y < <(puppet center "Remove " | head -1); N1=$(cities | tr -cd '[' | wc -c); took "the cross of a city" ${X:-487} ${Y:-877}; sleep 0.6; N2=$(cities | tr -cd '[' | wc -c); [ $N2 -lt $N1 ] && pass "removed: $(cities)" || fail "not removed: $(cities)"
over dotClock:m; through "right of the card" 1000 900; over dotClock:m; through "over the card" 600 690; over dotClock:m; through "left of the card" 200 900; over dotClock:m; through "in the hollow of the shoulder" 946 972; sleep 1; open_ && fail "the card stays after the pointer left" || pass "the card has gone"
over dotClock:m; puppet click 600 974; sleep 0.4; through "right of the card while its field is in use" 1000 900; sleep 1; open_ && note "card still open after that click" || pass "the card closed"
section "globe: names"
over dotClock:m; echo "pointer on the tile: '$(hint)'"; clear_
for p in "798 843" "760 800" "830 790" "760 880" "850 840"; do puppet move $p 20; sleep 0.5; G=$(hint); case "$G" in ""|Click*) fail "$p: '$G'";; *) pass "$p: '$G'";; esac; done; low g-named
for p in "798 800" "840 870" "742 850"; do puppet move $p 12; sleep 0.5; G=$(hint); puppet click $p; sleep 1; C=$(first); case "$G" in "$C "*) pass "$p named '$G', the click took $C";; *) fail "$p named '$G', the click took '$C'";; esac; done
section "globe: zoom"
pin() { shot "$1" 0 620 1920 460 >/dev/null; echo "  $1: $(cards pin "$(ls "$OUT"/*-"$1".png | tail -1)" 691 112 905 336)  names '$(hint)'"; }
defaults write $D world.cities -string "$FOUR"; over dotClock:m; puppet move 798 843 20; sleep 0.5; pin z0
puppet scroll 798 843 -60; sleep 0.5; pin z-minus60; puppet scroll 798 843 -60; sleep 0.5; pin z-minus120; for i in 1 2 3; do puppet scroll 798 843 -120; done; sleep 0.5; pin z-minus480
for i in 1 2 3; do puppet scroll 798 843 60; done; sleep 0.5; pin z-back180; for i in 1 2 3 4 5; do puppet scroll 798 843 160; done; sleep 0.5; pin z-plus-all
cards wheel 798 843 2; sleep 0.5; pin w-plus2; cards wheel 798 843 -4; sleep 0.5; pin w-minus4; cards wheel 798 843 20; cards wheel 798 843 -3; sleep 0.5; pin w-minus3
[ -s $LOG ] && fail "the window behind got $(got | cut -c1-200)" || pass "no turn of the wheel reached the window behind"
for p in "770 820" "830 870"; do puppet move $p 12; sleep 0.5; G=$(hint); puppet click $p; sleep 1; C=$(first); case "$G" in "$C "*) pass "nearer, $p named '$G', the click took $C";; *) fail "nearer, $p named '$G', the click took '$C'";; esac; done
defaults write $D world.cities -string "$FOUR"; puppet move 420 930 15; sleep 0.6; pin left0; case "$(hint)" in Click*) pass "off the globe the line says what to do";; *) fail "off the globe: '$(hint)'";; esac
puppet scroll 420 930 -240; puppet scroll 420 930 120; sleep 0.5; pin left1
section "globe: drag, and the wheel elsewhere"
over dotClock:m; puppet drag 798 843 850 825 0.4 0.1; sleep 0.6; pin dragged; case "$(hint)" in ""|Click*) fail "after a drag no name: '$(hint)'";; *) pass "after a drag: '$(hint)'";; esac
away; kill $BACK; wait $BACK 2>/dev/null
settings Behavior >/dev/null; row() { puppet find "Widgets open into" | head -1 | grep -oE '\[[0-9,-]+ '; }
over dotClock:m; puppet click 600 974; sleep 0.4; puppet drag 798 843 1100 600 0.6 0.1; sleep 0.4; open_ && echo "card still open" || echo "card closed"; A=$(row); puppet scroll 1100 600 -240; sleep 0.6; B=$(row); [ -n "$B" ] && [ "$A" != "$B" ] && pass "after a drag that ends off the card Settings scrolls: $A to $B" || fail "Settings does not scroll: $A $B"; shot s-after-drag
puppet key esc; puppet move 1100 600; sleep 1.5; open_ && note "the card is still open"; A=$(row); puppet scroll 1100 600 120; sleep 0.6; B=$(row); [ "$A" != "$B" ] && pass "and once the card is gone: $A to $B" || fail "Settings does not scroll without a card: $A $B"; nosettings
section "the card of the time converter"
over timeConverter:m; read -r X Y < <(pos timeConverter:m); puppet move $((X+170)) 843 15; sleep 0.5; G=$(hint $((X+56)) $((X+290))); case "$G" in ""|Click*) fail "converter: '$G'";; *) pass "converter: '$G'";; esac; puppet scroll $((X+170)) 843 -120; sleep 0.4; low conv-zoomed
echo "resting on the globe"; A=$(ps -o time= -p $(pid)); sleep 15; echo "CPU time $A -> $(ps -o time= -p $(pid)) in 15 s"; away; sleep 0.6; open_ && fail "a card is left open" || pass "no card left"
section "a floating card"
cards behind >> $LOG & BACK=$!; sleep 1; lay "dotClock:m,weather:c"; puppet click 1500 300; read -r X Y < <(pos dotClock:m); L=$((X-302)); over dotClock:m f-clock; echo "floating, $L..$((L+604)) x 701..993"; cards map $((L-8)) 693 $((L+612)) 1001 8 $CARD | grep ' = '
took "floating, beside the words" $((L+274)) 966; clear_; puppet type "suva"; sleep 0.7; puppet key return; sleep 0.9; [ "$(first)" = Suva ] && [ ! -s $LOG ] && pass "floating: $(cities)" || fail "floating: $(cities), behind got '$(got)'"
over dotClock:m; puppet move $((L+472)) 835 15; sleep 0.5; G=$(hint $((L+355)) $((L+590))); case "$G" in ""|Click*) fail "floating: '$G'";; *) pass "floating: '$G'";; esac; low f-named; kill $BACK; wait $BACK 2>/dev/null
LOOK=Ocean lay "dotClock:m,weather:c"; over dotClock:m look-ocean-floating
section "other looks"
defaults write $D world.cities -string "$FOUR"
for l in Light Butter Ocean; do LOOK=$l lay "$T"; over dotClock:m "look-$l-clock"; over date:m "look-$l-date"; [ $l = Light ] && over cpu:m "look-$l-system"; done
section "the music card"
python3 - <<'P'
import wave,math,struct
w=wave.open("/tmp/Test Tone.wav","w"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(8000)
w.writeframes(b"".join(struct.pack("<h",int(3000*math.sin(i/6))) for i in range(8000*240))); w.close()
P
state() { dump; python3 $PZ/cardax.py button Play Pause; }
lay "music:m,music:w,dotClock:m,date:m,cpu:m,weather:m"; open -a Music; sleep 6; AXAPP=Music puppet clickon "Start Listening" | cut -c1-80; sleep 3; open -a Music "/tmp/Test Tone.wav"; sleep 5
cards behind >> $LOG & BACK=$!; sleep 1.5; over music:m m0; read -r _ X Y < <(state); echo "in the card: $(state)"; X=${X:-665}; Y=${Y:-969}
for d in "0 0" "-14 -12" "14 12" "0 14"; do set -- $d; A=$(state); A=${A%% *}; took "music, $1,$2 from the middle of the button" $((X+$1)) $((Y+$2)); sleep 1.2; B=$(state); B=${B%% *}; [ "$A" != "$B" ] && [ -n "$B" ] && pass "the button goes from $A to $B" || fail "the button stays $A"; done; low m1
kill $BACK; wait $BACK 2>/dev/null; pkill -x Music
