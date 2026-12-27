# An app that is lowered or muted, opened anew behind the lock screen.
section "sound behind the lock: ready"
[ -d "$RUNNER_TEMP/bh" ] || loopback; mkdir -p "$HOME/Applications"
make() { local b="$HOME/Applications/$1.app"; mkdir -p "$b/Contents/MacOS"; cp "bin/$2" "$b/Contents/MacOS/$1"
  printf '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.%s</string><key>CFBundleName</key><string>%s</string><key>CFBundleExecutable</key><string>%s</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>' "$1" "$1" "$1" > "$b/Contents/Info.plist"; codesign -fs - "$b" 2>&1 | tail -1; }
make Tone sound; TP="$HOME/Applications/Tone.app"; hear() { sound rms LoopIn "$1" | sed 's/.*: //'; }
mid() { python3 -c 'import sys; a=sorted(map(float,sys.argv[1:])); print(a[len(a)//2] if a else 0)' $1; }
# late LIST : the loudest half second after the first two with the app open
late() { python3 -c 'import sys; a=[float(x) for x in sys.argv[1:]]; print(max(a[-6:]) if len(a)>=6 else 9)' $1; }
top() { python3 -c 'import sys; print(max([float(x) for x in sys.argv[1:]] or [0]))' $1; }
quit; defaults write $D sound.mixer -bool true; defaults delete $D sound.levels 2>/dev/null; echo "silence: $(hear 1)"; open "$TP"; sleep 2.5; FULL=$(mid "$(hear 2)"); pkill -x Tone; sleep 1; echo "the tone without Perch: $FULL"
defaults write $D sound.levels -data "$(data "{\"$TP\":0.2}")"; lay "date:m"; open "$TP"; sleep 4; LOW=$(mid "$(hear 2)"); ask " sound awake" 3 sound; echo "  open: heard $LOW | $A"; pkill -x Tone; sleep 3
READY=$(both "$(within "$FULL" 0.1 0.3)" "$(within "$LOW" "$(calc "$FULL*0.14")" "$(calc "$FULL*0.27")")"); [ -n "${BLIND:-}" ] && READY=$(within "$FULL" 0.1 0.3)
again() { # NAME LOWEST HIGHEST STATE : the tone is opened while the Mac counts as locked, with STATE in what Perch says before
  local h n s was; was=$(pgrep -x Tone | grep -c .); ask " sound awake" 3 sound; s=$A; ( sleep 0.6; open "$TP" ) & h=$(hear 9); n=$(pgrep -x Tone | grep -c .); ask " sound awake" 3 sound; echo "  each half second: $h"; echo "  before: $s"; echo "  after: $A"
  judge "$1" "$(both "$READY" "$(has "$s" "awake=false")" "$(has "$s" "$4")" "$(is "$was" 0)")" "$(both "$(is "$n" 1)" "$(has "$A" "awake=false")")" "$(within "$(late "$h")" "$2" "$3")" "$was open before; full $FULL, heard at last $(late "$h"), loudest at the start $(top "$h")"; pkill -x Tone; sleep 3
}
section "locked, as the message of macOS says it"
tell com.apple.screenIsLocked; sleep 1; again "locked: an app at 20 % that is opened anew stays at 20 %" "$(calc "$FULL*0.12")" "$(calc "$FULL*0.28")" 'muted=[]'
tell com.apple.screenIsUnlocked; sleep 1; ask " muted " 3 "mute $TP"; echo "  $A"; ask " sound awake" 3 sound; echo "  unlocked: $A"
section "locked with the keys of macOS, at the very end"
puppet key ctrl+cmd+q; sleep 4; shot locked; again "really locked: a muted app that is opened anew stays silent" 0 0.003 'muted=["'
ask " muted " 3 "mute $TP"; echo "  $A"; again "really locked: the same app, no longer muted, is heard at 20 %" "$(calc "$FULL*0.12")" "$(calc "$FULL*0.28")" 'muted=[]'; shot locked-2
