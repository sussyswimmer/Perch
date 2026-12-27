#!/bin/bash
# Temporary: run.sh <source folder> <new|old>. Compiles Perch's sources with the test program in place of
# Perch's own main, then runs every case. It never makes or uploads an app.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; src="$1"; kind="$2"; work="/tmp/fix-$kind"
rm -rf "$work"; mkdir -p "$work/s"; cp "$src"/Sources/Perch/*.swift "$work/s/"; cp "$here/TestMain.swift" "$work/s/"
sed -i '' 's/^@main$//' "$work/s/App.swift"
sed -i '' -e 's/fileprivate func handle(_ type: CGEventType/func handle(_ type: CGEventType/' -e 's/^    private func send(_ action: WindowSwitcher.Action) {$/&\
        Sent.list.append(String(describing: action)); if true { return }/' "$work/s/Switcher.swift"
grep -q 'Sent.list.append' "$work/s/Switcher.swift" || { echo "no switcher seam"; exit 1; }
flags=(); [ "$kind" = old ] && flags=(-D OLD)
swiftc -Onone -parse-as-library -swift-version 5 -target arm64-apple-macos14.4 ${flags[@]+"${flags[@]}"} "$work"/s/*.swift -o "$work/check" > "$work/build.txt" 2>&1 || { grep -A6 "error:" "$work/build.txt" | head -80; exit 1; }
swiftc "$here/Probe.swift" -o /tmp/probe || exit 1
failed=()
# One case, ended after 300 seconds.
one() { "$work/check" "$1" & local p=$!; ( sleep 300; kill -9 $p ) 2>/dev/null & local k=$!; wait $p; local s=$?; kill $k 2>/dev/null; return $s; }
for c in link asks sites held skip stuck uninstall dataonly copies quit others clip; do
  echo "== $c"; one "$c"; s=$?; [ $s = 0 ] || { failed+=("$c"); echo "  exit $s"; }
done
if [ "$kind" = new ]; then
  echo "== calculator"; "$work/check" --calc-check --all | tail -12 || failed+=(calculator)
  echo "== cleaner fixture"
  (cd "$src" && mkdir -p build/Perch.app/Contents/MacOS && cp build/Perch.app/Contents/MacOS/Perch /tmp/real-perch && cp "$work/check" build/Perch.app/Contents/MacOS/Perch && Scripts/make-cleanup-fixture.sh --check) || failed+=(fixture)
fi
echo "FAILED ($kind): ${failed[*]:-none}"
[ ${#failed[@]} = 0 ]
