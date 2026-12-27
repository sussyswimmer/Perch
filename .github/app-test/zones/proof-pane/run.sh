# app: e9626c117fc28793f736c29410612994b14edf0f
# os: macos-15 macos-26
# minutes: 25
# nogrant
export CI_START=$(date +%s); Z=.github/app-test/zones/proof-pane; . $Z/base.sh; . $Z/first.sh; . $Z/search.sh; . $Z/more.sh
OLD=fc14903334a602d5a3b7a099bc28ae75dfcef607
case "$(git -C src rev-parse HEAD)" in e9626c117*) WHO=now ;; *) WHO=now; fail "which version is this?" ;; esac
note "this is $WHO, macOS $(sw_vers -productVersion)"
LIMIT=1430
# do_ SECONDS name... : a part of the run, left out when the time that is left does not hold it
do_() { local need="$1" at=$(( $(date +%s) - CI_START )); shift; [ $((at+need)) -le $LIMIT ] || { void "no time for $*"; return; }; section "$*"; "$@"; echo "    ($(( $(date +%s) - CI_START - at )) s)"; }
wopen WinA "Alpha one:303,207,701,503"
A="Allow Accessibility"; L="Needs Accessibility"
several() { local h; for h in "$@"; do newmac ${h%%:*} ${h##*:} "$A" "$L"; done; settled; ended; }
plain() { local i; for i in $ALL; do defaults delete $D $i 2>/dev/null; done; }
do_ 120 several closed:Features open:Windows; plain; old_build $OLD; do_ 50 trees; do_ 150 calc; do_ 90 works; do_ 500 compared
section "end"; closeset; crashes; note "$VOIDS void, $FAILS failed"
