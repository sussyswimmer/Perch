# app: 25a92782cce9fd265798a94712738dd1e5cee139
# os: macos-15
# minutes: 25
Z=.github/app-test/zones/proof-base-2; source $Z/common.sh; source $Z/d.sh
hand input com.apple.keylayout.US; start; closewin; puppet windows Perch; quit; st
for part in handover life files codex tweaks; do echo; echo "##### $part $(date +%T)"; source $Z/$part.sh; alive && { quit || force; }; done
section "end"; crashes; head -20 "$OUT/perch-err.log"; tail -5 ~/Library/Logs/Perch.log
