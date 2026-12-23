#!/bin/bash
# Builds Crossmount and launches the real .app bundle.
#
#   script/build_and_run.sh              Debug build, quit any running Crossmount, launch it
#   script/build_and_run.sh --release    Release configuration instead
#   script/build_and_run.sh --fixtures   Debug build with sample disks (never touches a disk)
#   script/build_and_run.sh --snapshots DIR
#                                        Debug: render every screen and onboarding page in
#                                        light and dark to DIR (offscreen), then quit
#
# Builds go through the shared build slot; DerivedData lives outside the SMB drive.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG=Debug; ARGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --release) CONFIG=Release ;;
    --fixtures) ARGS+=(-CrossmountFixtures YES -CrossmountSkipOnboarding YES) ;;
    --snapshots) shift; ARGS+=(-CrossmountFixtures YES -CrossmountSnapshots "$1") ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done
APP="$HOME/Library/Developer/Xcode/DerivedData/Crossmount-local/Build/Products/$CONFIG/Crossmount.app"
LOG="$HOME/Library/Developer/Xcode/DerivedData/Crossmount-local/last-build.log"
echo "▸ Building ($CONFIG)"
if ! "$ROOT/script/xcb.sh" "$CONFIG" build > "$LOG" 2>&1; then
  grep -E "error:" "$LOG" | sort -u | head -40 >&2
  echo "✗ Build failed. Full log: $LOG" >&2
  exit 1
fi
echo "✓ Built $APP ($(grep -E 'warning:' "$LOG" | grep -vc 'appintents\|Vendor/' || true) warnings)"
pkill -x Crossmount 2>/dev/null || true
if [ ${#ARGS[@]} -gt 0 ]; then
  "$APP/Contents/MacOS/Crossmount" "${ARGS[@]}" &
else
  open "$APP"
fi
