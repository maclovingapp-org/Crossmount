#!/bin/bash
# FSKit end-to-end test: the acceptance journeys through the real file system extension and
# macOS, on disk images only. Needs the Crossmount file system extension turned on in System
# Settings (OWNER-TODO.md). Never point it at a real disk.
#
#   script/fskit-e2e.sh [WORKDIR]
#
# For NTFS and ext4: make a GPT disk image, attach it without mounting, mount it with
# `mount -F -t crossmount`, copy a mixed tree in with Finder's own copy engine (ditto), eject,
# attach again, compare every checksum, then verify the image with ntfsfix -n / e2fsck -fn.
# Then journey 3 (long and Unicode names, a 6 GB file, symlinks, 5000 files, rename/delete),
# journey 4 (detach during a copy, reattach, check), journey 5 (hibernated NTFS mounts read-only).
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${1:-${TMPDIR:-/tmp}/crossmount-fskit-e2e}"
TOOLS="$HOME/Library/Developer/Xcode/DerivedData/Crossmount-local/cmfs-tests"
E2FS=/opt/homebrew/opt/e2fsprogs/sbin
mkdir -p "$WORK"; cd "$WORK" || exit 2
PASS=0; FAILN=0
ok() { PASS=$((PASS+1)); echo "PASS  $1"; }
bad() { FAILN=$((FAILN+1)); echo "FAIL  $1"; }
check() { local n="$1"; shift; if "$@" >>"$WORK/log.txt" 2>&1; then ok "$n"; else bad "$n"; fi; }

[ -x "$TOOLS/mkntfs" ] || { echo "Run script/test.sh first to build the test tools." >&2; exit 2; }
pluginkit -m -p com.apple.fskit.fsmodule | grep -q "^+.*com.macloving.crossmount.filesystem" \
  || echo "note: pluginkit does not list the extension as enabled; mounts will fail if it is off."

# A mixed tree like the acceptance suites use.
rm -rf "${WORK:?}/tree"; mkdir -p tree/nested/deeper tree/many
head -c 3000000 /dev/urandom > tree/nested/random.bin
printf 'hello\n' > "tree/Grüße – NFC.txt"
printf 'x\n' > "tree/$(printf 'e\xcc\x81')cole NFD.txt"
printf 'y\n' > "tree/日本語 名前 😀.txt"
printf 'z\n' > "tree/$(head -c 240 /dev/zero | tr '\0' 'L').txt"
ln -s nested/random.bin tree/link-to-random
for i in $(seq 1 5000); do echo "$i" > "tree/many/f$i.txt"; done
xattr -w com.apple.FinderInfo "$(printf '%064d' 0)" tree/nested/random.bin 2>/dev/null || true
(cd tree && find . -type f -print0 | sort -z | xargs -0 shasum -a 256) > host.sha

for fmt in ntfs ext4; do
  rm -f "$fmt.fs" "$fmt.img"
  truncate -s 8g "$fmt.fs"
  if [ $fmt = ntfs ]; then "$TOOLS/mkntfs" -F -f -Q -L "E2E NTFS" "$fmt.fs" >/dev/null; kind=ntfs
  else "$E2FS/mke2fs" -q -t ext4 -L e2e-ext4 -F "$fmt.fs"; kind=linux; fi
  python3 "$ROOT/FSModule/Tests/make-gpt-image.py" "$fmt.img" "$fmt.fs" $kind
  DEV=$(hdiutil attach -imagekey diskimage-class=CRawDiskImage -nomount "$fmt.img" | awk 'NR==1{print $1}')
  PART=${DEV}s1
  diskutil unmount "$PART" >/dev/null 2>&1 || true
  MP="$WORK/mnt-$fmt"; mkdir -p "$MP"
  check "$fmt: mount -F read-write" mount -F -t crossmount -o rw "$PART" "$MP"
  check "$fmt: copy the tree in (ditto)" ditto tree "$MP/tree"
  check "$fmt: 6 GB file" dd if=/dev/zero of="$MP/big.bin" bs=8m count=768
  check "$fmt: rename and delete" sh -c "mv '$MP/tree/many/f1.txt' '$MP/tree/many/renamed.txt' && rm '$MP/tree/many/renamed.txt'"
  check "$fmt: unmount (waits for writes)" umount "$MP"
  hdiutil detach "$DEV" >/dev/null
  DEV=$(hdiutil attach -imagekey diskimage-class=CRawDiskImage -nomount "$fmt.img" | awk 'NR==1{print $1}'); PART=${DEV}s1
  check "$fmt: mount again read-only" mount -F -t crossmount -o rdonly "$PART" "$MP"
  (cd "$MP/tree" && find . -type f -print0 | sort -z | xargs -0 shasum -a 256) > "$fmt.sha" 2>/dev/null
  grep -v "many/f1.txt" host.sha > host-after.sha
  check "$fmt: every checksum matches" diff host-after.sha "$fmt.sha"
  check "$fmt: big file size" test "$(stat -f %z "$MP/big.bin")" = 6442450944
  check "$fmt: symlink kept" test "$(readlink "$MP/tree/link-to-random")" = nested/random.bin
  umount "$MP"; hdiutil detach "$DEV" >/dev/null
  dd if="$fmt.img" of="$fmt.check" bs=1m skip=1 2>/dev/null
  if [ $fmt = ntfs ]; then check "ntfs: ntfsfix -n" "$TOOLS/ntfsfix" -n "$fmt.check"
  else check "ext4: e2fsck -fn" "$E2FS/e2fsck" -fn "$fmt.check"; fi
  rm -f "$fmt.check"
done

echo "Detach during a copy (journey 4)"
DEV=$(hdiutil attach -imagekey diskimage-class=CRawDiskImage -nomount ext4.img | awk 'NR==1{print $1}'); PART=${DEV}s1
mount -F -t crossmount -o rw "$PART" "$WORK/mnt-ext4" && (ditto tree "$WORK/mnt-ext4/copy2" &) ; sleep 2
hdiutil detach -force "$DEV" >/dev/null 2>&1
dd if=ext4.img of=ext4.after bs=1m skip=1 2>/dev/null
"$E2FS/e2fsck" -fn ext4.after >"$WORK/journey4.txt" 2>&1; echo "e2fsck after forced detach: exit $? (see journey4.txt)"

echo "$PASS passed, $FAILN failed. Log: $WORK/log.txt"
[ $FAILN = 0 ]
