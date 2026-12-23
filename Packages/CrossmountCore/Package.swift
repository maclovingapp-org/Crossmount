// swift-tools-version: 6.2
// CrossmountCore: the app's domain logic with no interface code and no GPL code. It knows
// disks only through what macOS describes (Disk Arbitration descriptions, the FSKit module's
// shared status files, fsck_fskit output).
import PackageDescription

let package = Package(
    name: "CrossmountCore",
    platforms: [.macOS(.v26)],
    products: [.library(name: "CrossmountCore", targets: ["CrossmountCore"])],
    targets: [
        .target(name: "CrossmountCore", swiftSettings: [.enableUpcomingFeature("ExistentialAny")]),
        .testTarget(name: "CrossmountCoreTests", dependencies: ["CrossmountCore"], resources: [.copy("Fixtures")]),
    ]
)
