# Temporary: read by last.sh. Perch Cleaner on this Mac. All that it moves was made here: before a yes is pressed, the
# lines of the question are read, and with one strange line in them it is Cancel and a FAIL.
CL=.github/blood-test/cleaner.py; CACHES="$HOME/Library/Caches"; LOADS="$HOME/Downloads"; BIN="$HOME/.Trash"; PERCH="$APP/Contents/MacOS/Perch"; MANY=12000
window() { puppet windows Perch | grep '"Perch Cleaner"' | head -1; }
# snap: the tree of the window goes to out/cleaner.tree. stands PATTERN: the window says so now. Small captions are drawn
# in capitals, so capitals do not count
snap() { puppet ax $D 30 2>/dev/null | perl -ne '$on = /"Perch Cleaner"/ if /^\S/; print if $on' > out/cleaner.tree; }
told_there() { [ "$(grep -ciE "$1" out/cleaner.tree)" -gt 0 ]; }
stands() { snap; told_there "$1"; }
# await SECONDS PATTERN: waits for it, and says how long that took
await() { local s=$SECONDS; while :; do stands "$2" && { echo "$2 after $((SECONDS - s)) s"; return 0; }; [ $((SECONDS - s)) -lt "$1" ] || return 1; sleep 0.4; done; }
words_of() { grep -oE '(value|desc)="[^"]+"|^ *AX[A-Za-z]+ "[^"]+"' out/cleaner.tree | sed -E 's/^[^"]*//' | tr '\n' ' ' | cut -c1-"${1:-500}"; }
# thing NAME [ROLE]: its middle, and on, off or dead, in the last tree
thing() { python3 $CL at out/cleaner.tree "$@"; }
state_of() { thing "$@" | cut -d' ' -f3; }
hit() {
  local x y s=""; snap; read -r x y s <<<"$(thing "$@")"
  case "${s:-none}" in on|off) puppet click "$x" "$y"; return 0;; esac
  fail "\"$1\" can be pressed: ${s:-it is not there}; the window says $(words_of)"; return 1
}
# bring NAME [ROLE]: turns the wheel until it stands between the head of the list and its foot. X and Y are where
bring() {
  local i s left top wide high low; read -r left top wide high <<<"$(box "$(window)")"; low=$((top + high - 90)); top=$((top + 215))
  for i in 1 2 3 4 5 6 7 8 9; do
    s=""; snap; read -r X Y s <<<"$(thing "$@")"; [ -n "$s" ] || { fail "\"$1\" is in the list: $(words_of)"; return 1; }
    [ "$Y" -ge $top ] && [ "$Y" -le $low ] && return 0
    puppet scroll $((left + wide - 70)) $(((top + low) / 2)) $(((top + low) / 2 - Y)); sleep 0.8
  done
  fail "the wheel brings \"$1\" into the list: it is at $X $Y"; return 1
}
# tick NAME on|off: a click on its row
tick() {
  local s; snap; s=$(state_of "$1" AXCheckBox)
  [ "$s" = "$2" ] || { bring "$1" AXCheckBox || return 1; puppet click "$X" "$Y"; sleep 0.6; snap; s=$(state_of "$1" AXCheckBox); }
  [ "$s" = "$2" ] && echo "$1 is $2" || { fail "a click turns \"$1\" $2: ${s:-it is not there}"; return 1; }
}
unfold() { stands "\"$1, closed\"" || return 0; bring "$1, closed" && puppet click "$X" "$Y"; sleep 0.8; }
# none_ticked: takes every tick away. What of this Mac has one from the start must be in no question
none_ticked() {
  local i n name done="-"
  for i in $(seq 1 30); do
    snap; [ "$(state_of "Move to Trash…" AXButton)" = dead ] && { echo "nothing is ticked after $((i - 1)) groups"; return 0; }
    name=""; read -r n name <<<"$(python3 $CL next out/cleaner.tree "$done")"; [ -n "$name" ] || break; done="$done|$name"
    while [ "$n" -gt 0 ]; do puppet axpress "$name" --exact --role AXCheckBox >/dev/null; n=$((n - 1)); sleep 0.5; done
  done
  fail "the boxes of the groups take every tick away"; python3 $CL rows out/cleaner.tree | grep -v 'off$' | head -20; return 1
}
ASKS_MOVE='"Move [0-9]+ items? to the Trash\?"'
# question LINE...: the question is there within half a minute and has these lines and no other. Else it is cancelled
question() {
  await 30 "$ASKS_MOVE" >/dev/null || { fail "the question comes: $(words_of)"; return 1; }
  local right=0; sleep 0.5; snap; python3 $CL sheet out/cleaner.tree all "$@" > out/question.txt || right=1; sed 's/^/  /' out/question.txt
  [ $right = 0 ] && return 0; fail "the question has exactly what was ticked"; puppet key esc; sleep 1; return 1
}
# yes: only ever after a question that was right, and only when the button is there
yes_move() { [ "$(state_of "Move to Trash" AXButton)" = off ] && puppet click $(thing "Move to Trash" AXButton | cut -d' ' -f1,2); }
# cancelled WHAT HOW...: Cancel or Escape takes the question away, and nothing has moved
cancelled() { local what="$1"; shift; "$@" >/dev/null; sleep 1.5; stands "$ASKS_MOVE" && { fail "$what takes the question away"; puppet key esc; sleep 1; }; [ "$(lies)" = "$LIES" ] && pass "$what moves nothing" || fail "$what moves nothing"; }
# lies: where the files of this check are, and what else is in Downloads and in the Trash
lies() { { (cd "$LOADS" && ls -A) | sed 's/^/in Downloads: /'; (cd "$BIN" && ls -A) | sed 's/^/in the Trash: /'; find "$CACHES"/PerchCheck* -maxdepth 2; } 2>/dev/null | grep -v .DS_Store | sort | shasum; }
in_bin() { [ -e "$BIN/$1" ]; }
# tidy: takes away what this check has made, and nothing else
tidy() {
  hdiutil detach -quiet -force "$CACHES/PerchCheckMounted/perch-check-holder/volume" 2>/dev/null; [ "$(mount | grep -c PerchCheckMounted)" = 0 ] || { fail "the disk image goes again"; return 1; }
  rm -rf "${CACHES:?}"/PerchCheck* "${BIN:?}"/perch-check-* "${LOADS:?}"/perch-check-* "${HOME:?}/probe/linked" "${HOME:?}/probe/perch-check-disk.dmg"
}

section "the Cleaner: the files the repository makes for it"
pgrep -x Perch >/dev/null && { stop || true; }
# With access to the whole disk, macOS asks nothing about single folders.
allow kTCCServiceAccessibility; allow kTCCServiceSystemPolicyAllFiles; mkdir -p "$HOME/probe" "$CACHES" "$LOADS" "$BIN" build; puppet move 200 500
shut TextEdit Preview Calculator "System Settings"; close_folders
[ -x bin/rooms ] || swiftc -O .github/blood-test/rooms.swift -o bin/rooms 2>&1 | grep -A4 error:
LINKED=no; [ -e build/Perch.app ] || { ln -s "$APP" build/Perch.app; LINKED=yes; }
Scripts/make-cleanup-fixture.sh --check > out/fixture.txt 2>&1 & F=$!; W=no; while kill -0 $F 2>/dev/null; do listed . && W=yes; sleep 0.3; done; wait $F; R=$?; tail -30 out/fixture.txt
[ $R = 0 ] && pass "the lists for the made files are right" || fail "the lists for the made files are right"
[ $W = no ] && pass "a list for the terminal opens no window" || fail "a list for the terminal opens no window"
[ $LINKED = no ] || rm -f build/Perch.app

section "the Cleaner: its window, a scan, Stop"
tidy; mkdir -p "$CACHES/PerchCheckPlain/perch-check-sub" "$CACHES/PerchCheckMounted/perch-check-holder/volume" "$HOME/probe/linked"
lump() { head -c "$2" /dev/urandom > "$1"; }
lump "$LOADS/perch-check-a.dmg" 300000; lump "$LOADS/perch-check-b.zip" 200000; touch -t 202601010000 "$LOADS"/perch-check-[ab].*; lump "$LOADS/perch-check-new.pkg" 400000
lump "$CACHES/PerchCheckPlain/perch-check-one.bin" 1500000; lump "$CACHES/PerchCheckPlain/perch-check-sub/two.bin" 300000
lump "$CACHES/PerchCheckMounted/perch-check-loose.bin" 1200000; lump "$CACHES/PerchCheckMounted/perch-check-holder/beside.txt" 2000
lump "$HOME/probe/linked/perch-check-far.bin" 1500000; ln -s "$HOME/probe/linked" "$CACHES/PerchCheckLinked"
python3 $CL make "$CACHES/PerchCheckMany" $MANY
hdiutil create -quiet -size 5m -fs HFS+ -volname PerchCheck "$HOME/probe/perch-check-disk.dmg" && hdiutil attach -quiet -nobrowse -mountpoint "$CACHES/PerchCheckMounted/perch-check-holder/volume" "$HOME/probe/perch-check-disk.dmg"
[ "$(mount | grep -c PerchCheckMounted)" = 1 ] && echo "a disk image is mounted in one of them" || fail "a disk image can be mounted in a folder"
start "runs with the Cleaner" --run tool.cleanup; W=$(window); echo "$W"; shot cleaner-first
case "$W" in *'" layer 0 '*' 1040x720]') pass "the Cleaner opens in a window of its own";; *) fail "the Cleaner opens in a window of its own: $(puppet windows Perch | tr '\n' ' ')";; esac
sleep 1; stands '"Scan"' && ! told_there 'Measuring' && pass "nothing is measured before somebody asks" || fail "nothing is measured before somebody asks: $(words_of)"
hit Scan AXButton
if await 90 'Measuring [0-9]+ of 17.* so far'; then
  N=$(grep -oE 'Measuring [0-9]+' out/cleaner.tree | head -1 | cut -d' ' -f2); hit Stop AXButton; sleep 0.5; stands '"Scan Again"' && ! told_there 'Measuring' && pass "Stop ends the scan at once, at $N of 17" || fail "Stop ends the scan at once: $(words_of)"; shot cleaner-stopped
  await 90 '"Scan Again"' >/dev/null
  told_there '"[A-Z][^"]*, [0-9.,]+ (KB|MB|GB)"' && pass "what was found until then stays" || fail "what was found until then stays: $(words_of)"
  sleep 3; stands 'Measuring' && fail "no scan goes on after Stop" || pass "no scan goes on after Stop"
else fail "a scan shows how far it is until it can be stopped: $(words_of)"; fi
# The same look from the terminal, at the same time.
within 400 "$PERCH" --cleanup-dry-run > out/cleanup.json 2> out/cleanup-err.txt & C=$!
S=$SECONDS; if stands '"Scan Again"'; then hit "Scan Again" AXButton; else hit Scan AXButton; fi; sleep 1; shot cleaner-scan
await 330 '"Review"' && pass "a whole scan ends, after $((SECONDS - S)) s" || fail "a whole scan ends: $(words_of)"
shot cleaner-found; words_of 900; echo; wait $C; tail -2 out/cleanup-err.txt; LIES=$(lies)

section "the Cleaner: its list and the ticks"
hit Review AXButton; await 10 '"Back to the summary"' >/dev/null || fail "Review opens the list: $(words_of)"
unfold "App caches"; unfold "Old installers"; snap; python3 $CL rows out/cleaner.tree > out/rows.txt; echo "$(grep -c . out/rows.txt) rows in the window, of this check:"; grep -iE 'perch-?check' out/rows.txt
python3 $CL cli out/cleanup.json "$CACHES/PerchCheck" > out/cli.txt; python3 $CL cli out/cleanup.json "$LOADS/perch-check" >> out/cli.txt; echo "in the terminal:"; cat out/cli.txt
# has GROUP NAME STATE: the window and the terminal say the same of a file of this check
has() {
  local here there; here=$(awk -F'\t' -v g="$1" -v n="$2" '$1 == g && $2 == n { print $3 }' out/rows.txt); there=$(awk -F'\t' -v n="$2" '$3 == n { print $1 }' out/cli.txt)
  [ "$here" = "$3" ] && [ "$there" = "$3" ] && pass "$2 is listed, $3" || fail "$2 is listed, $3: in the window ${here:-not there}, in the terminal ${there:-not there}"
}
for n in PerchCheckPlain PerchCheckMounted PerchCheckMany; do has "App caches" $n on; done; for n in perch-check-a.dmg perch-check-b.zip; do has "Old installers" $n off; done
for n in PerchCheckLinked perch-check-new.pkg; do [ -s out/rows.txt ] && [ -s out/cli.txt ] && [ "$(cat out/rows.txt out/cli.txt | grep -c "$n")" = 0 ] && pass "$n is not listed" || fail "$n is not listed"; done
python3 $CL diff out/cleaner.tree out/cleanup.json; shot cleaner-list
# From here on only what was made here has a tick.
ASKS=no; none_ticked && ASKS=yes
for n in PerchCheckPlain PerchCheckMounted perch-check-a.dmg perch-check-b.zip; do tick $n on || ASKS=no; done
stands '"4 ticked ' && pass "the foot counts what is ticked" || { fail "the foot counts what is ticked: $(words_of)"; ASKS=no; }; shot cleaner-ticked

A="~/Downloads/perch-check-a.dmg"; B="~/Downloads/perch-check-b.zip"; P="~/Library/Caches/PerchCheckPlain/ (what is in it)"; M="~/Library/Caches/PerchCheckMounted/ (what is in it)"; ALL="~/Library/Caches/PerchCheckMany/ (what is in it)"
section "the Cleaner: the question"
if [ $ASKS = yes ]; then
  # Two clicks at once: the second takes a tick away while the question is being written. It comes too late when the row
  # has kept its tick, and then there are more tries. The click is at the right end of the row, where no question reaches.
  CAUGHT=no; read -r LEFT _ WIDE _ <<<"$(box "$(window)")"
  for i in 1 2 3 4 5; do
    tick perch-check-b.zip on && bring perch-check-b.zip AXCheckBox || break
    read -r BX BY _ <<<"$(thing "Move to Trash…" AXButton)"; rooms clicks "$BX" "$BY" $((LEFT + WIDE - 70)) "$Y"; await 30 "$ASKS_MOVE" >/dev/null || break; sleep 0.8; snap
    S=$(state_of perch-check-b.zip AXCheckBox); echo "try $i: perch-check-b.zip is $S"; [ "$S" = off ] && { CAUGHT=yes; break; }
    question "$A" "$B" "$P" "$M" && { puppet key esc; sleep 1; }
  done
  if [ $CAUGHT = yes ]; then shot cleaner-question; question "$A" "$P" "$M" && pass "a tick taken away while the question is written is not in it" && cancelled Cancel puppet clickon Cancel --exact --role AXButton
  else fail "a tick can be taken away while the question is written (each time the question was there first, so this is not checked): $(words_of)"; stands "$ASKS_MOVE" && cancelled Cancel puppet clickon Cancel --exact --role AXButton; fi
  tick perch-check-b.zip off; hit "Move to Trash…" AXButton; question "$A" "$P" "$M" && cancelled Escape puppet key esc
fi

section "the Cleaner: the move"
WHOLE=$(cat "$LOADS/perch-check-a.dmg" "$CACHES/PerchCheckPlain/perch-check-one.bin" "$CACHES/PerchCheckPlain/perch-check-sub/two.bin" | shasum)
beside() { ls -A "$LOADS" "$CACHES" | grep -v 'perch-check-a.dmg\|DS_Store' | sort; }
OTHERS=$(beside); MOVED=no; [ $ASKS = yes ] && hit "Move to Trash…" AXButton && question "$A" "$P" "$M" && yes_move && MOVED=yes
if [ $MOVED = yes ]; then
  for i in $(seq 1 60); do in_bin perch-check-loose.bin && in_bin perch-check-a.dmg && in_bin perch-check-one.bin && break; sleep 0.5; done; sleep 1
  [ "$(cat "$BIN/perch-check-a.dmg" "$BIN/perch-check-one.bin" "$BIN/perch-check-sub/two.bin" 2>/dev/null | shasum)" = "$WHOLE" ] && pass "a yes moves what the question said, whole, to the Trash" || { fail "a yes moves what the question said, whole, to the Trash"; ls -A "$BIN" | grep perch-check | head -20; }
  [ ! -e "$LOADS/perch-check-a.dmg" ] && [ -d "$CACHES/PerchCheckPlain" ] && [ -z "$(ls -A "$CACHES/PerchCheckPlain")" ] && pass "the folder of a cache stays, empty" || fail "the folder of a cache stays, empty: $(ls -AR "$CACHES/PerchCheckPlain" 2>&1 | tr '\n' ' ')"
  [ -e "$CACHES/PerchCheckMounted/perch-check-holder/beside.txt" ] && [ "$(mount | grep -c PerchCheckMounted)" = 1 ] && ! in_bin perch-check-holder && in_bin perch-check-loose.bin && pass "a folder with a mounted disk image stays, and only that" || { fail "a folder with a mounted disk image stays, and only that"; find "$CACHES/PerchCheckMounted" -maxdepth 2; mount | grep PerchCheck; }
  [ -s "$LOADS/perch-check-b.zip" ] && [ -s "$LOADS/perch-check-new.pkg" ] && ! in_bin perch-check-b.zip && [ "$(ls "$CACHES/PerchCheckMany" | wc -l)" -eq $MANY ] && pass "what had no tick stays" || fail "what had no tick stays"
  [ -L "$CACHES/PerchCheckLinked" ] && [ -s "$HOME/probe/linked/perch-check-far.bin" ] && pass "a linked folder stays, and what it leads to" || fail "a linked folder stays, and what it leads to"
  LOST=$(comm -23 <(echo "$OTHERS") <(beside)); [ -z "$LOST" ] && pass "nothing else left Downloads and the caches" || fail "nothing else left Downloads and the caches: $(tr '\n' ' ' <<<"$LOST")"
else fail "a yes moves what the question said: none was pressed"; fi

section "the Cleaner: quitting in the middle of a move"
# The list is measured anew after a move. Nobody needs to wait for all of it.
if [ $MOVED = yes ]; then
  await 20 'Measuring|"Scan Again"' >/dev/null || fail "the list is measured anew after a move: $(words_of)"
  await 20 '"Scan Again"' >/dev/null || { puppet axpress Stop --exact --role AXButton >/dev/null; await 15 '"Scan Again"' >/dev/null || fail "the second scan stops: $(words_of)"; }
  grep -oE '"Moved [^"]*"' out/cleaner.tree | head -1; told_there '"Moved [^"]* to the Trash\. 1 item could not be moved\.' && pass "the window says what moved and that one thing stayed" || fail "the window says what moved and that one thing stayed: $(words_of)"; shot cleaner-moved
fi
listing() { stands '"Back to the summary"' || { hit Review AXButton; sleep 1; }; unfold "App caches"; snap; [ -n "$(thing PerchCheckMany AXCheckBox)" ]; }
listing || { echo "stopped before its row was found, so once more"; hit "Scan Again" AXButton; sleep 1; await 330 '"Scan Again"'; listing; }
ASKS=no; none_ticked && tick PerchCheckMany on && ASKS=yes
if [ $ASKS = yes ] && hit "Move to Trash…" AXButton && question "$ALL" && yes_move; then
  for i in $(seq 1 100); do [ "$(ls "$CACHES/PerchCheckMany" | wc -l)" -lt $MANY ] && break; sleep 0.1; done; S=$SECONDS
  stop && pass "Perch ends in the middle of a move, after $((SECONDS - S)) s" || fail "Perch ends in the middle of a move"; sleep 1
  NOW=$(python3 $CL count "$CACHES/PerchCheckMany" $MANY); read -r LEFT GONE LOST BAD <<<"$NOW"; echo "of $MANY files $GONE are in the Trash and $LEFT where they were"; sleep 2
  [ "${LEFT:-0}" -gt 0 ] && [ "${GONE:-0}" -gt 0 ] && pass "it was in the middle" || fail "it was in the middle (with nothing left, the move was over too soon to check this)"
  [ "$LOST" = 0 ] && [ "$BAD" = 0 ] && pass "each file is whole, in one of the two places" || fail "each file is whole, in one of the two places: $LOST are gone, $BAD are broken or there twice"
  [ "$(python3 $CL count "$CACHES/PerchCheckMany" $MANY)" = "$NOW" ] && pass "nothing moves after the end" || fail "nothing moves after the end"
else fail "a move of many files can begin"; stop || fail "quits with the Cleaner"; fi
tidy

section "the Cleaner: an app and what belongs to it"
ID=org.perchcheck.probe; NEAR=org.perchcheck.other; APPS="$HOME/Applications"; LIB="$HOME/Library"; mkdir -p "$APPS" "$LIB/LaunchAgents"
DATA=("Application Support" Caches HTTPStorages Logs)
echo 'import AppKit; let a = NSApplication.shared; a.setActivationPolicy(.regular); a.run()' > out/tiny.swift; swiftc -O out/tiny.swift -o bin/tiny 2>&1 | grep -A4 error:
plist() { printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict>%s</dict></plist>\n' "$1"; }
pair() { printf '<key>%s</key><string>%s</string>' "$1" "$2"; }
# made NAME ID: an app with its data and something that runs at login. One of its folders has only its name
made() {
  local a="$APPS/$1.app" n; mkdir -p "$a/Contents/MacOS"; cp bin/tiny "$a/Contents/MacOS/$1"
  plist "$(pair CFBundleIdentifier "$2")$(pair CFBundleName "$1")$(pair CFBundleExecutable "$1")$(pair CFBundlePackageType APPL)$(pair CFBundleShortVersionString 1.0)" > "$a/Contents/Info.plist"
  codesign --force --sign - "$a" 2>/dev/null || fail "$1 can be signed"
  for n in "${DATA[@]}"; do mkdir -p "$LIB/$n/$2"; lump "$LIB/$n/$2/data.bin" 50000; done; mkdir -p "$LIB/Application Support/$1"; lump "$LIB/Application Support/$1/data.bin" 50000; defaults write "$2" seen -bool true
  plist "$(pair Label "$2.agent")<key>ProgramArguments</key><array><string>/bin/sleep</string><string>3600</string></array><key>RunAtLoad</key><true/>" > "$LIB/LaunchAgents/$2.agent.plist"
  launchctl bootstrap "gui/$UID" "$LIB/LaunchAgents/$2.agent.plist" 2>&1 | head -2
}
runs_at_login() { launchctl print "gui/$UID/$1.agent" >/dev/null 2>&1; }
# at_home: what there is in the folders an app writes to. The names macOS uses while it writes settings come and go
at_home() { local n; { ls -Ad "$APPS"/* /Applications/* "$LIB"/*; for n in "${DATA[@]}" Preferences LaunchAgents Containers "Group Containers" "Saved Application State"; do ls -Ad "$LIB/$n"/*; done; } 2>/dev/null | grep -v '\.plist\.[A-Za-z0-9]*$' | sort; }
made PerchCheckProbe $ID; made PerchCheckOther $NEAR; echo words > "$APPS/perch-check.txt"; SUM=$(shasum < "$APPS/PerchCheckProbe.app/Contents/MacOS/PerchCheckProbe")
runs_at_login $ID && LOADED=yes || { LOADED=no; echo "nothing can be loaded into the session of this shell"; }
open "$APPS/PerchCheckProbe.app"; start "runs with the apps" --run tool.uninstaller; hit Scan AXButton
await 120 '"Review Apps"' && pass "the apps are read" || fail "the apps are read: $(words_of)"; hit "Review Apps" AXButton; sleep 1
listed_apps() { grep -cE 'AXGroup desc="' out/cleaner.tree; }
snap; ALL=$(listed_apps); hit Search AXTextField && { puppet type PerchCheck; sleep 1; }; await 10 '"PerchCheckProbe, open"' >/dev/null; N=$(listed_apps); echo "rows: $ALL, with the search $N"
told_there '"PerchCheckProbe, open"' && told_there '"PerchCheckOther"' && [ "$N" -lt "$ALL" ] && pass "the search leaves these two, and one is open" || fail "the search leaves these two, and one is open: $(words_of)"
# reads_parts NAME: chooses it, and waits until its parts are there
reads_parts() { hit "$1" && sleep 1 && await 20 '"[0-9]+ parts?"' >/dev/null; }
reads_parts "PerchCheckProbe, open"; shot cleaner-app; S=$(state_of "Uninstall…" AXButton); [ "$S" = dead ] && pass "an open app cannot be uninstalled" || fail "an open app cannot be uninstalled: ${S:-no such button}"
hit "Quit PerchCheckProbe" AXButton; for i in $(seq 1 20); do pgrep -x PerchCheckProbe >/dev/null || break; sleep 0.5; done
pgrep -x PerchCheckProbe >/dev/null && { fail "its Quit ends it"; pkill -x PerchCheckProbe; } || pass "its Quit ends it"
for i in $(seq 1 30); do snap; [ -n "$(thing PerchCheckProbe)" ] && break; sleep 0.5; done; [ -n "$(thing PerchCheckProbe)" ] && pass "the list sees that it has ended" || fail "the list sees that it has ended: $(words_of)"
# The other one in between, so that the parts are read again.
reads_parts PerchCheckOther; reads_parts PerchCheckProbe; words_of 900; echo
within 60 "$PERCH" --leftovers-test $ID > out/leftovers.json 2> out/leftovers-err.txt || { fail "--leftovers-test finds the app"; cat out/leftovers-err.txt; }
python3 $CL cli out/leftovers.json / > out/parts.txt; cat out/parts.txt; WANT=(); STRANGE=""
while IFS=$'\t' read -r S F _; do
  [ "$S" = on ] || continue; WANT+=("~${F#"$HOME"}"); case "$F" in "$APPS/PerchCheckProbe.app"|"$LIB"/*/$ID|"$LIB"/*/$ID.*) ;; *) STRANGE="$STRANGE $F";; esac
done < out/parts.txt
N=${#WANT[@]}; [ -z "$STRANGE" ] && [ "$N" -ge 7 ] && pass "what has its identifier has a tick, and nothing else: $N things" || fail "what has its identifier has a tick, and nothing else: $N things,$STRANGE"
# A folder that has only the name of the app may be another's.
[ "$(awk -F'\t' '$1 == "off" && $2 ~ /Application Support\/PerchCheckProbe$/' out/parts.txt | grep -c .)" = 1 ] && pass "a folder that only has its name has no tick" || fail "a folder that only has its name has no tick"
HAD=$(at_home); ASKED=no; [ -z "$STRANGE" ] && [ "$N" -ge 2 ] && hit "Uninstall…" AXButton && question "${WANT[@]}" && {
  shot cleaner-uninstall; puppet key esc; sleep 1.5; [ -z "$(comm -23 <(echo "$HAD") <(at_home))" ] && ! stands "$ASKS_MOVE" && pass "Escape uninstalls nothing" || fail "Escape uninstalls nothing"
  hit "Uninstall…" AXButton && question "${WANT[@]}" && yes_move && ASKED=yes
}
if [ $ASKED = yes ]; then
  await 30 'PerchCheckProbe is in the Trash, with' && pass "the window says that the app is in the Trash" || fail "the window says that the app is in the Trash: $(words_of)"; sleep 2; shot cleaner-uninstalled
  LOST=$(comm -23 <(echo "$HAD") <(at_home)); MEANT=$(for F in "${WANT[@]}"; do echo "$HOME${F#\~}"; done | sort)
  [ "$LOST" = "$MEANT" ] && pass "the app and its data are gone, and nothing else" || { fail "the app and its data are gone, and nothing else (< meant, > gone)"; diff <(echo "$MEANT") <(echo "$LOST"); }
  [ "$(shasum < "$BIN/PerchCheckProbe.app/Contents/MacOS/PerchCheckProbe" 2>/dev/null)" = "$SUM" ] && pass "the app is whole in the Trash" || { fail "the app is whole in the Trash"; ls -A "$BIN" | grep -i perchcheck; }
  [ $LOADED = no ] || { runs_at_login $ID && fail "what ran at login for it is stopped" || pass "what ran at login for it is stopped"; runs_at_login $NEAR && pass "that of the other app runs on" || fail "that of the other app runs on"; }
else fail "the app can be uninstalled: no yes was pressed"; fi
# Files dropped from Finder on the window. Finder lies over its left part, and the drop is at the right.
close_folders; open "$APPS"; sleep 2; place Finder 0 60 700 560
icon() { AXAPP=com.apple.finder puppet center "$1" --exact 2>/dev/null || AXAPP=com.apple.finder puppet center "${1%.*}" --exact 2>/dev/null; }
read -r X Y W H <<<"$(box "$(window)")"; TO="$((X + W - 200)) $((Y + H / 2))"; F=$(icon perch-check.txt); G=$(icon PerchCheckOther.app); echo "text at ${F:-nowhere}, app at ${G:-nowhere}, dropped at $TO"
if [ -n "$F" ] && [ -n "$G" ]; then
  puppet drag $F $TO 1 0.6; sleep 1.5; stands "Choose an app, or drop one here" && pass "a text dropped on the window changes nothing" || fail "a text dropped on the window changes nothing: $(words_of)"
  puppet drag $G $TO 1 0.6; await 15 "\"$NEAR\"" >/dev/null && pass "an app dropped on the window shows its page" || fail "an app dropped on the window shows its page: $(words_of)"; shot cleaner-dropped
else fail "Finder shows the app and the text: $(AXAPP=com.apple.finder puppet ax com.apple.finder 12 | grep -i perch | head -5)"; fi
close_folders; stop || fail "quits after the apps"
for n in $ID $NEAR; do
  launchctl bootout "gui/$UID/$n.agent" 2>/dev/null; defaults delete $n 2>/dev/null; rm -f "$LIB/LaunchAgents/$n.agent.plist"; for i in "${DATA[@]}" "Saved Application State"; do rm -rf "${LIB:?}/$i/$n" "${LIB:?}/$i/$n.savedState"; done
done
rm -rf "${APPS:?}"/PerchCheck*.app "${APPS:?}/perch-check.txt" "${LIB:?}/Application Support"/PerchCheck* "${BIN:?}"/PerchCheckProbe* "${BIN:?}"/org.perchcheck.*; echo "the Cleaner took until minute $((SECONDS / 60))"
