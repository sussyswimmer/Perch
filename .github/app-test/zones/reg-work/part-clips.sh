# The clipboard history: a text, a picture and a file copied, their cards, what a click on a card puts on the clipboard, the order, pasting by the launcher, Clear all.
IDX="$SUP/Clips/index.json"
kinds() { python3 "$Z/clips.py" "$IDX" kinds 2>/dev/null; }
first() { [ "$(kinds | cut -d'|' -f1)" = "$1" ]; }
isopen() { puppet find "Open as a window" >/dev/null 2>&1; }
hoverpill() { puppet move 700 300; puppet move 960 14; sleep 0.9; }
tab() { local i; for i in 1 2 3; do isopen && break; hoverpill; done; puppet clickon "$1" --role AXButton --exact >/dev/null || echo "  no tab $1"; sleep 0.8; }
card() { puppet find "$1" --role AXButton --exact 2>/dev/null | head -1 | sed -nE 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1/p'; }
cards() { shot "$1" 540 0 840 280; }
press() { puppet clickon "$1" --role AXButton --exact >/dev/null || echo "  no card $1"; sleep 0.6; }
# typed TEXT : a new document with this text, copied by hand
typed() { doc "$1" && puppet key cmd+a cmd+c; sleep 0.2; [ "$(pbpaste)" = "$1" ]; }
section "clipboard: a text, a picture, a file"
closewin; quit || force; rm -rf "$SUP/Clips"; defaults write $D clips.enabled -bool true; start; closewin
TX="alder leaves in the gutter"; typed "$TX" && H=1 || H=0; upto 5 first "$TX"; judge "a text copied in TextEdit is in the history" "$(yes_ alive)" $H "$(yes_ first "$TX")" "history: $(kinds)"
nt photo png 1200 800 >/dev/null; H=$(has "$(nt boardimage)" 1200x800); upto 12 first picture; judge "a copied picture is in the history" "$(yes_ alive)" "$H" "$(both "$(yes_ first picture)" "$(is "$(ls "$SUP/Clips"/*.png 2>/dev/null | grep -c .)" 1)")" "history: $(kinds)"
mkdir -p "$HOME/Garden"; echo x > "$HOME/Garden/Hedge list.txt"; nt files "$HOME/Garden/Hedge list.txt"; upto 5 first "Hedge list.txt"; judge "a copied file is in the history" "$(yes_ alive)" "$(has "$(osascript -e 'POSIX path of (the clipboard as «class furl»)' 2>&1)" "Hedge list")" "$(yes_ first "Hedge list.txt")" "history: $(kinds)"
tab Clipboard; cards clips-three; X1=$(card "Hedge list.txt"); X2=$(card Picture); X3=$(card "$TX")
judge "their cards stand in the panel, the newest first" "$(is "$(kinds)" "Hedge list.txt|picture|$TX")" "$(both "$(yes_ isopen)" "$(yes_ puppet find "Clear all" --role AXButton --exact)")" "$([ -n "$X1" ] && [ -n "$X2" ] && [ -n "$X3" ] && [ "$X1" -lt "$X2" ] && [ "$X2" -lt "$X3" ] && echo 1 || echo 0)" "from the left: file ${X1:-?}, picture ${X2:-?}, text ${X3:-?}"
press "$TX"; judge "a click on the card of the text puts it on the clipboard" "$(some "$X3")" "$(yes_ upto 3 first "$TX")" "$(is "$(pbpaste)" "$TX")" "clipboard “$(pbpaste | head -c 60)”, history: $(kinds)"
press Picture; judge "a click on the card of the picture" "$(some "$X2")" "$(yes_ upto 3 first picture)" "$(has "$(nt boardimage)" 1200x800)" "clipboard: $(nt boardimage | cut -c1-80)"
press "Hedge list.txt"; G=$(osascript -e 'POSIX path of (the clipboard as «class furl»)' 2>&1); judge "a click on the card of the file" "$(some "$X1")" "$(yes_ upto 3 first "Hedge list.txt")" "$(is "$G" "$HOME/Garden/Hedge list.txt")" "clipboard: ${G/#$HOME/~}"
away
section "clipboard: the order of pasting"
for w in "first birch" "second birch" "third birch"; do typed "$w" || echo "  “$w” was not copied"; upto 4 first "$w"; done; K=$(kinds)
judge "three texts, the last one first" 1 "$(is "$(pbpaste)" "third birch")" "$(has "$K" "third birch|second birch|first birch|")" "$K"
doc "" ; go "Clipboard History" 0.8; L=$(rows 8); echo "$L"; shot clips-launcher 500 200 920 700
O=$(printf '%s\n' "$L" | grep -oE "(first|second|third) birch" | tr '\n' ' '); judge "the launcher lists them in the same order" "$(has "$K" "third birch|second birch|first birch|")" "$(yes_ eye shown)" "$(both "$(has "$O" "third birch second birch first birch")" "$(yes_ eval 'printf "%s\n" "$L" | grep -q "[*] third birch"')")" "$O"
puppet key down; sleep 0.3; S=$(rows 9 | grep '^  \*' | head -1); puppet key return; sleep 1.2; G=$(docs); judge "Return pastes the chosen one, not the newest" "$(has "$S" "second birch")" "$(no "$(yes_ eye shown)")" "$(is "$G" "second birch")" "chosen:$S; TextEdit has “$G”"
puppet key return; puppet key cmd+v; sleep 0.6; G2=$(docs | tr '\n' '/'); judge "pasting once more gives the same again" "$(is "$G" "second birch")" "$(no "$(is "$G2" "second birch")")" "$(is "$G2" "second birch/second birch")" "“$G2”"
K=$(kinds); judge "what was pasted is now the newest, nothing is there twice" "$(is "$G" "second birch")" 1 "$(both "$(has "$K" "second birch|third birch|first birch|")" "$(is "$(printf %s "$K" | tr '|' '\n' | sort | uniq -d | grep -c .)" 0)")" "$K"
section "clipboard: Clear all"
q "Clipboard History"; puppet key return; sleep 0.8; puppet type "first birch"; sleep 0.6; S=$(rows 9 | grep '^  \*' | head -1); puppet key cmd+shift+p; sleep 0.6; lclose; lclose
pinned() { python3 -c 'import json,sys; print("|".join(x.get("text") or "?" for x in json.load(open(sys.argv[1]))["clips"] if x.get("pinned")))' "$IDX"; }
upto 3 eval '[ "$(pinned)" = "first birch" ]'; B=$(kinds); NB=$(printf %s "$B" | tr '|' '\n' | grep -c .); PB=$(ls "$SUP/Clips"/*.png 2>/dev/null | grep -c .); STAR=$(pinned); [ -n "$STAR" ] || echo "  chosen for the star:$S"
tab Clipboard; cards clips-before-clear; H=0; puppet clickon "Clear all" --role AXButton --exact && H=1; sleep 1.8; A=$(kinds); cards clips-cleared
judge "Clear all empties the history and leaves the starred one" "$(both "$(is "$STAR" "first birch")" "$([ "$NB" -ge 5 ] && echo 1 || echo 0)")" $H "$(both "$(is "$A" "first birch")" "$(some "$(card "first birch")")" "$(is "$(card "third birch")" "")")" "before: $B; after: $A"
judge "the pictures of the history go with it" "$([ "$PB" -ge 1 ] && echo 1 || echo 0)" $H "$(is "$(ls "$SUP/Clips"/*.png 2>/dev/null | grep -c .)" 0)" "$PB before, $(ls "$SUP/Clips"/*.png 2>/dev/null | grep -c .) after"
judge "the file itself stays" 1 $H "$(yes_ test -f "$HOME/Garden/Hedge list.txt")" ""; away
typed "a new leaf" && H=1 || H=0; upto 4 first "a new leaf"; judge "what is copied afterwards is kept again" 1 $H "$(is "$(kinds)" "a new leaf${A:+|$A}")" "$(kinds)"; K=$(kinds)
quit && H=1 || H=0; start; closewin; back=$(kinds); tab Clipboard; judge "the history is there after Perch is opened again" "$(has "$K" "a new leaf|")" "$(both $H "$(yes_ isopen)" "$(yes_ puppet find "Clear all" --role AXButton --exact)")" "$(both "$(is "$back" "$K")" "$(some "$(card "a new leaf")")" "$([ "$(has "$K" "first birch")" = 0 ] || some "$(card "first birch")")")" "before: $K; after: $back"; away
