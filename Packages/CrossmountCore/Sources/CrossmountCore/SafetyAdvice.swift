import Foundation

/// A plain explanation of why a volume stays read-only, and what to do about it on the
/// computer the disk came from. Crossmount never repairs a volume itself.
public struct SafetyAdvice: Sendable, Equatable, Identifiable {
    public var id: String { code }
    /// Stable identifier, also used by the health check ("ntfs.hibernated").
    public let code: String
    public let title: String
    public let explanation: String
    /// Steps on the other computer, in order.
    public let steps: [String]
    /// True when the issue keeps the volume read-only.
    public let blocksWriting: Bool

    public init(code: String, title: String, explanation: String, steps: [String], blocksWriting: Bool = true) {
        self.code = code
        self.title = title
        self.explanation = explanation
        self.steps = steps
        self.blocksWriting = blocksWriting
    }

    /// Advice for every issue in the set, most important first.
    public static func advice(for issues: SafetyIssues, format: VolumeFormat) -> [SafetyAdvice] {
        var out: [SafetyAdvice] = []
        if issues.contains(.encrypted) {
            out.append(format == .luks ? luks : bitLocker)
        }
        if issues.contains(.hibernated) { out.append(hibernated) }
        if issues.contains(.fastStartup) { out.append(fastStartup) }
        if issues.contains(.uncleanLog) && !issues.contains(.fastStartup) && !issues.contains(.hibernated) {
            out.append(uncleanLog)
        }
        if issues.contains(.dirty) { out.append(format.line == .windows ? ntfsDirty : extDirty) }
        if issues.contains(.journalReplay) { out.append(journalReplay) }
        if issues.contains(.errors) { out.append(extErrors) }
        if issues.contains(.unsupported) { out.append(unsupported) }
        if issues.contains(.readOnlyFeatures) { out.append(readOnlyFeatures) }
        if issues.contains(.deviceReadOnly) { out.append(writeProtected) }
        if issues.contains(.needsCheck) { out.append(needsCheck) }
        return out
    }

    static let hibernated = SafetyAdvice(
        code: "ntfs.hibernated",
        title: "Windows is hibernated on this disk",
        explanation: "Windows saved its open session to this disk and expects to find it unchanged. Writing to it now could lose files when Windows wakes.",
        steps: [
            "Start Windows from this disk and sign in.",
            "Choose Start › Power › Shut down. Do not choose Sleep or Hibernate.",
            "Plug the disk into this Mac again.",
        ])

    static let fastStartup = SafetyAdvice(
        code: "ntfs.fast-startup",
        title: "Windows shut down with Fast Startup",
        explanation: "Fast Startup keeps part of Windows' session on this disk, so Windows still holds changes that are not written yet.",
        steps: [
            "Start Windows, then hold Shift while you choose Start › Power › Shut down. This shuts down fully once.",
            "To stop it for good: Control Panel › Power Options › Choose what the power buttons do, then turn off \"Turn on fast startup\".",
            "Plug the disk into this Mac again.",
        ])

    static let uncleanLog = SafetyAdvice(
        code: "ntfs.unclean-log",
        title: "This disk was not removed safely",
        explanation: "Windows' change log on this disk still has entries to finish. Only Windows can finish them safely.",
        steps: [
            "Plug the disk into a Windows PC and open it in File Explorer once.",
            "Use \"Safely Remove Hardware\" before unplugging it.",
            "Plug it into this Mac again.",
        ])

    static let ntfsDirty = SafetyAdvice(
        code: "ntfs.dirty",
        title: "Windows marked this disk for checking",
        explanation: "Windows found something it wants to check on this disk. Writing before that check could make a problem worse.",
        steps: [
            "Plug the disk into a Windows PC.",
            "In File Explorer, right-click the disk, choose Properties › Tools › Check, then Scan drive.",
            "Remove the disk safely and plug it into this Mac again.",
        ])

    static let extDirty = SafetyAdvice(
        code: "ext.dirty",
        title: "This disk was not unmounted cleanly",
        explanation: "Linux did not finish with this disk, so its records may be incomplete until it is checked.",
        steps: [
            "Plug the disk into a Linux computer without mounting it.",
            "Run: sudo e2fsck -f /dev/sdX1 (use the disk's real name from lsblk).",
            "Plug it into this Mac again.",
        ])

    static let journalReplay = SafetyAdvice(
        code: "ext.journal-replay",
        title: "Linux has unfinished changes in the journal",
        explanation: "The disk's journal holds changes Linux has not written out yet. Crossmount shows the files as they were before those changes and does not finish them itself.",
        steps: [
            "Plug the disk into a Linux computer and mount it once, then unmount it. Linux finishes the changes.",
            "Or run: sudo e2fsck -f /dev/sdX1",
            "Plug it into this Mac again.",
        ])

    static let extErrors = SafetyAdvice(
        code: "ext.errors",
        title: "Linux recorded errors on this disk",
        explanation: "The file system says errors were found on it earlier. It needs a check on Linux before it is safe to write.",
        steps: [
            "Plug the disk into a Linux computer without mounting it.",
            "Run: sudo e2fsck -f /dev/sdX1",
            "Plug it into this Mac again.",
        ])

    static let unsupported = SafetyAdvice(
        code: "ext.unsupported",
        title: "This disk uses features Crossmount can't read",
        explanation: "It was formatted with options Crossmount 1.0 does not support, such as inline data, encryption or case-insensitive folders.",
        steps: ["Copy what you need on a Linux computer, or reformat the disk there with default options."])

    static let readOnlyFeatures = SafetyAdvice(
        code: "ext.ro-features",
        title: "Crossmount can read this disk but not write it",
        explanation: "It uses a newer file system feature that Crossmount 1.0 can read but cannot keep consistent when writing.",
        steps: ["Write to this disk on Linux, or copy files off it here."])

    static let writeProtected = SafetyAdvice(
        code: "device.read-only",
        title: "The disk itself is write-protected",
        explanation: "The device refuses writes. Some memory cards and adapters have a lock switch.",
        steps: ["Check for a lock switch on the card or adapter, then plug it in again."])

    static let needsCheck = SafetyAdvice(
        code: "ext.needs-check",
        title: "A routine check is due",
        explanation: "Linux asks for a check after a number of mounts or a period of time. You can keep using the disk; check it on Linux when convenient.",
        steps: ["On Linux, run: sudo e2fsck -f /dev/sdX1"],
        blocksWriting: false)

    static let bitLocker = SafetyAdvice(
        code: "volume.encrypted",
        title: "This disk is encrypted with BitLocker",
        explanation: "Crossmount 1.0 cannot unlock BitLocker disks.",
        steps: ["Unlock and copy the files on Windows, or turn off BitLocker for this disk there."])

    static let luks = SafetyAdvice(
        code: "volume.encrypted",
        title: "This disk is encrypted with LUKS",
        explanation: "Crossmount 1.0 cannot unlock LUKS disks.",
        steps: ["Unlock and copy the files on Linux."])
}

/// The limits Crossmount states plainly in the app.
public enum KnownLimits {
    public static let lines: [String] = [
        "NTFS compressed files can be read but not written.",
        "BitLocker and LUKS encrypted disks are not supported.",
        "Crossmount never repairs a disk. Disks that need repair open read-only.",
        "Formatting disks is not part of Crossmount 1.0.",
    ]
}
