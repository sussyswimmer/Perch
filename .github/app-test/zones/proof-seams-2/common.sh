# Temporary: what the tries use. Everything this zone needs lies in its own folder.
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 OUT PYTHONDONTWRITEBYTECODE=1
osascript() { guard 15 /usr/bin/osascript "$@"; }  # never waits for a question of macOS
W="$HOME/zone"; APPS="$HOME/apps"; mkdir -p "$W" "$APPS"; source $Z/judge.sh
data() { printf '%s' "$1" | xxd -p | tr -d '\n'; }
upto() { local e=$(( SECONDS + $1 )); shift; while :; do "$@" >/dev/null 2>&1 && return 0; [ $SECONDS -lt $e ] || return 1; sleep 0.2; done; }
build() { cp $Z/*.swift "$W/"; local t; for t in hand wins eye who; do ( swiftc -swift-version 5 "$W/$t.swift" -o "bin/$t" 2>&1 | grep -A6 error: | head -30 ) & done; wait $(jobs -p | grep -v "^$CAFF$"); for t in hand wins eye who; do [ -x "bin/$t" ] || fail "$t was not built"; done; echo "tools after $((SECONDS-T0)) s"; }
# only KEYS... : of the Finder keys these are on and no other
FK="finder.escUp finder.returnOpens finder.deleteTrash finder.quitCloses finder.pasteAsFile"
only() { local k v; for k in $FK; do v=false; has " $* " " $k " && v=true; defaults write $D $k -bool $v; done; }
with() { only "$@"; restart; shut; rest; echo "    on now: $*"; }
settingsopen() { puppet windows Perch | grep -q '"Perch Settings"'; }
shut() { local i; for i in 1 2 3; do settingsopen || return 0; open -a /Applications/Perch.app; sleep 0.5; puppet key cmd+w; sleep 0.5; done; }
rest() { puppet move 700 640; sleep 0.3; }
front() { puppet front; }
who_() { echo "    $1: $(who)"; }
runs() { pgrep -x "$1" >/dev/null; }
wina() { local a="$APPS/WinA.app"; [ -d "$a" ] || { mkdir -p "$a/Contents/MacOS"; cp bin/wins "$a/Contents/MacOS/WinA"
cat > "$a/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleName</key><string>WinA</string><key>CFBundleIdentifier</key><string>test.WinA</string><key>CFBundleExecutable</key><string>WinA</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>NSHighResolutionCapable</key><true/><key>NSPrincipalClass</key><string>NSApplication</string></dict></plist>
P
codesign -s - --force "$a" 2>/dev/null; }; runs WinA || { open -n -a "$a" --args --log "$OUT/WinA-keys.log" "Alpha one:300,200,700,500"; sleep 1.5; }; }

# --- Finder
finds() { osascript -e 'tell application "Finder" to return name of front Finder window' 2>/dev/null; }
count() { osascript -e 'tell application "Finder" to return count of Finder windows' 2>/dev/null; }
closed() { osascript -e 'tell application "Finder" to close every window' >/dev/null 2>&1; }
folder() { closed; open "$FOLD"; sleep 1.6; }
chosen() { osascript -e 'tell application "Finder" to return name of item 1 of (selection as alias list)' 2>/dev/null; }
choose() { osascript -e "tell application \"Finder\" to select (POSIX file \"$1\" as alias)" >/dev/null 2>&1; sleep 0.5; }
# --- what of Perch is open over it
cover() { puppet windows Perch | grep -qE "layer $1 "; }
open_() { case $1 in area) cover 999 ;; text) cover 1000 ;; small) puppet find "Start focus automatically" >/dev/null 2>&1 ;; folder) puppet windows Perch | grep -qE 'layer 19 .*1920x1080' ;; panel) puppet find "Open as a window" >/dev/null 2>&1 ;; launcher) eye shown ;; esac; }
show_() { case $1 in area) puppet key ctrl+opt+cmd+4; sleep 1.4 ;; text) puppet key ctrl+opt+cmd+t; sleep 1.4 ;; small) puppet clickon "Pomodoro settings" >/dev/null; sleep 1.2 ;;
  folder) puppet clickon "Active apps" >/dev/null || puppet click $(awk '/^activeApps/ {print $2, $3}' /tmp/pos.txt); sleep 1.4 ;; panel) puppet move 700 300; sleep 0.2; puppet move 960 14; sleep 1 ;; launcher) puppet key alt+space; sleep 0.9 ;; esac; }
# away_ WHAT : closes what an Escape did not close. Without a window of Finder no key is taken for it.
away_() { local i; for i in 1 2 3; do open_ $1 || return 0; closed; puppet key esc; sleep 0.8; done; open_ $1 && { echo "    still open, Perch is started anew"; restart; shut; }; }
is_() { open_ "$1" && echo open || echo gone; }
