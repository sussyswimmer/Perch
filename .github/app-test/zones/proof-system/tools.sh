# Helpers of this zone.
ZD=.github/app-test/zones/proof-system
T="$HOME/probe-tools"; mkdir -p "$T"
[ -x "$T/probe" ] || swiftc -O "$ZD/probe.swift" -o "$T/probe" 2>&1 | grep error:
HEAD='<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0">'
put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "${2:-probe}" > "$1"; }
blob() { mkdir -p "$(dirname "$1")"; head -c "$2" /dev/urandom > "$1"; }
plistfile() { mkdir -p "$(dirname "$1")"; echo "$HEAD<dict><key>Shown</key><true/></dict></plist>" > "$1"; }
agent() { mkdir -p "$(dirname "$1")"; echo "$HEAD<dict><key>Label</key><string>$2</string><key>ProgramArguments</key><array><string>$3</string></array><key>RunAtLoad</key><true/></dict></plist>" > "$1"; }
# mkapp PATH.app ID [VERSION] [EXTRA PLIST XML] [GROUP CONTAINER] ; EXE=name for a program of another name
mkapp() {
  local a="$1" id="$2" ver="${3:-1.0}" extra="${4:-}" group="${5:-}" n x; n=$(basename "$a" .app); x="${EXE:-$n}"
  mkdir -p "$a/Contents/MacOS"; cp "$T/probe" "$a/Contents/MacOS/$x"
  echo "$HEAD<dict><key>CFBundleIdentifier</key><string>$id</string><key>CFBundleExecutable</key><string>$x</string><key>CFBundleName</key><string>$n</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleShortVersionString</key><string>$ver</string><key>CFBundleVersion</key><string>$ver</string>$extra</dict></plist>" > "$a/Contents/Info.plist"
  if [ -n "$group" ]; then
    echo "$HEAD<dict><key>com.apple.security.application-groups</key><array><string>$group</string></array></dict></plist>" > "$T/ent.plist"
    codesign --force --sign - --entitlements "$T/ent.plist" "$a" 2>&1 | grep -v replacing
  else codesign --force --sign - "$a" 2>&1 | grep -v replacing; fi
}
dump() { guard 60 puppet ax "${1:-$D}" 40; }
# axxy REGEX [n]: center of the n-th line of the tree that matches
axxy() { dump | grep -E "$1" | sed -n "${2:-1}p" | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk '{print int($1+$3/2), int($2+$4/2)}'; }
tap() { local p; p=$(axxy "$1" "${2:-1}"); if [ -z "$p" ]; then echo "nothing to click: $1"; return 1; fi; puppet click $p; echo "clicked $1 at $p"; sleep "${3:-0.8}"; }
waitfor() { local i; for i in $(seq 1 "${2:-60}"); do dump | grep -qE "$1" && return 0; sleep 1; done; echo "never saw: $1"; return 1; }
rowsof() { jq -r '.[] | "\(if .chosen then "TICKED" else "      " end) \(.confidence) \(.bytes) \(.path)\(if .locked then "  [" + .locked + "]" else "" end)\(if .reason then "  (" + .reason + ")" else "" end)"'; }
# what is there now, for a path pattern
there() { local f; for f in "$@"; do if [ -e "$f" ] || [ -L "$f" ]; then echo "  there  ${f/#$HOME/~}"; else echo "  GONE   ${f/#$HOME/~}"; fi; done; }
cleaner() { settings Cleaner; tap 'AXButton desc="Open Perch Cleaner"' 1 1.5; }
apps_open() { tap 'AXButton desc="Applications' 1 1; if dump | grep -q 'AXButton desc="Review Apps"'; then tap 'AXButton desc="Scan Again"' 1 1; else tap 'AXButton desc="Scan"' 1 1; fi; waitfor 'AXButton desc="Review Apps"' 180 && tap 'AXButton desc="Review Apps"' 1 1; }
apps_rescan() { tap 'AXButton desc="Scan Again"' 1 1; local i; for i in $(seq 1 120); do dump | grep -qE 'value="(READING|MEASURING)"' || break; sleep 1; done; sleep 1; }
# choose NAME: types it in the search field and clicks its row
choose() { tap 'AXTextField ' 1 0.3; puppet key cmd+a; puppet type "$1"; sleep 1; tap "AXButton desc=\"$1," "${2:-1}" 2.5; }
detail() { dump | grep -E 'AXStaticText|AXCheckBox|AXButton' | grep -vE 'Finder"|AXButton desc="(Apps|Safari|Messages|Mail|Maps|Photos|FaceTime|Phone|Calendar|Contacts|Reminders|Notes|TV|Music|Games|App Store|iPhone Mirroring|System Settings|Downloads|Perch panel)"' | sed -E 's/ \{.*//' ; }
# pane TITLE [n]: like settings, for a title that is also a tile in the dock
pane() { open -a /Applications/Perch.app; sleep 1.2; puppet axpress "$1" --exact --role AXButton --n "${2:-0}"; sleep 0.8; }
# reach REGEX: scrolls the pane until that line can be clicked, and says where it is
reach() { local i p y; for i in $(seq 1 16); do p=$(axxy "$1"); [ -n "$p" ] || return 1; y=${p#* }; if [ "$y" -gt 230 ] && [ "$y" -lt 800 ]; then echo "$p"; return 0; fi; if [ "$y" -ge 800 ]; then puppet scroll 1070 600 -320; else puppet scroll 1070 600 320; fi; sleep 0.5; done; return 1; }
flip() { reach "value=\"$1\"" >/dev/null || { echo "no option $1"; return 1; }; local p; p=$(dump | awk -v t="value=\"$1\"" 'index($0,t){f=1;next} f&&/AXSwitch/{print;exit}' | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk '{print int($1+$3/2), int($2+$4/2)}'); [ -n "$p" ] || { echo "no switch $1"; return 1; }; puppet click $p; echo "flipped $1 at $p"; sleep 1.2; }
press() { local p; p=$(reach "AXButton desc=\"$1\"") || { echo "no button $1"; return 1; }; puppet click $p; echo "pressed $1 at $p"; sleep 1.2; }
on() { local k; for k in "$@"; do defaults write $D "$k" -bool true; done; }
off() { local k; for k in "$@"; do defaults delete $D "$k" 2>/dev/null; done; }
one() { local host="" ; [ "$1" = -host ] && { host=-currentHost; shift; }; local v; v=$(defaults $host read "$1" "$2" 2>/dev/null) && echo "  $1 $2 = $v ($(defaults $host read-type "$1" "$2" 2>/dev/null | sed 's/Type is //'))" || echo "  $1 $2 = not set"; }
