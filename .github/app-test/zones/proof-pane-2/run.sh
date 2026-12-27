# app: 2b14f125506dff16e8f6826b834d1b92848bcdac
# os: macos-15 macos-26
# minutes: 25
export CI_START=$(date +%s); Z=.github/app-test/zones/proof-pane-2; . $Z/base.sh; . $Z/search.sh; . $Z/more.sh; . $Z/second.sh
OLD=fc14903334a602d5a3b7a099bc28ae75dfcef607
WHO=now; case "$(git -C src rev-parse HEAD)" in 2b14f1255*) ;; *) fail "which version is this?" ;; esac
note "this is $WHO, macOS $(sw_vers -productVersion)"
LIMIT=1430
do_() { local need="$1" at=$(( $(date +%s) - CI_START )); shift; [ $((at+need)) -le $LIMIT ] || { void "no time for $*"; return; }; section "$*"; "$@"; echo "    ($(( $(date +%s) - CI_START - at )) s)"; }
old_build $OLD; do_ 200 calculator; do_ 700 kept
section "end"; crashes; note "$VOIDS void, $FAILS failed"
