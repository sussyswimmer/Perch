#!/bin/bash
# Builds Perch Listen, the helper that turns speech into text for dictation (the Listen package,
# Swift, with FluidAudio), as vendor/PerchListen. build.sh then puts it in
# Perch.app/Contents/Helpers. Run this again when Listen/ changes. The first run needs the
# network, to fetch FluidAudio.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build --package-path Listen -c release --arch arm64 --product PerchListen
BIN="$(swift build --package-path Listen -c release --arch arm64 --show-bin-path)"
mkdir -p vendor
cp "$BIN/PerchListen" vendor/PerchListen
strip -x vendor/PerchListen
echo "Built vendor/PerchListen ($(du -h vendor/PerchListen | cut -f1))"
