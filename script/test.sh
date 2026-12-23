#!/bin/bash
# Runs Crossmount's automated tests. Headless: no screen control, images only, never a real disk.
#
#   script/test.sh          core package tests + both file system acceptance suites
#   script/test.sh --quick  skip the 6 GB file tests
#   script/test.sh --core   only the Swift package tests
#
# Heavy builds go through the shared build-slot script (25 sessions share this Mac).
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DD="$HOME/Library/Developer/Xcode/DerivedData/Crossmount-local"
run_slot() { if [ -x "$SLOT" ]; then "$SLOT" Crossmount -- "$@"; else "$@"; fi; }
QUICK=0; CORE_ONLY=0
for a in "$@"; do case "$a" in --quick) QUICK=1 ;; --core) CORE_ONLY=1 ;; esac; done
WORK="${TMPDIR:-/tmp}/crossmount-tests"
mkdir -p "$WORK"
FAIL=0

echo "▸ CrossmountCore (Swift Testing)"
if (cd "$ROOT/Packages/CrossmountCore" && swift test --scratch-path "$DD/core-spm" 2>&1 | tail -3); then :; else FAIL=1; fi
[ "$CORE_ONLY" = 1 ] && exit $FAIL

echo "▸ Building the file system core and its test tools (CMake)"
B="$DD/cmfs-tests"
cmake -S "$ROOT/FSModule" -B "$B" -G "Unix Makefiles" -DCMAKE_BUILD_TYPE=Release >/dev/null || exit 1
run_slot cmake --build "$B" -j 8 > "$WORK/cmake.log" 2>&1 || { tail -30 "$WORK/cmake.log"; exit 1; }

export SKIP_BIG=$QUICK
echo "▸ NTFS acceptance (ntfs-3g)"
bash "$ROOT/FSModule/Tests/ntfs-acceptance.sh" "$WORK/ntfs" "$B" > "$WORK/ntfs.log" 2>&1 || FAIL=1
grep -cE "^PASS" "$WORK/ntfs.log" | sed 's/^/  PASS steps: /'; grep -E "^FAIL" "$WORK/ntfs.log" | head -20
echo "▸ ext2/ext3/ext4 acceptance (lwext4)"
CMFS_TOOL="$B/cmfs-tool" bash "$ROOT/FSModule/Tests/ext-acceptance.sh" "$WORK/ext" > "$WORK/ext.log" 2>&1 || FAIL=1
grep -cE "^PASS" "$WORK/ext.log" | sed 's/^/  PASS steps: /'; grep -E "^FAIL" "$WORK/ext.log" | head -20

if [ $FAIL = 0 ]; then echo "✓ All tests passed (logs in $WORK)"; else echo "✗ Some tests failed (logs in $WORK)" >&2; fi
exit $FAIL
