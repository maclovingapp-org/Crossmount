import AppKit
import CrossmountCore
import FSKit
import Foundation
import os

private let log = Logger(subsystem: "com.macloving.crossmount", category: "tools")

/// Runs a system tool off the main actor and returns its exit status and output.
struct ToolResult: Sendable {
    var status: Int32
    var output: String
    var errorOutput: String
}

enum SystemTool {
    static func run(_ path: String, _ arguments: [String]) async -> ToolResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: path)
                process.arguments = arguments
                let out = Pipe(), err = Pipe()
                process.standardOutput = out
                process.standardError = err
                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: ToolResult(status: -1, output: "", errorOutput: error.localizedDescription))
                    return
                }
                // Both pipes at once: read one after the other, a tool that fills the second would wait forever.
                let errors = OSAllocatedUnfairLock(initialState: Data())
                let group = DispatchGroup()
                let errHandle = err.fileHandleForReading
                DispatchQueue.global(qos: .userInitiated).async(group: group) {
                    let data = errHandle.readDataToEndOfFile()
                    errors.withLock { $0 = data }
                }
                let outData = out.fileHandleForReading.readDataToEndOfFile()
                group.wait()
                let errData = errors.withLock { $0 }
                process.waitUntilExit()
                continuation.resume(returning: ToolResult(status: process.terminationStatus,
                                                          output: String(decoding: outData, as: UTF8.self),
                                                          errorOutput: String(decoding: errData, as: UTF8.self)))
            }
        }
    }
}

/// Mount points for volumes Crossmount mounts itself. macOS keeps /Volumes for Disk
/// Arbitration, so Crossmount uses a folder of its own in Application Support; Finder shows
/// the volume under Locations by its name either way.
enum MountPoints {
    static var root: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Crossmount/Volumes", isDirectory: true)
    }

    static func make(for name: String) throws -> URL {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let taken = Set((try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [])
        let folder = root.appendingPathComponent(MountCommand.mountPointName(for: name, taken: taken), isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        return folder
    }

    /// Removes empty mount point folders left behind (rmdir only: it never deletes contents,
    /// and skips folders that still have a volume mounted on them).
    static func cleanUp() {
        var parent = stat()
        guard stat(root.path, &parent) == 0 else { return }
        let items = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        for item in items {
            let path = root.appendingPathComponent(item).path
            var info = stat()
            guard stat(path, &info) == 0, info.st_dev == parent.st_dev else { continue }
            rmdir(path)
        }
    }

    static func remove(_ url: URL) { rmdir(url.path) }
}

/// Whether Crossmount's file system extension is installed and turned on.
enum ExtensionState: Sendable, Equatable {
    case unknown
    case notInstalled
    case disabled
    case enabled
}

enum FileSystemExtension {
    static let bundleID = "com.macloving.crossmount.filesystem"

    static func state() async -> ExtensionState {
        do {
            let modules = try await FSClient.shared.installedExtensions
            guard let module = modules.first(where: { $0.bundleIdentifier == bundleID }) else { return .notInstalled }
            return module.isEnabled ? .enabled : .disabled
        } catch {
            log.error("Could not list file system extensions: \(error.localizedDescription, privacy: .public)")
            return .unknown
        }
    }

    /// System Settings › General › Login Items & Extensions, where File System Extensions are
    /// turned on.
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!

    /// The extension's published source (GPL-2.0-or-later), built from `FSModule/`.
    static let sourceURL = URL(string: "https://github.com/maclovingapp-org/crossmount-fsmodule")!

    @MainActor static func openSettings() {
        if #available(macOS 27.0, *) {
            if FSClient.shared.openFileSystemExtensionsSettings() { return }
        }
        NSWorkspace.shared.open(settingsURL)
    }
}
