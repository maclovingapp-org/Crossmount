import Foundation

/// What the person chose for one disk.
public enum DiskChoice: String, Sendable, Codable, CaseIterable {
    /// Ask each time (the default): macOS's own read-only mount for NTFS, nothing for Linux.
    case ask
    /// Mount read-write whenever it is plugged in and safe to write.
    case readWrite
    /// Always read-only.
    case readOnly
}

public struct RememberedDisk: Sendable, Codable, Equatable {
    public var choice: DiskChoice
    /// The last name seen, for the Settings list.
    public var name: String
    public var format: VolumeFormat
    /// The module's key for this volume once it has mounted it ("ntfs-…", "ext-…").
    public var moduleKey: String?
    public var lastSeen: Date

    public init(choice: DiskChoice, name: String, format: VolumeFormat, moduleKey: String? = nil, lastSeen: Date = Date()) {
        self.choice = choice
        self.name = name
        self.format = format
        self.moduleKey = moduleKey
        self.lastSeen = lastSeen
    }
}

/// Where preferences live. The app passes the App Group defaults, so the file system module
/// can read `autoReadWriteVolumes` for mounts macOS starts on its own; tests pass a fresh suite.
public final class DiskPreferences: @unchecked Sendable {
    public static let disksKey = "rememberedDisks.v1"
    public static let autoReadWriteKey = "autoReadWriteKnownDisks"
    /// Read by the file system module (see its Support.swift).
    public static let moduleAutoReadWriteKey = "autoReadWriteVolumes"

    private let defaults: UserDefaults
    private let lock = NSLock()

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// Mount disks the person chose read-write without asking, as soon as they appear.
    public var autoMountKnownReadWrite: Bool {
        get { defaults.bool(forKey: Self.autoReadWriteKey) }
        set {
            defaults.set(newValue, forKey: Self.autoReadWriteKey)
            publishModuleList()
        }
    }

    public var all: [String: RememberedDisk] {
        lock.withLock {
            guard let data = defaults.data(forKey: Self.disksKey) else { return [:] }
            return (try? JSONDecoder().decode([String: RememberedDisk].self, from: data)) ?? [:]
        }
    }

    public func remembered(_ key: String) -> RememberedDisk? { all[key] }

    public func choice(for key: String) -> DiskChoice { all[key]?.choice ?? .ask }

    public func remember(_ volume: DiskVolume, choice: DiskChoice, moduleKey: String? = nil) {
        var disks = all
        var record = disks[volume.key] ?? RememberedDisk(choice: choice, name: volume.name, format: volume.format)
        record.choice = choice
        record.name = volume.name
        record.format = volume.format
        record.lastSeen = Date()
        if let moduleKey { record.moduleKey = moduleKey }
        disks[volume.key] = record
        save(disks)
    }

    /// Links a volume to the module's key once the module has reported it.
    public func link(_ key: String, moduleKey: String) {
        var disks = all
        guard var record = disks[key], record.moduleKey != moduleKey else { return }
        record.moduleKey = moduleKey
        disks[key] = record
        save(disks)
    }

    public func forget(_ key: String) {
        var disks = all
        disks.removeValue(forKey: key)
        save(disks)
    }

    private func save(_ disks: [String: RememberedDisk]) {
        lock.withLock {
            if let data = try? JSONEncoder().encode(disks) { defaults.set(data, forKey: Self.disksKey) }
        }
        publishModuleList()
    }

    /// The module mounts a volume read-write on its own only if its key is in this list.
    private func publishModuleList() {
        let keys: [String] = autoMountKnownReadWrite
            ? all.values.filter { $0.choice == .readWrite }.compactMap(\.moduleKey).sorted()
            : []
        defaults.set(keys, forKey: Self.moduleAutoReadWriteKey)
    }
}
