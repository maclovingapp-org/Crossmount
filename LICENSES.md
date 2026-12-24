# Licences

Crossmount is two products in one download, kept strictly apart (owner's decision, 13 Nov 2026):

| Part | Where | Licence | Links |
|---|---|---|---|
| **Crossmount app** | `Crossmount/`, `Packages/CrossmountCore/` | GPL-3.0 (see LICENSE). © 2026 Macloving, a Space Cherries LLC product. | CrossmountCore, MaclovingKit, Sparkle. Never links `FSModule/` code. |
| **Crossmount file system extension** (`CrossmountFS.appex`) | `FSModule/` | **GPL-2.0-or-later** (`FSModule/LICENSE`) | ntfs-3g's library, lwext4, FSKit |

The app never links or includes code from `FSModule/`. It reaches disks only through macOS:
Disk Arbitration (list, unmount, eject), `/sbin/mount -F` and `/sbin/fsck_fskit` (which run the
extension inside FSKit), and the App Group container (small JSON status files and a list of
volume keys). The extension is embedded in the app bundle because that is how macOS installs FSKit
modules; it is a separate executable in its own bundle.

## File system extension: vendored libraries

Checked file by file on 13 Nov 2026 with `FSModule/Tools/license-audit.sh`; the full per-file list
is `FSModule/LICENSE-AUDIT.txt` (149 files).

| Library | Version | Files | Result |
|---|---|---|---|
| ntfs-3g (libntfs-3g + a few ntfsprogs files for test tools) | tuxera/ntfs-3g tag 2026.12.17 (`54f904c`) | 81 with headers: GPL-2.0-or-later. 7 without a header (`realpath.c/.h`, ntfsprogs `attrdef.*`, `boot.h`, `sd.*`): covered by the project's `COPYING` (GPL-2.0). `COPYING.LIB` (LGPL) applies only to the FUSE parts, which are not vendored. | Fits: GPL extension |
| lwext4 | gkostka/lwext4 master `58bcf89` (22 Sep 2022) | 47 BSD-3-Clause, the rest GPL-2.0-or-later (`ext4_xattr.c`, `ext4_extent.c` and headers); project `LICENSE` is GPL-2.0 with "files with their own statement keep it". Crossmount's additions are GPL-2.0-or-later. | Fits: GPL extension (BSD is GPL-compatible) |
| Crossmount core and extension code | `FSModule/Core`, `Extension`, `Tools`, `Tests` | GPL-2.0-or-later (own) | Fits |

Changes to vendored code: `FSModule/Vendor/ntfs-3g/PATCHES.md`, `FSModule/Vendor/lwext4/PATCHES.md`.
Test-only tools built from ntfsprogs (`mkntfs`, `ntfsfix`) are never shipped.

**The extension's source** (everything under `FSModule/`, buildable as it stands with
`cmake -S FSModule`) is published, as the GPL requires, at
https://github.com/maclovingapp-org/crossmount-fsmodule (GPL-2.0-or-later). Settings › Extension
and the macloving.app page link to it. Republish it there whenever `FSModule/` changes in a release.

## App

| Component | Licence | Notes |
|---|---|---|
| MaclovingKit 1.0.0 | MIT, https://github.com/maclovingapp-org/macloving-kit | |
| Sparkle (through MaclovingKit) | MIT | Thinned to arm64 in Release |

## Development tools (not shipped)

e2fsprogs (Homebrew, GPL-2.0) for `mke2fs`/`e2fsck` in tests; CMake (BSD-3-Clause); XcodeGen (MIT).
