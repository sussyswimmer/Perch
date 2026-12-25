# Clicks the real dock of the merged code.
defaults write com.apple.dock autohide -bool true; defaults write com.apple.dock autohide-delay -float 1000; killall Dock || true; sleep 3
# A picture that macOS never lets through must not hold up the clicks.
( while sleep 4; do P=$(pgrep -x screencapture) || continue; sleep 6; for Q in $P; do kill $Q 2>/dev/null && echo "stopped a stuck screencapture $Q"; done; done ) & GUARD=$!
for CODE in after; do
  mkdir -p out/clicks
  t/Perch.app/Contents/MacOS/Perch --clicks "$PWD/out/clicks" 2>out/clicks/stderr.log > out/clicks/log.txt & PID=$!
  for N in $(seq 1 340); do
    kill -0 $PID 2>/dev/null || break
    if [ $N = 45 ] && ! grep -qE "^(PASS|FAIL)" out/clicks/log.txt; then
      sample $PID 2 -file out/clicks/sample.txt >/dev/null 2>&1 || true
      ps -axo pid,etime,command | grep -E "screencapture|UserNotificationCenter|tccd" | grep -v grep | tee out/clicks/ps.txt
    fi
    sleep 1
  done
  kill $PID 2>/dev/null || true
  echo "== $CODE"; cat out/clicks/log.txt; tail -n 15 out/clicks/stderr.log
  if [ -f out/clicks/sample.txt ]; then sed -n '/Call graph/,/Total number/p' out/clicks/sample.txt | head -n 70; fi
done
sleep 3; for R in $(ls -t ~/Library/Logs/DiagnosticReports/Perch*.ips 2>/dev/null | head -1); do python3 .github/bundle-check/stack.py "$R"; done
kill $GUARD 2>/dev/null || true
grep -q "^ALL PASS" out/clicks/log.txt
