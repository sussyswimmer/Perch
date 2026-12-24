# Runs the harness with the old folder code, then the new, and fails only on the new.
defaults write com.apple.dock autohide -bool true; defaults write com.apple.dock autohide-delay -float 1000; killall Dock || true; sleep 3
for CODE in before after; do
  mkdir -p out/$CODE
  apps/$CODE.app/Contents/MacOS/Perch "$PWD/out/$CODE" 2>out/$CODE/stderr.log > out/$CODE/log.txt & PID=$!
  for _ in $(seq 1 200); do kill -0 $PID 2>/dev/null || break; sleep 1; done
  kill $PID 2>/dev/null || true
  echo "== $CODE"; cat out/$CODE/log.txt; tail -n 15 out/$CODE/stderr.log
done
grep -q "^ALL PASS" out/after/log.txt
