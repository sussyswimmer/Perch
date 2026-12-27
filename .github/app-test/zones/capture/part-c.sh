# Temporary: a volume for each app.
section "sound: the devices"
sudo spctl --status; csrutil status; swiftc -O -swift-version 5 "$Z/sound.swift" -o bin/sound 2>&1 | grep -A5 error: | head -30; sound list
D1=$(sound list | awk -F'"' '/out [1-9]/ && / in 0/ {print $2}' | head -1); echo "output without a microphone: ${D1:-none}"
( cd "$RUNNER_TEMP" && git clone -q --depth 1 https://github.com/ExistentialAudio/BlackHole.git && cd BlackHole && xcodebuild -quiet -project BlackHole.xcodeproj -configuration Release -target BlackHole CONFIGURATION_BUILD_DIR="$RUNNER_TEMP/bh" PRODUCT_BUNDLE_IDENTIFIER=test.loop CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= GCC_PREPROCESSOR_DEFINITIONS='$GCC_PREPROCESSOR_DEFINITIONS kNumber_Of_Channels=2 kPlugIn_BundleID=\"test.loop\" kDriver_Name=\"Loop\" kHas_Driver_Name_Format=false kDevice_Name=\"LoopOut\" kDevice2_Name=\"LoopIn\" kDevice_HasInput=false kDevice2_HasOutput=false kDevice2_IsHidden=false' 2>&1 | grep -E "error|BUILD" | head -20 )
ls "$RUNNER_TEMP/bh" 2>&1 | head -5
if [ -d "$RUNNER_TEMP/bh/BlackHole.driver" ]; then sudo cp -R "$RUNNER_TEMP/bh/BlackHole.driver" "/Library/Audio/Plug-Ins/HAL/Loop.driver"; sudo chown -R root:wheel "/Library/Audio/Plug-Ins/HAL/Loop.driver"; sudo killall coreaudiod; sleep 5; fi
sound list; sound default LoopOut; sound default LoopIn input
make() { # NAME LEAD
  local a="$HOME/Applications/$1.app"; mkdir -p "$a/Contents/MacOS"; cp bin/sound "$a/Contents/MacOS/$1"
  printf '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.%s</string><key>CFBundleName</key><string>%s</string><key>CFBundleExecutable</key><string>%s</string><key>CFBundlePackageType</key><string>APPL</string><key>Lead</key><string>%s</string></dict></plist>' "$1" "$1" "$1" "$2" > "$a/Contents/Info.plist"; codesign -fs - "$a" 2>&1 | tail -1
}
make Tone 0; make Late 9; defaults write $D sound.mixer -bool true
T="$HOME/Applications/Tone.app" L="$HOME/Applications/Late.app"
open "$T"; sleep 2; echo "the tone alone:"; sound rms LoopIn 2
levels() { defaults write $D sound.levels -data "$(data "$1")"; }
panel() { local x; x=$(puppet ax | grep "AXMenuBarItem" | grep -v "\[0,1080" | tail -1 | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\].*/\1/'); echo "menu bar icon at ${x:-?}"; [ -n "$x" ] && puppet click $((x + 12)) 14; sleep 1.2; }
section "sound: an app that is silent for its first seconds"
pkill -x Tone; sleep 1; quit; levels "{\"$L\":0.2}"; start; closewin; sleep 2; open "$L"; echo "silent for 9 s, then a tone, level 20 %:"; sound rms LoopIn 80; panel; shot sound-late-panel; puppet key esc; sleep 0.4
echo "the same app without Perch in the way:"; quit; sound rms LoopIn 2; pkill -x Late
section "sound: a page in Safari and in Chrome"
mkdir -p "$HOME/web"; afconvert -f WAVE -d LEI16 /System/Library/Sounds/Submarine.aiff "$HOME/web/a.wav"
python3 - "$HOME/web/a.wav" <<'PY'
import wave, struct, math, sys
w = wave.open(sys.argv[1], "wb"); w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000)
w.writeframes(b"".join(struct.pack("<hh", *(2 * [int(8000 * math.sin(i * 2 * math.pi * 440 / 48000))])) for i in range(48000 * 5))); w.close()
PY
echo '<title>Loud page</title><audio id=a src=a.wav loop autoplay></audio><button style="width:900px;height:600px" onclick="a.play()">Play the tone</button>' > "$HOME/web/i.html"
( cd "$HOME/web"; python3 -m http.server 8123 >/dev/null 2>&1 & echo $! > "$HOME/web/pid" ); sleep 1; levels "{}"; start; closewin
page() { # APP
  if [ "$1" = Safari ]; then open -a Safari http://127.0.0.1:8123/i.html; else open -a "$1" --args --no-first-run --no-default-browser-check --autoplay-policy=no-user-gesture-required http://127.0.0.1:8123/i.html; fi; sleep 7; AXAPP="$1" puppet axpress "Play the tone" | tail -1; sleep 1.5; shot "page-${1// /-}"
  local path; path=$(osascript -l JavaScript -e "ObjC.import('AppKit'); var a=\$.NSWorkspace.sharedWorkspace.runningApplications, o=''; for (var i=0;i<a.count;i++) { var r=a.objectAtIndex(i); if (ObjC.unwrap(r.localizedName)=='$1') o=ObjC.unwrap(r.bundleURL.path) } o"); echo "$1 is at $path"; echo "its page alone:"; sound rms LoopIn 2
  panel; shot "mixer-${1// /-}"; puppet key esc; sleep 0.4; quit; levels "{\"$path\":0.2}"; start; closewin; sleep 5; echo "with its level at 20 %:"; sound rms LoopIn 3; quit; levels "{}"; start; closewin; osascript -e "tell application \"$1\" to quit"; sleep 2
}
page Safari; page "Google Chrome"
kill "$(cat "$HOME/web/pid")"; quit; defaults write $D sound.mixer -bool false
section "sound: at the end"
sound list; crashes
