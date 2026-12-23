import Foundation

/// Sample disks for the Debug-only fixture mode (screenshots, interface tests). Never shown in
/// normal use; the app only reaches them behind a DEBUG launch argument.
public enum SampleDisks {
    public static let volumes: [DiskVolume] = [
        DiskVolume(bsdName: "disk4s2", wholeDiskBSDName: "disk4", name: "Games Backup", format: .ntfs,
                   sizeBytes: 2_000_398_934_016, freeBytes: 612_884_000_000,
                   state: .mounted(path: "/Volumes/Games Backup", readOnly: false, owner: .crossmount),
                   deviceName: "Samsung T7", deviceProtocol: "USB", key: "sample-1"),
        DiskVolume(bsdName: "disk5s1", wholeDiskBSDName: "disk5", name: "WINDOWS", format: .ntfs,
                   sizeBytes: 512_110_190_592, freeBytes: 201_450_000_000,
                   state: .mounted(path: "/Volumes/WINDOWS", readOnly: true, owner: .macOS),
                   deviceName: "WD Elements", deviceProtocol: "USB", key: "sample-2"),
        DiskVolume(bsdName: "disk6s1", wholeDiskBSDName: "disk6", name: "Laptop C", format: .ntfs,
                   sizeBytes: 256_060_514_304, freeBytes: 88_100_000_000,
                   state: .mounted(path: "/Volumes/Laptop C", readOnly: true, owner: .crossmount),
                   deviceName: "USB SSD Enclosure", deviceProtocol: "USB", key: "sample-3"),
        DiskVolume(bsdName: "disk7s1", wholeDiskBSDName: "disk7", name: "homeserver", format: .ext4,
                   sizeBytes: 1_000_204_886_016, freeBytes: 402_000_000_000,
                   state: .mounted(path: "/Volumes/homeserver", readOnly: false, owner: .crossmount),
                   deviceName: "Seagate Expansion", deviceProtocol: "USB", key: "sample-4"),
        DiskVolume(bsdName: "disk8s2", wholeDiskBSDName: "disk8", name: "rpi-rootfs", format: .ext4,
                   sizeBytes: 63_864_569_856, state: .notMounted,
                   deviceName: "SD Card Reader", deviceProtocol: "USB", key: "sample-5"),
        DiskVolume(bsdName: "disk9s1", wholeDiskBSDName: "disk9", name: "Work Laptop", format: .bitLocker,
                   sizeBytes: 500_107_862_016, state: .notMounted,
                   deviceName: "Kingston XS1000", deviceProtocol: "USB", key: "sample-6"),
    ]

    public static let statuses: [VolumeStatus] = [
        VolumeStatus(key: "ntfs-1A2B3C4D5E6F7081", bsdName: "disk4s2", format: "NTFS", issues: [],
                     canMount: true, canWrite: true, mounted: true, readOnly: false),
        VolumeStatus(key: "ntfs-99AA88BB77CC66DD", bsdName: "disk6s1", format: "NTFS", issues: [.hibernated],
                     canMount: true, canWrite: false, mounted: true, readOnly: true,
                     detail: "Windows is hibernated."),
        VolumeStatus(key: "ext-6F1D2C3B-4A59-4E8F-9D7C-0B1A2C3D4E5F", bsdName: "disk7s1", format: "ext4", issues: [],
                     canMount: true, canWrite: true, mounted: true, readOnly: false),
    ]

    public static let healthReport: HealthReport = HealthReport.parse("""
    crossmount: info ntfs.boot-sector The boot sector and its backup match.
    crossmount: warning ntfs.free-count The free space record is slightly out of date; Windows corrects this on its next check.
    crossmount: summary directories=4127 files=58210 symlinks=12 bytes=1387440011264 problems=0 warnings=1 complete=1
    """)
}
