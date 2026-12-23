import Foundation

/// The actions a disk sign offers, and why an action is unavailable when it is.
public enum DiskAction: String, Sendable, CaseIterable {
    case mountReadWrite
    case mountReadOnly
    case eject
    case check
    case showInFinder

    public var title: String {
        switch self {
        case .mountReadWrite: "Mount Read-Write"
        case .mountReadOnly: "Mount Read-Only"
        case .eject: "Eject"
        case .check: "Check Health"
        case .showInFinder: "Show in Finder"
        }
    }
}

public struct ActionAvailability: Sendable, Equatable {
    public let action: DiskAction
    public let enabled: Bool
    /// Why it is disabled, in one short sentence.
    public let reason: String?

    public init(action: DiskAction, enabled: Bool, reason: String?) {
        self.action = action
        self.enabled = enabled
        self.reason = reason
    }
}

/// The headline state of a disk, as the sign prints it.
public enum DiskSignState: Sendable, Equatable {
    case readWrite
    case readOnlyByMacOS
    case readOnlyByChoice
    case readOnlyForSafety(SafetyIssues)
    case notMounted
    case encrypted
    case working(String)

    public var title: String {
        switch self {
        case .readWrite: "Read-write"
        case .readOnlyByMacOS: "Read-only (macOS)"
        case .readOnlyByChoice: "Read-only"
        case .readOnlyForSafety: "Read-only for safety"
        case .notMounted: "Not mounted"
        case .encrypted: "Encrypted"
        case let .working(text): text
        }
    }
}

public enum MountPlan {
    /// Decides the sign's state from the volume and the module's latest status for it.
    public static func state(of volume: DiskVolume, status: VolumeStatus?, busy: String? = nil) -> DiskSignState {
        if let busy { return .working(busy) }
        if volume.format.isEncrypted { return .encrypted }
        switch volume.state {
        case .notMounted:
            return .notMounted
        case let .mounted(_, readOnly, owner):
            guard readOnly else { return .readWrite }
            if owner == .macOS { return .readOnlyByMacOS }
            if let status, status.bsdName == volume.bsdName {
                let blocking = status.issues.intersection(.blocksWriting)
                if !blocking.isEmpty { return .readOnlyForSafety(blocking) }
            }
            return .readOnlyByChoice
        }
    }

    /// What each action does for this volume right now.
    public static func actions(for volume: DiskVolume, status: VolumeStatus?, moduleEnabled: Bool,
                               busy: Bool) -> [ActionAvailability]
    {
        let blocking = (status?.bsdName == volume.bsdName ? status?.issues : nil)?.intersection(.blocksWriting) ?? []
        func make(_ action: DiskAction, _ reason: String?) -> ActionAvailability {
            ActionAvailability(action: action, enabled: reason == nil, reason: reason)
        }
        let busyReason = busy ? "Wait for the current step to finish." : nil
        let moduleReason = moduleEnabled ? nil : "Turn on the Crossmount file system extension in System Settings first."

        var result: [ActionAvailability] = []
        // Read-write
        if volume.format.isEncrypted {
            result.append(make(.mountReadWrite, "Encrypted disks are not supported in Crossmount 1.0."))
        } else if !volume.isWritableMedia {
            result.append(make(.mountReadWrite, "The disk itself is write-protected."))
        } else if !blocking.isEmpty {
            result.append(make(.mountReadWrite, "Not safe to write until it is fixed on the computer it came from."))
        } else if volume.state.isMounted && !volume.state.isReadOnly {
            result.append(make(.mountReadWrite, "Already mounted read-write."))
        } else {
            result.append(make(.mountReadWrite, busyReason ?? moduleReason))
        }
        // Read-only
        if volume.format.isEncrypted {
            result.append(make(.mountReadOnly, "Encrypted disks are not supported in Crossmount 1.0."))
        } else if volume.state.isMounted && volume.state.isReadOnly {
            result.append(make(.mountReadOnly, "Already mounted read-only."))
        } else if volume.format.line == .windows && !volume.state.isMounted {
            // macOS can mount NTFS read-only itself, without the extension.
            result.append(make(.mountReadOnly, busyReason))
        } else {
            result.append(make(.mountReadOnly, busyReason ?? moduleReason))
        }
        result.append(make(.eject, busyReason ?? (volume.isEjectable || volume.state.isMounted ? nil : "This disk can't be ejected.")))
        result.append(make(.check, volume.format.isEncrypted ? "Encrypted disks can't be checked." : (busyReason ?? moduleReason)))
        result.append(make(.showInFinder, volume.state.isMounted ? nil : "Mount the disk first."))
        return result
    }

    /// What to do when a known disk appears, given the person's choices.
    public enum AutoAction: Sendable, Equatable {
        case none
        case mountReadWrite
        case mountReadOnly
        /// macOS mounted it read-only; tell the person read-write is one click away.
        case offerReadWrite
    }

    public static func onAppear(_ volume: DiskVolume, choice: DiskChoice, autoMountKnown: Bool,
                                status: VolumeStatus?, moduleEnabled: Bool) -> AutoAction
    {
        guard !volume.format.isEncrypted, !volume.isInternal else { return .none }
        let blocked = !((status?.bsdName == volume.bsdName ? status?.issues : nil)?.intersection(.blocksWriting) ?? []).isEmpty
        switch choice {
        case .readWrite where autoMountKnown && moduleEnabled && !blocked:
            if volume.state.isMounted && !volume.state.isReadOnly { return .none }
            return .mountReadWrite
        case .readOnly:
            if volume.state.isMounted { return .none }
            return moduleEnabled || volume.format.line == .windows ? .mountReadOnly : .none
        default:
            if volume.format.line == .windows, volume.state.owner == .macOS, volume.state.isReadOnly {
                return .offerReadWrite
            }
            return .none
        }
    }
}
