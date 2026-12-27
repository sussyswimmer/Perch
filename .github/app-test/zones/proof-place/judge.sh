# Judging: a try counts only when what was to be acted on was there, and the action itself took place.
TRIES=0; VOIDS=0; NOW=""; OK=0
# try NAME: a new try
try() { NOW="$*"; OK=1; TRIES=$((TRIES+1)); echo "-- try $TRIES: $NOW"; }
void() { VOIDS=$((VOIDS+1)); OK=0; echo "VOID $NOW: $*"; }
# had WHAT command... : before the action. did WHAT command... : the action itself took place.
had() { local w="$1" o; shift; [ $OK = 1 ] || return 1; if o=$("$@" 2>&1); then echo "  before: $w"; else void "before the action, not so: $w ${o:0:300}"; return 1; fi; }
did() { local w="$1" o; shift; [ $OK = 1 ] || return 1; if o=$("$@" 2>&1); then echo "  done: $w"; else void "the action did not take place: $w ${o:0:300}"; return 1; fi; }
# saw WHAT command... : the outcome, judged only when both were so
saw() { local w="$1" o; shift; [ $OK = 1 ] || { echo "  not judged: $w"; return 1; }; if o=$("$@" 2>&1); then pass "$NOW: $w"; else fail "$NOW: $w ${o:0:300}"; return 1; fi; }
# tally LEAST: fails the run when fewer tries than that counted
tally() { local c=$((TRIES-VOIDS)); echo "$TRIES tries, $VOIDS void, $c counted"; [ "$c" -ge "$1" ] || fail "only $c tries counted, at least $1 should"; }
not() { ! "$@"; }
is() { [ -e "$1" ] || [ -L "$1" ]; }
gone() { [ ! -e "$1" ] && [ ! -L "$1" ]; }
eq() { echo "[$1] and [$2]"; [ "$1" = "$2" ]; }
has() { printf '%s\n' "$1" | grep -qE -- "$2"; }
sums() { local f; for f in "$@"; do find "$f" -type f -print0 2>/dev/null | sort -z | xargs -0 md5sum 2>/dev/null || true; done; }
command -v md5sum >/dev/null || sums() { local f; for f in "$@"; do find "$f" -type f -print0 2>/dev/null | sort -z | xargs -0 md5 -r 2>/dev/null; done; }
# intact BEFORE NOW: every file of the first list of checksums is in the second, unchanged
intact() { local l n=0; [ -n "$1" ] || { echo "nothing to compare"; return 1; }; while IFS= read -r l; do printf '%s\n' "$2" | grep -qxF -- "$l" || { echo "missing or changed: ${l#* }"; n=1; }; done <<< "$1"; return $n; }
