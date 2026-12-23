import Foundation
import Testing
@testable import CrossmountCore

// Descriptions recorded from Disk Arbitration (DADiskCopyDescription) for an NTFS USB disk
// mounted by macOS, an unmounted ext4 partition and an APFS volume. See Fixtures/.
private func fixture(_ name: String) throws -> [String: Any] {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "plist", subdirectory: "Fixtures"))
    let data = try Data(contentsOf: url)
    var object = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    // DAVolumePath is a URL in the live description; plists store it as a string.
    if let path = object["DAVolumePath"] as? String { object["DAVolumePath"] = URL(fileURLWithPath: path) }
    return object
}

@Suite("Disk descriptions")
struct DiskDescriptionTests {
    @Test func ntfsMountedByMacOSIsReadOnlyWindowsVolume() throws {
        let volume = try #require(DiskDescription.volume(from: try fixture("ntfs-macos-mounted"), mountReadOnly: { _ in true }, status: nil))
        #expect(volume.format == .ntfs)
        #expect(volume.format.line == .windows)
        #expect(volume.bsdName == "disk4s2")
        #expect(volume.wholeDiskBSDName == "disk4")
        #expect(volume.name == "GAMES")
        #expect(volume.state == .mounted(path: "/Volumes/GAMES", readOnly: true, owner: .macOS))
        #expect(volume.deviceName == "Samsung PSSD T7")
        #expect(volume.key == "part-3C1E7A1B-7F0E-4E4B-9C83-0A5D2F7B1E64")
    }

    @Test func ext4PartitionIsLinuxVolumeNotMounted() throws {
        let volume = try #require(DiskDescription.volume(from: try fixture("ext4-unmounted"), mountReadOnly: { _ in false }, status: nil))
        #expect(volume.format == .linux)
        #expect(volume.state == .notMounted)
        #expect(volume.name == "63.86 GB Linux Disk")
    }

    @Test func moduleStatusNamesTheExactFormatAndOwner() throws {
        var description = try fixture("ext4-unmounted")
        description["DAVolumePath"] = URL(fileURLWithPath: "/Users/x/Mounts/rootfs")
        let status = VolumeStatus(key: "ext-AAA", bsdName: "disk6s2", format: "ext4", issues: [], canMount: true,
                                  canWrite: true, mounted: true, readOnly: false)
        let volume = try #require(DiskDescription.volume(from: description, mountReadOnly: { _ in false }, status: status))
        #expect(volume.format == .ext4)
        #expect(volume.state.owner == .crossmount)
    }

    @Test func apfsIsIgnored() throws {
        #expect(DiskDescription.volume(from: try fixture("apfs"), mountReadOnly: { _ in false }, status: nil) == nil)
    }

    @Test func wholeDiskName() {
        #expect(DiskDescription.wholeDisk(of: "disk12s3") == "disk12")
        #expect(DiskDescription.wholeDisk(of: "disk4") == "disk4")
    }

    @Test func keyWithoutUUIDsIsStableAcrossLaunches() {
        let description: [String: Any] = ["DADeviceModel": "Flash Disk", "DAMediaPath": "IODeviceTree:/usb@1/disk"]
        let a = VolumeKey.make(description: description, bsdName: "disk5s1", size: 1000)
        let b = VolumeKey.make(description: description, bsdName: "disk5s1", size: 1000)
        #expect(a == b)
        #expect(a.hasPrefix("dev-Flash Disk-1000-1-"))
    }
}

@Suite("Module status")
struct VolumeStatusTests {
    @Test func decodesWhatTheModuleWrites() throws {
        // Exactly the shape Support.swift in the module writes (JSONSerialization, sorted keys).
        let json = #"{"bsdName":"disk4s2","canMount":true,"canWrite":false,"detail":"Windows is hibernated.","error":0,"format":"NTFS","issues":1,"key":"ntfs-0011223344556677","mounted":true,"readOnly":true,"updated":1794000000.5,"version":1}"#
        let status = try JSONDecoder().decode(VolumeStatus.self, from: Data(json.utf8))
        #expect(status.issues == [.hibernated])
        #expect(status.readOnly)
        #expect(status.key == "ntfs-0011223344556677")
    }

    @Test func refusesANewerVersion() {
        let json = #"{"bsdName":"disk4s2","canMount":true,"canWrite":true,"format":"NTFS","issues":0,"key":"k","mounted":true,"readOnly":false,"updated":1,"version":2}"#
        #expect(throws: (any Error).self) { try JSONDecoder().decode(VolumeStatus.self, from: Data(json.utf8)) }
    }

    @Test func loadSetsDamagedFilesAside() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let good = VolumeStatus(key: "ext-1", bsdName: "disk3s1", format: "ext4", issues: [.journalReplay],
                                canMount: true, canWrite: false, mounted: true, readOnly: true)
        try JSONEncoder().encode(good).write(to: folder.appendingPathComponent("ext-1.json"))
        try Data("{not json".utf8).write(to: folder.appendingPathComponent("broken.json"))
        let loaded = VolumeStatus.load(from: folder)
        #expect(loaded.statuses.map(\.key) == ["ext-1"])
        #expect(loaded.damaged.map(\.lastPathComponent) == ["broken.json"])
    }
}

@Suite("Safety advice")
struct SafetyAdviceTests {
    @Test func hibernatedWindowsExplainsShutDown() {
        let advice = SafetyAdvice.advice(for: [.hibernated], format: .ntfs)
        #expect(advice.map(\.code) == ["ntfs.hibernated"])
        #expect(advice[0].steps.contains { $0.contains("Shut down") })
    }

    @Test func uncleanLogIsFoldedIntoFastStartup() {
        let advice = SafetyAdvice.advice(for: [.fastStartup, .uncleanLog], format: .ntfs)
        #expect(advice.map(\.code) == ["ntfs.fast-startup"])
    }

    @Test func dirtyAdviceDependsOnTheFormat() {
        #expect(SafetyAdvice.advice(for: [.dirty], format: .ntfs).first?.code == "ntfs.dirty")
        #expect(SafetyAdvice.advice(for: [.dirty], format: .ext4).first?.code == "ext.dirty")
    }

    @Test func needsCheckDoesNotBlockWriting() {
        let advice = SafetyAdvice.advice(for: [.needsCheck], format: .ext4)
        #expect(advice.first?.blocksWriting == false)
        #expect(!SafetyIssues.blocksWriting.contains(.needsCheck))
    }

    @Test func interfaceTextHasNoEmDashes() {
        let all = SafetyAdvice.advice(for: SafetyIssues(rawValue: 0x7FF), format: .ntfs)
            + SafetyAdvice.advice(for: SafetyIssues(rawValue: 0x7FF), format: .luks)
        for advice in all {
            for text in [advice.title, advice.explanation] + advice.steps {
                #expect(!text.contains("\u{2014}"), "\(advice.code)")
            }
        }
        #expect(KnownLimits.lines.allSatisfy { !$0.contains("\u{2014}") })
    }
}

@Suite("Mount plan")
struct MountPlanTests {
    let ntfsByMacOS = DiskVolume(bsdName: "disk4s2", name: "GAMES", format: .ntfs, sizeBytes: 1,
                                 state: .mounted(path: "/Volumes/GAMES", readOnly: true, owner: .macOS), key: "k1")

    @Test func macOSReadOnlyNTFSOffersReadWrite() {
        #expect(MountPlan.state(of: ntfsByMacOS, status: nil) == .readOnlyByMacOS)
        let actions = MountPlan.actions(for: ntfsByMacOS, status: nil, moduleEnabled: true, busy: false)
        #expect(actions.first { $0.action == .mountReadWrite }?.enabled == true)
        #expect(MountPlan.onAppear(ntfsByMacOS, choice: .ask, autoMountKnown: false, status: nil, moduleEnabled: true) == .offerReadWrite)
    }

    @Test func readWriteNeedsTheExtension() {
        let actions = MountPlan.actions(for: ntfsByMacOS, status: nil, moduleEnabled: false, busy: false)
        let rw = actions.first { $0.action == .mountReadWrite }
        #expect(rw?.enabled == false)
        #expect(rw?.reason?.contains("System Settings") == true)
    }

    @Test func hibernatedVolumeStaysReadOnlyWithReason() {
        let volume = DiskVolume(bsdName: "disk6s1", name: "C", format: .ntfs, sizeBytes: 1,
                                state: .mounted(path: "/x", readOnly: true, owner: .crossmount), key: "k")
        let status = VolumeStatus(key: "ntfs-1", bsdName: "disk6s1", format: "NTFS", issues: [.hibernated],
                                  canMount: true, canWrite: false, mounted: true, readOnly: true)
        #expect(MountPlan.state(of: volume, status: status) == .readOnlyForSafety([.hibernated]))
        let rw = MountPlan.actions(for: volume, status: status, moduleEnabled: true, busy: false).first { $0.action == .mountReadWrite }
        #expect(rw?.enabled == false)
        #expect(MountPlan.onAppear(volume, choice: .readWrite, autoMountKnown: true, status: status, moduleEnabled: true) == .none)
    }

    @Test func knownDiskMountsReadWriteOnlyWhenAutoIsOn() {
        let volume = DiskVolume(bsdName: "disk7s1", name: "srv", format: .ext4, sizeBytes: 1, state: .notMounted, key: "k")
        #expect(MountPlan.onAppear(volume, choice: .readWrite, autoMountKnown: true, status: nil, moduleEnabled: true) == .mountReadWrite)
        #expect(MountPlan.onAppear(volume, choice: .readWrite, autoMountKnown: false, status: nil, moduleEnabled: true) == .none)
        #expect(MountPlan.onAppear(volume, choice: .readWrite, autoMountKnown: true, status: nil, moduleEnabled: false) == .none)
    }

    @Test func encryptedDisksOfferNothingButEject() {
        let volume = DiskVolume(bsdName: "disk9s1", name: "W", format: .bitLocker, sizeBytes: 1, state: .notMounted, key: "k")
        #expect(MountPlan.state(of: volume, status: nil) == .encrypted)
        let actions = MountPlan.actions(for: volume, status: nil, moduleEnabled: true, busy: false)
        #expect(actions.filter(\.enabled).map(\.action) == [.eject])
        #expect(actions.allSatisfy { $0.enabled || $0.reason != nil })
    }

    @Test func busyDisablesEverythingWithAReason() {
        let actions = MountPlan.actions(for: ntfsByMacOS, status: nil, moduleEnabled: true, busy: true)
        #expect(actions.first { $0.action == .eject }?.reason == "Wait for the current step to finish.")
    }
}

@Suite("Preferences")
struct PreferencesTests {
    @Test func rememberedChoicesPublishModuleKeysOnlyWhenAutoIsOn() throws {
        let suite = "crossmount.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefs = DiskPreferences(defaults: defaults)
        let volume = DiskVolume(bsdName: "disk4s1", name: "A", format: .ntfs, sizeBytes: 1, state: .notMounted, key: "part-1")
        prefs.remember(volume, choice: .readWrite, moduleKey: "ntfs-AAAA")
        #expect(prefs.choice(for: "part-1") == .readWrite)
        #expect(defaults.stringArray(forKey: DiskPreferences.moduleAutoReadWriteKey) == [])
        prefs.autoMountKnownReadWrite = true
        #expect(defaults.stringArray(forKey: DiskPreferences.moduleAutoReadWriteKey) == ["ntfs-AAAA"])
        prefs.remember(volume, choice: .readOnly)
        #expect(defaults.stringArray(forKey: DiskPreferences.moduleAutoReadWriteKey) == [])
        prefs.forget("part-1")
        #expect(prefs.choice(for: "part-1") == .ask)
    }
}

@Suite("Health report")
struct HealthReportTests {
    @Test func parsesFindingsAndSummary() {
        let output = """
        fsck_fskit: checking disk4s2
        crossmount: warning ntfs.free-count The free space record is out of date.
        crossmount: info ntfs.boot-sector The boot sector and its backup match.
        crossmount: summary directories=12 files=340 symlinks=2 bytes=1048576 problems=0 warnings=1 complete=1
        """
        let report = HealthReport.parse(output)
        #expect(report.files == 340)
        #expect(report.directories == 12)
        #expect(report.verdict == .warnings)
        #expect(report.findings.first?.code == "ntfs.free-count")
        #expect(report.headline == "1 thing to look at")
    }

    @Test func missingSummaryIsIncomplete() {
        #expect(HealthReport.parse("crossmount: info x y").verdict == .incomplete)
        #expect(HealthReport.parse("").headline == "The check did not finish")
    }

    @Test func problemsWin() {
        let report = HealthReport.parse("""
        crossmount: problem tree.unreadable 3 entries could not be read.
        crossmount: summary directories=1 files=1 symlinks=0 bytes=0 problems=1 warnings=0 complete=1
        """)
        #expect(report.verdict == .problems)
    }
}

@Suite("Mount command")
struct MountCommandTests {
    @Test func argumentsUseTheModule() {
        #expect(MountCommand.mountArguments(device: "/dev/disk4s2", mountPoint: "/m/A", readOnly: false)
            == ["-F", "-t", "crossmount", "-o", "rw", "/dev/disk4s2", "/m/A"])
        #expect(MountCommand.checkArguments(device: "disk4s2", quick: true) == ["-t", "crossmount", "-q", "disk4s2"])
    }

    @Test func mountPointNamesAreSafeAndUnique() {
        #expect(MountCommand.mountPointName(for: "a/b:c", taken: []) == "a-b-c")
        #expect(MountCommand.mountPointName(for: "..hidden", taken: []) == "hidden")
        #expect(MountCommand.mountPointName(for: "", taken: []) == "Untitled")
        #expect(MountCommand.mountPointName(for: "Disk", taken: ["Disk", "Disk 2"]) == "Disk 3")
        #expect(MountCommand.mountPointName(for: String(repeating: "x", count: 100), taken: []).count == 64)
    }
}
