# app: 83bfbad91a27acdcee2a2094f5decddbc3660027 ce86cb25882f36f271327ad05d2cd9ff6a4431bc debca834325f9ad1d055da3781dad4374d10258d
# os: macos-15
# minutes: 15
Z="$PWD/.github/app-test/zones/proof-mic-old"; LIMIT=840; source "$Z/common.sh"; source "$Z/part-keys.sh"
# Temporary: the same steps with the version before any repair, with the first repair and with the last, to see that they tell them apart. Only the last is to pass them all.
again_() { quit; keep; begin; text; }
setup
group rightCommand controlOption
held "Dictation rightCommand, the first words after the start" rightCommand 3
WAIT=8; lost "Dictation rightCommand" rightCommand 3 gone; unset WAIT; quiet
settings Swoop > /dev/null; sleep 0.8; WAIT=8; speak controlOption controlOption 3 gone; unset WAIT; closewin; quiet
late "a hold of 1.6 s, Perch busy until just before the let-go" rightCommand before 1.6 1.5 over; late "a hold of 1.6 s, Perch busy until just before the let-go, once more" rightCommand before 1.6 1.5 over
forbidden pill rightCommand; again_; held "Accessibility back and Perch started again, rightCommand" rightCommand 3
forbidden box controlOption; again_; forbidden pill rightCommand
finish 7
