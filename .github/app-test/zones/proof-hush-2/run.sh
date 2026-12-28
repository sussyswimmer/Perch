# app: 4905804c8ee6135b8d2956c36423a5ea4d3e0036 9d1b81214687789856d7bb4192dd2074a2a3fb9f
# os: macos-26
# minutes: 25
# The icons drawn ahead for the launcher: on a display with two pixels a point, in the first seconds of Perch, on a display connected later, and what they cost. The version without them beside it.
Z="$PWD/.github/app-test/zones/proof-hush-2"; source "$Z/common.sh"; T0=$SECONDS; LIMIT=1400
room() { [ $((SECONDS-T0+$1)) -lt $LIMIT ] || { echo "NO TIME for $2"; return 1; }; }
section "ready, macOS $OSV"; echo "Perch here is $(git -C src rev-parse --short=8 HEAD); icons are drawn ahead: $(grep -c 'shared.drawIcons(' src/Sources/Perch/Launcher.swift), for each display kind: $(grep -c 'iconsDrawn: \[CGFloat' src/Sources/Perch/Launcher.swift)"
quit; caffeinate -dis & CAFF=$!
A=""; for t in lt nt bench pulse enter; do ( swiftc -O -swift-version 5 "$Z/$t.swift" -o "bin/$t" 2>&1 | grep -A6 error: | head -30 ) & A="$A $!"; done; wait $A
for t in lt nt bench pulse enter; do [ -x "bin/$t" ] || fail "$t was not built"; done
for k in dictation.enabled launcher.enabled launcher.guideShown clips.enabled; do defaults write $D $k -bool true; done
fine() { bin/vdisplay 1440 900 hidpi > "$OUT/vdisplay.txt" 2>&1 & VD=$!; sleep 4; cat "$OUT/vdisplay.txt"; bench mode2 1440 900; sleep 2.5; puppet screens; }
# where the fine display begins, from the top left; nothing when there is none
spot() { /usr/bin/osascript -l JavaScript -e 'ObjC.import("AppKit"); var s=$.NSScreen.screens, o="", h=s.objectAtIndex(0).frame.size.height; for (var i=0;i<s.count;i++) { var d=s.objectAtIndex(i), f=d.frame; if (d.backingScaleFactor==2) o=Math.round(f.origin.x+f.size.width/2)+" "+Math.round(h-f.origin.y-f.size.height/2) } o'; }
fine; read -r FX FY <<< "$(spot)"; echo "the middle of the fine display: ${FX:-none} ${FY:-}"; [ -n "${FX:-}" ] || fail "no display with two pixels a point"
echo "ready after $((SECONDS-T0)) s"

# round NAME DISPLAY(fine|plain) : the icons are new to this Mac, Perch opens. First letters at once, or after 20 s in which nobody types.
where() { if [ "$1" = fine ]; then puppet move $FX $FY; else puppet move 960 500; fi; sleep 0.2; }
at_once() { end_; [ "${2:-}" = old ] || icons_new; where fine; open_ || return; sleep 0.4; EARLY=1 guard 70 lt words launcher alive 5 now 10 0 "$OUT/words-$1.txt"; }
after() { end_; icons_new; where "$2"; pulse 20 & local p=$!; sleep 0.3; open_ || return; work 18; wait $p; weigh "20 s after the start ($1)"; closewin; where "$2"; guard 100 lt words launcher alive 5 now 20 0 "$OUT/words-$1.txt"; }
section "words typed into the launcher"; open_; sleep 4; echo "windows of Perch after a start as at login: $(puppet windows Perch | grep -c "Perch Settings") of Settings"; end_
for i in 1 2 3; do room 330 "round $i on the fine display" || break; echo "-- round $i"; at_once fine-at-once; after fine-after fine; done
for i in 1 2 3; do room 200 "round $i on the plain display" || break; echo "-- plain $i"; after plain-after plain; done
section "a fine display connected later: Perch started without it, the first words after it came are typed there"
gone_() { kill $VD; wait $VD 2>/dev/null; sleep 3; }
for i in 1 2 3; do
  room 160 "the display connected later" || break; echo "-- later $i"; end_; gone_; echo "displays: $(puppet screens | wc -l)"; icons_new; open_; work 22; M=$(makers); fine > "$OUT/later.txt" 2>&1; tail -1 "$OUT/later.txt"; read -r FX FY <<< "$(spot)"; echo "now at ${FX:-none} ${FY:-}"; alive || fail "Perch is gone"
  echo "LATER the makers of icons worked $(awk -v a="$M" -v b="$(makers)" 'BEGIN {printf("%.1f", b - a)}') s while the display came"; work 18; where fine; guard 100 lt words launcher alive 5 now 12 0 "$OUT/words-later-display.txt"
done
section "end"; python3 "$Z/judge.py" | tee "$OUT/judge.txt"; end_; kill $VD $CAFF 2>/dev/null; crashes
