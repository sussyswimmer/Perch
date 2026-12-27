# Temporary: the earlier run in which 24 questions stood, again, with the list of the test Mac and with that of a person.
AXPERCH="/Applications/Perch.app/Contents/MacOS/Perch"
st() { hand mins "$1" | grep -oE '=[01]' | tr -d '=\n'; }                 # 1 for each window in the Dock, by title
until_() { local i w="$1"; shift; for i in $(seq 1 14); do [ "$("$@")" = "$w" ] && return 0; sleep 0.3; done; echo "[$("$@")] and [$w]"; return 1; }
tile() { puppet clickon "$1" --role AXButton; sleep 0.4; }
quitall() { local a; for a in "$@"; do osascript -e "tell application \"$a\" to quit" >/dev/null 2>&1; done; sleep 0.8; }
infront() { until_ "$1" puppet front; }
shown() { hand list | grep -cE "^[0-9]+ $1 "; }
more_keys() { python3 - "$SUP/shortcuts.json" <<'P'
import json, sys
l = json.load(open(sys.argv[1]))
l += [{"id": "c" + v, "combo": {"code": k, "mods": 256+512+2048+4096}, "action": {"kind": "command", "value": v}} for v, k in dict(minimizeall=40, unminimizeall=45, minimizeothers=46, minimizeappothers=47).items()]
json.dump(l, open(sys.argv[1], "w"))
P
}
mkdir -p ~/docs; for n in one two three four five; do echo $n > ~/docs/$n.txt; done
docs() { local n f=(); for n in "$@"; do f+=("$HOME/docs/$n.txt"); done; open -a TextEdit "${f[@]}"; until_ $# doccount; sleep 0.8; }
doccount() { hand mins TextEdit | grep -oE '=[01]' | grep -c .; }
# names : whose questions stand, one line each
names() { puppet ax com.apple.UserNotificationCenter 40 2>/dev/null | grep -oE '“[^”]+” is requesting' | sed 's/ is requesting//'; }
byperch() { names | grep -c Perch; }
# nq WORDS : the questions that stand now, and the looks macOS has noted of all apps since the pass began
nq() { echo "    QUESTIONS $1: $(qs), looks $(($(pics) - LP))"; }
# pass_ WORDS LIST LEAST PARTS... : the parts with a fresh list. LIST "as it is": the Mac just as the test set it up
pass_() {
  local PW="$1" PL="$2" PM="$3" PT; shift 3; time_left || return; echo; echo "##### $PW ($(date +%T))"; PT="$OUT/questions-$1-${PL// /-}.txt"
  [ "$PL" = "as it is" ] || { quit || force; clearq; state "$AXPERCH" dev.perch.Perch "$PL"; sleep 1; }
  LP=$(pics); python3 $Z/approval.py show dev.perch.Perch "$AXPERCH"; QB=$(byperch); echo "    before: $(qs) questions, $QB of Perch"
  ( while :; do echo "$(date +%T) $(qs) $(($(pics) - LP))"; sleep 1; done > "$PT" ) & TICK=$!; tilekeys
  for PART in "$@"; do source $Z/$PART.sh; done
  # what came next in that run: another start, and windows put at the edges
  restart; shut; wopen WinC "Gamma:200,150,900,600"; hand raise WinC Gamma; for PART in maximize right lastThird; do do_ $PART 1; done; sleep 1; nq "after the edges"
  kill $TICK; wait $TICK 2>/dev/null; QN=$(qs); QP=$(byperch); QL=$(($(pics) - LP)); shot "pile-${PL// /-}"; names | sort | uniq -c | sed 's/^/      asks: /'; python3 $Z/approval.py show dev.perch.Perch "$AXPERCH"
  try "questions, $PW"; [ "$QB" = 0 ] && echo "  before: no question of Perch stood" || void "a question of Perch stood already"
  did "macOS noted at least $PM looks" test "$QL" -ge "$PM"; did "every question says whose it is" eq "$(names | grep -c .)" "$QN"
  echo "COUNT $PW: $QN questions, $QP of them of Perch, $QL looks, at most $(awk '{ if ($2 > m) m = $2 } END { print m + 0 }' "$PT") at once"
  case $PL in "as it is"|rig*) ;; asked-*) saw "no question of Perch stands" eq "$QP" 0;; *) saw "one question of Perch at most stands" test "$QP" -le 1;; esac
  wquit WinA WinB WinC WinH; quitall TextEdit; clearq
}
