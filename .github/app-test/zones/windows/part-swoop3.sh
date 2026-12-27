sed '/^wquit WinA WinB/,$d' $Z/part-swoop2.sh > /tmp/swoop-build.sh; source /tmp/swoop-build.sh; [ -d src/build/Perch.app ] || return 0
section "Swoop with Perch's settings closed"
shut() { local i; for i in 1 2 3 4; do puppet windows Perch | grep -q "Perch Settings" || return 0; open -b dev.perch.Perch; sleep 1; puppet front; closewin; sleep 0.6; done; return 1; }
shut && echo "settings are closed" || fail "settings stay open, what follows says nothing"
wquit WinA; wopen WinA "Alpha one:300,200,700,500"; puppet windows Perch | head -4
n=$(downs); turns '[{"calls":[{"name":"left_click","input":{"coordinate":[900,400]}}]},{"text":"Over."}]'; say "click it"; await "Over." 8; sleep 0.5; echo "click at 900,400: $(( $(downs)-n )) clicks in WinA"; asked
open -a Safari http://localhost:8099/page; sleep 8; hand set Safari "*" 100 60 1200 800; sleep 1; shut; puppet front
AXAPP=Safari puppet ax Safari 30 | grep -iE "AXText(Area|Field)" | cut -c1-120 | head -8
W1=$(mid "Password" --role AXTextField); X=${W1%,*}; Y=${W1#*,}; echo "password field at $W1"
turns "[{\"calls\":[{\"name\":\"left_click\",\"input\":{\"coordinate\":[$((X-200)),$((Y+87))]}},{\"name\":\"type\",\"input\":{\"text\":\"hello\\n\"}}]},{\"text\":\"Over.\"}]"; say "write it"; sleep 4; box 4; shot message; hits 2; puppet key esc; sleep 2; echo "after no:"; hits 2; asked; await "Over." 5; sleep 1
for card in "4111 1111 1111 1111" "4111 1111 1111 1111 12/29 123" "4111.1111.1111.1111" "4111111111111111"; do C=$(mid "Card number" --role AXTextField); turns "[{\"calls\":[{\"name\":\"left_click\",\"input\":{\"coordinate\":[$C]}},{\"name\":\"type\",\"input\":{\"text\":\"$card\"}}]},{\"text\":\"Over.\"}]"; say "the card"; sleep 4; echo "card \"$card\": $(box 4 | grep -E 'Static|Button' | cut -c1-140)"; hits 1; puppet key esc; sleep 1.5; asked; await "Over." 4; sleep 1; done; shot card
turns "[{\"calls\":[{\"name\":\"left_click\",\"input\":{\"coordinate\":[$W1]}},{\"name\":\"type\",\"input\":{\"text\":\"secret\"}}]},{\"text\":\"Over.\"}]"; say "sign in"; await "Over." 8; hits 1; asked
crashes; quit || force; kill $STUB; rm -rf src/build
