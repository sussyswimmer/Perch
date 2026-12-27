section "right Option types the signs of other keyboards"
sign() { # layout code sign
  local s n got f; for s in 0.05 0.25 0.6; do back; n=$(keysin WinA); hand opt $s "#$2"; got=$(newkeys WinA $n); f=$(fr $T "$W")
    if [ "$got" = "KEY $2 \"$3\" " ] && [ "$f" = "$W0" ]; then pass "$1: $3 typed after $s s, the window stands still"; else fail "$1: $3 after $s s: typed [$got] window [$f]"; fi; done; }
keeps() { # layout code action
  back; hand opt 0.3 "#$2"; same "$1: key $2 still gives $3" "$(wantf "$3" "$AREA")" "$(fr $T "$W")"; }
lay_ Spanish-ISO; sign Spanish-ISO 19 @; sign Spanish-ISO 20 "#"; sign Spanish-ISO 18 "|"; sign Spanish-ISO 33 "["; sign Spanish-ISO 30 "]"; keeps Spanish-ISO 123 left; keeps Spanish-ISO 36 maximize
lay_ French; sign French 27 "}"; sign French 30 "€"; keeps French 18 firstThird; keeps French 124 right
lay_ German; sign German 37 @; sign German 28 "{"; keeps German 20 lastThird; keeps German 126 top
lay_ British; sign British 20 "#"; sign British 19 "€"; keeps British 18 firstThird; keeps British 125 bottom
lay_ PolishPro; sign PolishPro 6 "ż"; sign PolishPro 8 "ć"; keeps PolishPro 18 firstThird
back; hand opt 0.3 "#3"; sleep 1.5; echo "Polish F: full screen $(hand isset $T "$W" AXFullScreen)"; [ "$(hand isset $T "$W" AXFullScreen)" = true ] && pass "PolishPro: F still gives full screen" || fail "PolishPro: F gives no full screen, typed $(tail -1 "$OUT/WinA-keys.log")"; hand put $T "$W" AXFullScreen false >/dev/null; sleep 2
lay_ US; keeps US 18 firstThird; keeps US 19 centerThird; keeps US 20 lastThird; back; hand ring left; hand opt 0.3 "#6"; same "US: Z still takes a tile back" "$W0" "$(fr $T "$W")"
back; n=$(keysin WinA); hand opt 0.05 "#20"; echo "US, 3 within 0.05 s: typed [$(newkeys WinA $n)] window $(fr $T "$W")"
section "the note in Settings follows the keyboard"
settings Windows; lay_ Spanish-ISO; sleep 1; echo "Spanish: $(puppet find 'types a character with' | grep -o '"Right[^"]*"' | head -1)"; puppet hoveron "types a character with" >/dev/null 2>&1; sleep 0.5; shot note-spanish
for l in PolishPro French US; do lay_ $l; sleep 1.2; echo "$l: $(puppet find 'types a character with' | grep -o '"Right[^"]*"' | head -1)"; done; shot note-us; closewin
section "a password field"
wopen WinP "Secret:303,207,701,503;secret"; hand raise WinP Secret; hand state | grep -o "secure.*"
[ "$(hand state | grep -o 'secure.*')" = "secure true" ] || echo "the field does not shut the keys off"
still() { local f; f=$(fr WinP Secret); [ "$f" = "$1" ] && pass "$2" || { fail "$2: the window went to $f"; hand set WinP Secret $1; }; }
hand set WinP Secret $W0; hand raise WinP Secret; P0=$(fr WinP Secret)
for l in German Spanish-ISO US; do lay_ $l; for k in 37 19 20; do n=$(keysin WinP); hand opt 0.3 "#$k"; still "$P0" "$l: right Option and key $k in a password field, typed [$(newkeys WinP $n)]"; done; hand opt 0.6; still "$P0" "$l: right Option alone in a password field"; done
hand ring left; still "$P0" "an arrow with right Option in a password field"
shot password; echo "- and outside of it the ring is there"; back; hand state | grep -o "secure.*"; hand ring left; same "the ring after the password field" "$(wantf left "$AREA")" "$(fr $T "$W")"; hand ring z; wquit WinP
section "a Mac in Greek, on a US keyboard"
quit || force; start -AppleLanguages "(el)" >/dev/null; closewin; back; hand ring left; same "Greek: the ring" "$(wantf left "$AREA")" "$(fr $T "$W")"; hand opt 0.3 "#6"; same "Greek: Z still takes a tile back" "$W0" "$(fr $T "$W")"; quit || force; start >/dev/null; closewin
