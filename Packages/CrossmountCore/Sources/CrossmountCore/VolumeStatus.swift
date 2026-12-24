import Foundation

/// What the Crossmount file system module last decided about a volume. The module writes one
/// JSON file per volume to the App Group container (`VolumeStatus/<key>.json`); see the
/// module's `Support.swift` for the writer. Version 1 fields:
/// `version, key, bsdName, format, issues, canMount, canWrite, mounted, readOnly, error, detail, updated`.
public struct VolumeStatus: Sendable, Equatable, Codable {
    public var version: Int
    /// The module's key: "ntfs-<serial>" or "ext-<uuid>".
    public var key: String
    public var bsdName: String
    public var format: String
    public var issues: SafetyIssues
    public var canMount: Bool
    public var canWrite: Bool
    public var mounted: Bool
    public var readOnly: Bool
    public var error: Int
    public var detail: String
    public var updated: Date

    public init(version: Int = 1, key: String, bsdName: String, format: String, issues: SafetyIssues,
                canMount: Bool, canWrite: Bool, mounted: Bool, readOnly: Bool, error: Int = 0, detail: String = "",
                updated: Date = Date())
    {
        self.version = version
        self.key = key
        self.bsdName = bsdName
        self.format = format
        self.issues = issues
        self.canMount = canMount
        self.canWrite = canWrite
        self.mounted = mounted
        self.readOnly = readOnly
        self.error = error
        self.detail = detail
        self.updated = updated
    }

    enum CodingKeys: String, CodingKey {
        case version, key, bsdName, format, issues, canMount, canWrite, mounted, readOnly, error, detail, updated
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(Int.self, forKey: .version)
        guard version == 1 else {
            // A newer module wrote this; refuse rather than misread it.
            throw DecodingError.dataCorruptedError(forKey: .version, in: c, debugDescription: "Unknown version \(version)")
        }
        key = try c.decode(String.self, forKey: .key)
        bsdName = try c.decode(String.self, forKey: .bsdName)
        format = try c.decode(String.self, forKey: .format)
        issues = SafetyIssues(rawValue: try c.decode(UInt32.self, forKey: .issues))
        canMount = try c.decode(Bool.self, forKey: .canMount)
        canWrite = try c.decode(Bool.self, forKey: .canWrite)
        mounted = try c.decode(Bool.self, forKey: .mounted)
        readOnly = try c.decode(Bool.self, forKey: .readOnly)
        error = try c.decodeIfPresent(Int.self, forKey: .error) ?? 0
        detail = try c.decodeIfPresent(String.self, forKey: .detail) ?? ""
        updated = Date(timeIntervalSince1970: try c.decode(Double.self, forKey: .updated))
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(version, forKey: .version)
        try c.encode(key, forKey: .key)
        try c.encode(bsdName, forKey: .bsdName)
        try c.encode(format, forKey: .format)
        try c.encode(issues.rawValue, forKey: .issues)
        try c.encode(canMount, forKey: .canMount)
        try c.encode(canWrite, forKey: .canWrite)
        try c.encode(mounted, forKey: .mounted)
        try c.encode(readOnly, forKey: .readOnly)
        try c.encode(error, forKey: .error)
        try c.encode(detail, forKey: .detail)
        try c.encode(updated.timeIntervalSince1970, forKey: .updated)
    }

    /// Reads every status file in a folder. Damaged files are returned separately so the caller
    /// can set them aside and say so; they are never deleted silently.
    public static func load(from folder: URL) -> (statuses: [VolumeStatus], damaged: [URL]) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var statuses: [VolumeStatus] = []
        var damaged: [URL] = []
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file) else { continue }
            if let status = try? JSONDecoder().decode(VolumeStatus.self, from: data) {
                statuses.append(status)
            } else {
                damaged.append(file)
            }
        }
        return (statuses, damaged)
    }
}

extension VolumeStatus {
    /// The newest status of each attached device, by BSD name, leaving out what was written about an earlier disk.
    /// macOS hands names like "disk4s1" to one disk after another, and status files outlive the disk: without
    /// this, a disk would inherit the previous one's format, warnings and remembered read-write choice.
    /// - Parameter attachedSince: when each attached device appeared.
    public static func current(_ statuses: [VolumeStatus], attachedSince: [String: Date]) -> [String: VolumeStatus] {
        var result: [String: VolumeStatus] = [:]
        for status in statuses {
            guard let since = attachedSince[status.bsdName], status.updated >= since,
                  (result[status.bsdName]?.updated ?? .distantPast) < status.updated else { continue }
            result[status.bsdName] = status
        }
        return result
    }
}

/// The module's reasons a volume is not safe to write. Bit values match `CMFS_ISSUE_*` in the
/// module's `cmfs.h`.
public struct SafetyIssues: OptionSet, Sendable, Hashable, Codable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static let hibernated = SafetyIssues(rawValue: 1 << 0)
    public static let fastStartup = SafetyIssues(rawValue: 1 << 1)
    public static let uncleanLog = SafetyIssues(rawValue: 1 << 2)
    public static let dirty = SafetyIssues(rawValue: 1 << 3)
    public static let journalReplay = SafetyIssues(rawValue: 1 << 4)
    public static let errors = SafetyIssues(rawValue: 1 << 5)
    public static let readOnlyFeatures = SafetyIssues(rawValue: 1 << 6)
    public static let unsupported = SafetyIssues(rawValue: 1 << 7)
    public static let encrypted = SafetyIssues(rawValue: 1 << 8)
    public static let deviceReadOnly = SafetyIssues(rawValue: 1 << 9)
    public static let needsCheck = SafetyIssues(rawValue: 1 << 10)

    /// Issues that keep a volume read-only. `needsCheck` is advice only.
    public static let blocksWriting: SafetyIssues = [
        .hibernated, .fastStartup, .uncleanLog, .dirty, .journalReplay, .errors, .readOnlyFeatures,
        .unsupported, .encrypted, .deviceReadOnly,
    ]
}
