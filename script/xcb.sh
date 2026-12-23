#!/bin/bash
# Builds Crossmount through the shared build slot. Usage: script/xcb.sh [Debug|Release] [action...]
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="${1:-Debug}"; shift || true
ACTIONS=("${@:-build}")
cd "$ROOT"
xcodebuild -project Crossmount.xcodeproj -scheme Crossmount -configuration "$CONFIG" \
  -derivedDataPath "$HOME/Library/Developer/Xcode/DerivedData/Crossmount-local" -destination 'platform=macOS' \
  -allowProvisioningUpdates \ \
  "${ACTIONS[@]}"
