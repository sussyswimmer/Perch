# Temporary: what dictation says when it cannot listen.
section "dictation cannot listen"
start; closewin; doc; T=$(now); kit mod 54 100010 0.12; waitev "$T" 3 "pill Listening"; sleep 0.6; sound default "Null Audio Device" input; notice changed "$T" "The microphone changed" "Hold the key again" 6; shot microphone-changed; sound default LoopIn input; sleep 1
quit; USR="$HOME/Library/Application Support/com.apple.TCC/TCC.db"; sudo sqlite3 "$USR" "UPDATE access SET auth_value=0 WHERE service='kTCCServiceMicrophone' AND client='dev.perch.Perch'"; killall tccd; sleep 1; start; closewin; doc; T=$(now); kit mod 54 100010 1.5 & notice not-allowed "$T" "Microphone not allowed" "Allow Perch in Privacy & Security" 6; shot microphone-not-allowed; wait $!; pkill -x "System Settings"
sudo sqlite3 "$USR" "UPDATE access SET auth_value=2 WHERE service='kTCCServiceMicrophone' AND client='dev.perch.Perch'"; killall tccd; quit; pkill -9 TextEdit; sleep 1; start; closewin
