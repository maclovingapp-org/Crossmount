import CrossmountCore
import MaclovingOnboarding
import ServiceManagement
import SwiftUI

/// First-run onboarding on the shared Macloving template, in the native macOS style.
@MainActor
enum Onboarding {
    /// The template's native style: Crossmount's windows use the native macOS look.
    static func style() -> OnboardingStyle { OnboardingStyle() }

    @OnboardingBuilder
    static func pages(model: AppModel) -> [OnboardingPage] {
        OnboardingPage.welcome(
            title: "Welcome to Crossmount",
            message: "Use disks from Windows and Linux in Finder like any other disk. Crossmount reads and writes NTFS, ext2, ext3 and ext4.",
            items: [
                OnboardingItem(symbol: "externaldrive", title: "Plug in and use it",
                               detail: "Copy, rename and delete files on the disk from any app."),
                OnboardingItem(symbol: "lock", title: "Careful with disks that need attention",
                               detail: "A disk Windows left hibernated, or one that needs a check, opens read-only with a note on what to do."),
                OnboardingItem(symbol: "eject", title: "Eject waits for every write",
                               detail: "So the disk is ready for Windows or Linux when you unplug it."),
            ])
        OnboardingPage.permission(OnboardingPermission(
            id: "file-system-extension",
            name: "File System Extensions",
            symbol: OnboardingSymbol("puzzlepiece.extension"),
            reason: "Crossmount works through its own file system extension, which macOS asks you to turn on once.",
            instructions: "In Login Items & Extensions, open File System Extensions and turn on Crossmount.",
            settingsURL: FileSystemExtension.settingsURL,
            isGranted: {
                Task { await model.refreshExtensionState() }
                return model.extensionState == .enabled
            }))
        OnboardingPage.choices(
            title: "How should Crossmount start?",
            message: "You can change these later in Settings.",
            symbol: nil,
            toggles: [
                OnboardingToggle("Open Crossmount at login", detail: "It sits in the menu bar and notices disks as you plug them in.",
                                 isOn: Binding(get: { SMAppService.mainApp.status == .enabled }, set: { on in
                                     guard !model.isFixtureMode else { return }
                                     if on { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
                                 })),
                OnboardingToggle("Mount disks I chose read-write as soon as they're plugged in",
                                 detail: "Only disks you set to Read-write, and only when they are safe to write.",
                                 isOn: Binding(get: { model.preferences.autoMountKnownReadWrite },
                                               set: { model.preferences.autoMountKnownReadWrite = $0 })),
            ])
        OnboardingPage.done(
            title: "Plug in a disk",
            message: "Crossmount's mark is in the menu bar. When macOS opens a Windows disk read-only, choose Mount Read-Write there or in the Disks window.",
            items: [],
            finishTitle: "Show Disks")
    }

    @discardableResult
    static func showIfNeeded(model: AppModel, onFinish: @escaping () -> Void) -> Bool {
        MaclovingOnboarding.showIfNeeded(style: style(), pages: { pages(model: model) }, onFinish: { _ in onFinish() })
    }

    static func show(model: AppModel) {
        MaclovingOnboarding.show(style: style(), pages: { pages(model: model) })
    }
}

@MainActor
enum MaclovingOnboardingState {
    static var isShowing: Bool { MaclovingOnboarding.isShowing }
}
