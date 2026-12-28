# Temporary: where the keyboard is after a drag out of an open folder, after a folder was closed and after what else of Perch comes to the front; and what long answers cost when they are over.
# app: f1264cda8a4015e0d5208a0041bfe8810e70a3be
# os: macos-26
# minutes: 34
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 OUT
Z="$PWD/.github/app-test/zones/proof-keys"; T0=$SECONDS; ALL=${LIMIT:-1990}; OS=$(sw_vers -productVersion | cut -d. -f1)
VERSION=$(git -C src rev-parse --short=7 HEAD 2>/dev/null || echo unknown); ROLE=new; [ "$VERSION" = f60b300 ] && ROLE=old; W=/tmp/work; mkdir -p "$W"
[ $ROLE = new ] && { ALL=$((ALL-60)); FORKEYS=${FORKEYS:-1000}; } || FORKEYS=${FORKEYS:-1400}; LIMIT=$ALL
section "does it compile, and the checks Perch carries"
for t in "hand:$Z/hand.swift" "wins:$Z/keys/wins.swift" "tk:$Z/keys/tk.swift" "lab:$Z/keys/lab.swift" "fonts:$Z/fonts.swift"; do ( swiftc -swift-version 5 "${t#*:}" -o "bin/${t%%:*}" 2>&1 | grep -A6 error: | head -40 ) & done
( clang -c "$Z/hook.c" -o hook.o 2>&1 | grep -A4 error:; swiftc -swift-version 5 -emit-library "$Z/hook.swift" hook.o -framework ApplicationServices -framework Security -o "$PWD/libhook.dylib" 2>&1 | grep -A6 error: | head -40 ) &
wait
for t in bin/hand bin/wins bin/tk libhook.dylib; do [ -f $t ] || { fail "without $t nothing can be judged"; return 1; }; done; for t in lab fonts; do [ -f bin/$t ] || fail "$t did not compile"; done
osascript() { guard 15 osascript "$@"; }
TRIED=0; COUNTED=0; VOIDS=0
# judge WHAT READY HAPPENED RIGHT WHY : the first three are 1 or 0. What was not seen to take place is VOID and never a pass
judge() {
  TRIED=$((TRIED+1))
  if [ "$2" != 1 ]; then VOIDS=$((VOIDS+1)); echo "VOID $1: not ready. $5"; elif [ "$3" != 1 ]; then VOIDS=$((VOIDS+1)); echo "VOID $1: it did not take place. $5"
  elif [ "$4" = 1 ]; then COUNTED=$((COUNTED+1)); pass "$1. $5"; else COUNTED=$((COUNTED+1)); fail "$1. $5"; fi
}
# the lists of warnings, without the lines they stand in and what another compiler calls them
plain() { sed -E 's/:[0-9]+:[0-9]+:/:/; s/ \[#[A-Za-z-]+\]$//' "$1" | tr 'A-Z' 'a-z' | sort -u; }
plain "$Z/known-warnings.txt" > $W/known.txt; plain app/warnings.txt > $W/now.txt 2>/dev/null; comm -13 $W/known.txt $W/now.txt > "$OUT/warnings-new.txt"
judge "it compiled, without a new warning" "$([ -s $W/known.txt ] && [ -f app/warnings.txt ] && echo 1 || echo 0)" "$([ -x "$P" ] && echo 1 || echo 0)" "$([ -s "$OUT/warnings-new.txt" ] && echo 0 || echo 1)" "$(wc -l < $W/now.txt | tr -d ' ') now, $(wc -l < $W/known.txt | tr -d ' ') before, new: $(tr '\n' ';' < "$OUT/warnings-new.txt" | cut -c1-600)"
guard 200 "$P" --calc-check --all > "$OUT/calc-check.txt" 2>&1; c=$?; judge "--calc-check --all" 1 "$(grep -c 'checks passed' "$OUT/calc-check.txt")" "$([ $c = 0 ] && ! grep -q FAIL "$OUT/calc-check.txt" && echo 1 || echo 0)" "exit $c, $(tail -1 "$OUT/calc-check.txt")"
guard 60 "$P" --layout-check > "$OUT/layout-check.txt" 2>&1; c=$?; n=$(grep -c PASS "$OUT/layout-check.txt"); judge "--layout-check" 1 "$([ "$n" -ge 1 ] && echo 1 || echo 0)" "$([ $c = 0 ] && ! grep -q FAIL "$OUT/layout-check.txt" && echo 1 || echo 0)" "exit $c, $n parts pass; $(grep FAIL "$OUT/layout-check.txt" | head -3 | tr '\n' ';')"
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
fresh() { fresh_ "$1" || { echo "the start for $1 is tried once more"; fresh_ "$1"; } || { judge "$1: a start with the meter in it" 0 0 0 "nothing of it is measured"; return 1; }; }
fresh_() {
  ! alive || quit || force; keepstacks; sleep 0.5; hstart || return 1; [ $HOOK = 1 ] || return 1; closeset; open -a "$HOME/apps/WinB.app"; sleep 0.5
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
# asked_ WORD SECONDS : waits until the question has reached the service
asked_() { local i; for i in $(seq 1 $(($2*10))); do [ "$(seen ask "$1")" -gt 0 ] && return 0; sleep 0.1; done; return 1; }
# one WORD [below] : one answer, from Return until Perch rests. below: asked in the chat that is open. How it went goes to asked.txt, a picture is taken after the measure
one() {
  local w=$1 p c0 t0 i ready=1 asked=0 over=0 rest=0 f0 load why=""; p=$(pid); f0=$(cs "$(pgrep -x fontd | head -1)")
  if [ "${2:-}" = below ]; then [ "$(lshown)" = 1 ] || { ready=0; why="the launcher is not open"; }; puppet type "$w"; else
    [ "$(lshown)" = 0 ] || { puppet key alt+space; sleep 0.8; }; [ "$(lshown)" = 0 ] || { ready=0; why="the launcher does not close"; }
    puppet key alt+space; sleep 0.9; [ "$(lshown)" = 1 ] || { ready=0; why="$why the launcher does not open"; }
    puppet type "?$w"; fi
  sleep 0.8; c0=$(cs); t0=$(now); puppet key return
  # a Return that did not send the question is pressed again, and that is said
  for i in 1 2 3; do asked_ "$w" 4 && { asked=1; break; }; [ $i -lt 3 ] || break; echo "  NOT SENT by Return number $i, the launcher is $([ "$(lshown)" = 1 ] && echo open || echo closed), in front is $(puppet front)"; shot "unsent-$w" 580 240 770 500; [ "$(lshown)" = 1 ] || { puppet key alt+space; sleep 0.9; puppet type "?$w"; sleep 0.8; }; c0=$(cs); t0=$(now); puppet key return; done
  if [ $asked = 1 ]; then for i in $(seq 1 400); do [ "$(seen "stream over" "$w")" -gt 0 ] && { over=1; break; }; [ "$(seen "hung up" "$w")" -gt 0 ] && break; sleep 0.25; done; rests 70 && rest=1; else REST="$t0 $c0"; fi
  shot "$w" 580 240 770 500; PICTURE="$OUT/$(printf %03d $N)-$w.png"; load=$(sysctl -n vm.loadavg 2>/dev/null | tr -d '{}' | awk '{print $1}')
  echo "$w $STARTS $ready $asked $over $rest $([ "$p" = "$(pid)" ] && echo 1 || echo 0) $SEES $t0 $REST $c0 $(cs "$(pgrep -x fontd | head -1)") $f0 ${load:-0} $(printf %03d $N)-$w.png" >> "$OUT/asked.txt"
  python3 "$Z/report.py" "$OUT" "$w" | head -1; [ -z "$why" ] || echo "  $why"
  guard 20 bin/hand read "$PICTURE" 432 > "$OUT/read-$w.txt" 2>&1; local end; end=$(tail -c 9 "$OUT/answer-$w.txt" 2>/dev/null | tr -d ' ')
  judge "$w: the end of the answer shows" $((ready && SEES)) $((asked && over)) $(has "$(tr -d ' ' < "$OUT/read-$w.txt")" "${end:-nothing}") "$end"
}
# words WORD parts|whole : only now the text is read out of Perch, and what that costs stands by itself. Then whether it is one text or stands in parts
words() {
  local t0 t1 n r o; t0=$(now); guard 30 bin/hand bar 400000 > "$OUT/shown-$1.txt"; sleep 0.3; t1=$(now); echo "$1 $t0 $t1" >> "$OUT/readings.txt"; python3 "$Z/report.py" "$OUT" "$1" reading
  r=$(has "$(head -c 300 "$OUT/shown-$1.txt")" "Paste Answer"); o=$(seen "stream over" "$1"); [ "$o" -le 1 ] || o=1
  judge "$1: all of it is there" "$r" "$o" "$(python3 "$Z/shown.py" "$OUT/shown-$1.txt" "$OUT/answer-$1.txt" 2>/dev/null)" "$(wc -c < "$OUT/answer-$1.txt" | tr -d ' ') bytes"
  n=$(python3 "$Z/shown.py" "$OUT/shown-$1.txt" "$1" pieces); n_=$n; if [ "$2" = whole ]; then judge "$1: it is one text" "$r" "$o" $((n == 1)) "$n"; else judge "$1: it stands in parts" "$r" "$o" $((n > 1)) "$n of them"; fi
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
stop_() {
  rm -f /tmp/stall; pkill -x WinB; local r q n; r=$(alive && echo 1 || echo 0); quit && q=1 || { q=0; force; }; keepstacks; kill $STUB 2>/dev/null; judge "Perch quits when it is asked to" $STARTED "$r" $q "started $STARTS times with the meter"
  crashes | tee $W/crashes.txt; n=$(ls "$HOME"/Library/Logs/DiagnosticReports/Perch*.ips /Library/Logs/DiagnosticReports/Perch*.ips 2>/dev/null | wc -l | tr -d ' '); judge "no crash report" $STARTED 1 $((n == 0)) "$n"
  echo "TRIED $TRIED COUNTED $COUNTED VOID $VOIDS"
}
is_() { [ "$1" = "$2" ] && echo 1 || echo 0; }
STARTED=1; judge "Perch opens" 1 $KEY "$(alive && echo 1 || echo 0)" "its Settings took the key"
section "the keyboard"
keys_() {
  local TCC C who kind b n k; quit || force; keepstacks; mkdir -p "$OUT/keys"
  TCC="$HOME/Library/Application Support/com.apple.TCC/TCC.db"; C="service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified"
  for b in 1 2 3 4; do
    { sudo sqlite3 "$TCC" "select distinct client||'|'||client_type from access"; sudo sqlite3 "$SYS" "select distinct client||'|'||client_type from access"; echo "/usr/bin/osascript|1"; } 2>/dev/null | sort -u | while IFS='|' read -r who kind; do
      case "$who" in dev.perch*) continue ;; esac
      for k in com.apple.TextEdit com.apple.finder com.apple.systemevents; do sudo sqlite3 "$TCC" "INSERT OR REPLACE INTO access ($C) VALUES('kTCCServiceAppleEvents','$who',$kind,2,3,1,NULL,NULL,0,'$k',NULL,0,$(date +%s));" 2>/dev/null; done
    done
    killall tccd 2>/dev/null; sudo killall tccd 2>/dev/null
    sleep 2; osascript -e 'tell application "Finder" to get name of startup disk' >/dev/null 2>$W/asks.txt && break; echo "the scripts may not speak to Finder yet, number $b: $(cat $W/asks.txt)"
  done
  defaults write com.apple.finder FXEnableExtensionChangeWarning -bool false; defaults write com.apple.TextEdit NSQuitAlwaysKeepsWindows -bool false; killall Finder; sleep 2
  defaults write com.apple.dock autohide -bool true; killall Dock; sleep 1
  OUT="$OUT/keys" ROLE=$ROLE BUDGET=$FORKEYS PYTHONDONTWRITEBYTECODE=1 python3 -u "$Z/keys/keys.py" 2>&1 | tee "$OUT/keys.txt"
  n=$(grep -c '^PASS ' "$OUT/keys.txt"); b=$(grep -c '^FAIL ' "$OUT/keys.txt"); who=$(grep -c '^VOID ' "$OUT/keys.txt"); COUNTED=$((COUNTED+n+b)); FAILS=$((FAILS+b)); VOIDS=$((VOIDS+who)); TRIED=$((TRIED+n+b+who)); [ $((n+b)) -gt 0 ] || fail "nothing of the keyboard counted"
}
keys_; rm -f /tmp/slowkey
section "fonts"; guard 30 bin/fonts
section "long answers as one text"
defaults write $D finder.reopenTab -bool false; open -n -a "$HOME/apps/WinB.app" --args --log "$OUT/WinB-keys.log" "Beta:100,700,300,300"; sleep 1.5; touch /tmp/stall; LATE=-1
# size KIND BORDER [LETTER] [parts]: one answer just under so many thousands. Leaves the standstill after its last words in LATE, in hundredths of a second
size() {
  local w=$1$2$3 e t; one "$w"; read -r e LATE t <<< "$(python3 "$Z/report.py" "$OUT" "$w" figures)"; words "$w" ${4:-whole}
  echo "SIZE $1 $2 $(python3 "$Z/answers.py" "$w"), $n_ text(s), after the last words $LATE, before them $e" | tee -a "$OUT/sizes.txt"
  [ "${4:-whole}" = parts ] || judge "$w: after the last words Perch stands still for at most 40 hundredths of a second" $SEES $((LATE >= 0)) $((LATE <= 40)) "$LATE"
}
if [ $ROLE = old ]; then
  # what the border of today costs on this Mac, just under it
  for t in "" b; do for L in ko ja zh hi ar emoji he hy th; do room 60 "$L$t" || break 2; fresh "$L $t" && size $L 15 "$t"; done; done
  room 60 "over the border" && fresh "over the border" && size ko 19 "" parts
else
  for t in "" b c; do
    section "just under the border, start ${t:-a}"
    for L in ko ja zh hi ar emoji; do room 60 "$L$t" || break 2; fresh "$L $t" && size $L 20 "$t"; done
    [ -n "$t" ] || for L in he hy th code; do room 60 "$L" || break; fresh "$L" && size $L 20; done
  done
  room 60 "over the border" && fresh "over the border" && size ko 24 "" parts
  for t in d e; do section "at 17,000, start $t"; for L in ja emoji hi ar ko; do room 60 "$L$t" || break 2; fresh "$L $t" && size $L 17 "$t"; done; done
fi
section "all of it"; python3 "$Z/report.py" "$OUT"; cat "$OUT/sizes.txt"
section "the end"; [ -n "$(pid)" ] || start; stop_
[ $((VOIDS*5)) -le "$TRIED" ] || fail "too few steps counted"
# run 1798446837
# run 1798447769
