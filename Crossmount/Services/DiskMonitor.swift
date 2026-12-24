import CrossmountCore
import DiskArbitration
import Foundation
import os

private let log = Logger(subsystem: "com.macloving.crossmount", category: "disks")

/// Watches Disk Arbitration for disks appearing, changing and going away, and keeps the list
/// of Windows and Linux volumes. Event driven: no polling.
@MainActor
final class DiskMonitor {
    private let session: DASession
    private var disks: [String: DADisk] = [:]
    /// When each device appeared, so what the module wrote about an earlier disk of the same name is ignored.
    private(set) var attachedSince: [String: Date] = [:]
    private var started = Date()
    /// Called with the full list whenever anything changes.
    var onChange: (() -> Void)?
    /// Asked before macOS mounts a volume on its own. Return true to stop macOS (Crossmount
    /// then mounts it read-write itself).
    var shouldBlockSystemMount: ((String, [String: Any]) -> Bool)?

    init?() {
        guard let session = DASessionCreate(kCFAllocatorDefault) else { return nil }
        self.session = session
    }

    func start() {
        started = Date()
        DASessionSetDispatchQueue(session, .main)
        let context = Unmanaged.passUnretained(self).toOpaque()
        DARegisterDiskAppearedCallback(session, nil, { disk, context in
            let monitor = Unmanaged<DiskMonitor>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.appeared(disk) }
        }, context)
        DARegisterDiskDisappearedCallback(session, nil, { disk, context in
            let monitor = Unmanaged<DiskMonitor>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.disappeared(disk) }
        }, context)
        DARegisterDiskDescriptionChangedCallback(session, nil, nil, { disk, _, context in
            let monitor = Unmanaged<DiskMonitor>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.appeared(disk) }
        }, context)
        DARegisterDiskMountApprovalCallback(session, nil, { disk, context in
            let monitor = Unmanaged<DiskMonitor>.fromOpaque(context!).takeUnretainedValue()
            let block = MainActor.assumeIsolated { monitor.approveMount(disk) }
            guard block else { return nil }
            let message = "Crossmount mounts this disk read-write." as CFString
            return Unmanaged.passRetained(DADissenterCreate(kCFAllocatorDefault, DAReturn(kDAReturnBusy), message))
        }, context)
    }

    private func appeared(_ disk: DADisk) {
        guard let bsd = DADiskGetBSDName(disk).map({ String(cString: $0) }) else { return }
        disks[bsd] = disk
        if attachedSince[bsd] == nil {
            // Disk Arbitration reports the disks that were already there right after the start. They may have been
            // mounted long before; anything since the Mac started can be about them.
            let now = Date()
            attachedSince[bsd] = now.timeIntervalSince(started) < 5 ? Self.bootTime : now
        }
        onChange?()
    }

    private func disappeared(_ disk: DADisk) {
        guard let bsd = DADiskGetBSDName(disk).map({ String(cString: $0) }) else { return }
        disks.removeValue(forKey: bsd)
        attachedSince.removeValue(forKey: bsd)
        onChange?()
    }

    private static var bootTime: Date {
        var time = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &time, &size, nil, 0) == 0 else { return .distantPast }
        return Date(timeIntervalSince1970: Double(time.tv_sec))
    }

    private func approveMount(_ disk: DADisk) -> Bool {
        guard let bsd = DADiskGetBSDName(disk).map({ String(cString: $0) }),
              let description = DADiskCopyDescription(disk) as? [String: Any] else { return false }
        return shouldBlockSystemMount?(bsd, description) ?? false
    }

    func description(of bsd: String) -> [String: Any]? {
        guard let disk = disks[bsd] else { return nil }
        return DADiskCopyDescription(disk) as? [String: Any]
    }

    /// Every Windows or Linux volume currently attached.
    func volumes(statuses: [String: VolumeStatus]) -> [DiskVolume] {
        disks.keys.sorted().compactMap { bsd in
            guard let description = description(of: bsd) else { return nil }
            var volume = DiskDescription.volume(from: description, mountReadOnly: Self.isReadOnly(path:), status: statuses[bsd])
            if let path = volume?.state.path { volume?.freeBytes = Self.freeBytes(path: path) }
            return volume
        }
    }

    static func freeBytes(path: String) -> UInt64? {
        var info = statfs()
        guard statfs(path, &info) == 0 else { return nil }
        return UInt64(info.f_bavail) * UInt64(info.f_bsize)
    }

    static func isReadOnly(path: String) -> Bool {
        var info = statfs()
        guard statfs(path, &info) == 0 else { return false }
        return (info.f_flags & UInt32(MNT_RDONLY)) != 0
    }

    // MARK: - Unmount, mount and eject through Disk Arbitration

    func unmount(_ bsd: String, force: Bool = false) async -> String? {
        guard let disk = disks[bsd] else { return "The disk is no longer attached." }
        return await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            let box = Unmanaged.passRetained(ContinuationBox(continuation))
            DADiskUnmount(disk, DADiskUnmountOptions(force ? kDADiskUnmountOptionForce : kDADiskUnmountOptionDefault), { _, dissenter, context in
                let box = Unmanaged<ContinuationBox>.fromOpaque(context!).takeRetainedValue()
                box.continuation.resume(returning: dissenter.map(DiskMonitor.message(of:)))
            }, box.toOpaque())
        }
    }

    /// Asks macOS to mount the disk its own way (for NTFS: read-only).
    func systemMount(_ bsd: String) async -> String? {
        guard let disk = disks[bsd] else { return "The disk is no longer attached." }
        return await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            let box = Unmanaged.passRetained(ContinuationBox(continuation))
            DADiskMount(disk, nil, DADiskMountOptions(kDADiskMountOptionDefault), { _, dissenter, context in
                let box = Unmanaged<ContinuationBox>.fromOpaque(context!).takeRetainedValue()
                box.continuation.resume(returning: dissenter.map(DiskMonitor.message(of:)))
            }, box.toOpaque())
        }
    }

    /// Unmounts every volume on the whole disk, then ejects it.
    func eject(wholeDisk: String) async -> String? {
        let whole = disks[wholeDisk] ?? DADiskCreateFromBSDName(kCFAllocatorDefault, session, wholeDisk)
        guard let whole else { return "The disk is no longer attached." }
        let unmountError: String? = await withCheckedContinuation { continuation in
            let box = Unmanaged.passRetained(ContinuationBox(continuation))
            DADiskUnmount(whole, DADiskUnmountOptions(kDADiskUnmountOptionWhole), { _, dissenter, context in
                let box = Unmanaged<ContinuationBox>.fromOpaque(context!).takeRetainedValue()
                box.continuation.resume(returning: dissenter.map(DiskMonitor.message(of:)))
            }, box.toOpaque())
        }
        if let unmountError { return unmountError }
        return await withCheckedContinuation { continuation in
            let box = Unmanaged.passRetained(ContinuationBox(continuation))
            DADiskEject(whole, DADiskEjectOptions(kDADiskEjectOptionDefault), { _, dissenter, context in
                let box = Unmanaged<ContinuationBox>.fromOpaque(context!).takeRetainedValue()
                box.continuation.resume(returning: dissenter.map(DiskMonitor.message(of:)))
            }, box.toOpaque())
        }
    }

    nonisolated static func message(of dissenter: DADissenter) -> String {
        if let status = DADissenterGetStatusString(dissenter) as String?, !status.isEmpty { return status }
        let code = DADissenterGetStatus(dissenter)
        switch Int(code) {
        case Int(kDAReturnBusy): return "The disk is in use. Close any files or apps using it and try again."
        case Int(kDAReturnNotPermitted), Int(kDAReturnNotPrivileged): return "macOS did not allow this."
        default: return "macOS could not do this (error \(String(format: "0x%x", code)))."
        }
    }
}

private final class ContinuationBox: @unchecked Sendable {
    let continuation: CheckedContinuation<String?, Never>
    init(_ continuation: CheckedContinuation<String?, Never>) { self.continuation = continuation }
}
