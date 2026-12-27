# app: 7682d22746fe211b64fc5c9f5c1df0102f29cc69 08b7b7a907bebeb674ff45b23104da5b835a5014
# os: macos-15 macos-26
# minutes: 25
# nogrant
export CI_START=$(date +%s); Z=.github/app-test/zones/proof-pane; . $Z/base.sh; . $Z/first.sh; . $Z/search.sh; . $Z/more.sh
OLD=fc14903334a602d5a3b7a099bc28ae75dfcef607
case "$(git -C src rev-parse HEAD)" in 7682d2274*) WHO=before ;; 08b7b7a90*) WHO=now ;; *) WHO=now; fail "which version is this?" ;; esac
note "this is $WHO, macOS $(sw_vers -productVersion)"
LIMIT=1430
# do_ SECONDS name... : a part of the run, left out when the time that is left does not hold it
do_() { local need="$1" at=$(( $(date +%s) - CI_START )); shift; [ $((at+need)) -le $LIMIT ] || { void "no time for $*"; return; }; section "$*"; "$@"; echo "    ($(( $(date +%s) - CI_START - at )) s)"; }
wopen WinA "Alpha one:303,207,701,503"
A="Allow Accessibility"; L="Needs Accessibility"
several() { local h; for h in "$@"; do newmac ${h%%:*} ${h##*:} "$A" "$L"; done; settled; ended; }
plain() { local i; for i in $ALL; do defaults delete $D $i 2>/dev/null; done; }
case $WHO in
before) do_ 600 several film:Features open:Windows open:Features open:Windows open:Features open:Windows open:Features open:Windows closed:Features all:Features all:Windows
  plain; do_ 60 trees; do_ 120 measure before; do_ 60 works ;;
now) do_ 300 several film:Features open:Windows closed:Features all:Features
  old_build $OLD; plain; do_ 50 trees; do_ 150 calc; do_ 30 notices; do_ 60 works; do_ 50 ways; do_ 220 several open:Features open:Windows all:Features all:Windows; plain; do_ 500 compared ;;
esac
section "end"; closeset; crashes; note "$VOIDS void, $FAILS failed"
