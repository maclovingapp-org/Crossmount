#if DEBUG
import AppKit
import CrossmountCore
import MaclovingOnboarding
import SwiftUI

/// Debug only: renders every main surface offscreen, in light and dark, with sample data, to PNG
/// files for the design review (`-CrossmountSnapshots <folder>`). Never touches a real disk and
/// needs no screen control: windows are drawn offscreen.
@MainActor
enum SnapshotWriter {
    static func run(to folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A build without a Sparkle key shows a modal "updater failed to start" alert; end any
        // modal session so the snapshots can run.
        let dismisser = Timer(timeInterval: 0.2, repeats: true) { _ in
            MainActor.assumeIsolated {
                if let modal = NSApp.modalWindow {
                    NSApp.abortModal()
                    modal.orderOut(nil)
                }
            }
        }
        RunLoop.main.add(dismisser, forMode: .common)
        RunLoop.main.add(dismisser, forMode: .modalPanel)
        var written: [String] = []
        for (appearance, suffix) in [(NSAppearance.Name.aqua, "light"), (.darkAqua, "dark")] {
            func shot<V: View>(_ name: String, _ size: CGSize, _ model: AppModel, _ view: V) {
                let url = folder.appendingPathComponent("\(name)-\(suffix).png")
                render(view.environment(model), size: size, appearance: appearance, to: url)
                written.append(url.lastPathComponent)
            }
            let full = AppModel(fixtures: true)
            shot("01-disks", CGSize(width: 860, height: 980), full, DisksWindow())
            shot("02-disks-smallest", CGSize(width: 560, height: 420), full, DisksWindow())
            let report = AppModel(fixtures: true)
            report.debugConfigure(reportFor: "disk4s2")
            shot("03-health-report", CGSize(width: 460, height: 430), report,
                 HealthReportSheet(volume: SampleDisks.volumes[0], report: SampleDisks.healthReport)
                     .background(Roles.window))
            let empty = AppModel(fixtures: true)
            empty.debugConfigure(volumes: [])
            shot("04-empty", CGSize(width: 860, height: 420), empty, DisksWindow())
            let off = AppModel(fixtures: true)
            off.debugConfigure(volumes: Array(SampleDisks.volumes.prefix(2)), extensionState: .disabled,
                               notices: [Notice(kind: .problem, title: "Games Backup is in use",
                                                detail: "The disk is in use. Close any files or apps using it and try again.")])
            shot("05-extension-off-and-error", CGSize(width: 860, height: 760), off, DisksWindow())
            shot("06-settings-general", CGSize(width: 720, height: 500), full, SettingsView(tab: .general))
            shot("07-settings-disks", CGSize(width: 720, height: 500), full, SettingsView(tab: .disks))
            shot("08-settings-extension", CGSize(width: 720, height: 500), full, SettingsView(tab: .fileSystem))
        }
        // Onboarding pages are drawn offscreen like the rest: the shared
        // MaclovingOnboarding.writeSnapshots activates the app and makes its window key, which
        // would take focus from whoever is using the Mac.
        let model = AppModel(fixtures: true)
        written += renderOnboarding(Onboarding.pages(model: model),
                                    to: folder.appendingPathComponent("onboarding", isDirectory: true))
        let off = AppModel(fixtures: true)
        off.debugConfigure(extensionState: .disabled)
        written += renderOnboarding([Onboarding.pages(model: off)[1]],
                                    to: folder.appendingPathComponent("onboarding-extension-off", isDirectory: true))
        print(written.joined(separator: "\n"))
        NSApp.terminate(nil)
    }

    /// Every onboarding page in light and dark, as `01-<page>-light.png`, … The window has the
    /// real onboarding window's frame (transparent title bar) but is never put on screen.
    static func renderOnboarding(_ pages: [OnboardingPage], to folder: URL) -> [String] {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var written: [String] = []
        for (index, page) in pages.enumerated() {
            for (appearance, suffix) in [(NSAppearance.Name.aqua, "light"), (.darkAqua, "dark")] {
                let flow = OnboardingFlow(pages: pages, startAt: index)
                let view = MaclovingOnboardingView(flow: flow, style: Onboarding.style())
                    .environment(\.controlActiveState, .key)
                    .transaction { $0.disablesAnimations = true }
                let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 500),
                                      styleMask: [.titled, .closable, .fullSizeContentView],
                                      backing: .buffered, defer: false)
                window.titlebarAppearsTransparent = true
                window.titleVisibility = .hidden
                window.standardWindowButton(.miniaturizeButton)?.isHidden = true
                window.standardWindowButton(.zoomButton)?.isHidden = true
                window.isReleasedWhenClosed = false
                window.appearance = NSAppearance(named: appearance)
                let host = NSHostingView(rootView: view)
                window.contentView = host
                // On screen the hosting view grows the window by the title bar's safe area; offscreen
                // it doesn't, so size it the same way here.
                host.layoutSubtreeIfNeeded()
                window.setContentSize(CGSize(width: 600, height: 500 + host.safeAreaInsets.top))
                guard let frameView = host.superview else { continue }
                for _ in 0..<3 {
                    frameView.layoutSubtreeIfNeeded()
                    frameView.displayIfNeeded()
                }
                guard let rep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds) else { continue }
                frameView.cacheDisplay(in: frameView.bounds, to: rep)
                let name = String(format: "%02d-%@-%@.png", index + 1, page.id, suffix)
                try? rep.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent(name))
                written.append(folder.lastPathComponent + "/" + name)
            }
        }
        return written
    }

    static func render<V: View>(_ view: V, size: CGSize, appearance: NSAppearance.Name, to url: URL) {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.sizingOptions = []
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        window.contentView = host
        // No run loop turn here: queued main-queue work (such as Sparkle's start-up alert in a
        // build without an update key) must not run in the middle of a snapshot.
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
        }
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
#endif
