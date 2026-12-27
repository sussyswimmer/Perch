# Temporary: does the launcher stay when macOS was asked about the key, and does a click elsewhere still close it?
# since WORDS : what happened since that line of the test, with the time from it
since() { python3 - "$1" <<'P'
import sys
a=[l.rstrip("\n").split(" ",1) for l in open("/tmp/trace.txt") if " " in l]; s=[i for i,l in enumerate(a) if l[1]=="TEST "+sys.argv[1]]
if not s: print("  no line “%s”"%sys.argv[1]); sys.exit()
t=float(a[s[-1]][0])
for x in a[s[-1]:][:60]: print("    %+.3f %s"%(float(x[0])-t,x[1][:300]))
P
}
# allow1 HOW [COMMAND] : answers every question of macOS, with Return or with a click on Allow. ASKED counts them. COMMAND comes right after the second
allow1() {
  local f x y w h id k i; ASKED=0
  for k in 1 2 3 4; do
    f=""; for i in $(seq 1 $([ $k = 1 ] && echo 30 || echo 10)); do f=$(puppet windows | grep "^SecurityAgent" | head -1); [ -n "$f" ] && break; sleep 0.12; done; [ -n "$f" ] || break; id=$(echo "$f" | grep -o '#[0-9]*' | head -1); read -r x y w h <<< "$(echo "$f" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/')"; [ -n "$h" ] || break; ASKED=$((ASKED+1))
    puppet click $((x+w*2/3)) $((y+h-76)); sleep 0.4; puppet key cmd+a; puppet type "pw"; sleep 0.3; tmark "Allow $ASKED, with $1"; if [ "$1" = click ]; then puppet click $((x+w-60)) $((y+h-31)); else puppet key return; fi
    for i in $(seq 1 40); do puppet windows | grep -q "^SecurityAgent $id " || break; sleep 0.05; done
    if [ -n "${2:-}" ] && [ $ASKED = 2 ]; then $2; return; fi
  done
}
# ask1 NAME : the launcher asks for the key. UP says whether macOS came with its question
ask1() { lclose; lopen; puppet type "?short"; sleep 0.5; tmark "Return in the launcher, $1"; puppet key return; UP=0; local i; for i in $(seq 1 30); do [ "$(agent)" -gt 0 ] && { UP=1; break; }; sleep 0.15; done; sleep 0.9; [ "$(agent)" -gt 0 ] || UP=0; }
shows() { eye shown && echo 1 || echo 0; }
quiet_() { [ "$(agent)" = 0 ] || answer deny; lclose; sleep 0.4; }
stays() { # stays NAME HOW
  local s b left; ask1 "$1"; shot "open-$1-asked"; allow1 "$2"; sleep 1.2; s=$(shows); sleep 3.3; left=$(agent); b=$(hand bar 200); puppet type "abc"; sleep 0.5; shot "open-$1-after"; since "Return in the launcher, $1"
  judge "$1: after Allow the launcher is still there with its answer" $UP $(( ASKED > 0 && left == 0 )) $(( s == 1 && $(has "$b" "Two and two are four.") )) "macOS asked $ASKED times, there after 1.2 s: $s, $b"
  b=$(hand bar 60); judge "$1: and it has the keyboard" $UP $(( ASKED > 0 && left == 0 )) $(has "$b" "field “abc”") "$b"; quiet_
}
atonce() { WAS=$(shows); tmark "a click elsewhere at once"; puppet click 510 500; tmark "the click is over"; }
newkey() { quit || force; security delete-generic-password -s dev.perch.Perch.ai -a claude >/dev/null 2>&1; hstart; closewin; typekey made-up-claude; served; }
part_open() {
  need part_open || return
  section "the launcher after Allow, $VERSION"; local d s gone; update 9990; hstart || return; pkill -x WinB; pkill -x WinA; sleep 0.3; closewin; wopen WinA "Alpha one:500,150,900,700"; wfront WinA; echo "in front: $(puppet front), keys stored $(stored)"
  stays another-app return
  room 40 "Allow with the mouse" && { wfront WinA; stays with-the-mouse click; }
  if [ $SHORT = 0 ]; then
    room 40 "Settings in front" && { pane_ General; echo "in front: $(puppet front)"; stays settings-in-front return; nt closeall >/dev/null; }
    room 40 "a click elsewhere" && { wfront WinA; WAS=0; ask1 "a click at once"; d=$(downs); allow1 return atonce; sleep 0.7; gone=$(no $(shows)); shot open-click-at-once; since "Return in the launcher, a click at once"
    judge "a click elsewhere at once after Allow closes the launcher" $(( UP == 1 && ASKED == 2 && WAS == 1 )) $(( $(downs) > d )) $gone "macOS asked $ASKED times, the launcher was there before the click: $WAS, gone after it: $gone"; sleep 1; quiet_; }
    room 40 "a click later" && { wfront WinA; ask1 "a click later"; allow1 return; sleep 2.5; s=$(shows); d=$(downs); tmark "a click elsewhere later"; puppet click 510 500; sleep 0.6; gone=$(no $(shows)); since "a click elsewhere later"
    judge "a click elsewhere 2.5 s later closes it" $(( UP == 1 && ASKED > 0 && s == 1 )) $(( $(downs) > d )) $gone "there before: $s, gone after: $gone"; quiet_; }
  fi
  newkey
}
