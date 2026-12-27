# Temporary: hidden files, the closed Finder window, the shelf, the music looks, the clipboard.
part_hidden() {
  section "Show or Hide Hidden Files with a value from Terminal"; mkdir -p ~/hid; echo a > ~/hid/plain.txt; echo b > ~/hid/.secret.txt; local v k s w before now t
  one_() { # VALUE-ARGS KIND TITLE AFTER
    defaults write com.apple.finder AppleShowAllFiles $1; killall Finder; sleep 2.5; k=$(kindof com.apple.finder AppleShowAllFiles); before=$(defaults read com.apple.finder AppleShowAllFiles); open ~/hid; sleep 1.5; shot "hidden-$4-before" 0 0 1920 1080; t=0; go "Show or Hide Hidden Files" 1 && t=1; s=$(eye said); sleep 2; now=$(defaults read com.apple.finder AppleShowAllFiles); w=$(kindof com.apple.finder AppleShowAllFiles); open ~/hid; sleep 1.5; shot "hidden-$4-after"
    judge "stored as “$1” ($k): one press switches" $(is "$k" "$2") $(( t == 1 && $(is "$w" boolean) )) $(( $(has "$s" "$3") && $(is "$now" "$4") )) "it was $before, is $now, $s"; }
  one_ "YES" string "Hidden files are hidden" 0; one_ "-bool false" boolean "Hidden files are showing" 1; one_ "-string true" string "Hidden files are hidden" 0; one_ "-string NO" string "Hidden files are showing" 1
  defaults delete com.apple.finder AppleShowAllFiles; killall Finder; sleep 1.5
}
fwins() { eye wins Finder | grep -c "hid" ; }
part_reopen() {
  section "Reopen Closed Finder Window"; local a b s t
  closeone() { open ~/hid; sleep 1.5; open -a Finder; sleep 0.6; a=$(fwins); puppet key cmd+w; sleep 0.8; b=$(fwins); echo "  windows of the folder: $a, after closing $b ($(puppet front))"; }
  defaults read $D finder.reopenTab 2>/dev/null || echo "  the switch was never touched"
  closeone; t=0; go "Reopen Closed Finder Window" 0.8 && t=1; s=$(eye said); shot reopen-off 560 0 800 160; judge "with its switch off it says so and names the switch" $(( a > 0 && b < a )) $t $(( $(has "$s" "Reopening windows is off") && $(has "$s" "Turn on ⇧⌘T in Settings, Finder") && $(is "$(fwins)" "$b") )) "$s"
  hand read "$OUT/$(printf %03d $N)-reopen-off.png"
  room 40 "with the switch on" || return; quit || force; defaults write $D finder.reopenTab -bool true; hstart || return; closewin
  closeone; t=0; go "Reopen Closed Finder Window" 0.8 && t=1; sleep 1; s=$(fwins); judge "with its switch on the launcher brings the window back" $(( a > 0 && b < a )) $t $(( s > b )) "windows of the folder $a, after closing $b, then $s"
  closeone; open -a Finder; sleep 0.6; puppet key cmd+shift+t; sleep 1.6; s=$(fwins); judge "with its switch on the keys Shift-Command-T bring it back" $(( a > 0 && b < a )) $(is "$(puppet front)" Finder) $(( s > b )) "windows of the folder $a, after closing $b, then $s"
  puppet key cmd+w; quit || force; defaults delete $D finder.reopenTab; hstart
}
SHELFOUT="$SUP/Shelf Output"; T="$HOME/Shelf"
put() { quit || force; python3 - "$@" <<'PY'
import plistlib, subprocess, sys
d = plistlib.loads(subprocess.run(["defaults", "export", "dev.perch.Perch", "-"], capture_output=True).stdout); d["shelf"] = sys.argv[1:]
subprocess.run(["defaults", "import", "dev.perch.Perch", "-"], input=plistlib.dumps(d))
PY
hstart >/dev/null; hoverpill; tab Shelf; }
onshelf() { defaults export $D - | python3 -c 'import plistlib,sys;d=plistlib.loads(sys.stdin.buffer.read());print(len(d.get("shelf",[])), "|".join(p.split("/")[-1][:24] for p in d.get("shelf",[])))'; }
made() { ls "$SHELFOUT" 2>/dev/null | tr '\n' '|'; }
# texts_ SECONDS FILE : what the panel says meanwhile
part_shelf() {
  section "the shelf: Convert and Remove BG"; mkdir -p "$T"; nt image "$T/turned.jpg" 600 400 6 - - >/dev/null; local i M s n x; for i in 1 2 3 4 5; do nt image "$T/pic$i.jpg" 300 200 1 - - >/dev/null; done; nt image "$T/person.png" 600 600 1 - person >/dev/null
  M=$(python3 -c "print('m'*246)"); cp "$T/pic1.jpg" "$T/$M.jpg"; ls "$T" | cut -c1-40 | tr '\n' ' '
  conv() { tab Shelf; puppet clickon Convert --role AXButton --exact >/dev/null || return 1; sleep 0.7; nt texts 6 > "$PWD/said.txt" & local tp=$!; nt menu "Convert to PNG" | cut -c1-120 || { kill $tp; return 1; }; [ -n "${1:-}" ] && { sleep 1.4; shot "$1" 540 0 840 300; }; wait $tp; }
  rm -rf "$SHELFOUT"; put "$T/turned.jpg" "$T/pic1.jpg" "$T/pic2.jpg" "$T/pic3.jpg" "$T/pic4.jpg" "$T/pic5.jpg" "$T/$M.jpg"; n=0; conv convert-failed && n=1; s=$(cat said.txt); x=$(ls "$SHELFOUT" | wc -l | tr -d ' '); echo "$s" | tail -12
  judge "Convert names the picture it could not write" $(is "$(ls "$T" | grep -c "^mmmmm")" 1) $(( n == 1 && x == 6 )) $(( $(has "$s" "Convert: 6 on the shelf") && $(has "$s" "“mmmmmmmmmm…mmmmmm.jpg” did not work") )) "made $x: $(made)"
  rm -rf "$SHELFOUT"; put "$T/turned.jpg"; conv; local first second; first=$(made); sleep 1; conv; second=$(made); echo "  first $first then $second, on the shelf $(onshelf)"; judge "Convert twice does not convert its own results" $(is "$first" "turned.png|") $(( $(has "$second" "turned 2.png") )) $(is "$second" "turned 2.png|turned.png|") "first $first, then $second"
  room 60 "Remove BG" || return; bg() { tab Shelf; puppet clickon "Remove BG" --role AXButton --exact >/dev/null || return 1; for i in $(seq 1 40); do sleep 0.3; [ "$(ls "$SHELFOUT" 2>/dev/null | wc -l)" -gt "$1" ] && break; done; sleep 1; }
  rm -rf "$SHELFOUT"; put "$T/person.png"; bg 0; first=$(made); shot removebg 540 0 840 300; if [ -z "$first" ]; then v VOID "Remove BG twice: this Mac finds nothing to cut out ($(nt texts 1 | tail -2 | tr '\n' ' '))"; else bg 1; second=$(made); judge "Remove BG twice does not take its own results" $(is "$first" "person cutout.png|") $(has "$second" "person cutout 2.png") $(is "$second" "person cutout 2.png|person cutout.png|") "first $first, then $second"; fi
  puppet move 330 760; sleep 0.8
}
part_looks() {
  section "music looks saved by 0.19.0"; quit || force; defaults write $D music.cardStyle glow; defaults write $D music.floatStyle glow; defaults write $D lockScreen.style glow; defaults write $D music.playerStyle glow; local a b s; a="$(defaults read $D music.cardStyle) $(defaults read $D music.floatStyle) $(defaults read $D lockScreen.style) $(defaults read $D music.playerStyle)"; hstart || return; b="$(defaults read $D music.cardStyle) $(defaults read $D music.floatStyle) $(defaults read $D lockScreen.style) $(defaults read $D music.playerStyle)"
  judge "the old names become the new one, the full screen look stays" $(is "$a" "glow glow glow glow") $(is "$(alive && echo yes)" yes) $(is "$b" "artSide artSide artSide glow") "$a then $b"
  pane_ "Now Playing"; s=$(puppet ax $D 40 | grep -i "PopUp\|Art Beside\|Record in Its\|Glow" | cut -c1-140); echo "$s"; shot looks-settings; puppet scroll 1100 600 -12 2>/dev/null; sleep 0.8; shot looks-settings-2; s="$s$(puppet ax $D 40 | grep -i "PopUp\|Art Beside\|Record in Its\|Glow" | cut -c1-140)"
  judge "Settings shows Art Beside and Record in Its Sleeve" $(is "$(puppet windows Perch | grep -c "Perch Settings")" 1) 1 $(( $(has "$s" "Art Beside") && $(has "$s" "Record in Its Sleeve") && $(no $(has "$s" "Glow")) )) "Glow named: $(has "$s" Glow)"
  puppet axpress "Open the Full-Screen Player" | tail -1 | cut -c1-90; sleep 1.8; shot looks-full; puppet key esc; sleep 0.8; closewin
}
part_snaps() { section "pictures of the music looks"; quit || force; mkdir -p "$OUT/snap"; local w; for w in music-cards player-glow; do guard 60 "$P" --snapshot "$OUT/snap" --demo-media --shots $w > "$OUT/snap-$w.txt" 2>&1; done; ls "$OUT/snap" | tr '\n' ' '; hstart; }
part_clips() {
  section "the clipboard: three texts, then quit at once"; local k c n x; for k in 1 2 3; do alive || hstart; nt closeall >/dev/null; wopen WinA "Alpha one:500,150,900,700"; wfront WinA; echo "  in front: $(puppet front)"; x=0; for n in one two three; do eye say "Clip $n of round $k"; sleep 0.75; [ "$(eye get)" = "Clip $n of round $k" ] && x=$((x+1)); done; quit || { force; echo "  it had to be stopped"; }; c=$(python3 -c "
import json,sys
print('|'.join((x.get('text') or '')[:40] for x in json.load(open(sys.argv[1]))['clips'][:6]))" "$SUP/Clips/index.json" 2>/dev/null); hstart; judge "round $k: all three texts are kept" $(is $x 3) $(alive && echo 1 || echo 0) $(( $(has "$c" "Clip one of round $k") && $(has "$c" "Clip two of round $k") && $(has "$c" "Clip three of round $k") )) "$c"; done
}
# a made-up player that says it is Spotify: the card in the panel and the full-screen player, with what 0.19.0 saved
player() {
  local a="$APPS/Spotify.app"; mkdir -p "$a/Contents/MacOS" "$a/Contents/Resources"; cp bin/song "$a/Contents/MacOS/Spotify"; cp "$Z/song.sdef" "$a/Contents/Resources/song.sdef"
  cat > "$a/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleName</key><string>Spotify</string><key>CFBundleIdentifier</key><string>com.spotify.client</string><key>CFBundleExecutable</key><string>Spotify</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>NSAppleScriptEnabled</key><true/><key>OSAScriptingDefinition</key><string>song.sdef</string><key>NSPrincipalClass</key><string>NSApplication</string></dict></plist>
P
  codesign -s - --force "$a" 2>/dev/null; /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$a"; rm -f /tmp/song.txt /tmp/heard.txt; guard 20 open -a "$a"; sleep 3
  local u="$HOME/Library/Application Support/com.apple.TCC/TCC.db"; sudo sqlite3 "$u" "DELETE FROM access WHERE service='kTCCServiceAppleEvents' AND client='dev.perch.Perch' AND indirect_object_identifier='com.spotify.client'; INSERT INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCServiceAppleEvents','dev.perch.Perch',0,2,3,1,NULL,NULL,0,'com.spotify.client',NULL,0,$(date +%s));" 2>&1 | head -2; killall tccd 2>/dev/null; sleep 1
  echo "  the made-up player says: $(cat /tmp/song.txt 2>&1)"
}
# card NAME STYLE PLAYERSTYLE : both looks as they were saved, on the screen. The panel has the one widget for music
card() {
  quit || force; local k; for k in music.cardStyle music.floatStyle lockScreen.style; do defaults write $D $k "$2"; done; defaults write $D music.playerStyle "$3"; mkdir -p "$SUP"; echo '[{"id":"M1","kind":"music","size":"medium"}]' > "$SUP/notch.json"; hstart || return 1; closewin
  hoverpill; tab Widgets; sleep 2.2; shot "music-$1-card" 480 0 960 420; CARD="$OUT/$(printf %03d $N)-music-$1-card.png"; READ=$(letters "$CARD"); puppet move 330 760; sleep 0.8
  FULL=""; pane_ "Now Playing"; puppet axpress "Show the Floating Player" | tail -1 | cut -c1-90; sleep 1.4; shot "music-$1-float" 1500 0 420 460; FLOAT=$(letters "$OUT/$(printf %03d $N)-music-$1-float.png"); if puppet axpress "Open the Full-Screen Player" | tail -1 | cut -c1-90; then sleep 2.4; shot "music-$1-full"; FULL="$OUT/$(printf %03d $N)-music-$1-full.png"; puppet key esc; sleep 1; closewin; fi
}
part_music() {
  section "music looks: a real card with what 0.19.0 saved"; local a b c fa fb r; player
  card saved-glow glow glow; a=$CARD; fa=$FULL; r=$READ; judge "the card shows the song" $(is "$(pgrep -x Spotify | wc -l | tr -d ' ')" 1) $([ -f "$a" ] && echo 1 || echo 0) $(has "$r" "WeightlessTest") "macOS reads: $(echo "$r" | cut -c1-160)"; judge "the floating player shows the song" $(is "$(pgrep -x Spotify | wc -l | tr -d ' ')" 1) $(has "$(puppet windows Perch)" "240x368") $(has "$FLOAT" "WeightlessTest") "macOS reads: $(echo "$FLOAT" | cut -c1-160)"; touch /tmp/asksong; sleep 1.5; echo "  Perch hears: $(cat /tmp/heard.txt 2>&1)"
  room 40 "Art Beside" || return; card artside artSide glow; b=$CARD
  room 40 "Record" || return; card record vinyl vinyl; c=$CARD; fb=$FULL
  local same other; same=$(nt same "$a" "$b" | head -1); other=$(nt same "$a" "$c" | head -1); judge "a card saved as Glow looks like Art Beside, and not like Record" $(has "$r" "WeightlessTest") $([ -f "$b" ] && [ -f "$c" ] && echo 1 || echo 0) $(( $(num "$(echo "$same" | grep -oE '[0-9]+' | head -1)" 999999) * 4 < $(num "$(echo "$other" | grep -oE '[0-9]+' | head -1)" 0) )) "with Art Beside: $same; with Record: $other"
  [ -n "$fa" ] && [ -n "$fb" ] && echo "  full screen, saved Glow and Record: $(nt same "$fa" "$fb" | head -1)"
  pkill -x Spotify; quit || force; rm -f "$SUP/notch.json"; for r in music.cardStyle music.floatStyle lockScreen.style music.playerStyle; do defaults delete $D $r 2>/dev/null; done; hstart
}
