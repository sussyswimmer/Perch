# app: 83bfbad91a27acdcee2a2094f5decddbc3660027 ce86cb25882f36f271327ad05d2cd9ff6a4431bc
# os: macos-15
# minutes: 15
Z="$PWD/.github/app-test/zones/proof-mic-2"; LIMIT=840; source "$Z/common.sh"; source "$Z/part-keys.sh"
# Temporary: the same steps with the version before the repair and with the first repair, to see that they tell them apart. FAIL is what is expected here of all that was repaired later.
setup
group rightCommand controlOption
held "Dictation rightCommand, the first words after the start" rightCommand 3; held "Dictation rightCommand" rightCommand 0.5
WAIT=8; lost "Dictation rightCommand" rightCommand 3 gone; unset WAIT; held "Perch is left out for a moment while the key stays down, rightCommand" rightCommand 5 doze
SHOTL=busy-hold late "a hold of 1 s while Perch is busy" rightCommand before 1 1.4 over; SHOTL=""; late "a hold of 1.6 s, Perch busy until just before the let-go" rightCommand before 1.6 1.45 over
SHOTL=busy-tap late "a tap, Perch busy right after it" rightCommand after 0.15 0.8 free; SHOTL=""; late "a tap, Perch busy right after it, once more" rightCommand after 0.12 1.2 free
settings Swoop > /dev/null; sleep 0.8; speak controlOption controlOption 3 -; WAIT=8; speak controlOption controlOption 3 gone; unset WAIT; closewin
taken controlOption
forbidden box controlOption; sleep 6; forbidden pill rightCommand; sleep 4
finish 8
