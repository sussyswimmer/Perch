# app: debca834325f9ad1d055da3781dad4374d10258d
# os: macos-15 macos-26
# minutes: 25
Z="$PWD/.github/app-test/zones/proof-mic-2"; LIMIT=1440; source "$Z/common.sh"; source "$Z/part-keys.sh"
# Temporary: Dictation and Swoop end with the key, also when Perch is busy or not shown the let-go. Whether the microphone is on is asked of macOS, not of Perch.
setup
group rightCommand controlOption
usual rightCommand 20; lost "Dictation rightCommand, down again at once" rightCommand 3 gone+again; held "Perch is left out for a moment while the key stays down, rightCommand" rightCommand 5 doze
SHOTL=busy-hold late "a hold of 1 s while Perch is busy" rightCommand before 1 1.4 over; SHOTL=""; late "a hold of 1.6 s, Perch busy until just before the let-go" rightCommand before 1.6 1.45 over
SHOTL=busy-tap late "a tap, Perch busy right after it" rightCommand after 0.15 0.8 free; SHOTL=""; late "a tap, Perch busy right after it, once more" rightCommand after 0.12 1.2 free
hands "then another tap" - again 0; hands "its let-go goes by unseen, then Return" gone "puppet key return" 1
swoopkey controlOption 20
room 200 "Globe" && { group function rightControl; usual function 20; swoopkey rightControl; }
room 200 "Control and Option" && { group controlOption function; usual controlOption 20; swoopkey function; }
room 150 "Option" && { group rightOption hyper; usual rightOption; swoopkey hyper; }
room 150 "Control" && { group rightControl rightCommand; usual rightControl; swoopkey rightCommand; }
room 150 "Hyper" && { group hyper rightOption; usual hyper; swoopkey rightOption; }
room 120 "a busy Mac" && {
  group rightCommand controlOption; taken controlOption; quit; keep; section "a busy Mac"; LOAD=""; for i in 1 2 3 4 5 6 7 8; do yes > /dev/null & LOAD="$LOAD $!"; done
  mic ends 12 0.45; mic ends 3 3; begin; text; MOST=1.5 held "Dictation rightCommand, the first words after the start on a busy Mac" rightCommand 3; MOST=1.5 held "Dictation rightCommand on a busy Mac" rightCommand 3; lost "Dictation rightCommand on a busy Mac" rightCommand 3 gone
  kill $LOAD; wait $LOAD 2>/dev/null; }
room 100 "Accessibility" && { section "Accessibility taken away"; forbidden box controlOption; sleep 6; held "with Accessibility back, rightCommand" rightCommand 3; forbidden pill rightCommand; sleep 4; }
room 30 "another user" && { section "macOS itself, not judged"; settings Swoop > /dev/null; touch "$W/held"; mic hold controlOption "$W/held" - "$(pid)" > "$W/held.txt" & K=$!; sleep 2; echo "  microphone $(live)"; guard 5 mic switch; sleep 3; echo "  microphone $(live) 3 s after the login window came"; rm -f "$W/held"; wait $K; cat "/tmp/gap-news-$(pid)"; tail -3 "$LV"; }
finish 45
# run 1798414434
