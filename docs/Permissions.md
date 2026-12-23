# Permissions

What Crossmount asks for, why, and what it never asks for. Matches `Config/Crossmount.entitlements`
and `FSModule/Extension/CrossmountFS.entitlements`.

| Capability | Mechanism | Who | When it is asked | Why |
|---|---|---|---|---|
| File system extension | System Settings › General › Login Items & Extensions › File System Extensions (the person turns on Crossmount) | Extension | Onboarding page 2 and the plate at the top of the Disks window, with live status | macOS runs FSKit modules only after the person turns them on |
| FSKit module | `com.apple.developer.fskit.fsmodule` entitlement | Extension | Build time (automatic signing) | Required for every FSKit module |
| App Sandbox | `com.apple.security.app-sandbox` | Extension only | Build time | FSKit modules must be sandboxed |
| App Group `group.com.macloving.crossmount` | `com.apple.security.application-groups` | App and extension | Build time | Status files from the extension, the list of disks to mount read-write |
| Hardened Runtime | code signing option | App and extension | Build time | Notarization |
| Open at login | `SMAppService.mainApp` | App | Only when the person turns it on (Settings or onboarding) | Notice disks as they are plugged in |

Not used: Full Disk Access, Accessibility, Input Monitoring, Screen Recording, notifications,
network access of its own (only Sparkle's update check through MaclovingKit), administrator
rights, a privileged helper, a kernel extension, or any change to system security settings.

The app is **not sandboxed** because it runs `/sbin/mount -F`, `/sbin/fsck_fskit` and asks Disk
Arbitration to unmount and eject disks.

## Privacy

No telemetry, analytics or accounts. Logs (`com.macloving.crossmount`,
`com.macloving.crossmount.filesystem`) never contain file names, paths inside volumes or file
contents: the core prints nothing, and status files hold only the volume's key, BSD name,
format, issue flags and a technical sentence without names.

## Data locations

| What | Where |
|---|---|
| Remembered disks, auto read-write setting | App Group defaults `group.com.macloving.crossmount` |
| Volume status from the extension | `~/Library/Group Containers/group.com.macloving.crossmount/VolumeStatus/*.json` (damaged files are renamed `.damaged`, never deleted) |
| Mount points for volumes Crossmount mounts | `~/Library/Application Support/Crossmount/Volumes/` (empty folders are removed, never their contents) |
| Window and app settings | `~/Library/Preferences/com.macloving.crossmount.plist` |
