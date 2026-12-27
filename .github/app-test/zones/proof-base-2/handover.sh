section "an update from 0.19.0 and an end of 0.19.0: the Dock stays the person's"
OLD=/tmp/old/Perch.app; mkdir -p $OLD/Contents/MacOS /tmp/old/src; cp $Z/oldcopy.swift /tmp/old/src/main.swift; git -C src show 1b47cfb3884c0b17d65bca0e0a4758f428b6b02d:Sources/Perch/NativeDock.swift > /tmp/old/src/NativeDock.swift; wc -l /tmp/old/src/NativeDock.swift
swiftc -O -swift-version 5 /tmp/old/src/*.swift -o $OLD/Contents/MacOS/Perch 2>&1 | grep -A4 error:
cat > $OLD/Contents/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>$D</string><key>CFBundleExecutable</key><string>Perch</string><key>CFBundleName</key><string>Perch</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>LSUIElement</key><true/></dict></plist>
P
codesign -s - --force $OLD 2>/dev/null
oldcopy() { $OLD/Contents/MacOS/Perch > /tmp/old/out.txt 2>&1 & O=$!; disown $O; local i; for i in $(seq 1 20); do sleep 0.25; [ "$(st)" = right/1/1000 ] && break; done; [ "$(st)" = right/1/1000 ] || fail "the old copy did not hide the Dock: $(st)"; }
quit >/dev/null 2>&1; settle() { local i; for i in $(seq 1 12); do [ "$(st)" = "$1" ] && return; sleep 0.5; done; }
update() { # own values, pause
  oldcopy; [ -f "$SUP/dock-restore" ] || echo "no ticket of the old copy"; sleep $2; kill -USR1 $O; ( for k in $(seq 1 45); do st; done ) | uniq -c | tr '\n' ' ' > /tmp/seen; sleep 1
  if [ "$(st)" = right/1/1000 ] && [ ! -f "$SUP/dock-restore" ] && [ "$(pid)" != "$O" ] && alive; then echo "  handed over, seen: $(cat /tmp/seen)"; else fail "after the update: $(st), $(ls "$SUP/dock-restore" 2>/dev/null), perch $(pid) old $O, seen: $(cat /tmp/seen)"; fi
  quit || force; sleep 0.8; want "update after $2 s, then quit" "$1"; }
setdock left false 0.5; for p in 0.1 0.5 0.9 1.3 1.7 2.1; do update left/0/0.5 $p; done
setdock - - -; for p in 0.3 1.1 1.9; do update -/-/- $p; done
ended() { # own values, pause : the old copy ends suddenly, the new one starts a moment later
  oldcopy; sleep 1; kill -9 $O; sleep $2; start >/dev/null; hid "new copy $2 s after the end"; quit || force; sleep 0.8; want "0.19.0 ended, new copy $2 s later, then quit" "$1"; sleep 2.4; [ "$(st)" = "$1" ] || fail "and 2.4 s later it is $(st)"; }
setdock left false 0.5; for p in 0 0.4 0.8 1.2 1.6 2 2.4 3; do ended left/0/0.5 $p; setdock left false 0.5; done
note "the same with 0.19.0 opened again, to see that this test can fail"
for p in 0.8 1.2 1.6 1.8 2; do oldcopy; sleep 1; kill -9 $O; sleep $p; $OLD/Contents/MacOS/Perch >/dev/null 2>&1 & O2=$!; sleep 0.1; disown $O2 2>/dev/null; sleep $(python3 -c "print($p+3)"); kill -TERM $(pgrep -x Perch | tail -1); sleep 1.5; echo "  0.19.0 after 0.19.0, $p s: $(st), should be left/0/0.5"; pkill -x Perch; sleep 2.5; setdock left false 0.5; done
rm -rf /tmp/old; rm -f "$SUP/dock-restore"; for k in saved foreign autohide delay orientation owner restarting; do defaults delete $D nativeDock.$k 2>/dev/null; done
