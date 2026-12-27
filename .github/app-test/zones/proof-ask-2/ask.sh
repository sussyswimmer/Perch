# Temporary: how many questions about the screen stand, after one use and after several, while none is answered.
AXPERCH="/Applications/Perch.app/Contents/MacOS/Perch"
qs() { puppet windows UserNotificationCenter 2>/dev/null | grep -c .; }
clearq() { killall UserNotificationCenter 2>/dev/null; sleep 0.4; }
list_() { python3 $Z/approval.py show "$@"; }
# pics : how many pictures and streams of apps macOS has noted so far. asked : how many questions it has shown
pics() { grep -c approveOnStreamStart "$OUT/replayd.log"; }
asked() { grep -c "showAlertWithTitle.*:87" "$OUT/replayd.log"; }
# watchq SECONDS : every change of the number of questions until then. Q is the number at the end.
watchq() { local e n l=-1 o=""; e=$(($(date +%s) + $1)); while [ "$(date +%s)" -lt $e ]; do n=$(qs); [ "$n" = "$l" ] || { o="$o $(date +%T)=$n"; l=$n; }; sleep 0.25; done; Q=$(qs); echo "    questions for $1 s:$o"; }
# again : the capture service begins anew and reads its list
again() { local a; a=$(pgrep -x replayd); killall -9 replayd 2>/dev/null; sleep 0.4; echo "    capture service $a then $(pgrep -x replayd || echo none)"; }
# state NAMES... STATE : what macOS remembers of having asked: forgotten (never), old (40 days ago), rig (as this test Mac is set up), rig-N and asked-N (a yes 5 days ago) with N looks since
state() {
  local s="${@: -1}" w; again
  for w in "${@:1:$#-1}"; do case $s in forgotten) python3 $Z/approval.py forget "$w";; old) python3 $Z/approval.py old "$w" 40;; rig*|asked-*) python3 $Z/approval.py "$s" "$w";; esac; done
  # it reads the list at its first look: one that is up again already has read the old one. Two ends in a row make it wait ten seconds.
  pgrep -x replayd >/dev/null && { killall -9 replayd; sleep 0.4; echo "    once more, now $(pgrep -x replayd || echo none)"; }
  # a picture by the test itself brings it up again, so that no use waits for that
  local t; t=$(date +%s); screencapture -x "$HOME/warm.png"; echo "    capture service $(pgrep -x replayd || echo none), up after $(($(date +%s) - t)) s, macOS has $s"
}
ready() { quit || force; clearq; state "$AXPERCH" dev.perch.Perch "$1"; start; shut; hand raise WinA Marble; sleep 0.3; }
says() { puppet ax dev.perch.Perch 40 2>/dev/null | grep AXStaticText | grep -oE 'value="[^"]{3,80}"' | sort | uniq -c | grep -iE 'screen|macos|answer|record|allow|read|copied|window|question|saved' | head -8 | sed 's/^/    says /'; }
hover() { puppet move 960 700; sleep 0.5; puppet move 960 1078; sleep 1.1; puppet hoveron "$1" --role AXButton >/dev/null; sleep 0.7; puppet hoveron "$1" --role AXButton >/dev/null; sleep 1.6; }
# use KIND : takes pictures of the screen the way a person does. SEEN says what came of it.
use() {
  local t p; t=$(date +%T); p=$(pics)
  case $1 in
    dock) hover WinA; SEEN="names over the dock: $(puppet ax dev.perch.Perch 40 | grep -v AXMenu | grep -cE '"(Marble|Coral|Slate|Pane [0-9])"')";;
    tab) SEEN="$(hand cmdtab tab sleep:1.4 esc | grep -m1 'marked')";;
    shot) hand hot 41; sleep 2.2; SEEN="thumbnail: $(puppet count Annotate --exact --role AXButton)";;
    grab) puppet key ctrl+opt+cmd+t; sleep 0.9; SEEN="box: $(puppet windows Perch | grep -c 'layer 1000')"; puppet drag 320 220 700 420 0.4; sleep 2;;
    record) hand hot 40; sleep 1; puppet type "record the screen"; sleep 1; puppet key return; sleep 2.5; SEEN="windows of Perch $(puppet windows Perch | grep -c .)";;
    sound) settings "Now Playing" >/dev/null; puppet axpress "Open the Full-Screen Player" >/dev/null; sleep 2.5; SEEN="player: $(puppet windows Perch | grep -c '0,0 1920x1080')";;
  esac
  echo "    $t $1: $SEEN, $(($(pics) - p)) looks"
}
undo() { case $1 in dock) puppet move 960 700; sleep 0.5;; shot) puppet key esc;; record) hand hot 40; sleep 0.8; puppet type "record the screen"; sleep 0.8; puppet key return; sleep 1;; sound) puppet key esc; sleep 0.5; shut;; esac; }
# count KIND STATE TIMES : one use, then the others, none answered
count() {
  local b one all i p; time_left || return; section "$1, macOS has $2"; ready "$2"; b=$(qs); p=$(pics)
  try "$1, macOS has $2"; had "no question stands" eq "$b" 0
  use "$1"; watchq 2; one=$Q; shot "$1-$2-once"; says; list_ dev.perch.Perch; undo "$1"
  for i in $(seq 2 "$3"); do use "$1"; undo "$1"; done; watchq 2; all=$Q; shot "$1-$2-more"; list_ dev.perch.Perch
  did "macOS noted looks of Perch" test "$(pics)" -gt "$p"; saw "one question at most stands after $3 uses" test "$all" -le 1
  echo "COUNT $1, $2: $one after one use, $all after $3 uses, $(($(pics) - p)) looks"
}
# cross KIND STATE TIMES : the same thing again and again, none answered, with the looks and the questions after each
cross() {
  local b i p; time_left || return; section "$1 $3 times, macOS has $2"; ready "$2"; b=$(qs); p=$(pics); list_ dev.perch.Perch
  try "$1 $3 times, macOS has $2"; had "no question stands" eq "$b" 0
  for i in $(seq 1 "$3"); do use "$1"; undo "$1"; echo "    after $i: $(($(pics) - p)) looks, $(qs) questions"; done; watchq 2; shot "cross-$1-$2"; list_ dev.perch.Perch
  did "macOS noted looks of Perch" test "$(pics)" -gt "$p"
  case $2 in rig*) ;; *) saw "one question at most stands" test "$Q" -le 1;; esac
  echo "COUNT $1 $3 times, $2: $Q questions, $(($(pics) - p)) looks"
}
# answer Allow|Settings : a real click on that button of the question on top
answer() { local c; c=$(AXAPP=com.apple.UserNotificationCenter puppet center "$1" --role AXButton 2>/dev/null); [ -n "$c" ] || { echo "    no button $1"; return 1; }; puppet click $c; echo "    clicked $1 at $c"; sleep 0.7; }
