# Temporary: shared by the parts of this zone.
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 OUT
Z="$PWD/.github/app-test/zones/last-talk"; U=http://localhost:8099; T0=$SECONDS
OS=$(sw_vers -productVersion | cut -d. -f1)
for t in hand eye kit words nt wins song; do ( swiftc -swift-version 5 "$Z/$t.swift" -o "bin/$t" 2>&1 | grep -A6 error: | head -40 ) & done
( clang -c "$Z/hook.c" -o hook.o 2>&1 | grep -A4 error:; swiftc -swift-version 5 -emit-library "$Z/hook.swift" hook.o -framework ApplicationServices -o "$PWD/libhook.dylib" 2>&1 | grep -A6 error: | head -40 ) &
wait
for t in bin/hand bin/eye bin/kit bin/words bin/nt bin/wins bin/song libhook.dylib; do [ -f "$t" ] || fail "$t was not built"; done
osascript() { guard 15 /usr/bin/osascript "$@"; }
# Every verdict goes through here: a step that was not seen is VOID and never a pass.
TRIED=0; COUNTED=0; VOIDS=0
# num TEXT [OTHERWISE] : the number at its beginning. A text without one must not end up in a sum
num() { local s; s=$(echo "$1" | grep -oE '^-?[0-9]+' | head -1); echo "${s:-${2:-0}}"; }
# what a part leaves behind for the next one, since each runs in a shell of its own
KEPT="FAILS TRIED COUNTED VOIDS N SERVED HOOK EN"
keep() { local k; for k in $KEPT; do echo "$k=$(eval echo "\${$k:-0}")"; done > /tmp/kept.new && mv /tmp/kept.new /tmp/kept; }
v() { count_ "$@"; keep; }
count_() { TRIED=$((TRIED+1)); case "$1" in PASS) COUNTED=$((COUNTED+1)); pass "${*:2}" ;; FAIL) COUNTED=$((COUNTED+1)); fail "${*:2}" ;; *) VOIDS=$((VOIDS+1)); echo "VOID ${*:2}" ;; esac; }
# judge WHAT READY HAPPENED RIGHT WHY : READY, HAPPENED and RIGHT are 1 or 0
judge() { if [ "$2" != 1 ]; then v VOID "$1: not ready. $5"; elif [ "$3" != 1 ]; then v VOID "$1: the step itself did not take place. $5"; elif [ "$4" = 1 ]; then v PASS "$1. $5"; else v FAIL "$1. $5"; fi; }
is() { [ "$1" = "$2" ] && echo 1 || echo 0; }
has() { case "$1" in *"$2"*) echo 1 ;; *) echo 0 ;; esac; }
no() { [ "$1" = 1 ] && echo 0 || echo 1; }
room() { [ $((SECONDS-T0+${1:-30})) -lt ${LIMIT:-1370} ] || { echo "NO TIME for ${2:-this}"; return 1; }; }
# Perch with the hook in it
SYS="/Library/Application Support/com.apple.TCC/TCC.db"
allback() { local s; for s in Accessibility ScreenCapture PostEvent ListenEvent SystemPolicyAllFiles; do sudo sqlite3 "$SYS" "DELETE FROM access WHERE service='kTCCService$s' AND client='dev.perch.Perch'; INSERT INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCService$s','dev.perch.Perch',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; done; sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null; }
HOOK=0
hstart() { # opens Perch with the hook. HOOK says whether it is in; the parts that need the made-up service look at that
  defaults write $D didFirstRun -bool true; rm -f /tmp/hook.txt
  open -a /Applications/Perch.app --env "DYLD_INSERT_LIBRARIES=$PWD/libhook.dylib" --stdout "$OUT/perch-out.log" --stderr "$OUT/perch-err.log"
  local i; for i in $(seq 1 40); do alive && break; sleep 0.25; done; sleep 3
  alive || { fail "Perch did not start"; tail -5 "$OUT/perch-err.log"; return 1; }
  if grep -q "loaded $(pid)" /tmp/hook.txt 2>/dev/null; then HOOK=1; echo "Perch runs with the hook, pid $(pid)"; else HOOK=0; echo "Perch runs WITHOUT the hook, pid $(pid)"; cat /tmp/hook.txt 2>/dev/null; tail -5 "$OUT/perch-err.log"; fi
  return 0
}
# the other way in, when macOS does not hand the hook over: it stands in the app's own Info.plist
hookplist() {
  echo "the hook goes into the Info.plist"; quit || force; local p=/Applications/Perch.app/Contents/Info.plist
  /usr/libexec/PlistBuddy -c "Delete :LSEnvironment" $p 2>/dev/null; /usr/libexec/PlistBuddy -c "Add :LSEnvironment dict" -c "Add :LSEnvironment:DYLD_INSERT_LIBRARIES string $PWD/libhook.dylib" $p; codesign --force --sign - /Applications/Perch.app 2>&1 | tail -1
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/Perch.app; allback; sleep 1; hstart
}
need() { [ $HOOK = 1 ] && [ $SERVED = 1 ] || { v VOID "$1: Perch does not reach the made-up service"; return 1; }; }
hrestart() { quit || force; hstart; }
# the made-up service
EV="$OUT/events.jsonl.txt"; BOX="$OUT/box.jsonl.txt"; : > "$EV"; : > "$BOX"; rm -f /tmp/answer /tmp/hand /tmp/stall /tmp/fields /tmp/busy; : > /tmp/trace.txt; : > /tmp/stalls.txt
python3 -u "$Z/stub.py" > "$OUT/stub-err.txt" 2>&1 & STUB=$!
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do [ -n "$(curl -s $U/state)" ] && break; command sleep 0.3; done; [ "$(curl -s $U/state)" = "0 0 0" ] || fail "the made-up service does not answer: $(cat "$OUT/stub-err.txt")"
hand asker "$OUT/kind-" >> "$BOX" 2>/dev/null & ASKER=$!
now() { perl -MTime::HiRes=time -e 'printf "%.3f\n", time'; }
# tmark WORDS : a line of the test among what Perch itself writes down about its windows
tmark() { echo "$(now) TEST $*" >> /tmp/trace.txt; }
plan() { curl -s -X POST --data-binary "$1" $U/plan >/dev/null; }
state() { curl -s $U/state; }
nasks() { num "$(state | cut -d' ' -f3)"; }
nq() { grep -c '"kind":"question"' "$BOX"; }
last() { python3 - "$EV" <<'P'
import json,sys
a=[json.loads(l) for l in open(sys.argv[1])]; a=[e for e in a if e["kind"]=="ask"]; print(a[-1]["results"][-1] if a and a[-1]["results"] else "")
P
}
# say WORDS : opens the line of Swoop, checks that it is there, writes and sends
say() {
  local i k; for k in 1 2; do puppet key ctrl+opt+s; for i in 1 2 3 4 5 6 7 8; do sleep 0.15; hand box 2>/dev/null | grep -q "a line to write in" && break 2; done; done
  hand box 2>/dev/null | grep -q "a line to write in" || { echo "  the line of Swoop did not open: $(hand box)"; return 1; }
  puppet type "$1"; sleep 0.25; puppet key return
}
# finish [SECONDS without news] : until the plan is used up
finish() {
  local a b old="" still=0 most=$(( ${1:-14} * 5 ))
  while :; do read -r a b _ <<< "$(state)"; [ "${a:-0}" -ge "${b:-0}" ] && return 0; if [ "$a" = "$old" ]; then still=$((still+1)); else still=0; old=$a; fi; [ $still -gt $most ] && return 1; sleep 0.2; done
}
APPS="$HOME/apps"; mkdir -p "$APPS"
mk() { local a="$APPS/$1.app"; mkdir -p "$a/Contents/MacOS"; cp bin/wins "$a/Contents/MacOS/$1"
cat > "$a/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleName</key><string>$1</string><key>CFBundleIdentifier</key><string>test.$1</string><key>CFBundleExecutable</key><string>$1</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>NSHighResolutionCapable</key><true/><key>NSPrincipalClass</key><string>NSApplication</string></dict></plist>
P
codesign -s - --force "$a" 2>/dev/null; }
wopen() { local n="$1"; shift; [ -d "$APPS/$n.app" ] || mk "$n"; open -n -a "$APPS/$n.app" --args --log "$OUT/$n-keys.log" "$@"; sleep 1.5; }
wfront() { open -a "$APPS/$1.app"; sleep 0.7; }
downs() { local n; n=$(grep -c DOWN "$OUT/WinA-keys.log" 2>/dev/null); num "$n"; }
# a keychain of this test's own, so that its password is known
mykeychain() { local k="$HOME/Library/Keychains/talk.keychain-db"; security create-keychain -p pw talk.keychain; security set-keychain-settings talk.keychain; security unlock-keychain -p pw talk.keychain; security list-keychains -d user -s "$k" "$HOME/Library/Keychains/login.keychain-db"; security default-keychain -d user -s "$k"; security default-keychain; }
# typekey KEY : typed in Settings, Swoop, as a person does. Only then macOS lets Perch read it without a question
typekey() {
  local f x y w h; pane_ Swoop; f=$(puppet ax dev.perch.Perch 30 | grep "AXTextField/AXSecureTextField" | head -1); read -r x y w h <<< "$(echo "$f" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/')"
  [ -n "$h" ] && { puppet click $((x+w/2)) $((y+h/2)); sleep 0.4; puppet type "$1"; sleep 0.3; puppet key return; sleep 1; } || echo "no field for a key: $f"
  puppet find "is in the Keychain"; nt closeall >/dev/null; sleep 0.5
}
SERVED=0
served() { local a; a=$(nasks); plan '[{"text":"Over."}]'; say "hello"; finish 5; sleep 0.6; SERVED=$(( $(nasks) > a )); echo "the service is reached: $SERVED, the box: $(hand box)"; [ $SERVED = 1 ] || shot not-served; }
esc() { touch /tmp/hand; puppet key esc; sleep 0.3; rm -f /tmp/hand; }
pane_() { local i; open -a /Applications/Perch.app; for i in 1 2 3 4 5 6 7 8; do sleep 0.6; puppet axpress "$1" --exact --role AXButton >/dev/null 2>&1 && break; done; sleep 0.9; }
lopen() { eye shown || { puppet key alt+space; sleep 0.5; }; eye shown; }
lclose() { local i; for i in 1 2 3; do eye shown || return 0; puppet key alt+space; sleep 0.35; done; }
# go TEXT [wait] : a command of the launcher by its name, and only when it is the chosen row
go() { local r; lclose; lopen || { echo "  the launcher does not open"; return 1; }; puppet type "$1"; sleep 0.6; r=$(eye rows 3); case "$r" in *"* $1"*) ;; *) echo "  the first row is not “$1”:"; echo "$r"; lclose; return 1 ;; esac; puppet key return; sleep "${2:-0.9}"; }
isopen() { puppet find "Open as a window" >/dev/null 2>&1; }
hoverpill() { puppet move 700 300; puppet move 960 14; sleep 0.9; }
tab() { isopen || hoverpill; puppet clickon "$1" --role AXButton --exact >/dev/null || echo "no tab $1"; sleep 0.7; }
kindof() { defaults read-type "$1" "$2" 2>/dev/null | sed 's/Type is //'; }
# read by macOS from a picture; every space taken out, so that a gap read wrongly does not count
letters() { hand read "$1" | tr -d ' '; }
