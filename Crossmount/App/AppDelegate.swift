import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model: AppModel
    /// Opens the Disks window scene. Captured from the window the first time it appears.
    var openDisksWindow: (() -> Void)?
    private var openDisksWindows = 0
    private var launchHandled = false

    override init() {
        #if DEBUG
        model = AppModel(fixtures: UserDefaults.standard.bool(forKey: "CrossmountFixtures"))
        #else
        model = AppModel()
        #endif
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if let folder = UserDefaults.standard.string(forKey: "CrossmountSnapshots") {
            SnapshotWriter.run(to: URL(fileURLWithPath: folder))
            return
        }
        #endif
        model.start()
        let skip = UserDefaults.standard.bool(forKey: "CrossmountSkipOnboarding")
        if !skip, Onboarding.showIfNeeded(model: model, onFinish: { [weak self] in self?.showDisks() }) {
            closeDisksWindow()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showDisks() }
        return true
    }

    func showDisks() {
        NSApp.setActivationPolicy(.regular)
        openDisksWindow?()
        NSApp.activate()
    }

    private func closeDisksWindow() {
        for window in NSApp.windows where window.identifier?.rawValue.hasPrefix(CrossmountApp.disksWindowID) == true {
            window.close()
        }
    }

    /// While the Disks window is open Crossmount is a regular app with a Dock icon and the full
    /// menu bar; otherwise it lives only in the menu bar.
    func disksWindowOpened(open: @escaping () -> Void) {
        openDisksWindow = open
        openDisksWindows += 1
        NSApp.setActivationPolicy(.regular)
        if !launchHandled {
            launchHandled = true
            // The window scene opens by itself at launch; honour the setting.
            if !(UserDefaults.standard.object(forKey: "showDisksAtLaunch") as? Bool ?? true) || MaclovingOnboardingState.isShowing {
                DispatchQueue.main.async { self.closeDisksWindow() }
            }
        }
    }

    func disksWindowClosed() {
        openDisksWindows = max(0, openDisksWindows - 1)
        if openDisksWindows == 0 { NSApp.setActivationPolicy(.accessory) }
    }
}
