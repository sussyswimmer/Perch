# Temporary: the tools of this zone. Everything it needs lies in its own folder.
export LC_ALL=en_US.UTF-8; Z=.github/app-test/zones/proof-pane; export OUT
for t in hand wins flip eyes; do swiftc -O $Z/$t.swift -o bin/$t 2>&1 | grep -A4 error:; [ -x bin/$t ] || fail "the tool $t was not made"; done
SYS="/Library/Application Support/com.apple.TCC/TCC.db"
APPS="$HOME/apps"; mkdir -p "$APPS"; LOG="$OUT/perch-err.log"
mk() { local a="$APPS/$1.app"; mkdir -p "$a/Contents/MacOS"; cp bin/wins "$a/Contents/MacOS/$1"
cat > "$a/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleName</key><string>$1</string><key>CFBundleIdentifier</key><string>test.$1</string><key>CFBundleExecutable</key><string>$1</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>NSHighResolutionCapable</key><true/><key>NSPrincipalClass</key><string>NSApplication</string></dict></plist>
P
codesign -s - --force "$a" 2>/dev/null; }
wopen() { local n="$1"; shift; [ -d "$APPS/$n.app" ] || mk "$n"; open -n -a "$APPS/$n.app" --args --log "$OUT/$n-keys.log" "$@"; sleep 1.2; }
now() { perl -MTime::HiRes=time -e 'printf "%.2f", time'; }
VOIDS=0
void() { VOIDS=$((VOIDS+1)); echo "VOID $1"; }
# until_ SECONDS command... : waits for the command to succeed
until_() { local s=$(( $(date +%s) + $1 )); shift; while :; do "$@" >/dev/null 2>&1 && return 0; [ "$(date +%s)" -ge $s ] && return 1; sleep 0.25; done; }
# up [args] : Perch started again, what it wrote before is kept
K=0
up() { quit || force; [ -s "$LOG" ] && mv "$LOG" "$OUT/err-$K.log"; K=$((K+1)); start "$@" >/dev/null; sleep 2; alive; }
fresh_ui() { open -a /Applications/Perch.app; sleep 1; }
shows() { puppet windows Perch | grep -q '"Perch Settings"'; }
