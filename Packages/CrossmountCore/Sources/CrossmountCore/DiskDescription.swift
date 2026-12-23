import Foundation

/// Turns a Disk Arbitration description (the dictionary from `DADiskCopyDescription`, with
/// its `DA…` string keys) into a `DiskVolume`, or nil when it is not a Windows or Linux volume.
///
/// Kept free of DiskArbitration types so it can be tested with recorded descriptions.
public enum DiskDescription {
    // Partition type GUIDs and MBR content hints.
    static let microsoftBasicData = "EBD0A0A2-B9E5-4433-87C0-68B6B72699C7"
    static let linuxFilesystem = "0FC63DAF-8483-4772-8E79-3D69D8477DE4"
    static let linuxLUKS = "CA7D7CCB-63ED-4C53-861C-1742536059CC"

    /// - Parameters:
    ///   - description: the DA description.
    ///   - mountReadOnly: whether the volume at a mount path is mounted read-only (from statfs).
    ///   - status: what the Crossmount module last said about this device, if anything.
    public static func volume(from description: [String: Any], mountReadOnly: (String) -> Bool,
                              status: VolumeStatus?) -> DiskVolume?
    {
        guard let bsd = description["DAMediaBSDName"] as? String else { return nil }
        let leaf = description["DAMediaLeaf"] as? Bool ?? true
        let whole = description["DAMediaWhole"] as? Bool ?? false
        guard leaf else { return nil }
        let kind = (description["DAVolumeKind"] as? String)?.lowercased()
        let content = (description["DAMediaContent"] as? String) ?? ""

        let format: VolumeFormat
        if let status, status.bsdName == bsd, let known = VolumeFormat(moduleName: status.format) {
            format = known
        } else if kind == "ntfs" {
            format = .ntfs
        } else if let kind, let ext = VolumeFormat(moduleName: kind), ext.line == .linux {
            format = ext
        } else if content == "Linux" || content.uppercased() == linuxFilesystem {
            format = .linux
        } else if content.uppercased() == linuxLUKS {
            format = .luks
        } else if content == "Windows_NTFS" && kind == nil {
            // MBR type 0x07 that macOS could not read: NTFS that needs attention, or BitLocker.
            format = .ntfs
        } else {
            return nil
        }
        // A whole disk with a partition map is not a volume; a partitionless one can be.
        if whole && kind == nil && format == .linux && !content.isEmpty && content != "Linux" { return nil }

        let size = (description["DAMediaSize"] as? NSNumber)?.uint64Value ?? 0
        let name = (description["DAVolumeName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? defaultName(format: format, size: size)

        var state = MountState.notMounted
        if let url = description["DAVolumePath"] as? URL {
            let path = url.path
            let owner: MountOwner = (status?.mounted == true && status?.bsdName == bsd) ? .crossmount : .macOS
            state = .mounted(path: path, readOnly: mountReadOnly(path), owner: owner)
        }

        let deviceName = [description["DADeviceVendor"] as? String, description["DADeviceModel"] as? String]
            .compactMap { $0?.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        return DiskVolume(
            bsdName: bsd,
            wholeDiskBSDName: wholeDisk(of: bsd),
            name: name,
            format: format,
            sizeBytes: size,
            state: state,
            deviceName: deviceName.isEmpty ? (description["DAMediaName"] as? String) : deviceName,
            deviceProtocol: description["DADeviceProtocol"] as? String,
            isInternal: description["DADeviceInternal"] as? Bool ?? false,
            isEjectable: description["DAMediaEjectable"] as? Bool ?? true,
            isWritableMedia: description["DAMediaWritable"] as? Bool ?? true,
            key: VolumeKey.make(description: description, bsdName: bsd, size: size)
        )
    }

    static func defaultName(format: VolumeFormat, size: UInt64) -> String {
        let sizeText = ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
        switch format.line {
        case .windows: return "\(sizeText) Windows Disk"
        case .linux: return "\(sizeText) Linux Disk"
        }
    }

    /// "disk4s2" → "disk4"; "disk4" → "disk4".
    public static func wholeDisk(of bsd: String) -> String {
        guard bsd.hasPrefix("disk") else { return bsd }
        let rest = bsd.dropFirst(4)
        let digits = rest.prefix { $0.isNumber }
        return "disk" + digits
    }
}

/// A key that stays the same for a volume across plug-ins and Macs, for remembered choices.
public enum VolumeKey {
    /// Prefers the partition's own UUID (GPT), then the volume UUID macOS read, then a
    /// fingerprint of the device and partition size (MBR disks without either).
    public static func make(description: [String: Any], bsdName: String, size: UInt64) -> String {
        if let media = uuidString(description["DAMediaUUID"]) { return "part-\(media)" }
        if let volume = uuidString(description["DAVolumeUUID"]) { return "vol-\(volume)" }
        let model = (description["DADeviceModel"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        let path = description["DAMediaPath"] as? String ?? ""
        let partition = bsdName.range(of: "s", options: .backwards).map { String(bsdName[$0.upperBound...]) } ?? "0"
        return "dev-\(model)-\(size)-\(partition)-\(stableHash(path))"
    }

    static func uuidString(_ value: Any?) -> String? {
        guard let value else { return nil }
        if let uuid = value as? UUID { return uuid.uuidString }
        if let text = value as? String, UUID(uuidString: text) != nil { return text.uppercased() }
        // CFUUID arrives as an opaque CF object; its description is the UUID text.
        let text = String(describing: value)
        if let range = text.range(of: #"[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}"#, options: .regularExpression) {
            return text[range].uppercased()
        }
        return nil
    }

    /// FNV-1a, so the key does not change between launches (Swift's hashValue does).
    static func stableHash(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return hash
    }
}
