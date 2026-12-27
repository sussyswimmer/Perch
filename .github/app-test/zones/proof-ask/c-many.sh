# Temporary: more than fifty looks, without and with Perch: a list with a date far ahead, as the test Macs have it, against the list of a person.
mkdir -p "$APPS/Asker.app/Contents/MacOS"; swiftc -O $Z/asker.swift -o "$APPS/Asker.app/Contents/MacOS/Asker" 2>&1 | grep -A4 error:
cat > "$APPS/Asker.app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleName</key><string>Asker</string><key>CFBundleIdentifier</key><string>test.Asker</string><key>CFBundleExecutable</key><string>Asker</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>LSUIElement</key><true/></dict></plist>
P
codesign -s - --force "$APPS/Asker.app" 2>/dev/null
sudo sqlite3 "$SYS" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCServiceScreenCapture','test.Asker',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null; sleep 1
AW="file://$APPS/Asker.app/"; PN=0
asker() { local l="$OUT/asker-c$PN.txt"; open -n -a "$APPS/Asker.app" --args --log "$l" "$@"; }
# probe WORDS STATE steps... : one start of the app, the questions while it runs, and what it wrote down
probe() {
  local w="$1" s="$2"; shift 2; PN=$((PN+1)); LP=$(pics); echo; echo "-- probe $PN: $w, macOS has $s ($*)"
  pkill -x Asker; clearq; state "$AW" "$s"; asker "$@"; watchq "${SECS:-6}"; shot "cprobe-$PN"; sed 's/^/    /' "$OUT/asker-c$PN.txt" | cut -c1-200; list_ "$AW"
  echo "COUNT probe $PN, $w, $s: $Q questions, $(($(pics) - LP)) looks"
}
section "what macOS does by itself with many looks"
SECS=8 probe "70 pictures in a row" rig row:70
sleep 0.3; killall -9 replayd; pkill -x Asker; sleep 0.5; B=$(qs); LP=$(pics); PN=$((PN+1)); asker row:12; watchq 4; echo "COUNT probe $PN, 12 more after the capture service began anew: $B then $Q questions, $(($(pics) - LP)) looks"; list_ "$AW"
probe "10 pictures in a row" rig-46 row:10
SECS=8 probe "70 pictures in a row" asked-1 row:70
probe "10 pictures in a row" asked-46 row:10
SECS=8 probe "70 pictures in a row" forgotten row:70
SECS=8 probe "70 pictures in a row" old row:70
pkill -x Asker; clearq
wopen WinA --more Coral "Marble:300,200,700,500" "Slate:700,420,700,480" "Pane 1:340,240,600,400" "Pane 2:380,280,600,400" "Pane 3:420,320,600,400" "Pane 4:460,360,600,400" "Pane 5:500,400,600,400"; pkill -USR1 -x WinA; sleep 0.8; wopen WinB "Beta:200,300,520,360"
cross tab rig 8
cross tab asked-40 4
cross dock asked-40 4
cross dock old 4
