#!/bin/bash
# Temporary: run.sh <source folder> <new|old> <a|b>. Compiles Perch's sources with the test program in place
# of Perch's own main, then runs half of the cases. It never makes or uploads an app.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; src="$1"; kind="$2"; part="$3"; work="/tmp/fix-$kind"
rm -rf "$work"; mkdir -p "$work/s" "$work/o"; cp "$src"/Sources/Perch/*.swift "$work/s/"; cp "$here/TestMain.swift" "$work/s/"
sed -i '' 's/^@main$//' "$work/s/App.swift"
sed -i '' -e 's/fileprivate func handle(_ type: CGEventType/func handle(_ type: CGEventType/' -e 's/^    private func send(_ action: WindowSwitcher.Action) {$/&\
        Sent.list.append(String(describing: action)); if true { return }/' "$work/s/Switcher.swift"
grep -q 'Sent.list.append' "$work/s/Switcher.swift" || { echo "no switcher seam"; exit 1; }
flags=(); [ "$kind" = old ] && flags=(-D OLD)
swiftc "$here/Probe.swift" -o /tmp/probe || exit 1
# The object files get a folder of their own: in the compiler's temporary one they were gone before the link.
( cd "$work/o" && swiftc -c -Onone -enable-batch-mode -j "$(sysctl -n hw.ncpu)" -module-name check -parse-as-library -swift-version 5 -target arm64-apple-macos14.4 ${flags[@]+"${flags[@]}"} "$work"/s/*.swift ) > "$work/build.txt" 2>&1 \
  && swiftc -target arm64-apple-macos14.4 "$work"/o/*.o -o "$work/check" >> "$work/build.txt" 2>&1 \
  || { grep -A6 "error:" "$work/build.txt" | head -80; echo "--"; grep -v "warning:" "$work/build.txt" | tail -40 | cut -c1-400; ls "$work/o" | wc -l; df -h /tmp | tail -1; exit 1; }
echo "compiled in ${SECONDS}s"
# One case, ended after 240 seconds.
one() { "$work/check" "$1" & local p=$!; ( sleep 240; kill -9 $p ) >/dev/null 2>&1 & local k=$!; wait $p; local s=$?; kill $k 2>/dev/null; return $s; }
# Cases that share nothing run together; each writes a file of its own.
together() { for c in "$@"; do ( one "$c" > "$work/$c.txt" 2>&1; echo $? > "$work/$c.code" ) & done; wait; for c in "$@"; do show "$c"; done; }
alone() { one "$1" > "$work/$1.txt" 2>&1; echo $? > "$work/$1.code"; show "$1"; }
failed=()
show() { echo "== $1"; cat "$work/$1.txt"; local s; s="$(cat "$work/$1.code")"; [ "$s" = 0 ] || { failed+=("$1"); echo "  exit $s"; }; }
calculator() { "$work/check" --calc-check --all; }
fixture() { cd "$src" && mkdir -p build/Perch.app/Contents/MacOS && cp "$work/check" build/Perch.app/Contents/MacOS/Perch && Scripts/make-cleanup-fixture.sh --check; }
if [ "$part" = a ]; then
  if [ "$kind" = new ]; then
    ( calculator > "$work/calculator.txt" 2>&1; echo $? > "$work/calculator.code" ) &
    ( fixture > "$work/fixture.txt" 2>&1; echo $? > "$work/fixture.code" ) &
  fi
  together link asks sites held skip
  if [ "$kind" = new ]; then wait; tail -12 "$work/calculator.txt" > "$work/t"; mv "$work/t" "$work/calculator.txt"; show calculator; show fixture; fi
else
  together stuck uninstall dataonly copies skipped gone
  # These look at the app in front or at the clipboard, which the whole Mac shares.
  for c in quit others clip; do alone "$c"; done
fi
echo "FAILED ($kind $part): ${failed[*]:-none}, ${SECONDS}s"
[ ${#failed[@]} = 0 ]
