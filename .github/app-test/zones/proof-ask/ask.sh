# Temporary: how many questions about the screen stand, after one use and after several, while none is answered.
AXPERCH="/Applications/Perch.app/Contents/MacOS/Perch"
qs() { puppet windows UserNotificationCenter 2>/dev/null | grep -c .; }
clearq() { killall UserNotificationCenter 2>/dev/null; sleep 0.4; }
approvals() { python3 $Z/approval.py show "$AXPERCH"; python3 $Z/approval.py show dev.perch.Perch; }
# watchq SECONDS : every change of the number of questions until then. Q is the number at the end.
watchq() { local e n l=-1 o=""; e=$(($(date +%s) + $1)); while [ "$(date +%s)" -lt $e ]; do n=$(qs); [ "$n" = "$l" ] || { o="$o $(date +%T)=$n"; l=$n; }; sleep 0.25; done; Q=$(qs); echo "    questions for $1 s:$o"; }
# ready forgotten|old : Perch starts with macOS never having asked, or having asked 40 days ago
ready() {
  quit || force; killall replayd 2>/dev/null; clearq
  case $1 in forgotten) python3 $Z/approval.py forget "$AXPERCH" dev.perch.Perch;; old) python3 $Z/approval.py old "$AXPERCH" 40; python3 $Z/approval.py old dev.perch.Perch 40;; esac
  killall replayd 2>/dev/null; sleep 0.5; start; shut; hand raise WinA Marble; approvals
}
says() { puppet ax dev.perch.Perch 40 2>/dev/null | grep AXStaticText | grep -oE 'value="[^"]{3,80}"' | sort | uniq -c | grep -iE 'screen|macos|answer|record|allow|read|copied|window|question|saved' | head -8 | sed 's/^/    says /'; }
hover() { puppet move 960 700; sleep 0.5; puppet move 960 1078; sleep 1.1; puppet hoveron "$1" --role AXButton >/dev/null; sleep 0.7; puppet hoveron "$1" --role AXButton | cut -c1-120; sleep 1.6; }
# use KIND : takes pictures of the screen the way a person does. SEEN says what came of it.
use() {
  local t; t=$(date +%T)
  case $1 in
    dock) hover WinA; SEEN="names over the dock: $(puppet ax dev.perch.Perch 40 | grep -v AXMenu | grep -cE '"(Marble|Coral|Slate)"')";;
    tab) SEEN="$(hand cmdtab tab sleep:0.8 esc | grep -m1 'marked')";;
    shot) hand hot 41; sleep 2.2; SEEN="thumbnail: $(puppet count Annotate --exact --role AXButton)";;
    grab) puppet key ctrl+opt+cmd+t; sleep 0.9; SEEN="box: $(puppet windows Perch | grep -c 'layer 1000')"; puppet drag 320 220 700 420 0.4; sleep 2;;
    record) hand hot 40; sleep 1; puppet type "record the screen"; sleep 1; puppet key return; sleep 2.5; SEEN="launcher used, windows of Perch $(puppet windows Perch | grep -c .)";;
    sound) open -a /Applications/Perch.app; sleep 1; settings "Now Playing" >/dev/null; puppet axpress "Open the Full-Screen Player" >/dev/null; sleep 2.5; SEEN="player: $(puppet windows Perch | grep -c '0,0 1920x1080')";;
  esac
  echo "    $t $1: $SEEN"
}
undo() { case $1 in dock) puppet move 960 700;; shot) puppet key esc;; record) hand hot 40; sleep 0.8; puppet type "record the screen"; sleep 0.8; puppet key return; sleep 1;; sound) puppet key esc; sleep 0.5; shut;; esac; }
# count KIND STATE TIMES : one use, then the others, none answered
count() {
  local b one all i; section "$1, macOS has $2"; ready "$2"; b=$(qs)
  use "$1"; watchq 3; one=$Q; shot "$1-$2-once"; says; approvals; undo "$1"
  for i in $(seq 2 "$3"); do use "$1"; undo "$1"; done; watchq 2; all=$Q; shot "$1-$2-more"; says; approvals
  echo "COUNT $1, $2: $b before, $one after one use, $all after $3 uses"
}
# answer Allow|Settings : a real click on that button of the question on top
answer() { local c; c=$(AXAPP=com.apple.UserNotificationCenter puppet center "$1" --role AXButton 2>/dev/null); [ -n "$c" ] || { echo "    no button $1"; return 1; }; puppet click $c; echo "    clicked $1 at $c"; sleep 0.7; }
