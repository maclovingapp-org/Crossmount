<p align="center">
  <a href="https://macloving.app/apps/crossmount"><img src="docs/icon.png" width="128" height="128" alt="Crossmount app icon"></a>
</p>

<h1 align="center">Crossmount for Mac</h1>

<p align="center"><strong>Read and write Windows and Linux disks on your Mac, right in Finder.</strong></p>

<p align="center">
  <img alt="macOS: 26+" src="https://img.shields.io/badge/macOS-26%2B-1f6feb">
  <img alt="Mac: Apple silicon" src="https://img.shields.io/badge/Mac-Apple%20silicon-444">
  <img alt="License: GPL-3.0" src="https://img.shields.io/badge/License-GPL--3.0-2ea043">
  <img alt="Price: Free" src="https://img.shields.io/badge/Price-Free-8957e5">
</p>

<p align="center">
  <a href="https://macloving.app/download/crossmount"><strong>Download</strong></a> ·
  <a href="https://macloving.app/apps/crossmount">Website</a> ·
  <a href="#features">Features</a> ·
  <a href="#questions">Questions</a> ·
  <a href="https://macloving.app/support">Support</a>
</p>

Use NTFS and ext2, ext3, ext4 disks in Finder like any other disk, with careful handling of disks that are not safe to write.

<!-- screenshot: docs/screenshot-light.png and docs/screenshot-dark.png go here once they exist -->

## What it does

macOS opens Windows (NTFS) disks read-only and can't open Linux (ext2, ext3, ext4) disks at all. Crossmount adds a file system extension so you can copy, rename and delete files on these disks from Finder or any app.

It lives in the menu bar and in a Disks window that lists every Windows and Linux disk with its format, free space and state. When macOS has opened an NTFS disk read-only, one click mounts it read-write. Crossmount remembers how you mounted each disk and can do the same the next time you plug it in.

Disks that aren't safe to write stay read-only. If Windows is hibernated on a disk, or a disk wasn't removed safely, Crossmount opens it read-only and tells you what to do on the computer it came from. It never repairs or formats a disk.

Use it to:

- Copy files to and from a Windows or Linux disk without reformatting it.
- Write to an NTFS disk that macOS opened read-only, with one click.
- Know why a disk is read-only and what to do about it.
- Unplug a disk knowing every write has finished, so it's ready for Windows or Linux.

## Features

- **Windows disks, read and write:** Reads and writes NTFS disks in Finder and in any app: copy, rename, move and delete files.
- **Linux disks, read and write:** Reads and writes ext2, ext3 and ext4 disks, which macOS can't open by itself.
- **One click to read-write:** When macOS opens an NTFS disk read-only, Mount Read-Write mounts it again through Crossmount so you can change files on it.
- **Remembers each disk:** Choose Ask, Read-write or Read-only per disk. If you like, disks set to Read-write mount that way as soon as you plug them in.
- **Read-only for safety:** A disk Windows left hibernated or shut down with Fast Startup, one that wasn't removed safely, or a Linux disk that needs a check opens read-only, with steps to fix it on its own computer.
- **Health check:** Check Health reads a disk without changing it and reports what it found in plain words.
- **Menu bar and Disks window:** See every Windows and Linux disk with its format, size, free space and state, and mount, eject or show it in Finder.
- **Eject waits for every write:** Ejecting finishes all writes first, so the disk is ready for Windows or Linux when you unplug it.

## Install

1. [Download Crossmount](https://macloving.app/download/crossmount) from macloving.app.
2. Open the disk image and drag Crossmount to Applications.
3. Open it. Crossmount checks macloving.app for updates and installs them when you agree.

The download is signed and notarized by Apple. It's free, with no Macloving account.

## Requirements

- macOS 26 or later
- A Mac with Apple silicon
- You turn on Crossmount's file system extension once, in System Settings › General › Login Items & Extensions › File System Extensions.
- Doesn't write to NTFS-compressed files, and doesn't open BitLocker or LUKS encrypted disks.

### Permissions

| Permission | Why |
| --- | --- |
| File System Extensions | Asked once, during setup and in the Disks window until it's on. Crossmount reads and writes disks through its own file system extension, which macOS runs only after you turn it on in System Settings. |
| Open at login (optional) | Only if you turn it on in setup or Settings, so Crossmount is in the menu bar to notice disks as you plug them in. |

## Privacy

- **Network:** Crossmount connects to the internet only to check macloving.app for updates.
- **Your data:** No accounts, analytics or tracking. Your disk choices and settings stay on your Mac, and logs never contain file names or file contents.

Read the full [privacy policy](https://macloving.app/privacy).

## Questions

### Does Crossmount repair or format disks?

No. It never repairs or formats a disk. If a disk needs fixing, Crossmount keeps it read-only and tells you what to do on the Windows or Linux computer it came from.

### Why does a disk stay read-only?

Writing to it could lose files, for example when Windows is hibernated on it or it wasn't removed safely. The disk's card in the Disks window says why and lists the steps to fix it.

### Does it need a kernel extension or an administrator password?

No. Crossmount uses the file system extension support built into macOS. You turn the extension on once in System Settings.

### Where is the source code of the file system extension?

Crossmount's file system extension is free software under the GNU General Public License, version 2 or later, built on ntfs-3g and lwext4. Its source code is at https://github.com/maclovingapp-org/crossmount-fsmodule. The rest of the app is open source too, under GPL-3.0, in this repository.

## Build from source

You need Xcode 27 or later.

```bash
git clone https://github.com/maclovingapp-org/Crossmount.git
cd Crossmount
open Crossmount.xcodeproj
```

Pick the **Crossmount** scheme, choose your own team under Signing & Capabilities, and press Run.

[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) explains how the code is laid out and tested.

## Help and contributing

- Found a bug or have an idea? [Open an issue](https://github.com/maclovingapp-org/Crossmount/issues).
- Want to send a change? Read [CONTRIBUTING.md](CONTRIBUTING.md) first.
- Found a security problem? Please report it privately. [SECURITY.md](SECURITY.md) explains how.

## More free Mac apps from Macloving

- [BrowserPick](https://github.com/maclovingapp-org/BrowserPick): The right browser for every link.
- [Clonewell](https://github.com/maclovingapp-org/Clonewell): Keeps a complete, verified copy of your Mac on another disk, up to date on a schedule and simple to restore.
- [Edgehop](https://github.com/maclovingapp-org/Edgehop): Use one keyboard and mouse for your Mac and the PC beside it, moving the pointer across the shared screen edge.
- [Farscreen](https://github.com/maclovingapp-org/Farscreen): See and use your other Macs, Windows PCs and Linux computers from this Mac.

See [all apps](https://macloving.app/apps).

## License

Crossmount is released under the [GPL-3.0 license](LICENSE). Third-party parts keep their own licenses.

The Macloving and Crossmount names, logos and icons are not covered by that license. Please use your own if you publish a changed version.

© 2026 Macloving, a Space Cherries LLC product.
