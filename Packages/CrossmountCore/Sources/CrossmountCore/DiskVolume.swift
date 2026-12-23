import Foundation

/// The file system on a volume, as far as Crossmount can tell from what macOS reports.
public enum VolumeFormat: String, Sendable, Codable, CaseIterable {
    case ntfs
    case ext2, ext3, ext4
    /// A Linux partition whose exact ext version is not known until it is mounted or checked.
    case linux
    case bitLocker
    case luks

    /// The "line" a format runs on: Windows formats on the blue line, Linux on the amber line.
    public enum Line: String, Sendable { case windows, linux }

    public var line: Line {
        switch self {
        case .ntfs, .bitLocker: .windows
        case .ext2, .ext3, .ext4, .linux, .luks: .linux
        }
    }

    public var displayName: String {
        switch self {
        case .ntfs: "NTFS"
        case .ext2: "ext2"
        case .ext3: "ext3"
        case .ext4: "ext4"
        case .linux: "Linux ext"
        case .bitLocker: "BitLocker"
        case .luks: "LUKS"
        }
    }

    /// Encrypted formats Crossmount 1.0 recognises only to explain them.
    public var isEncrypted: Bool { self == .bitLocker || self == .luks }

    public init?(moduleName: String) {
        switch moduleName.lowercased() {
        case "ntfs": self = .ntfs
        case "ext2": self = .ext2
        case "ext3": self = .ext3
        case "ext4": self = .ext4
        case "bitlocker": self = .bitLocker
        case "luks": self = .luks
        default: return nil
        }
    }
}

/// Who mounted a volume, which decides what Crossmount can offer.
public enum MountOwner: String, Sendable, Codable {
    /// macOS mounted it itself (for NTFS: always read-only).
    case macOS
    /// Mounted through Crossmount's file system module.
    case crossmount
}

public enum MountState: Sendable, Equatable {
    case notMounted
    case mounted(path: String, readOnly: Bool, owner: MountOwner)

    public var isMounted: Bool { if case .mounted = self { true } else { false } }

    public var isReadOnly: Bool {
        if case let .mounted(_, readOnly, _) = self { return readOnly }
        return false
    }

    public var path: String? {
        if case let .mounted(path, _, _) = self { return path }
        return nil
    }

    public var owner: MountOwner? {
        if case let .mounted(_, _, owner) = self { return owner }
        return nil
    }
}

/// One Windows or Linux volume Crossmount shows.
public struct DiskVolume: Sendable, Identifiable, Equatable {
    /// The BSD name, such as "disk4s2". Unique while the disk is attached.
    public var id: String { bsdName }
    public var bsdName: String
    public var wholeDiskBSDName: String?
    /// The volume's name, or a description when it has none.
    public var name: String
    public var format: VolumeFormat
    public var sizeBytes: UInt64
    public var freeBytes: UInt64?
    public var state: MountState
    /// The name of the physical device ("SanDisk Extreme"), for the second line of a sign.
    public var deviceName: String?
    /// "USB", "Thunderbolt", "Disk Image" and so on.
    public var deviceProtocol: String?
    public var isInternal: Bool
    public var isEjectable: Bool
    /// Whether the device itself accepts writes (a write-protected card does not).
    public var isWritableMedia: Bool
    /// Stable key for remembered choices (see `VolumeKey`).
    public var key: String

    public init(bsdName: String, wholeDiskBSDName: String? = nil, name: String, format: VolumeFormat,
                sizeBytes: UInt64, freeBytes: UInt64? = nil, state: MountState, deviceName: String? = nil,
                deviceProtocol: String? = nil, isInternal: Bool = false, isEjectable: Bool = true,
                isWritableMedia: Bool = true, key: String)
    {
        self.bsdName = bsdName
        self.wholeDiskBSDName = wholeDiskBSDName
        self.name = name
        self.format = format
        self.sizeBytes = sizeBytes
        self.freeBytes = freeBytes
        self.state = state
        self.deviceName = deviceName
        self.deviceProtocol = deviceProtocol
        self.isInternal = isInternal
        self.isEjectable = isEjectable
        self.isWritableMedia = isWritableMedia
        self.key = key
    }

    /// The device node Crossmount mounts, "/dev/disk4s2".
    public var devicePath: String { "/dev/\(bsdName)" }
}
