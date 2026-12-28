# An app that is muted in the volume mixer, closed and opened again.
section "a muted app: ready"
make() { local b="$HOME/Applications/$1.app"; mkdir -p "$b/Contents/MacOS"; cp bin/sound "$b/Contents/MacOS/$1"
  printf '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.%s</string><key>CFBundleName</key><string>%s</string><key>CFBundleExecutable</key><string>%s</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>' "$1" "$1" "$1" > "$b/Contents/Info.plist"; codesign -fs - "$b" 2>&1 | tail -1; }
make Tone; TP="$HOME/Applications/Tone.app"; runs() { pgrep -x Tone | grep -c .; }
quit || force; pkill -x Tone; defaults write $D sound.mixer -bool true; defaults delete $D sound.levels 2>/dev/null; sleep 0.5
QUIET=$(mid "$(hear 1)"); open "$TP"; sleep 2.5; FULL=$(mid "$(hear 2)"); pkill -x Tone; sleep 1; echo "silence $QUIET, the tone without Perch $FULL"
LOUD=$(both "$(within "$QUIET" 0 0.003)" "$(within "$FULL" 0.1 0.3)")
section "a muted app: with Perch"
start; closewin; open "$TP"; sleep 4; H=$(mid "$(hear 2)"); judge "with nothing set the app is as loud as without Perch" "$LOUD" "$(is "$(runs)" 1)" "$(within "$H" "$(calc "$FULL*0.9")" "$(calc "$FULL*1.1")")" "$H of $FULL"
mixer Tone && M=1 || M=0; shot mixer; puppet clickon "Mute Tone" --role AXButton --exact | cut -c1-90; sleep 0.8; U=$(yes_ puppet find "Unmute Tone" --role AXButton); shot mixer-muted; closepanel; sleep 1; H=$(top "$(hear 2)")
judge "muted in the mixer it is silent" "$(both "$LOUD" $M)" "$(both $U "$(is "$(runs)" 1)")" "$(within "$H" 0 0.003)" "loudest $H of $FULL"; MUTED=$(within "$H" 0 0.003)
pkill -x Tone; sleep 3; was=$(runs); ( sleep 0.6; open "$TP" ) & L=$(hear 9); H=$(late "$L"); echo "  each half second: $L"
# The app plays all the while: it is heard as soon as it is no longer muted, without being opened again.
P1=$(pgrep -x Tone | head -1); mixer Tone && M=1 || M=0; shot mixer-again; K=$(yes_ puppet find "Unmute Tone" --role AXButton); puppet clickon "Unmute Tone" --role AXButton --exact | cut -c1-90; sleep 1; closepanel; sleep 0.8; B=$(mid "$(hear 2)"); P2=$(pgrep -x Tone | head -1)
judge "a muted app that is opened again stays silent" "$(both "$LOUD" $U "$MUTED" "$(is "$was" 0)")" "$(both "$(some "$P1")" "$(is "$P1" "$P2")" "$(within "$B" "$(calc "$FULL*0.5")" 0.4)")" "$(within "$H" 0 0.003)" "heard at last $H, loudest at the start $(top "$L"), full $FULL; heard once it was no longer muted: $B"
judge "the mixer shows it as muted" "$(both $U "$(is "$was" 0)")" $M $K ""
judge "and it is as loud as before once it is no longer muted" "$(both "$LOUD" $K)" "$(is "$P1" "$P2")" "$(within "$B" "$(calc "$FULL*0.9")" "$(calc "$FULL*1.1")")" "$B of $FULL"
pkill -x Tone; sleep 1; quit
if room 40 "an app at 20 percent"; then
  section "an app at 20 percent, Perch opened again"
  defaults write $D sound.levels -data "$(printf '{"%s":0.2}' "$TP" | xxd -p | tr -d '\n')"; start; closewin; open "$TP"; sleep 4; H=$(mid "$(hear 2)")
  judge "an app at 20 percent is that quiet after Perch and the app were opened again" "$LOUD" "$(is "$(runs)" 1)" "$(within "$H" "$(calc "$FULL*0.14")" "$(calc "$FULL*0.27")")" "$H of $FULL"; pkill -x Tone; quit
fi
defaults delete $D sound.levels 2>/dev/null; defaults write $D sound.mixer -bool false
