#!/bin/bash
# Builds the GPL file system core (FSModule/) with CMake into Xcode's build folder, producing
# libcmfs_all.a for the CrossmountFS extension target. Called from that target's pre-build phase;
# also usable by hand: script/build-core.sh <build-dir> [Debug|Release]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-${PROJECT_TEMP_DIR:-$HOME/Library/Developer/Xcode/DerivedData/Crossmount-local/cmfs}/cmfs-${CMFS_BUILD_TYPE:-Release}}"
TYPE="${2:-${CMFS_BUILD_TYPE:-Release}}"
CMAKE="$(command -v cmake || true)"
[ -n "$CMAKE" ] || CMAKE=/opt/homebrew/bin/cmake
[ -x "$CMAKE" ] || { echo "error: cmake not found (brew install cmake)" >&2; exit 1; }
mkdir -p "$OUT"
if [ ! -f "$OUT/CMakeCache.txt" ]; then
  "$CMAKE" -S "$ROOT/FSModule" -B "$OUT" -G "Unix Makefiles" -DCMAKE_BUILD_TYPE="$TYPE" >/dev/null
fi
LOG="$OUT/build.log"
if ! "$CMAKE" --build "$OUT" --target cmfs_all -j "$(sysctl -n hw.ncpu)" > "$LOG" 2>&1; then
  grep -E "error" "$LOG" >&2 || tail -20 "$LOG" >&2
  exit 1
fi
grep -E "warning: " "$LOG" || true
test -f "$OUT/libcmfs_all.a"
