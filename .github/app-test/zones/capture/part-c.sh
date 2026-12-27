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
make Tone 0; make Late 9
T="$HOME/Applications/Tone.app" L="$HOME/Applications/Late.app"
open "$T"; sleep 2; echo "the tone alone:"; sound rms LoopIn 2
levels() { defaults write $D sound.levels -data "$(data "$1")"; }
section "sound: a level, quit, kill -9"
quit; defaults write $D sound.mixer -bool true; levels "{\"$T\":0.2}"; start; closewin; sleep 4; echo "at 20 %:"; sound rms LoopIn 3
settings Sound; shot sound-pane; closewin
quit; sleep 1; echo "after quit:"; sound rms LoopIn 2; start; sleep 3; echo "started again:"; sound rms LoopIn 2; force; echo "right after kill -9:"; sound rms LoopIn 3; start; closewin; sleep 3; echo "started again:"; sound rms LoopIn 2
section "sound: the app stops and comes back, another output"
osascript -e 'tell application id "test.Tone" to quit'; pkill -x Tone; sleep 4; open "$T"; echo "the app opened again:"; sound rms LoopIn 8
section "sound: an app that is silent for its first seconds"
pkill -x Tone; sleep 1; quit; levels "{\"$L\":0.2}"; start; closewin; sleep 2; open "$L"; echo "silent for 9 s, then a tone, level 20 %:"; sound rms LoopIn 28; settings Sound; shot sound-late; puppet find "heard nothing" | head -2; closewin
echo "the same app without Perch in the way:"; quit; sound rms LoopIn 2; pkill -x Late
section "sound: which apps are listed"
levels "{}"; start; settings Sound; mkdir -p "$HOME/web"; cp /System/Library/Sounds/Submarine.aiff "$HOME/web/a.aiff"; afconvert -f WAVE -d LEI16 "$HOME/web/a.aiff" "$HOME/web/a.wav"
echo '<audio id=a src=a.wav loop autoplay controls></audio><button style="width:600px;height:400px" onclick="a.play()">Play</button>' > "$HOME/web/i.html"; ( cd "$HOME/web"; python3 -m http.server 8123 >/dev/null 2>&1 & echo $! > "$HOME/web/pid" ); open -a Safari http://127.0.0.1:8123/i.html; sleep 5; S=$(puppet windows Safari | grep "layer 0" | head -1); echo "$S"; read -r fx fy fw fh <<< "$(echo "$S" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\]/\1 \2 \3 \4/')"; puppet click $((fx + 300)) $((fy + 300)); sleep 3; sound rms LoopIn 2; ps -axo pid,comm | grep -i "webkit" | head -5
settings Sound; sleep 3; shot sound-safari; puppet find Safari | head -5; open "$T"; sleep 4; shot sound-safari-and-tone; puppet find Tone | head -3; closewin
osascript -e 'tell application "Safari" to quit'; pkill -x Tone; kill "$(cat "$HOME/web/pid")"; quit; defaults write $D sound.mixer -bool false; levels "{}"
section "sound: at the end"
sound list; crashes
