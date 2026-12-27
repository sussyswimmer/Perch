# Accessibility switched off while Perch runs, and on again. A try counts only when macOS stored the change
# and Perch's watchers were there before; everything else is VOID and never a PASS.
source .github/app-test/zones/windows/common.sh
sed '/^section "the permission removed while Perch runs, by command"/,$d' $Z/part-gone.sh > /tmp/gone.sh; source /tmp/gone.sh
sed '/^for t in usual every every/,$d' $Z/part-switchoff.sh | sed 's/^wopen WinA [^;]*; //' > /tmp/off.sh; source /tmp/off.sh
SS=com.apple.systempreferences; VOIDS=0; COUNTED=0; W0="303 207 701 503"
void() { VOIDS=$((VOIDS+1)); echo "VOID $1"; }
now() { perl -MTime::HiRes=time -e 'printf "%.1f", time'; }
since() { perl -e 'printf "%.1f", $ARGV[0]-$ARGV[1]' "$(now)" "$1"; }
n() { hand taps Perch | grep -c ' on '; }
press() { AXAPP=$SS puppet axpress Perch_Toggle >/dev/null; }
# stored WANTED : waits up to 5 s until macOS has it so
stored() { local i; for i in $(seq 1 20); do [ "$(DB)" = "$1" ] && return 0; sleep 0.25; done; return 1; }
# watch TARGET SECONDS : looks again and again, watchers/keys of 3. HIT is when the target was first there, DEAD how many looks got no key
watch() { local t0 e c k s="" after=0; t0=$(now); HIT=""; DEAD=0; while :; do c=$(n); k=$(hand arrive key 3 | sed -E 's/.*arrived ([0-9]+).*/\1/'); e=$(since $t0); s="$s $e:$c/$k"; [ "$k" = 0 ] && DEAD=$((DEAD+1))
  if [ "$c" = "$1" ]; then [ -z "$HIT" ] && HIT=$e; after=$((after+1)); [ $after -ge 4 ] && break; else HIT=""; after=0; fi; [ "${e%.*}" -ge "$2" ] && break; done; echo "   $s"; }
# does Perch itself hear the keys: right Option and the left arrow put the window on the left half
rings() { local f; hand set WinA "Alpha one" $W0 >/dev/null; hand raise WinA "Alpha one"; sleep 0.2; hand ring left; sleep 0.4; f=$(fr WinA "Alpha one"); hand ring z; echo "    after right Option and left: $f"; case "$f" in "0 "*) return 0 ;; esac; return 1; }
keysok() { [ "$DEAD" = 0 ] && pass "$1: keys arrive in every look" || { fail "$1: no key in $DEAD looks"; look; }; }
closeset() { osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; }
# ready : a fresh Perch with the permission, its watchers on, the switch on
ready() { local i; for i in 1 2 3 4; do closeset; quit || force; giveback; sleep 2; start >/dev/null; sleep 2; B=$(n); [ "$B" -gt 0 ] && rings && return 0; done; return 1; }
gone() { [ "$HIT" ] && { pass "$1: all $B watchers closed after $HIT s"; return 0; }; fail "$1: $(n) of $B watchers stay although the permission is gone"; return 1; }
came() { [ "$HIT" ] && pass "$1: $B of $B watchers back after $HIT s" || fail "$1: $(n) of $B watchers back"; words WinA "$1"; rings && pass "$1: the ring works again" || fail "$1: the ring does not work"; }
( notifyutil -v -w com.apple.tcc.access.changed > "$OUT/notice.txt" 2>&1 & )

# usual or all, then the seconds it stays off; Perch is not started again in between, as with a person
switched() { local set="$1" s w; shift; section "$set: by the switch in System Settings"; if [ $set = all ]; then only $ALL; else only; fi
  ready || { void "$set: Perch has no watchers to begin with"; return; }; echo "  $B watchers"; pane
  for s in "$@"; do w="$set, off for $s s"; echo "- $w"; hand raise WinA "Alpha one"
    [ "$(isw)" = 1 ] && [ "$(DB)" = "2 " ] && [ "$(n)" = "$B" ] || { void "$w: switch $(isw), stored $(DB), $(n) of $B watchers before"; ready; pane; continue; }
    press; stored "0 " || { void "$w: macOS did not store it, switch $(isw), stored $(DB)"; puppet key esc; sleep 1; continue; }
    if [ $s = 0 ]; then press; stored "2 " || { void "$w: not back on"; ready; pane; continue; }; COUNTED=$((COUNTED+1)); sleep 1; watch $B 30; keysok "$w"; came "$w"; continue; fi
    COUNTED=$((COUNTED+1)); hand raise WinA "Alpha one"; watch 0 25; keysok "$w, while off"; gone "$w"; rings && fail "$w: the ring works without the permission"; sleep $s
    press; stored "2 " || { void "$w: not back on, switch $(isw), stored $(DB)"; ready; pane; continue; }
    hand raise WinA "Alpha one"; watch $B 40; keysok "$w, on again"; came "$w"; done; closeset; }
switched all 3 0 20 1 60 0 5 10
switched usual 5 0 30

section "all: taken by command, ten times"
only $ALL
for i in 1 2 3 4 5 6 7 8 9 10; do w="command $i"; ready || { void "$w: no watchers to begin with"; continue; }
  tccutil reset Accessibility dev.perch.Perch; stored "" || { void "$w: stored $(DB)"; continue; }; echo "- $w, $B watchers"; COUNTED=$((COUNTED+1)); hand raise WinA "Alpha one"
  if [ $i -gt 7 ]; then sleep 1; giveback; watch $B 45; keysok "$w, given back after 1 s"; rings && echo "  the ring works" || note "$w: given back in the file after 1 s, the ring does not work, $(n) watchers"; continue; fi
  watch 0 30; keysok "$w"; gone "$w"; giveback; watch $B 40; keysok "$w, given back"; note "$w: given back in the file only, $(n) of $B watchers after ${HIT:-more than 40} s"; done
closeset; note "$COUNTED tries counted, $VOIDS void"; [ $COUNTED -ge 12 ] || fail "too few tries counted to say anything"
tail -40 "$OUT/notice.txt"; crashes
