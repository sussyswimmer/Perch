# app: 9106ba35f2e9a5be75d25fdefd3dd9dfd22ee4e2 0.19.0
# os: macos-15 macos-26
# minutes: 25
# Safari going silent, and letters that are missing in the launcher. The first version is f7041d84 with lines on stderr about what the mixer and the launcher do; beside it 0.19.0.
Z="$PWD/.github/app-test/zones/proof-hush"; source "$Z/common.sh"; T0=$SECONDS; LIMIT=1415
room() { [ $((SECONDS-T0+${1:-30})) -lt $LIMIT ] || { echo "NO TIME for ${2:-this}"; return 1; }; }
section "ready, macOS $OSV"; display_ || echo "NO DISPLAY: this Mac takes no pictures"; echo "Perch here is $(git -C src rev-parse --short=8 HEAD 2>/dev/null || echo unknown)"
quit; for s in ListenEvent PostEvent; do tccutil reset $s dev.perch.Perch; done 2>&1 | sort -u; defaults write com.apple.HIToolbox AppleFnUsageType -int 0; caffeinate -dis & CAFF=$!
build & A1=$!; loopback & A2=$!; wait $A1 $A2; ears_app; for t in sound eye hand nt lt; do [ -x "bin/$t" ] || fail "$t was not built"; done; [ -x "$HOME/Applications/Ears.app/Contents/MacOS/Ears" ] || fail "Ears was not built"
sound list; sound default LoopOut; sound default LoopIn input; echo "ready after $((SECONDS-T0)) s"
source "$Z/part-keys.sh"
section "the volume of Safari"; asked "before Safari"; S=$((LIMIT-(SECONDS-T0))); echo "$S seconds for it"
python3 "$Z/safari.py" "$S"; X=$?; [ $X = 0 ] || fail "Safari: $X steps were wrong"; asked "after Safari"
section "end"; kill $CAFF; quit; crashes; ls "$OUT" | wc -l
