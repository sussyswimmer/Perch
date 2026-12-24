# Runs the harness with the old folder code, then the new, and fails only on the new.
defaults write com.apple.dock autohide -bool true; defaults write com.apple.dock autohide-delay -float 1000; killall Dock || true; sleep 3
# A picture that macOS never lets through must not hold up the clicks.
( while sleep 4; do P=$(pgrep -x screencapture) || continue; sleep 6; for Q in $P; do kill $Q 2>/dev/null && echo "stopped a stuck screencapture $Q"; done; done ) & GUARD=$!
for CODE in before after; do
  mkdir -p out/$CODE
  apps/$CODE.app/Contents/MacOS/Perch "$PWD/out/$CODE" 2>out/$CODE/stderr.log > out/$CODE/log.txt & PID=$!
  for N in $(seq 1 240); do
    kill -0 $PID 2>/dev/null || break
    if [ $N = 45 ] && ! grep -qE "^(PASS|FAIL)" out/$CODE/log.txt; then
      sample $PID 2 -file out/$CODE/sample.txt >/dev/null 2>&1 || true
      ps -axo pid,etime,command | grep -E "screencapture|UserNotificationCenter|tccd" | grep -v grep | tee out/$CODE/ps.txt
    fi
    sleep 1
  done
  kill $PID 2>/dev/null || true
  echo "== $CODE"; cat out/$CODE/log.txt; tail -n 15 out/$CODE/stderr.log
  if [ -f out/$CODE/sample.txt ]; then sed -n '/Call graph/,/Total number/p' out/$CODE/sample.txt | head -n 70; fi
done
kill $GUARD 2>/dev/null || true
grep -q "^ALL PASS" out/after/log.txt
