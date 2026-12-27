# Temporary: the tools of this zone. Everything it needs lies in its own folder.
Z=.github/app-test/zones/back2; export OUT
for t in hand wins flip; do swiftc -O $Z/$t.swift -o bin/$t 2>&1 | grep -A4 error:; done
SYS="/Library/Application Support/com.apple.TCC/TCC.db"; SS=com.apple.systempreferences
APPS="$HOME/apps"; mkdir -p "$APPS"
mk() { local a="$APPS/$1.app"; mkdir -p "$a/Contents/MacOS"; cp bin/wins "$a/Contents/MacOS/$1"
cat > "$a/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleName</key><string>$1</string><key>CFBundleIdentifier</key><string>test.$1</string><key>CFBundleExecutable</key><string>$1</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>NSHighResolutionCapable</key><true/><key>NSPrincipalClass</key><string>NSApplication</string></dict></plist>
P
codesign -s - --force "$a" 2>/dev/null; }
wopen() { local n="$1"; shift; [ -d "$APPS/$n.app" ] || mk "$n"; open -n -a "$APPS/$n.app" --args --log "$OUT/$n-keys.log" "$@"; sleep 1.2; }
fr() { hand frame "$1" "$2"; }
words() { local a b; a=$(grep -c KEY "$OUT/$1-keys.log"); hand type a b c d e f; sleep 0.6; b=$(grep -c KEY "$OUT/$1-keys.log"); [ $((b-a)) = 6 ] && pass "$2: 6 typed keys arrive" || fail "$2: $((b-a)) of 6 typed keys arrive"; }
ALL="windows.maximize windows.yellowHides windows.modifierDrag windows.unminimize windows.quitOnClose snippets.enabled keys.quitHold keys.closeHold keys.debounce mouse.invert mouse.clickFilter finder.cut finder.returnOpens finder.escUp finder.middleClick dictation.enabled swoop.enabled"
# only NAMES : these features on, the others off
only() { local k; for k in $ALL; do defaults write $D $k -bool false; done; for k in "$@"; do defaults write $D $k -bool true; done; }
feat() { SET=$1; if [ $1 = all ]; then only $ALL; else only; fi; }
DB() { sudo sqlite3 "$SYS" "SELECT auth_value FROM access WHERE client='dev.perch.Perch' AND service='kTCCServiceAccessibility';" | tr '\n' ' '; }
extras() { sudo sqlite3 "$SYS" "SELECT service||'='||auth_value FROM access WHERE client='dev.perch.Perch' AND service IN ('kTCCServicePostEvent','kTCCServiceListenEvent');" | tr '\n' ' '; }
pane() { osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; sleep 1; open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"; sleep 6; }
closeset() { osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; }
sw() { local v; v=$(flip value); case "$v" in 0|1) echo "$v" ;; *) pane; flip value ;; esac; }
now() { perl -MTime::HiRes=time -e 'printf "%.2f", time'; }
since() { perl -e 'printf "%.1f", $ARGV[0]-$ARGV[1]' "$(now)" "$1"; }
n() { hand taps Perch | grep -c ' on '; }
press() { local p; p="$(flip press)"; T0=$(echo "$p" | sed -nE 's/^pressed ([0-9.]+) .*/\1/p'); [ "$T0" ] || { T0=$(now); echo "    the switch: $p"; }; echo "    $1 $p"; }
# still : keys are sent all the time around the next press. stood WHAT : how long none arrived after it
still() { hand gap 3 > "$OUT/gap.txt" & GAP=$!; sleep 0.4; }
stood() { wait $GAP; read -r LOSTKEYS STOOD < <(perl -ne 'if (/lost (\d+) from (\S+) to (\S+)/) { print $1, " ", $1 ? sprintf("%.2f", $3-$2+0.025) : 0, "\n" }' "$OUT/gap.txt"); echo "    $(cat "$OUT/gap.txt"), switch pressed at $T0"
  [ "$STOOD" ] || { fail "$1: the keys were not measured"; return; }; soon "$STOOD" 0.5 && pass "$1: keys stood still for $STOOD s, $LOSTKEYS lost" || fail "$1: keys stood still for $STOOD s, $LOSTKEYS lost"; }
stored() { local i; for i in $(seq 1 24); do [ "$(DB)" = "$1" ] && return 0; sleep 0.25; done; return 1; }
# watch TARGET SECONDS : looks again and again, seconds since the switch was pressed:watchers/keys of 3
watch() { local e c k s="" after=0; HIT=""; DEAD=0; LOOKS=0; while :; do c=$(n); e=$(since $T0); k=$(hand arrive key 3 | sed -E 's/.*arrived ([0-9]+).*/\1/'); s="$s $e:$c/$k"; LOOKS=$((LOOKS+1)); [ "$k" -ge 1 ] 2>/dev/null || DEAD=$((DEAD+1))
  if [ "$c" = "$1" ]; then [ -z "$HIT" ] && HIT=$e; after=$((after+1)); [ $after -ge 4 ] && break; else HIT=""; after=0; fi; [ "${e%.*}" -ge "$2" ] && break; done; echo "   $s"; }
W0="303 207 701 503"
# does Perch itself hear the keys: right Option and the left arrow put the window on the left half
rings() { local f; hand set WinA "Alpha one" $W0 >/dev/null; hand raise WinA "Alpha one"; sleep 0.2; hand ring left; sleep 0.4; f=$(fr WinA "Alpha one"); hand ring z; echo "    after right Option and left: $f"; case "$f" in "0 "*) return 0 ;; esac; return 1; }
look() { S=$((${S:-0}+1)); sample $(pid) 2 -file "$OUT/still-$S.txt" >/dev/null 2>&1; echo "    sample still-$S.txt"; hand taps | cut -c1-110; }
keysok() { TK=$((${TK:-0}+LOOKS)); LOST=$((${LOST:-0}+DEAD)); [ "$DEAD" = 0 ] && pass "$1: keys arrive in every look" || { fail "$1: no key in $DEAD of $LOOKS looks"; look; }; }
# row_ VALUE : what is stored about Perch, written without the switch
row_() { if [ "$(DB)" ]; then sudo sqlite3 "$SYS" "UPDATE access SET auth_value=$1 WHERE client='dev.perch.Perch' AND service='kTCCServiceAccessibility';"; else sudo sqlite3 "$SYS" "INSERT INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCServiceAccessibility','dev.perch.Perch',0,$1,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; fi; sudo killall tccd; }
K=0
# Perch started again, what it wrote before is kept
up() { quit || force; [ -s "$OUT/perch-err.log" ] && mv "$OUT/perch-err.log" "$OUT/err-$K.log"; K=$((K+1)); start >/dev/null; sleep 3; echo "    Perch started, number $K, at $(now)"; }
VOIDS=0; COUNTED=0
void() { VOIDS=$((VOIDS+1)); echo "VOID $1"; }
on_() { [ "$(sw)" = 1 ] && [ "$(DB)" = "2 " ] && return 0; press "on"; stored "2 "; }
# ready : a fresh Perch with the switch on, its watchers there and the ring at work
ready() { local i; for i in 1 2 3; do on_; up; B=$(n); [ "$B" -gt 0 ] && rings && return 0; echo "    start $i: $B watchers, switch $(sw), stored $(DB)"; done; return 1; }
# The switch answers without a person at the Mac.
KEEP=$(mktemp -d)
keep() { [ -s "$KEEP/$1" ] || security authorizationdb read "$1" > "$KEEP/$1" 2>/dev/null; }
open_switch() { local R r
  for r in com.apple.tcc.util.admin system.preferences system.preferences.security; do keep $r; sudo security authorizationdb write $r allow >/dev/null 2>&1; done
  pane; echo "switch $(sw), stored $(DB)"; press "first"; sleep 2; echo "switch $(sw), stored $(DB)"
  R=$(log show --last 14s --info --debug --style compact --predicate 'process == "authd" OR subsystem == "com.apple.Authorization"' 2>/dev/null | grep -oE "(system|com\.apple)\.[A-Za-z0-9._-]+" | grep -vE "Authorization$|SecurityAgent|systempreferences$|authd|xpc" | sort -u | head -12); echo "rights: $(echo $R)"
  for r in $R; do security authorizationdb read "$r" >/dev/null 2>&1 && keep "$r" && sudo security authorizationdb write "$r" allow >/dev/null 2>&1; done
  puppet key esc; sleep 1; pane; echo "switch $(sw), stored $(DB)"
  # Off and on once by the switch, so what is stored is what macOS wrote.
  [ "$(DB)" = "2 " ] && { press "off"; stored "0 " || { echo "the switch does not take"; shot switch; flip tree > "$OUT/tree.txt"; }; sleep 1; }
  [ "$(DB)" = "0 " ] && { press "on"; stored "2 "; }; echo "switch $(sw), stored $(DB)"; }
