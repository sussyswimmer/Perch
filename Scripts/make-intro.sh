#!/bin/bash
# Draws Perch's first-launch film and its last frame into Resources/Intro, from
# Scripts/make-intro.swift and the bird in Sources/Perch/PerchMark.swift. Needs ffmpeg with x264
# (brew install ffmpeg); FFMPEG names another one. Takes about a minute.
set -euo pipefail
cd "$(dirname "$0")/.."

FFMPEG="${FFMPEG:-$(command -v ffmpeg || echo /opt/homebrew/bin/ffmpeg)}"
mkdir -p build/make-intro-src Resources/Intro
# Two files: the one with the top-level code has to be called main.swift.
cp Scripts/make-intro.swift build/make-intro-src/main.swift
swiftc -O -module-cache-path build/ModuleCache -target arm64-apple-macos14.0 \
  build/make-intro-src/main.swift Sources/Perch/PerchMark.swift -o build/make-intro
build/make-intro --ffmpeg "$FFMPEG" --video Resources/Intro/intro.mp4 --end Resources/Intro/intro-end.png "$@"
echo "Wrote Resources/Intro/intro.mp4 and Resources/Intro/intro-end.png"
