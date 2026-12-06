#!/bin/bash
# Regenerates Resources/AppIcon.icns, and the icons of the project page in docs/assets, from
# Scripts/make-icon.swift and the bird in Sources/Perch/PerchMark.swift.
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p build/make-icon-src
# Two files: the one with the top-level code has to be called main.swift.
cp Scripts/make-icon.swift build/make-icon-src/main.swift
swiftc -module-cache-path build/ModuleCache -target arm64-apple-macos14.0 \
  build/make-icon-src/main.swift Sources/Perch/PerchMark.swift -o build/make-icon
build/make-icon Resources/AppIcon.icns build/AppIcon-preview.png docs/assets
echo "Wrote Resources/AppIcon.icns and the icons in docs/assets"
