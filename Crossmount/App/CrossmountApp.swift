import CrossmountCore
import MaclovingKit
import MaclovingOnboarding
import SwiftUI

@main
struct CrossmountApp: App {
    static let disksWindowID = "disks"

    /// Debug snapshot runs (`-CrossmountSnapshots <folder>`) draw everything offscreen, so they
    /// open no window and add no menu bar item on the owner's screen.
    static var isSnapshotRun: Bool {
        #if DEBUG
        UserDefaults.standard.string(forKey: "CrossmountSnapshots") != nil
        #else
        false
        #endif
    }

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var macloving = Macloving(appSlug: "crossmount")

    var body: some Scene {
        Window("Disks", id: Self.disksWindowID) {
            VStack(spacing: 0) {
                DisksWindow()
            }
            .environment(appDelegate.model)
            .environmentObject(macloving)
            .modifier(DisksWindowLifecycle(appDelegate: appDelegate))
            .onDisappear { appDelegate.disksWindowClosed() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 860, height: 640)
        .windowResizability(.contentMinSize)
        .defaultLaunchBehavior(Self.isSnapshotRun ? .suppressed : .automatic)
        .commands {
            MaclovingCommands(macloving: macloving)
            DiskCommands(model: appDelegate.model)
            CommandGroup(after: .help) {
                Button(MaclovingOnboarding.welcomeTitle) { Onboarding.show(model: appDelegate.model) }
            }
            CommandGroup(replacing: .newItem) {}
        }

        MenuBarExtra(isInserted: .constant(!Self.isSnapshotRun)) {
            MenuBarMenu()
                .environment(appDelegate.model)
        } label: {
            Image(nsImage: MenuBarIcon.image)
        }

        Settings {
            SettingsView()
                .environment(appDelegate.model)
        }
    }
}

/// The Disks menu: every disk and its actions, plus commands for all disks.
struct DiskCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandMenu("Disks") {
            Button("Show Disks") { openWindow(id: CrossmountApp.disksWindowID) }
                .keyboardShortcut("0")
            Divider()
            ForEach(model.volumes) { volume in
                Menu(volume.name) {
                    ForEach(model.actions(for: volume), id: \.action) { item in
                        Button(item.action.title) { model.perform(item.action, on: volume) }
                            .disabled(!item.enabled)
                    }
                }
            }
            if model.volumes.isEmpty {
                Text("No Windows or Linux disks")
            }
            Divider()
            Button("Eject All Windows and Linux Disks") {
                for volume in model.volumes where model.actions(for: volume).contains(where: { $0.action == .eject && $0.enabled }) {
                    model.perform(.eject, on: volume)
                }
            }
            .keyboardShortcut("e", modifiers: [.command, .option])
            .disabled(model.volumes.isEmpty)
            Button("File System Extension Settings…") { FileSystemExtension.openSettings() }
        }
    }
}

/// Tells the app delegate when the Disks window opens and closes, and hands it the action that
/// reopens the window.
private struct DisksWindowLifecycle: ViewModifier {
    let appDelegate: AppDelegate
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content
            .onAppear {
                let open = openWindow
                appDelegate.disksWindowOpened(open: { open(id: CrossmountApp.disksWindowID) })
            }
    }
}
