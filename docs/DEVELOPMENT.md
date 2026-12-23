# Working on Crossmount

## What it does

- Lists every Windows and Linux volume, in the menu bar and in the Disks window, with its format,
  state and Mount Read-Write, Mount Read-Only and Eject.
- macOS opens NTFS disks read-only by itself. Crossmount offers to remount such a disk read-write
  with one click and says what that does.
- Remembers how each disk was mounted (Ask, Read-write, Read-only) and can mount known disks
  read-write as soon as they are plugged in.
- Checks a volume's health read-only and reports in plain words.
- Keeps disks that are not safe to write read-only, with what to do on Windows or Linux:
  Windows hibernated or shut down with Fast Startup, an NTFS volume marked dirty or not removed
  safely, an ext journal that needs replay, an ext volume not cleanly unmounted or with errors.
- Limits, stated in the app: no writing to NTFS-compressed files, no BitLocker or LUKS, no repair,
  no formatting.

## Architecture

```
Crossmount.app (GPL-3.0, not sandboxed, Hardened Runtime)
├── Crossmount/            SwiftUI + AppKit interface, Disk Arbitration monitor, mount service
├── Packages/CrossmountCore  domain logic: disk models, safety advice, remembered choices,
│                            mount plan, health report parsing (Swift Testing)
└── Contents/Extensions/CrossmountFS.appex   FSKit module (GPL-2.0-or-later, sandboxed)
    ├── FSModule/Extension/  Swift: FSUnaryFileSystem, volume operations, check
    └── FSModule/Core/       C core "cmfs": one inode-based API over
        ├── ntfs-3g (libntfs-3g) for NTFS, wired through its device-operations layer
        └── lwext4 for ext2/3/4, wired through its block-device interface
```

The app is GPL-3.0; the file system extension (`FSModule/`) stays GPL-2.0-or-later. The two
never link each other (LICENSES.md). The app
talks to disks only through macOS:

| Need | How |
|---|---|
| See disks appear, change, go | Disk Arbitration callbacks (no polling) |
| Mount through Crossmount | `/sbin/mount -F -t crossmount -o rw|rdonly /dev/diskNsM <folder>` |
| Unmount, eject, hand a disk back to macOS | Disk Arbitration (`DADiskUnmount`, `DADiskEject`, `DADiskMount`) |
| Hold back macOS's read-only mount for disks set to auto read-write | Disk Arbitration mount approval callback |
| Health check | `/sbin/fsck_fskit -t crossmount -n diskNsM`, parsing the module's `crossmount:` lines |
| Why a volume is read-only | The module writes `VolumeStatus/<key>.json` in the App Group container |
| Which disks the module may mount read-write on its own | App Group defaults `autoReadWriteVolumes` |

Inside the module, `cmfs` serialises every call per volume, does aligned I/O to the block device,
detects BitLocker and LUKS, and enforces read-only. The NTFS backend maps Windows-forbidden
characters to the Services for Macintosh code points, ignores case like Windows, stores macOS
xattrs as named streams, and marks the volume dirty while mounted read-write. The ext backend adds
inode-based operations to lwext4, keeps on-disk ownership, stores xattrs in `user.`, and marks
the volume not-clean while mounted read-write so an unplug forces a check. Details:
docs/DECISIONS.md, docs/FSKit-notes.md, FSModule/Vendor/*/PATCHES.md.

## Build, test, run

```bash
script/build_and_run.sh              # Debug build, launch the app
script/build_and_run.sh --fixtures   # sample disks, never touches a disk
script/build_and_run.sh --release    # Release configuration
script/test.sh                       # Swift tests + NTFS and ext acceptance suites (images only)
script/test.sh --quick               # without the 6 GB files
script/fskit-e2e.sh                  # through FSKit; needs the extension turned on (OWNER-TODO.md)
```

Builds use XcodeGen (`project.yml` → `Crossmount.xcodeproj`, committed), DerivedData in
`~/Library/Developer/Xcode/DerivedData/Crossmount-local` (never on the SMB drive), and the shared
build slot. The extension target builds the C core with CMake in a pre-build phase
(`script/build-core.sh`); CMake and, for tests, e2fsprogs come from Homebrew.

## Verification (13 Nov 2026)

| What | Result |
|---|---|
| CrossmountCore, Swift Testing | 26 tests pass |
| NTFS acceptance through the core (`FSModule/Tests/ntfs-acceptance.sh`) | 90 steps pass: mixed tree in, unmount, sha256 of every file equal; long and Unicode names; Windows-forbidden characters; symlinks; hard links; xattrs; 5000 files in a folder; rename, move, delete; a 6 GB file; 4 KiB sectors; unplug at 3 to 40000 device writes (comes back dirty, refuses read-write, mounts read-only, check clean); hibernated, Fast Startup, unclean-log and dirty fixtures mount read-only with the right reason; `ntfsfix -n` processes every written image successfully |
| ext acceptance through the core (`FSModule/Tests/ext-acceptance.sh`) | 286 steps pass on ext2, ext3, ext4 (1 KiB and 4 KiB blocks) and nine feature mixes: the same journeys, a 6 GB file on ext4 and 3 GB on block-mapped ext3; `e2fsck -fn` clean after every phase; unplug leaves a not-clean volume that `e2fsck -fy` repairs to clean; journal-replay, dirty, errors and inline_data fixtures behave as specified, read-only mounts leave the image byte-identical |
| Real app with attached test images (Disk Arbitration) | NTFS image macOS mounted read-only shows "Read-only (macOS)" with the offer; ext4 partition shows "Not mounted" |
| FSKit end to end | Not run: the extension must be turned on by the owner. `mount -F -t crossmount` reaches the module and reports it disabled (OWNER-TODO.md) |

Release app on this Mac (M5 Pro; the base-M1 reference Mac was not available): window 0.76 s after a
cold launch, idle CPU 0.00% over 10 s, memory footprint 34 MB.

Throughput of the core on image files on the internal SSD (an upper bound; reads largely from the
page cache): NTFS 1 GB write 628–1271 MB/s, ext4 881 MB/s; 20,000 small files 1–4 s (NTFS),
0.4 s (ext4); peak memory of the core under 30 MB.

## Permissions and data

See docs/Permissions.md. In short: one thing to turn on (the file system extension); no Full Disk
Access, no administrator password, no kernel extension, no network use of its own.

## Troubleshooting

- **"Turn on the file system extension"** stays: System Settings › General › Login Items &
  Extensions › File System Extensions › Crossmount. If Crossmount is missing there, move the app
  to Applications and open it once.
- **"… is in use"** when mounting read-write or ejecting: close files and apps using the disk.
- **A disk stays "Read-only for safety"**: follow the steps on its sign on the computer it came
  from; Crossmount never repairs disks.
- **A Linux disk shows as "Linux ext" with no name**: macOS cannot read ext; the name and exact
  version appear once Crossmount mounts it.
- Logs: `log stream --predicate 'subsystem BEGINSWITH "com.macloving.crossmount"'` (no file names
  are ever logged).
