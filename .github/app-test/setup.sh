#!/bin/bash
# Temporary: gets a throwaway GitHub Mac ready. Permissions, a larger display, the tools, the app in /Applications.
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "only for a GitHub Mac"; exit 1; }
mkdir -p "$OUT" bin
swiftc -O .github/app-test/puppet.swift -o bin/puppet 2>&1 | grep -A4 error:
swiftc -O -import-objc-header .github/app-test/VirtualDisplay.h .github/app-test/vdisplay.swift -o bin/vdisplay 2>&1 | grep -A4 error:
ditto app/Perch.app /Applications/Perch.app
SYS="/Library/Application Support/com.apple.TCC/TCC.db"; USR="$HOME/Library/Application Support/com.apple.TCC/TCC.db"
now=$(date +%s)
cols="service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified"
grant() { # db service [indirect bundle id]
  local db="$1" svc="$2" ind="${3:-UNUSED}" t=NULL; [ "$ind" = UNUSED ] || t=0
  sudo sqlite3 "$db" "INSERT OR REPLACE INTO access ($cols) VALUES('$svc','dev.perch.Perch',0,2,3,1,NULL,NULL,$t,'$ind',NULL,0,$now);" 2>&1 | head -2
}
if ! grep -q '^# nogrant' ".github/app-test/zones/$ZONE/run.sh"; then
  for s in Accessibility ScreenCapture PostEvent ListenEvent SystemPolicyAllFiles; do grant "$SYS" kTCCService$s; done
  for s in Calendar Reminders Microphone AudioCapture SystemPolicyDesktopFolder SystemPolicyDownloadsFolder SystemPolicyDocumentsFolder BluetoothAlways; do grant "$USR" kTCCService$s; done
  for b in com.apple.finder com.apple.Music com.spotify.client com.apple.systemevents com.apple.mail com.apple.Notes com.apple.Safari com.apple.Terminal; do grant "$USR" kTCCServiceAppleEvents $b; done
fi
sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null
# macOS 15 and later ask again about screen recording; this says the answer was given.
AP="$HOME/Library/Group Containers/group.com.apple.replayd/ScreenCaptureApprovals.plist"; mkdir -p "$(dirname "$AP")"
for who in /Applications/Perch.app/Contents/MacOS/Perch dev.perch.Perch /usr/sbin/screencapture; do
  defaults write "$AP" "$who" -date "2036-01-01 00:00:00 +0000" 2>/dev/null
done
killall replayd 2>/dev/null
defaults write com.apple.CrashReporter DialogType none
bin/puppet mode 1920 1080 || { bin/puppet mode | sort -u | tail -5; bin/puppet mode 1440 900; }
sleep 1; bin/puppet screens
sw_vers | tr '\n' ' '; echo
exit 0
