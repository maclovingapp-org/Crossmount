import AppKit
import CrossmountCore
import Foundation
import Observation
import os

private let log = Logger(subsystem: "com.macloving.crossmount", category: "model")

/// A message the disks window shows at the top until the person dismisses it.
struct Notice: Identifiable, Equatable {
    enum Kind { case info, problem }
    let id = UUID()
    var kind: Kind
    var title: String
    var detail: String?
}

/// Everything the windows and the menu show, and every action they can take.
@MainActor
@Observable
final class AppModel {
    static let appGroupID = "group.com.macloving.crossmount"

    private(set) var volumes: [DiskVolume] = []
    private(set) var statuses: [String: VolumeStatus] = [:]   // by BSD name, for attached disks only
    /// Everything the module has written, including about disks that are gone.
    private var writtenStatuses: [VolumeStatus] = []
    private(set) var busy: [String: String] = [:]              // BSD name -> what is happening
    private(set) var extensionState: ExtensionState = .unknown
    private(set) var healthReports: [String: HealthReport] = [:]
    var notices: [Notice] = []
    /// The disk whose health report is open.
    var reportFor: String?
    /// Disks macOS mounted read-only that the person has not acted on yet (offer read-write).
    private(set) var offers: Set<String> = []

    let preferences: DiskPreferences
    let isFixtureMode: Bool
    private var monitor: DiskMonitor?
    private var statusWatcher: (any DispatchSourceFileSystemObject)?
    private var handledAppearances: Set<String> = []
    /// Disks Crossmount is about to mount read-write itself; macOS's own mount is held back.
    private var claimed: Set<String> = []

    init(fixtures: Bool = false) {
        isFixtureMode = fixtures
        let defaults = fixtures ? UserDefaults(suiteName: "crossmount.fixtures")! : (UserDefaults(suiteName: Self.appGroupID) ?? .standard)
        preferences = DiskPreferences(defaults: defaults)
        if fixtures {
            volumes = SampleDisks.volumes
            statuses = Dictionary(uniqueKeysWithValues: SampleDisks.statuses.map { ($0.bsdName, $0) })
            extensionState = .enabled
            offers = ["disk5s1"]
            healthReports["disk4s2"] = SampleDisks.healthReport
            defaults.removeObject(forKey: DiskPreferences.disksKey)
            preferences.remember(SampleDisks.volumes[0], choice: .readWrite, moduleKey: "ntfs-1A2B3C4D5E6F7081")
            preferences.remember(SampleDisks.volumes[3], choice: .readWrite)
            preferences.remember(SampleDisks.volumes[4], choice: .readOnly)
        }
    }

    func start() {
        guard !isFixtureMode else { return }
        MountPoints.cleanUp()
        reloadStatuses()
        watchStatuses()
        if let monitor = DiskMonitor() {
            self.monitor = monitor
            monitor.onChange = { [weak self] in self?.refresh() }
            monitor.shouldBlockSystemMount = { [weak self] bsd, description in
                self?.shouldBlockSystemMount(bsd: bsd, description: description) ?? false
            }
            monitor.start()
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
            // Everything written to Crossmount volumes reaches the disk before the Mac sleeps.
            sync()
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            _ = MainActor.assumeIsolated { Task { await self?.refreshExtensionState() } }
        }
        Task { await refreshExtensionState() }
    }

    // MARK: - State

    var moduleEnabled: Bool { extensionState == .enabled }

    func refreshExtensionState() async {
        guard !isFixtureMode else { return }
        extensionState = await FileSystemExtension.state()
    }

    private func refresh() {
        guard let monitor else { return }
        statuses = VolumeStatus.current(writtenStatuses, attachedSince: monitor.attachedSince)
        let new = monitor.volumes(statuses: statuses)
        let appeared = Set(new.map(\.bsdName)).subtracting(volumes.map(\.bsdName))
        volumes = new
        offers = offers.intersection(Set(new.map(\.bsdName)))
        for volume in new {
            if let status = statuses[volume.bsdName] { preferences.link(volume.key, moduleKey: status.key) }
        }
        for bsd in appeared { handledAppearances.remove(bsd) }
        for volume in new where !handledAppearances.contains(volume.bsdName) {
            handleAppearance(of: volume)
        }
    }

    private var statusFolder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupID)?
            .appendingPathComponent("VolumeStatus", isDirectory: true)
    }

    private func reloadStatuses() {
        guard let folder = statusFolder else { return }
        let loaded = VolumeStatus.load(from: folder)
        writtenStatuses = loaded.statuses
        statuses = VolumeStatus.current(writtenStatuses, attachedSince: monitor?.attachedSince ?? [:])
        for file in loaded.damaged {
            // Set aside, never deleted silently.
            let aside = file.deletingPathExtension().appendingPathExtension("damaged")
            try? FileManager.default.moveItem(at: file, to: aside)
            log.error("A volume status file was damaged and has been set aside.")
        }
    }

    /// The module writes status files when it mounts and unmounts; react to those events.
    private func watchStatuses() {
        guard let folder = statusFolder else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let fd = open(folder.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                self?.reloadStatuses()
                self?.refresh()
            }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        statusWatcher = source
    }

    func status(for volume: DiskVolume) -> VolumeStatus? {
        guard let status = statuses[volume.bsdName], status.bsdName == volume.bsdName else { return nil }
        return status
    }

    func signState(for volume: DiskVolume) -> DiskSignState {
        MountPlan.state(of: volume, status: status(for: volume), busy: busy[volume.bsdName])
    }

    func actions(for volume: DiskVolume) -> [ActionAvailability] {
        var actions = MountPlan.actions(for: volume, status: status(for: volume), moduleEnabled: moduleEnabled,
                                        busy: busy[volume.bsdName] != nil)
        // A check reads the device directly; while it is mounted read-write the picture can be
        // out of date, so it is offered only when read-only or not mounted.
        if let index = actions.firstIndex(where: { $0.action == .check }), actions[index].enabled,
           volume.state.isMounted, !volume.state.isReadOnly
        {
            actions[index] = ActionAvailability(action: .check, enabled: false,
                                                reason: "Mount it read-only or eject it first, so the check sees a settled disk.")
        }
        return actions
    }

    func choice(for volume: DiskVolume) -> DiskChoice { preferences.choice(for: volume.key) }

    func setChoice(_ choice: DiskChoice, for volume: DiskVolume) {
        preferences.remember(volume, choice: choice, moduleKey: status(for: volume)?.key)
    }

    // MARK: - Appearing disks

    private func handleAppearance(of volume: DiskVolume) {
        handledAppearances.insert(volume.bsdName)
        let action = MountPlan.onAppear(volume, choice: choice(for: volume),
                                        autoMountKnown: preferences.autoMountKnownReadWrite,
                                        status: status(for: volume), moduleEnabled: moduleEnabled)
        switch action {
        case .none: break
        case .offerReadWrite: offers.insert(volume.bsdName)
        case .mountReadWrite: Task { await mount(volume, readOnly: false) }
        case .mountReadOnly:
            if volume.format.line == .windows {
                Task { _ = await monitor?.systemMount(volume.bsdName) }
            } else {
                Task { await mount(volume, readOnly: true) }
            }
        }
    }

    /// Holds back macOS's own read-only NTFS mount for disks the person chose to always mount
    /// read-write, so Crossmount can mount them read-write straight away.
    private func shouldBlockSystemMount(bsd: String, description: [String: Any]) -> Bool {
        if claimed.contains(bsd) { return true }
        guard moduleEnabled, preferences.autoMountKnownReadWrite,
              let volume = DiskDescription.volume(from: description, mountReadOnly: { _ in true }, status: statuses[bsd]),
              volume.format == .ntfs, choice(for: volume) == .readWrite else { return false }
        if let status = statuses[bsd], !status.issues.intersection(.blocksWriting).isEmpty { return false }
        claimed.insert(bsd)
        return true
    }

    // MARK: - Actions

    func perform(_ action: DiskAction, on volume: DiskVolume) {
        switch action {
        case .mountReadWrite: Task { await mount(volume, readOnly: false) }
        case .mountReadOnly:
            if volume.format.line == .windows && !moduleEnabled {
                Task { await systemMount(volume) }
            } else {
                Task { await mount(volume, readOnly: true) }
            }
        case .eject: Task { await eject(volume) }
        case .check: Task { await check(volume) }
        case .showInFinder:
            if let path = volume.state.path { NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: path) }
        }
    }

    func dismissOffer(_ volume: DiskVolume) { offers.remove(volume.bsdName) }

    private func setBusy(_ volume: DiskVolume, _ text: String?) {
        busy[volume.bsdName] = text
    }

    private func report(_ title: String, _ detail: String?, kind: Notice.Kind = .problem) {
        notices.append(Notice(kind: kind, title: title, detail: detail))
    }

    /// Remounts through Crossmount's module: unmount macOS's mount if there is one, then
    /// `mount -F`. If that fails after macOS's mount was removed, macOS mounts it again so the
    /// disk is never left unavailable.
    func mount(_ volume: DiskVolume, readOnly: Bool) async {
        guard !isFixtureMode, let monitor else { return }
        guard moduleEnabled else {
            report("Turn on the file system extension first", "Crossmount needs its extension to mount \(volume.name). Open System Settings › General › Login Items & Extensions › File System Extensions.")
            return
        }
        offers.remove(volume.bsdName)
        claimed.insert(volume.bsdName)
        defer { claimed.remove(volume.bsdName) }
        let wasMountedByMacOS = volume.state.owner == .macOS
        if volume.state.isMounted {
            setBusy(volume, "Unmounting")
            if let error = await monitor.unmount(volume.bsdName) {
                setBusy(volume, nil)
                report("\(volume.name) is in use", error)
                return
            }
        }
        setBusy(volume, readOnly ? "Mounting read-only" : "Mounting read-write")
        let mountPoint: URL
        do {
            mountPoint = try MountPoints.make(for: volume.name)
        } catch {
            setBusy(volume, nil)
            report("Could not prepare a folder for \(volume.name)", error.localizedDescription)
            return
        }
        let result = await SystemTool.run(MountCommand.mountTool,
                                          MountCommand.mountArguments(device: volume.devicePath, mountPoint: mountPoint.path, readOnly: readOnly))
        setBusy(volume, nil)
        if result.status != 0 {
            MountPoints.remove(mountPoint)
            log.error("mount -F failed with status \(result.status, privacy: .public)")
            report("\(volume.name) could not be mounted", result.errorOutput.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                ?? "The file system extension refused it.")
            if wasMountedByMacOS { _ = await monitor.systemMount(volume.bsdName) }
            return
        }
        reloadStatuses()
        // Remember the choice so the same disk is treated the same next time.
        preferences.remember(volume, choice: readOnly ? .readOnly : .readWrite, moduleKey: statuses[volume.bsdName]?.key)
        refresh()
        if let status = statuses[volume.bsdName], !readOnly, status.readOnly {
            let advice = SafetyAdvice.advice(for: status.issues, format: volume.format).first
            report("\(volume.name) opened read-only for safety", advice?.title, kind: .info)
        }
    }

    func systemMount(_ volume: DiskVolume) async {
        guard let monitor else { return }
        setBusy(volume, "Mounting read-only")
        let error = await monitor.systemMount(volume.bsdName)
        setBusy(volume, nil)
        if let error { report("\(volume.name) could not be mounted", error) }
    }

    /// Unmounts (the module writes everything back first) and ejects the whole disk.
    func eject(_ volume: DiskVolume) async {
        guard !isFixtureMode, let monitor else { return }
        let mountPoint = volume.state.path.map(URL.init(fileURLWithPath:))
        setBusy(volume, volume.state.isMounted && !volume.state.isReadOnly ? "Writing remaining changes" : "Ejecting")
        let error = await monitor.eject(wholeDisk: volume.wholeDiskBSDName ?? volume.bsdName)
        setBusy(volume, nil)
        if let error {
            report("\(volume.name) was not ejected", error)
            return
        }
        if let mountPoint, mountPoint.path.hasPrefix(MountPoints.root.path) { MountPoints.remove(mountPoint) }
        offers.remove(volume.bsdName)
        report("\(volume.name) can be unplugged", "Every change was written to the disk.", kind: .info)
    }

    func check(_ volume: DiskVolume) async {
        guard !isFixtureMode else { reportFor = volume.bsdName; return }
        setBusy(volume, "Checking")
        let result = await SystemTool.run(MountCommand.checkTool, MountCommand.checkArguments(device: volume.bsdName, quick: false))
        setBusy(volume, nil)
        var report = HealthReport.parse(result.output + "\n" + result.errorOutput)
        if !report.hasSummary && report.findings.isEmpty {
            report.findings = [HealthReport.Finding(severity: .problem, code: "check.unavailable",
                                                    message: result.errorOutput.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                                                        ?? "The check could not run.")]
        }
        healthReports[volume.bsdName] = report
        reportFor = volume.bsdName
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

#if DEBUG
extension AppModel {
    /// Fixture-mode only: shape the sample state for snapshots.
    func debugConfigure(volumes: [DiskVolume]? = nil, extensionState: ExtensionState? = nil, reportFor: String? = nil,
                        notices: [Notice]? = nil)
    {
        precondition(isFixtureMode)
        if let volumes { self.volumes = volumes }
        if let extensionState { self.extensionState = extensionState }
        self.reportFor = reportFor
        if let notices { self.notices = notices }
    }
}
#endif
