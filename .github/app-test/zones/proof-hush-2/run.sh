# app: f7041d84198fd01a756325965a3c1a984ee3b54f 5eff81cb434703dc7e487cf5193f6d8dd342e10a
# os: macos-15 macos-26
# minutes: 25
# The icons drawn ahead for the launcher: on a display with two pixels a point, in the first seconds of Perch, on a display connected later, and what they cost. The version without them beside it.
Z="$PWD/.github/app-test/zones/proof-hush-2"; source "$Z/common.sh"; T0=$SECONDS; LIMIT=1400
room() { [ $((SECONDS-T0+$1)) -lt $LIMIT ] || { echo "NO TIME for $2"; return 1; }; }
section "ready, macOS $OSV"; echo "Perch here is $(git -C src rev-parse --short=8 HEAD); icons are drawn ahead: $(grep -c 'drawIcons(of: found' src/Sources/Perch/Launcher.swift), for each display: $(grep -c 'iconsDrawn: \[CGFloat' src/Sources/Perch/Launcher.swift)"
quit; caffeinate -dis & CAFF=$!
A=""; for t in lt nt bench pulse enter; do ( swiftc -O -swift-version 5 "$Z/$t.swift" -o "bin/$t" 2>&1 | grep -A6 error: | head -30 ) & A="$A $!"; done; wait $A
for t in lt nt bench pulse enter; do [ -x "bin/$t" ] || fail "$t was not built"; done
for k in dictation.enabled launcher.enabled launcher.guideShown clips.enabled; do defaults write $D $k -bool true; done
fine() { bin/vdisplay 1440 900 hidpi > "$OUT/vdisplay.txt" 2>&1 & VD=$!; sleep 4; cat "$OUT/vdisplay.txt"; bench mode2 1440 900; sleep 2.5; puppet screens; }
# where the fine display begins, from the top left; nothing when there is none
spot() { /usr/bin/osascript -l JavaScript -e 'ObjC.import("AppKit"); var s=$.NSScreen.screens, o="", h=s.objectAtIndex(0).frame.size.height; for (var i=0;i<s.count;i++) { var d=s.objectAtIndex(i), f=d.frame; if (d.backingScaleFactor==2) o=Math.round(f.origin.x+f.size.width/2)+" "+Math.round(h-f.origin.y-f.size.height/2) } o'; }
fine; read -r FX FY <<< "$(spot)"; echo "the middle of the fine display: ${FX:-none} ${FY:-}"; [ -n "${FX:-}" ] || fail "no display with two pixels a point"
echo "ready after $((SECONDS-T0)) s"

section "is a picture drawn ahead of use to the view that shows it"
for c in "none 2" "draw1 2" "draw2 2" "ctm2 2" "bmp2 2" "none 1" "draw1 1" "none 2" "draw1 2" "draw2 2"; do icons_new; guard 60 bench $c 24; done
echo "a new program, the pictures are still there from the one before:"; guard 60 bench none 2 24

# round NAME DISPLAY(fine|plain) : the icons are new to this Mac, Perch opens. First letters at once, or after 20 s in which nobody types.
where() { if [ "$1" = fine ]; then puppet move $FX $FY; else puppet move 960 500; fi; sleep 0.2; }
at_once() { end_; [ "${2:-}" = old ] || icons_new; where fine; open_ || return; sleep 0.4; EARLY=1 guard 70 lt words launcher alive 5 now 10 0 "$OUT/words-$1.txt"; }
after() { end_; icons_new; where "$2"; pulse 20 & local p=$!; sleep 0.3; open_ || return; work 18; wait $p; weigh "20 s after the start ($1)"; closewin; where "$2"; guard 100 lt words launcher alive 5 now 20 0 "$OUT/words-$1.txt"; }
section "words typed into the launcher"; open_; sleep 4; echo "windows of Perch after a start as at login: $(puppet windows Perch | grep -c "Perch Settings") of Settings"; end_
for i in 1 2 3 4 5; do room 330 "round $i on the fine display" || break; echo "-- round $i"; at_once fine-at-once; after fine-after fine; done
puppet key opt+space; sleep 0.8; puppet type s; sleep 1.5; guard 12 screencapture -x "$OUT/list-plain.png" "$OUT/list-fine.png"; puppet key esc; puppet key esc; weigh "after the words"
for i in 1 2; do room 280 "round $i on the plain display" || break; echo "-- plain $i"; after plain-after plain; done
section "Perch opened again, the icons are known to macOS"
for i in 1 2; do room 240 "again $i" || break; at_once known-at-once old; end_; where fine; pulse 12 & p=$!; sleep 0.3; open_; work 10; wait $p; weigh "12 s after the start, icons known"; done
section "a fine display connected later"
if room 220 "the display connected later"; then
  end_; kill $VD; wait $VD 2>/dev/null; sleep 3; puppet screens; icons_new; open_; t=$SECONDS; sleep 20; fine; read -r FX FY <<< "$(spot)"; echo "now at ${FX:-none} ${FY:-}"; alive || fail "Perch is gone"
  while [ $((SECONDS-t)) -lt 124 ]; do sleep 1; done
  where fine; puppet key opt+space; sleep 1; puppet windows Perch | grep 870x610 | head -2; work 14; puppet key opt+space; sleep 0.5; guard 100 lt words launcher alive 5 now 20 0 "$OUT/words-later-display.txt"
fi
section "end"; python3 "$Z/judge.py" | tee "$OUT/judge.txt"; end_; kill $VD $CAFF 2>/dev/null; crashes
