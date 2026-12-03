#!/bin/bash
# Regenerates Resources/AppIcon.icns from Scripts/make-icon.swift.
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p build
swiftc -module-cache-path build/ModuleCache Scripts/make-icon.swift -o build/make-icon
build/make-icon Resources/AppIcon.icns build/AppIcon-preview.png
echo "Wrote Resources/AppIcon.icns"
