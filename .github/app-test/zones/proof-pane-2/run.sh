# app: 68b340382301e140023cce4639345221449e0798
# os: macos-15 macos-26
# minutes: 25
export CI_START=$(date +%s); Z=.github/app-test/zones/proof-pane-2; . $Z/base.sh; . $Z/search.sh; . $Z/more.sh; . $Z/second.sh
OLD=fc14903334a602d5a3b7a099bc28ae75dfcef607
WHO=now; case "$(git -C src rev-parse HEAD)" in 68b3403*) ;; *) fail "which version is this?" ;; esac
note "this is $WHO, macOS $(sw_vers -productVersion)"
LIMIT=1430
do_() { local need="$1" at=$(( $(date +%s) - CI_START )); shift; [ $((at+need)) -le $LIMIT ] || { void "no time for $*"; return; }; section "$*"; "$@"; echo "    ($(( $(date +%s) - CI_START - at )) s)"; }
old_build $OLD; do_ 200 calculator; do_ 90 works; do_ 60 refine; do_ 10 notices; do_ 60 trees; do_ 60 panes; do_ 80 measure now; do_ 300 kept
section "end"; crashes; note "$VOIDS void, $FAILS failed"
