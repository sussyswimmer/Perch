# Temporary: shared by the parts of this zone (from reg-work).
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 OUT PWD0="$PWD" Z
osascript() { guard 15 /usr/bin/osascript "$@"; }
W="$HOME/zone"; mkdir -p "$W"; OSV=$(sw_vers -productVersion)
upto() { local e=$(( SECONDS + $1 )); shift; while :; do "$@" >/dev/null 2>&1 && return 0; [ $SECONDS -lt $e ] || return 1; sleep 0.2; done; }
asked() { local n; n=$(puppet windows UserNotificationCenter 2>/dev/null | grep -c "#"); [ "$n" = 0 ] && return 0; echo "QUESTION of macOS ($1), $n on the screen: $(puppet ax com.apple.UserNotificationCenter 40 2>/dev/null | grep -oE '(value|desc|title)="[^"]*"' | tr '\n' ' ' | cut -c1-600)"; }
display_() { local i; for i in 1 2 3 4 5 6 7 8; do guard 12 /usr/sbin/screencapture -x /tmp/there.png 2>/dev/null; [ -s /tmp/there.png ] && return 0; caffeinate -u -t 2; puppet move $((500+i)) 500; sleep 4; done; return 1; }
baricon() {
  local x all; all=$(puppet ax 2>/dev/null | grep "AXMenuBarItem" | grep -vE '\[-?[0-9]+,(-|[0-9]{3,})'); x=$(echo "$all" | grep 'desc="Perch"' | tail -1); [ -n "$x" ] || x=$(echo "$all" | tail -1)
  x=$(echo "$x" | sed -nE 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x.*/\1 \3/p' | awk '$1 > 400 {print int($1 + $2 / 2)}')
  [ -n "$x" ] || x=$(puppet windows Perch | grep 'layer 25' | head -1 | sed -E 's/.*\[([0-9]+),([0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \3/' | awk '{print int($1 + $2 / 2)}'); echo "$x"
}
# mixer : the panel under the icon in the menu bar, on the mixer. Prints the slider of Safari when there is one, or "none"; fails when the mixer itself does not come up.
mixer() {
  local x i r up=0; for i in 1 2 3; do
    r=$(puppet find "Volume of Safari" --role AXSlider 2>/dev/null | head -1); [ -n "$r" ] && { echo "$r"; return 0; }
    puppet find "Volume Mixer" --role AXButton >/dev/null 2>&1 || { x=$(baricon); [ -n "$x" ] && puppet click $x 12; sleep 1.1; }
    puppet clickon "Volume Mixer" --role AXButton >/dev/null 2>&1 && up=1; sleep 0.8
    [ $up = 1 ] && [ $i -ge 2 ] && break
  done
  r=$(puppet find "Volume of Safari" --role AXSlider 2>/dev/null | head -1); if [ -n "$r" ]; then echo "$r"; return 0; fi
  [ $up = 1 ] && { echo none; return 0; }; return 1
}
nt_closed() { ! puppet windows Perch | grep -q '"Perch Settings"'; }
closewin() { local i; for i in 1 2 3; do nt closeall >/dev/null 2>&1; sleep 0.4; nt_closed && return 0; done; }
build() {
  python3 "$Z/makeears.py" src "$Z" "$W/ears-main.swift" || return
  local t; for t in sound eye hand nt lt icons; do ( swiftc -O -swift-version 5 "$Z/$t.swift" -o "bin/$t" 2>&1 | grep -A6 error: | head -30 ) & done
  ( swiftc -swift-version 5 "$W/ears-main.swift" -o "$W/ears" 2>&1 | grep -A6 error: | head -30 ) & wait
}
# the program with Perch's own sound code, as an app of its own that macOS allows to listen
ears_app() {
  local b="$HOME/Applications/Ears.app" now; now=$(date +%s); mkdir -p "$b/Contents/MacOS"; cp "$W/ears" "$b/Contents/MacOS/Ears" || return 1
  printf '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.ears</string><key>CFBundleName</key><string>Ears</string><key>CFBundleExecutable</key><string>Ears</string><key>CFBundlePackageType</key><string>APPL</string><key>LSUIElement</key><true/><key>NSAudioCaptureUsageDescription</key><string>test</string></dict></plist>' > "$b/Contents/Info.plist"; codesign -fs - "$b" 2>&1 | tail -1
  sudo sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCServiceAudioCapture','test.ears',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$now);" 2>&1 | head -2
  killall tccd 2>/dev/null; sleep 0.5
}
loopback() {
  ( cd "$RUNNER_TEMP" && git clone -q --depth 1 https://github.com/ExistentialAudio/BlackHole.git && cd BlackHole && xcodebuild -quiet -project BlackHole.xcodeproj -configuration Release -target BlackHole CONFIGURATION_BUILD_DIR="$RUNNER_TEMP/bh" PRODUCT_BUNDLE_IDENTIFIER=test.loop CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= GCC_PREPROCESSOR_DEFINITIONS='$GCC_PREPROCESSOR_DEFINITIONS kNumber_Of_Channels=2 kPlugIn_BundleID=\"test.loop\" kDriver_Name=\"Loop\" kHas_Driver_Name_Format=false kDevice_Name=\"LoopOut\" kDevice2_Name=\"LoopIn\" kDevice_HasInput=false kDevice2_HasOutput=false kDevice2_IsHidden=false' 2>&1 | grep -E "error|BUILD" | head -20 )
  if [ -d "$RUNNER_TEMP/bh/BlackHole.driver" ]; then sudo cp -R "$RUNNER_TEMP/bh/BlackHole.driver" "/Library/Audio/Plug-Ins/HAL/Loop.driver"; sudo chown -R root:wheel "/Library/Audio/Plug-Ins/HAL/Loop.driver"; sudo killall coreaudiod; sleep 5; fi
}
