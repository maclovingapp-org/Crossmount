import Foundation

/// The system commands Crossmount runs. The app never opens a disk itself: mounting goes
/// through `mount -F` (FSKit), checking through `fsck_fskit`, unmounting and ejecting through
/// Disk Arbitration.
public enum MountCommand {
    /// The FSKit short name of Crossmount's module (FSShortName in its Info.plist).
    public static let moduleShortName = "crossmount"
    public static let mountTool = "/sbin/mount"
    public static let checkTool = "/sbin/fsck_fskit"

    public static func mountArguments(device: String, mountPoint: String, readOnly: Bool) -> [String] {
        ["-F", "-t", moduleShortName, "-o", readOnly ? "rdonly" : "rw", device, mountPoint]
    }

    /// `fsck_fskit` runs the module's own read-only check. `-n` answers no to every repair
    /// question (the module never repairs anyway); `-q` is the quick state-only check.
    public static func checkArguments(device: String, quick: Bool) -> [String] {
        ["-t", moduleShortName, quick ? "-q" : "-n", device]
    }

    /// A safe folder name for a mount point from a volume name: no slashes, no leading dots,
    /// no control characters, at most 64 characters, and unique among `taken`.
    public static func mountPointName(for volumeName: String, taken: Set<String>) -> String {
        var name = volumeName.unicodeScalars
            .filter { !CharacterSet.controlCharacters.contains($0) }
            .map { $0 == "/" || $0 == ":" ? "-" : String($0) }
            .joined()
            .trimmingCharacters(in: .whitespaces)
        while name.hasPrefix(".") { name.removeFirst() }
        if name.isEmpty { name = "Untitled" }
        name = String(name.prefix(64))
        // A folder name can hold 255 bytes, and one visible character can take many. Leaves room for " 2".
        while name.utf8.count > 240 { name.removeLast() }
        name = name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty { name = "Untitled" }
        // The startup disk doesn't tell "USB" from "usb".
        let taken = Set(taken.map { $0.lowercased() })
        var candidate = name
        var n = 2
        while taken.contains(candidate.lowercased()) {
            candidate = "\(name) \(n)"
            n += 1
        }
        return candidate
    }
}
