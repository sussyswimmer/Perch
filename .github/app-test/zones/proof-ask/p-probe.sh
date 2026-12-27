# Temporary: the same without Perch: a small app that takes pictures, to see what macOS itself does.
mkdir -p "$APPS/Asker.app/Contents/MacOS"; swiftc -O $Z/asker.swift -o "$APPS/Asker.app/Contents/MacOS/Asker" 2>&1 | grep -A4 error:
cat > "$APPS/Asker.app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleName</key><string>Asker</string><key>CFBundleIdentifier</key><string>test.Asker</string><key>CFBundleExecutable</key><string>Asker</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>LSUIElement</key><true/></dict></plist>
P
codesign -s - --force "$APPS/Asker.app" 2>/dev/null
sudo sqlite3 "$SYS" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCServiceScreenCapture','test.Asker',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null; sleep 1
AW="file://$APPS/Asker.app/"; PN=0
asker() { local l="$OUT/asker-$PN.txt"; open -n -a "$APPS/Asker.app" --args --log "$l" "$@"; }
# probe WORDS STATE steps... : one start of the app, the questions while it runs, and what it wrote down
probe() {
  local w="$1" s="$2"; shift 2; PN=$((PN+1)); LP=$(pics); echo; echo "-- probe $PN: $w, macOS has $s ($*)"
  pkill -x Asker; clearq; state "$AW" "$s"; asker "$@"; watchq "${SECS:-6}"; shot "probe-$PN"; sed 's/^/    /' "$OUT/asker-$PN.txt" | cut -c1-200; list_ "$AW"
  echo "COUNT probe $PN, $w, $s: $Q questions, $(($(pics) - LP)) looks"
}
section "what macOS does by itself"
probe "the list of windows alone" old content
probe "the list of windows alone" forgotten content
probe "one picture" old picture:1
probe "one picture" forgotten picture:1
SECS=8 probe "one picture, then one, then one" old picture:1 wait:2.5 picture:1 wait:2 picture:1
SECS=8 probe "one picture, then one, then one" rig picture:1 wait:2.5 picture:1 wait:2 picture:1
probe "eight pictures at once" rig picture:8
probe "eight pictures at once" old picture:8
probe "eight pictures at once" forgotten picture:8
SECS=7 probe "one picture, a moment later seven at once" old picture:1 wait:0.3 picture:7
probe "four pictures at once" old picture:4
A=$Q; answer Allow; watchq 2; echo "COUNT four at once, after one Allow: $Q of $A"; sed 's/^/    /' "$OUT/asker-$PN.txt" | tail -4 | cut -c1-200; list_ "$AW"
for i in $(seq 1 12); do [ "$(qs)" = 0 ] && break; answer Allow || break; done
PN=$((PN+1)); echo "-- probe $PN: four pictures at once after it was allowed"; pkill -x Asker; sleep 0.5; asker picture:4; watchq 5; sed 's/^/    /' "$OUT/asker-$PN.txt" | cut -c1-200; echo "COUNT probe $PN, four pictures after it was allowed: $Q"
SECS=8 probe "one picture, refused, then one more" old picture:1 wait:12 picture:1; answer Settings; sleep 1; shot probe-refused; killall "System Settings" 2>/dev/null; watchq 8; sed 's/^/    /' "$OUT/asker-$PN.txt" | cut -c1-200; list_; echo "COUNT after a refusal and one more picture: $Q"
pkill -x Asker; clearq
