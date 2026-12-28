# Shared by the uninstaller and the cleaner: made-up apps, clicking in Perch Cleaner, and judging. A try counts only when what was to be
# acted on was there, and the action itself took place.
ZD="$Z"; A=/Applications; L="$HOME/Library"; C="$L/Caches"; AS="$L/Application Support"
HEAD='<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0">'
put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "${2:-probe}" > "$1"; }
blob() { mkdir -p "$(dirname "$1")"; head -c "$2" /dev/urandom > "$1"; }
plistfile() { mkdir -p "$(dirname "$1")"; echo "$HEAD<dict><key>Shown</key><true/></dict></plist>" > "$1"; }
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
dump() { guard 60 "$T/probe" --tree; }
axxy() { dump | grep -E "$1" | sed -n "${2:-1}p" | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk '{print int($1+$3/2), int($2+$4/2)}'; }
tap() { local p; p=$(axxy "$1" "${2:-1}"); if [ -z "$p" ]; then echo "nothing to click: $1"; return 1; fi; puppet click $p; echo "clicked $1 at $p"; sleep "${3:-0.8}"; }
waitfor() { local i; for i in $(seq 1 "${2:-60}"); do dump | grep -qE "$1" && return 0; sleep 1; done; echo "never saw: $1"; return 1; }
cleaner() { settings Cleaner; tap 'AXButton desc="Open Perch Cleaner"' 1 1.5; }
apps_open() { tap 'AXButton desc="Applications' 1 1; if dump | grep -q 'AXButton desc="Review Apps"'; then tap 'AXButton desc="Scan Again"' 1 1; else tap 'AXButton desc="Scan"' 1 1; fi; waitfor 'AXButton desc="Review Apps"' 180 && tap 'AXButton desc="Review Apps"' 1 1; }
TRIES=0; VOIDS=0; NOW=""; OK=0
# try NAME: a new try
try() { NOW="$*"; OK=1; TRIES=$((TRIES+1)); echo "-- try $TRIES: $NOW"; }
void() { VOIDS=$((VOIDS+1)); OK=0; echo "VOID $NOW: $*"; }
# had WHAT command... : before the action. did WHAT command... : the action itself took place.
had() { local w="$1" o; shift; [ $OK = 1 ] || return 1; if o=$("$@" 2>&1); then echo "  before: $w"; else void "before the action, not so: $w ${o:0:300}"; return 1; fi; }
did() { local w="$1" o; shift; [ $OK = 1 ] || return 1; if o=$("$@" 2>&1); then echo "  done: $w"; else void "the action did not take place: $w ${o:0:300}"; return 1; fi; }
# saw WHAT command... : the outcome, judged only when both were so
saw() { local w="$1" o; shift; [ $OK = 1 ] || { echo "  not judged: $w"; return 1; }; if o=$("$@" 2>&1); then pass "$NOW: $w"; else fail "$NOW: $w ${o:0:300}"; return 1; fi; }
not() { ! "$@"; }
is() { [ -e "$1" ] || [ -L "$1" ]; }
gone() { [ ! -e "$1" ] && [ ! -L "$1" ]; }
eq() { echo "[$1] and [$2]"; [ "$1" = "$2" ]; }
has() { printf '%s\n' "$1" | grep -qE -- "$2"; }
sums() { local f; for f in "$@"; do find "$f" -type f -print0 2>/dev/null | sort -z | xargs -0 md5sum 2>/dev/null || true; done; }
command -v md5sum >/dev/null || sums() { local f; for f in "$@"; do find "$f" -type f -print0 2>/dev/null | sort -z | xargs -0 md5 -r 2>/dev/null; done; }
# intact BEFORE NOW: every file of the first list of checksums is in the second, unchanged
intact() { local l n=0; [ -n "$1" ] || { echo "nothing to compare"; return 1; }; while IFS= read -r l; do printf '%s\n' "$2" | grep -qxF -- "$l" || { echo "missing or changed: ${l#* }"; n=1; }; done <<< "$1"; return $n; }
full() { # full ID NAME: what an app leaves
  put "$AS/$1/data.json" "data of $1"; blob "$C/$1/c.bin" 2000000; plistfile "$L/Preferences/$1.plist"
  put "$L/HTTPStorages/$1/x"; blob "$L/Logs/$1/l.log" 100000; put "$L/Saved Application State/$1.savedState/w"
}
of() { local f; for f in "$AS/$1" "$C/$1" "$L/Preferences/$1.plist" "$L/HTTPStorages/$1" "$L/Logs/$1" "$L/Saved Application State/$1.savedState"; do is "$f" && echo "$f"; done; }
places() { of "$1" | grep -c .; }
# The window positions are left out: macOS itself clears them away when an app opens.
state() { local IFS=$'\n'; sums $(of "$1" | grep -v savedState); }
runs() { pgrep -f "$1/Contents/MacOS/" >/dev/null; }
opened() { open -g "$1"; local i; for i in 1 2 3 4 5 6; do runs "$1" && break; sleep 0.5; done; sleep 1.5; }
only() { local i; for i in 1 2 3; do dump | grep -q 'desc="Search settings"' || return 0; osascript -e "tell application \"System Events\" to tell (first process whose bundle identifier is \"$D\") to click (first button of (first window whose name is \"Perch Settings\") whose subrole is \"AXCloseButton\")" >/dev/null 2>&1; sleep 0.8; done; echo "Settings is still open"; }
page() { dump > "$T/page.txt"; }
pick() { tap 'AXTextField ' 1 0.3 >/dev/null; puppet key cmd+a; puppet type "$1"; sleep 1; tap "AXButton desc=\"$1, ${2:-}" 1 0.5; local i; for i in 1 2 3 4 5 6; do page; grep -qE 'value="[0-9]+ PARTS?"' "$T/page.txt" && break; sleep 1; done; }
onpage() { grep -q "value=\"$1\"" "$T/page.txt"; }
rows() { { python3 $ZD/ui.py rows < "$T/page.txt"; puppet scroll 1200 600 -400; sleep 0.5; dump | python3 $ZD/ui.py rows; puppet scroll 1200 600 2000; sleep 0.3; } | sort -u > "$OUT/$1-rows.txt"; sed 's/^/    /' "$OUT/$1-rows.txt"; }
ask() { tap "AXButton desc=\"$1…\"" 1 1; local i; for i in 1 2 3; do dump | python3 $ZD/ui.py sheet > "$OUT/$2-sheet.txt" && break; sleep 1; done; sed 's/^/    | /' "$OUT/$2-sheet.txt"; shot "$2-sheet"; }
asks() { grep -q "to the Trash?" "$OUT/$1-sheet.txt"; }
NOTE=""; SAID='in the Trash|to the Trash\.|could not|reset|Quit .* first|is uninstalled'
HOW=one
go() { # presses Move to Trash and waits for what Perch says after it. In a try that does not count nothing is moved.
  local i; NOTE=""; [ $OK = 1 ] || { tap 'AXButton desc="Cancel"' 1 1; page; return 1; }
  case $HOW in
    clicks) local p; p=$(axxy 'AXButton desc="Move to Trash"'); puppet click $p 2; echo "clicked Move to Trash twice at $p"; sleep 1.2;;
    keys) puppet key return return; echo "pressed Return twice"; sleep 1.2;;
    *) tap 'AXButton desc="Move to Trash"' 1 1.2;;
  esac
  for i in $(seq 1 25); do page; if grep -q AXSheet "$T/page.txt"; then [ $i = 3 ] && tap 'AXButton desc="Move to Trash"' 1 1; else NOTE=$(python3 $ZD/ui.py note "$SAID" < "$T/page.txt"); fi; [ -n "$NOTE" ] && break; sleep 1; done
  echo "    says: $NOTE"; shot "$1-after"; }
says() { has "$NOTE" "$1"; }
closed() { grep -q "^end of tree" "$T/page.txt" && not grep -q AXSheet "$T/page.txt"; }
trash() { ls -A ~/.Trash | wc -l | tr -d ' '; }
kill_() { pkill -f "$1/Contents/MacOS/"; sleep 1.5; }
# what this part counted, as the other parts count it
counts() { TRIED=$TRIES; COUNTED=$((TRIES-VOIDS)); }
