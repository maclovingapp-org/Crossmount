# FSKit notes (macOS 27.2 host, SDK 27.2, deployment target 26.0)

What was checked against the installed SDK and this Mac while building Crossmount, and what was
surprising. FSKit is young; re-check these on each macOS release.

## Verified on this Mac

- `FSUnaryFileSystem` + `FSVolume.Operations` and friends (the "Operations" protocols) are
  available from macOS 15.4 and deprecated in macOS 27 in favour of the new `…Handler` protocols.
  With a 26.0 deployment target they compile without deprecation warnings. **Moving to the
  Handler protocols is a follow-up when the minimum becomes 27.**
- The extension point is `com.apple.fskit.fsmodule`; the module is an ExtensionKit extension in
  `Contents/Extensions/` of the app. Its Info.plist keys were modelled on Apple's own
  `com.apple.fskit.msdos.appex` (FSShortName, FSSupportsBlockResources, FSMediaTypes,
  FSPersonalities, FSActivateOptionSyntax, FSCheckOptionSyntax, FSVolumeAlwaysIgnoreOwnership).
- Automatic signing for your team granted `com.apple.developer.fskit.fsmodule` and the App
  Group to the Debug build (Apple Development identity).
- After building, `pluginkit -m -p com.apple.fskit.fsmodule` lists
  `com.macloving.crossmount.filesystem(1.0.0)`, not enabled.
- `mount -F -t crossmount …` and `fsck_fskit -t crossmount …` find the module by its short name and
  answer "Module com.macloving.crossmount.filesystem is disabled!" until it is turned on in System
  Settings. Turning it on is an owner step (OWNER-TODO.md), so **the module has not yet mounted a
  volume through FSKit on this Mac**; the core it runs is verified headless (see README, Tests).
- An unprivileged `mount -F` works for a device node the user owns (disk images the user
  attached) and a mount point the user owns: checked with Apple's `msdos` module. `/Volumes` is
  root-owned, so `mount -F` cannot target a new folder there.
- macOS 27's own NTFS support is now an FSKit-style read-only driver: `mount` shows
  `ntfs, local, read-only, noowners, noatime, fskit`.
- Disk Arbitration descriptions for attached images were recorded and match the keys the app
  parses (`DAMediaContent`, `DAVolumeKind`, `DAVolumeUUID` as a CFUUID, `DAVolumePath` as a URL).

## Not yet verified (needs the extension turned on)

- Whether Disk Arbitration offers third-party FSKit modules for automatic mounting of Linux
  partitions through `FSMediaTypes` (the module declares the Linux content hints).
- Whether a non-root `mount -F` works on a real USB disk, whose device node is
  `root:operator 0640` (it does for images the user attached).
- Which form the read-only request reaches the module in (`-r`, `-o rdonly` or `ro`); the module
  accepts all of them.
- That `sync(2)` on sleep reaches the module's `synchronize`.
- FSKit's own pre-mount check: the header says block-device file systems are mounted only after a
  check passes; the module implements `startCheck` with `-q` for that.
- Throughput and memory of the module inside FSKit (the core alone: see README).

`script/fskit-e2e.sh` runs the acceptance journeys through FSKit once the extension is on.
