# app: e3d45b6536e1c0fecd2ffc7c552ab7f5e578b908 d54676b552b0e9a3cc656c05c9863fb94d731d09 57b224c9e101821523bd9b583791f91db0362efd
# os: macos-15
# minutes: 25
# nogrant
export CI_START=$(date +%s); Z=.github/app-test/zones/proof-pane; . $Z/base.sh; . $Z/first.sh; . $Z/search.sh; . $Z/more.sh
case "$(git -C src rev-parse HEAD)" in e3d45b653*) WHO=old ;; d54676b55*) WHO=before ;; 57b224c9e*) WHO=now ;; *) WHO=now; fail "which version is this?" ;; esac
note "this is $WHO, macOS $(sw_vers -productVersion)"
LIMIT=1430
# do_ SECONDS name... : a part of the run, left out when the time that is left does not hold it
do_() { local need="$1" at=$(( $(date +%s) - CI_START )); shift; [ $((at+need)) -le $LIMIT ] || { void "no time for $*"; return; }; section "$*"; "$@"; echo "    ($(( $(date +%s) - CI_START - at )) s)"; }
wopen WinA "Alpha one:303,207,701,503"
A="Allow Accessibility"
permission() { newmac film Features "$A" "Needs Accessibility"; newmac open Windows "$A" "Needs Accessibility"; newmac closed Features "$A" "Needs Accessibility"; newmac all Features "$A" "Needs Accessibility"; [ "${1:-4}" -gt 4 ] && newmac open Permissions "Allow… Accessibility" "Accessibility"; settled; ended; }
case $WHO in
old) do_ 260 newmac film Permissions "Allow… Accessibility" "Allow… Accessibility"; do_ 150 newmac open Permissions "Allow… Accessibility" "Allow… Accessibility"; ended
  do_ 200 measure old; do_ 200 measure old-again; AXON=1 do_ 200 measure old-ax; do_ 40 sampled old; do_ 130 works ;;
before) do_ 600 permission 4; do_ 130 trees; do_ 200 measure before; do_ 150 newmac open Windows "$A" "Needs Accessibility"; do_ 150 newmac all Features "$A" "Needs Accessibility"; ended ;;
now) do_ 520 permission 4; do_ 170 measure lazy; do_ 170 measure eager --pane-eager; AXON=1 do_ 170 measure lazy-ax; do_ 100 works; do_ 60 ways; do_ 90 trees; do_ 140 calc; do_ 30 notices; do_ 30 sampled lazy ;;
esac
section "end"; closeset; crashes; note "$VOIDS void, $FAILS failed"
