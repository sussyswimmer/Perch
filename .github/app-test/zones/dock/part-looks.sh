section "previews"
S=~/Stuff; mkdir -p "$S/docs" "$S/www"; for i in 1 2 3 4 5 6 7 8 9; do echo "document $i" > "$S/docs/doc$i.txt"; done
put text; start; closewin; open -a TextEdit "$S"/docs/doc[123].txt; sleep 2.5; puppet move 1500 400; P=$(tp ^TextEdit$); echo "TextEdit $P"; puppet move $P; sleep 2; shot preview3; puppet windows Perch; tiles
note "a click on a picture brings that window"; T=$(puppet center "doc1.txt" --n 0); echo "doc1 at $T"; osascript -e 'tell application "TextEdit" to get name of window 1'; puppet move $P; sleep 1; puppet move ${T}; sleep 0.4; puppet click $T; sleep 1.2; osascript -e 'tell application "TextEdit" to get name of window 1'; puppet front
puppet move 1500 400; sleep 1; puppet move $P; sleep 1.6; T=$(puppet center "doc2.txt" --n 0); puppet move $T; sleep 0.6; shot preview-close; puppet clickon "Close Window" --n 0; sleep 1.2; osascript -e 'tell application "TextEdit" to get name of every window'; shot preview-closed; puppet move 1500 400; sleep 1.2; puppet windows Perch
note "nine windows"; open -a TextEdit "$S"/docs/*.txt; sleep 2.5; puppet move $P; sleep 2.5; shot preview9; puppet windows Perch | grep -v "layer 2[07]"
note "nine windows on 1440 by 900"; puppet move 900 300; puppet mode 1440 900; sleep 3; P=$(tp ^TextEdit$); puppet move 700 400; sleep 0.5; puppet move $P; sleep 2.5; shot preview9-small; puppet windows Perch; puppet mode 1024 768; sleep 3; P=$(tp ^TextEdit$); puppet move 500 300; sleep 0.5; puppet move $P; sleep 2.5; shot preview9-tiny; puppet windows Perch; puppet mode 1920 1080; sleep 3; osascript -e 'quit app "TextEdit" saving no'
section "auto-hide"
defaults write $D autohide -bool true; put text; start; closewin; puppet move 900 500; sleep 1.5; puppet windows Perch; shot hidden; puppet move 960 1079; sleep 0.7; shot shown; puppet move 900 500; for i in 1 2 3 4 5 6; do sleep 0.2; puppet windows Perch | grep "layer 20" | sed "s/^/$i /"; done
note "hidden dock and a click at the foot of the screen"; puppet move 300 1078; sleep 1; puppet windows Perch | grep "layer 20"; puppet move 900 500; sleep 1; defaults write $D autohide -bool false
section "sizes"
for s in 36 52 72 96; do defaults write $D iconSize -float $s; put many; start; closewin; puppet move 900 400; sleep 1; echo "size $s: $(puppet windows Perch | grep 'layer 20')"; shot size-$s 0 900 1920 180; puppet key ctrl+cmd+right; sleep 1.2; echo "size $s, 36 apps: $(puppet windows Perch | grep 'layer 20')"; shot size-$s-many 0 900 1920 180; P=$(tp ^Calculator$); [ -n "$P" ] && puppet move $P; sleep 0.8; shot size-$s-hover 0 800 1920 280; done; defaults delete $D iconSize
note "many tiles on a small display"; puppet mode 1024 768; sleep 2; put many; start; closewin; puppet key ctrl+cmd+right; sleep 1.5; puppet windows Perch; shot many-1024; puppet mode 1920 1080; sleep 2
note "magnification"; put many; defaults write $D magnifyScale -float 2; start; closewin; puppet key ctrl+cmd+right; sleep 1; puppet move $(tp ^Photos$); sleep 0.8; shot magnify; defaults write $D magnify -bool false; restart; closewin; puppet key ctrl+cmd+right; sleep 1; puppet move $(tp ^Photos$); sleep 0.8; shot magnify-off; defaults delete $D magnify; defaults delete $D magnifyScale
section "icons"
W="${RUNNER_TEMP:-/tmp}/mcp"; mkdir -p "$W"; python3 - <<'P'
import sys, os
sys.argv = ["mcp", "none"]; sys.path.insert(0, ".github/app-test/zones/dock"); import mcp
w = mcp.W
mcp.gif(w + "/film.gif", 30); mcp.png(w + "/good.png", 512, 512); mcp.png(w + "/half.png", 512, 512, noise=True, cut=0.5); open(w + "/text.png", "w").write("no picture"); mcp.gif(w + "/halffilm.gif", 30, cut=0.5); open(w + "/zero.png", "w").close(); mcp.png(w + "/big.png", 16000, 16000)
P
put text; start; closewin; m "$(tp ^Calculator$)" "Customize Icon"; sleep 1.2; shot picker; puppet windows Perch
file() { puppet clickon "Choose File" ; sleep 1.5; puppet key cmd+shift+g; sleep 1; puppet type "$1"; sleep 0.5; puppet key return; sleep 1; puppet key return; sleep "${2:-2.5}"; }
for f in good.png film.gif text.png half.png halffilm.gif zero.png; do file "$W/$f"; shot icon-$f; puppet ax $D 12 | grep -A12 '"Icon' | grep StaticText | cut -c1-140; defaults read $D customIcons | tr -d '\n'; echo; done
note "a picture of 16000 by 16000"; cpu; file "$W/big.png" 0.5; for i in $(seq 1 12); do echo "$i: $(cpu) $(guard 3 puppet count "Choose File")"; sleep 1; done; shot icon-big
file "$W/film.gif" 3; closewin; puppet move 900 400; sleep 1; P=$(tp ^Calculator$); puppet move $P; for i in 1 2 3; do shot film-$i $(( ${P% *} - 60 )) $(( ${P#* } - 60 )) 120 100; sleep 0.25; done; puppet move 900 400; sleep 3; echo "at rest: $(cpu)"; ls -la "$SUP/icons" | head; restart; closewin; shot icon-kept; m "$(tp ^Calculator$)" "Reset Icon"; sleep 1; shot icon-reset; ls "$SUP/icons"
