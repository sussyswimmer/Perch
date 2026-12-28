# Temporary: what answers in Chinese, Japanese, Korean and Vietnamese cost Perch, beside English of the same length.
# app: f7041d84198fd01a756325965a3c1a984ee3b54f 2b77cdc9c40c74b821f5f600cf9653a24d104534
# os: macos-26 macos-15
# minutes: 26
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 OUT
Z="$PWD/.github/app-test/zones/proof-cjk"; T0=$SECONDS; LIMIT=${LIMIT:-1440}; OS=$(sw_vers -productVersion | cut -d. -f1)
VERSION=$(git -C src rev-parse --short=7 HEAD 2>/dev/null || echo unknown); [ "$VERSION" = f7041d8 ] && OLD=1 || OLD=0
python3 "$Z/answers.py" "$OUT"
for t in hand wins; do ( swiftc -swift-version 5 "$Z/$t.swift" -o "bin/$t" 2>&1 | grep -A6 error: | head -40 ) & done
( clang -c "$Z/hook.c" -o hook.o 2>&1 | grep -A4 error:; swiftc -swift-version 5 -emit-library "$Z/hook.swift" hook.o -framework ApplicationServices -o "$PWD/libhook.dylib" 2>&1 | grep -A6 error: | head -40 ) &
wait
for t in bin/hand bin/wins libhook.dylib; do [ -f $t ] || { fail "without $t nothing can be judged"; return 1; }; done
osascript() { guard 15 osascript "$@"; }
TRIED=0; COUNTED=0; VOIDS=0
# judge WHAT READY HAPPENED RIGHT WHY : the first three are 1 or 0. What was not seen to take place is VOID and never a pass
judge() {
  TRIED=$((TRIED+1))
  if [ "$2" != 1 ]; then VOIDS=$((VOIDS+1)); echo "VOID $1: not ready. $5"; elif [ "$3" != 1 ]; then VOIDS=$((VOIDS+1)); echo "VOID $1: it did not take place. $5"
  elif [ "$4" = 1 ]; then COUNTED=$((COUNTED+1)); pass "$1. $5"; else COUNTED=$((COUNTED+1)); fail "$1. $5"; fi
}
has() { case "$1" in *"$2"*) echo 1 ;; *) echo 0 ;; esac; }
room() { [ $((SECONDS-T0+$1)) -lt $LIMIT ] || { echo "NO TIME for $2"; return 1; }; }
now() { perl -MTime::HiRes=time -e 'printf "%.3f\n", time'; }
# processor time in hundredths of a second
cs() { ps -o cputime= -p "${1:-$(pid)}" 2>/dev/null | awk -F'[:-]' '{t=0; for(i=1;i<=NF;i++) t=t*60+$i} END{printf "%d\n", t*100+.5}'; }
display_() { local i; for i in 1 2 3 4 5 6 7 8 9 10 11 12; do guard 12 screencapture -x /tmp/there.png 2>/dev/null; [ -s /tmp/there.png ] && return 0; caffeinate -u -t 2; puppet move $((500+i)) 500; sleep 5; done; return 1; }
display_ || { fail "NO DISPLAY: this Mac shows nothing, so nothing can be judged"; return 1; }
SYS="/Library/Application Support/com.apple.TCC/TCC.db"
allback() { local s; for s in Accessibility ScreenCapture PostEvent ListenEvent SystemPolicyAllFiles; do sudo sqlite3 "$SYS" "DELETE FROM access WHERE service='kTCCService$s' AND client='dev.perch.Perch'; INSERT INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCService$s','dev.perch.Perch',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; done; sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null; }
HOOK=0; STARTS=0; SEES=0; STALLS="$OUT/stalls.txt"; : > "$STALLS"; ln -sf "$STALLS" /tmp/stalls.txt
# what the main thread did in its standstills, for the start of Perch that ends now
keepstacks() { [ $STARTS = 0 ] || for f in stacks names; do [ -s /tmp/$f.txt ] && mv /tmp/$f.txt "$OUT/$f-$(printf %02d $STARTS).txt"; done; }
hstart() { # opens Perch with the hook
  defaults write $D didFirstRun -bool true; rm -f /tmp/hook.txt /tmp/stacks.txt /tmp/names.txt /tmp/busy /tmp/nap
  open -a /Applications/Perch.app --env "DYLD_INSERT_LIBRARIES=$PWD/libhook.dylib" --stdout "$OUT/perch-out.log" --stderr "$OUT/perch-err.log"
  local i; for i in $(seq 1 40); do alive && break; sleep 0.25; done; sleep 3; STARTS=$((STARTS+1))
  alive || { fail "Perch did not start"; tail -5 "$OUT/perch-err.log"; return 1; }
  if grep -q "loaded $(pid)" /tmp/hook.txt 2>/dev/null; then HOOK=1; else HOOK=0; echo "Perch runs WITHOUT the hook"; tail -5 "$OUT/perch-err.log"; fi
}
# the other way in, when macOS does not hand the hook over: it stands in the app's own Info.plist
hookplist() {
  echo "the hook goes into the Info.plist"; quit || force; local p=/Applications/Perch.app/Contents/Info.plist
  /usr/libexec/PlistBuddy -c "Delete :LSEnvironment" $p 2>/dev/null; /usr/libexec/PlistBuddy -c "Add :LSEnvironment dict" -c "Add :LSEnvironment:DYLD_INSERT_LIBRARIES string $PWD/libhook.dylib" $p; codesign --force --sign - /Applications/Perch.app 2>&1 | tail -1
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/Perch.app; allback; sleep 1; hstart
}
# the launcher, asked of the window server and not of Perch: nothing may read the windows of Perch while it is measured
lshown() { local n; n=$(puppet windows Perch | grep -c '870x610'); [ "$n" -gt 0 ] && echo 1 || echo 0; }
# Settings opens by itself a few seconds after the start. It is closed, or it would be drawn meanwhile and be measured too
setopen() { puppet windows Perch | grep -q 'layer 0 '; }
closeset() {
  local i; for i in $(seq 1 48); do setopen && break; sleep 0.25; done
  for i in 1 2 3 4 5 6; do sleep 0.6; setopen || return 0; [ $i -lt 3 ] || { open -a /Applications/Perch.app; sleep 1; }; puppet key cmd+w; done
  sleep 0.6; ! setopen || echo "SETTINGS IS STILL OPEN and is measured too"
}
# fresh NAME : Perch starts anew. SEES says whether a standstill made on purpose is noticed in this start
fresh() {
  quit || force; keepstacks; sleep 0.5; hstart || return 1; [ $HOOK = 1 ] || return 1; closeset; open -a "$HOME/apps/WinB.app"; sleep 0.5
  local n; n=$(wc -l < "$STALLS"); sleep 0.4; touch /tmp/nap; sleep 1.6; SEES=$(tail -n +$((n+1)) "$STALLS" | awk '$2>=0.55 && $2<1.5{n++} END{print (n>=1)?1:0}')
  echo; echo "start $STARTS, for $1, pid $(pid) ($(date +%T), $((SECONDS-T0)) s). A standstill of 0.6 s made on purpose is seen: $SEES. Windows: $(puppet windows Perch | sed -E 's/.*layer ([0-9-]+) .*\[(.*)\]/\1 [\2]/' | tr '\n' ';' | cut -c1-200)"
}
# rests SECONDS : until Perch uses next to no processor time, twice in a row. Leaves in REST what it had used and when that began
rests() {
  local a b i ok=0; a=$(cs)
  for i in $(seq 1 $(($1*2))); do sleep 0.5; b=$(cs); if [ ! -f /tmp/busy ] && [ $((b-a)) -lt 7 ]; then [ $ok = 0 ] && REST="$(now) $b"; ok=$((ok+1)); [ $ok -ge 3 ] && return 0; else ok=0; fi; a=$b; done
  REST="$(now) $b"; return 1
}
seen() { grep -c "\"kind\": \"$1\".*\"said\": \"$2\"" "$EV"; }
# one WORD [sample] : one answer, from Return until Perch rests. How it went goes to asked.txt, a picture is taken after the measure
one() {
  local w=$1 p c0 t0 i ready=1 asked=0 over=0 rest=0 f0 load why="" SMP=""; p=$(pid); f0=$(cs "$(pgrep -x fontd | head -1)")
  [ "$(lshown)" = 0 ] || { puppet key alt+space; sleep 0.8; }; [ "$(lshown)" = 0 ] || { ready=0; why="the launcher does not close"; }
  puppet key alt+space; sleep 0.9; [ "$(lshown)" = 1 ] || { ready=0; why="$why the launcher does not open"; }
  puppet type "?$w"; sleep 0.8; [ "${2:-}" != sample ] || { sudo sample "$p" 17 3 -mayDie -file "$OUT/sample-$w.txt" > /dev/null 2>&1 & SMP=$!; sleep 1; }
  c0=$(cs); t0=$(now); puppet key return
  for i in $(seq 1 40); do [ "$(seen ask "$w")" -gt 0 ] && { asked=1; break; }; sleep 0.1; done
  if [ $asked = 1 ]; then for i in $(seq 1 400); do [ "$(seen "stream over" "$w")" -gt 0 ] && { over=1; break; }; [ "$(seen "hung up" "$w")" -gt 0 ] && break; sleep 0.25; done; rests 70 && rest=1; else REST="$t0 $c0"; fi; [ -z "$SMP" ] || wait $SMP
  shot "$w" 580 240 770 500; load=$(sysctl -n vm.loadavg 2>/dev/null | tr -d '{}' | awk '{print $1}')
  echo "$w $STARTS $ready $asked $over $rest $([ "$p" = "$(pid)" ] && echo 1 || echo 0) $SEES $t0 $REST $c0 $(cs "$(pgrep -x fontd | head -1)") $f0 ${load:-0} $(printf %03d $N)-$w.png" >> "$OUT/asked.txt"
  python3 "$Z/report.py" "$OUT" "$w" | head -1; [ -z "$why" ] || echo "  $why"
  guard 20 bin/hand read "$OUT/$(printf %03d $N)-$w.png" > "$OUT/read-$w.txt" 2>&1; local end; end=$(tail -c 9 "$OUT/answer-$w.txt" 2>/dev/null | tr -d ' ')
  judge "$w: the end of the answer shows" $((ready && SEES)) $((asked && over)) $(has "$(tr -d ' ' < "$OUT/read-$w.txt")" "${end:-nothing}") "$end"
}
# words WORD [sample] : only now the text is read out of Perch, and what that costs stands by itself
words() {
  local t0 t1 SMP=""; [ "${2:-}" != sample ] || { sudo sample "$(pid)" 5 3 -mayDie -file "$OUT/sample-reading-$1.txt" > /dev/null 2>&1 & SMP=$!; sleep 1; }
  t0=$(now); guard 30 bin/hand bar 400000 > "$OUT/shown-$1.txt"; sleep 0.3; t1=$(now); echo "$1 $t0 $t1" >> "$OUT/readings.txt"; [ -z "$SMP" ] || wait $SMP; python3 "$Z/report.py" "$OUT" "$1" reading
  judge "$1: all of it is there" "$(has "$(head -c 300 "$OUT/shown-$1.txt")" "Paste Answer")" "$(seen "stream over" "$1")" "$(python3 "$Z/shown.py" "$OUT/shown-$1.txt" "$OUT/answer-$1.txt" 2>/dev/null)" "$(wc -c < "$OUT/answer-$1.txt" | tr -d ' ') bytes"
}
# the made-up service, and a key for it typed in Settings
EV="$OUT/events.jsonl.txt"; : > "$EV"; rm -f /tmp/stall /tmp/busy /tmp/nap
python3 -u "$Z/stub.py" > "$OUT/stub-err.txt" 2>&1 & STUB=$!
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do [ -n "$(curl -s http://localhost:8099/)" ] && break; sleep 0.3; done
k="$HOME/Library/Keychains/talk.keychain-db"; security create-keychain -p pw talk.keychain; security set-keychain-settings talk.keychain; security unlock-keychain -p pw talk.keychain; security list-keychains -d user -s "$k" "$HOME/Library/Keychains/login.keychain-db"; security default-keychain -d user -s "$k"
defaults write $D swoop.enabled -bool true; defaults write $D swoop.talk -bool false; defaults write $D swoop.asks -bool true; defaults write $D swoop.model claude-opus-5-6; defaults write $D clips.enabled -bool true
defaults write $D updates.checkedAt -float "$(date +%s)"; for k in launcher.enabled launcher.guideShown shortcuts.enabled; do defaults write $D $k -bool true; done; for k in NSAutomaticSpellingCorrectionEnabled NSAutomaticCapitalizationEnabled NSAutomaticPeriodSubstitutionEnabled; do defaults write -g $k -bool false; done
allback; sleep 1; hstart; [ $HOOK = 1 ] || hookplist
KEY=0
for t in 1 2 3; do
  open -a /Applications/Perch.app; for i in 1 2 3 4 5 6 7 8; do sleep 0.6; puppet axpress Swoop --exact --role AXButton >/dev/null 2>&1 && break; done; sleep 0.9
  if puppet find "A key for Claude is in the Keychain"; then KEY=1; break; fi; h=""
  read -r x y w h <<< "$(puppet ax dev.perch.Perch 30 | grep "AXTextField/AXSecureTextField" | head -1 | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/')"
  [ -n "$h" ] && { puppet click $((x+w/2)) $((y+h/2)); sleep 0.4; puppet type made-up-claude; sleep 0.3; puppet key return; sleep 1.5; } || echo "no field for a key"
done
echo "macOS $(sw_vers -productVersion), Perch $VERSION, $(sysctl -n hw.ncpu) processors"
[ $KEY = 1 ] || { fail "the key is not in the Keychain, so nothing can be asked"; shot no-key; puppet ax dev.perch.Perch 12 > "$OUT/no-key.txt"; kill $STUB; return 1; }
mkdir -p "$HOME/apps/WinB.app/Contents/MacOS"; cp bin/wins "$HOME/apps/WinB.app/Contents/MacOS/WinB"; /usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string test.WinB" -c "Add :CFBundleExecutable string WinB" -c "Add :CFBundleName string WinB" -c "Add :CFBundlePackageType string APPL" -c "Add :CFBundleVersion string 1" -c "Add :NSPrincipalClass string NSApplication" "$HOME/apps/WinB.app/Contents/Info.plist" >/dev/null; codesign -s - --force "$HOME/apps/WinB.app" 2>/dev/null
open -n -a "$HOME/apps/WinB.app" --args --log "$OUT/WinB-keys.log" "Beta:100,700,300,300"; sleep 1.5; touch /tmp/stall
stop_() { rm -f /tmp/stall; kill $STUB 2>/dev/null; pkill -x WinB; quit || force; keepstacks; crashes; echo "TRIED $TRIED COUNTED $COUNTED VOID $VOIDS"; }
section "is the service reached"; fresh "a short answer"; one short1
[ "$(seen "stream over" short1)" = 1 ] || { fail "Perch does not reach the made-up service"; tail -n 5 "$OUT/stub-err.txt"; tail -n 5 "$OUT/perch-err.log"; stop_; return 1; }
# swift WORD EARLY LATE : the longest standstill before the last words and after them, against so many hundredths of a second
swift_() { local e l t; read -r e l t <<< "$(python3 "$Z/report.py" "$OUT" "$1" figures)"; judge "$1: while it comes in, Perch stands still for at most $2 hundredths of a second" $SEES $((e >= 0)) $((e <= $2)) "$e, all over 0.1 s together $t"; judge "$1: when it is over, for at most $3" $SEES $((l >= 0)) $((l <= $3)) "$l"; }
# spotof FILE WORD : where a word stands on the screen, read from a picture of the launcher
spotof() { guard 20 bin/hand read "$1" | python3 -c "
import re,sys
m=re.search(r'“[^”]*%s[^”]*” at (\d+),(\d+) (\d+)x(\d+)'%sys.argv[1],sys.stdin.read())
if m: x,y,w,h=map(int,m.groups()); print(580+x+w//2,240+y+h//2)" "$2"; }
# what a person does with a finished answer: copy it, select in it, click its links
use() {
  local f b x y fx fy hit c i; b=$(guard 20 bin/hand bar 40); shot use 580 240 770 500; f="$OUT/$(printf %03d $N)-use.png"
  printf 'nothing yet' | pbcopy; puppet axpress "Copy" --role AXButton | tail -1 | cut -c1-80; sleep 0.5; pbpaste > "$OUT/copied.txt"; judge "Copy gives the whole answer, letter for letter" $(has "$b" "Paste Answer") $(( $(wc -c < "$OUT/copied.txt") > 20 )) $(cmp -s "$OUT/copied.txt" "$OUT/answer-use1.txt" && echo 1 || echo 0) "$(wc -c < "$OUT/copied.txt" | tr -d ' ') of $(wc -c < "$OUT/answer-use1.txt" | tr -d ' ') bytes"
  # six rows inside the last part, then seven rows over the seam before it
  printf 'nothing yet' | pbcopy; puppet drag 640 475 1000 575 0.5; sleep 0.3; shot use-selected 580 240 770 500; puppet key cmd+c; sleep 0.5; pbpaste > "$OUT/selected.txt"; c=$(grep -c '' "$OUT/selected.txt"); judge "a drag in the finished answer selects its words" $(has "$b" "Paste Answer") $(( $(has "$(cat "$OUT/selected.txt")" "nothing yet") == 0 )) $(( $(python3 "$Z/part_of.py" "$OUT/selected.txt" "$OUT/answer-use1.txt" 40) && c >= 5 )) "$c lines: $(tr '\n' '/' < "$OUT/selected.txt" | cut -c1-200)"
  printf 'nothing yet' | pbcopy; puppet drag 640 335 1000 535 0.5; sleep 0.3; shot use-seam 580 240 770 500; puppet key cmd+c; sleep 0.5; pbpaste > "$OUT/selected-seam.txt"; echo "NOTE a drag over the seam copies $(grep -c '' "$OUT/selected-seam.txt") lines: $(tr '\n' '/' < "$OUT/selected-seam.txt" | cut -c1-200)"
  read -r fx fy <<< "$(spotof "$f" OPENFILE)"; read -r x y <<< "$(spotof "$f" OPENPAGE)"; echo "  the links lie at $fx,$fy and $x,$y"
  [ -n "$fy" ] && puppet click $fx $fy; sleep 1.8; c=$(pgrep -x Calculator | wc -l | tr -d ' '); hit=$(grep -c '"kind": "hit"' "$EV"); [ -n "$y" ] && puppet click $x $y; for i in $(seq 1 40); do [ "$(grep -c '"kind": "hit"' "$EV")" -gt "$hit" ] && break; sleep 0.25; done
  judge "links in the finished answer: the page opens, the file does not" $(( ${#fy} > 0 && ${#y} > 0 )) $(( $(grep -c '"kind": "hit"' "$EV") > hit )) $(is_ "$c" 0) "Calculator open: $c"; pkill -x Calculator; pkill -x Safari; sleep 0.6
}
is_() { [ "$1" = "$2" ] && echo 1 || echo 0; }
three() { room 95 $1 || return 1; fresh $1 && { one ${1}1; one ${1}2; words ${1}2; }; fresh "$1 again" && { one ${1}3; words ${1}3; }; }
section "each language: twice in one start, once more after a restart, then the text"
for L in ${LANGS:-zh ko ja}; do three $L || break; for i in 1 2 3; do swift_ $L$i 30 30; done; done
section "paragraphs instead of lines"
for L in ${PARAS:-zhpara kopara enpara}; do room 70 $L || break; fresh $L && { one ${L}1; words ${L}1; case $L in zh*) swift_ ${L}1 15 30 ;; ko*) swift_ ${L}1 25 30 ;; *) swift_ ${L}1 15 150 ;; esac; }; done
section "what a person does with a finished answer"
room 70 use && fresh use && { one use1; words use1; swift_ use1 30 30; use; }
section "910 lines"
room 130 "910 lines, zh" && fresh "910 lines, zh" && { one longzh1; words longzh1; swift_ longzh1 30 30; }
section "three languages in every line"
room 45 asian && fresh asian && { one asian1; words asian1; swift_ asian1 30 30; }
section "what is not changed: English and Vietnamese, for these the limits are the times before"
for L in ${KEPT:-en vi}; do three $L || break; for i in 1 2 3; do swift_ $L$i 30 80; done; done
room 60 "910 lines, en" && fresh "910 lines, en" && { one longen1; words longen1; }
if [ $OLD = 0 ]; then
  section "just under the length from which an answer stays in parts, for the figures only"; room 60 "short ones" && fresh "short ones" && for L in zh ja ko; do one ${L}less1; done
  W=""; section "other scripts, for the figures only"; room 60 "other scripts" && fresh "other scripts" && for L in hi th ar ru emoji; do room 40 $L || break; one ${L}1; W=$L; done; [ -z "${W:-}" ] || words ${W}1; fi
rm -f /tmp/stall; pkill -x WinB; quit || force; keepstacks
section "all of it"; python3 "$Z/report.py" "$OUT"; stop_
[ "$COUNTED" -ge 10 ] && [ $((VOIDS*5)) -le "$TRIED" ] || fail "too few steps counted"
