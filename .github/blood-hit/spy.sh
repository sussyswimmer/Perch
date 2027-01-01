#!/bin/bash
# Temporary: clicks on the dock with one part of the click-through left out at a time.
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "only for a GitHub Mac"; exit 1; }
mkdir -p bin out; export PATH="$PWD/bin:$PATH"
git fetch -q --depth 1 origin claude/kind-brahmagupta-osi2jq && git show FETCH_HEAD:.github/app-test/puppet.swift > out/puppet.swift
swiftc -O out/puppet.swift -o bin/puppet 2>&1 | grep -A4 error:
clang -fobjc-arc -dynamiclib .github/blood-hit/spy.m -framework AppKit -o bin/spy.dylib || exit 1
puppet mode 1920 1080; sleep 1
APP="$PWD/Blood/build/Perch.app/Contents/MacOS/Perch"
open -a TextEdit; sleep 3
for without in nothing local; do
  echo; echo "=== without $without ($(date +%T))"
  open -a Finder; sleep 0.5; puppet move 10 10
  if [ "$without" = nospy ]; then "$APP" > out/run.txt 2>&1 & else SPY_WITHOUT="$without" DYLD_INSERT_LIBRARIES="$PWD/bin/spy.dylib" "$APP" > out/run.txt 2>&1 & fi
  sleep 5
  read -r X Y <<<"$(puppet center Safari --role AXButton)"; echo "Safari at ${X:-nowhere} ${Y:-}"
  puppet windows Perch
  puppet move $((X-4)) "$Y"; sleep 0.2; puppet move "$X" "$Y"; sleep 1
  echo "--- hover" ; grep -vE '^(far|near|look)' out/run.txt | uniq -c | tail -12; N=$(wc -l < out/run.txt)
  puppet click "$X" "$Y"
  for i in $(seq 1 12); do pgrep -x Safari >/dev/null && break; sleep 0.5; done
  pgrep -x Safari >/dev/null && echo "CLICK WORKS without $without" || echo "CLICK LOST without $without"
  N2=$(wc -l < out/run.txt)
  for d in 60 110 60 0; do puppet move "$X" $((Y-d)); sleep 0.3; echo "at $d: $(tail -1 out/run.txt)"; done
  echo "--- up and back"; tail -n +$((N2+1)) out/run.txt | uniq -c | cut -c1-170 | tail -40
  echo "--- click"; tail -n +$((N+1)) out/run.txt | uniq -c | cut -c1-170 | head -24
  pkill -x Safari; pkill -TERM -x Perch; sleep 3; pkill -9 -x Perch; sleep 0.5
done
true
