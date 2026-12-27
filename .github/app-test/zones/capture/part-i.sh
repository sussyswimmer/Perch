# Temporary: a device that lets the script hear what is played.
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
pkill -x Tone
