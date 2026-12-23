import AppKit
import CrossmountCore
import SwiftUI

/// The menu bar menu (a standard macOS menu): every disk with its state and actions.
struct MenuBarMenu: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if model.volumes.isEmpty {
            Text("No Windows or Linux disks")
        } else {
            ForEach(model.volumes) { volume in
                Menu("\(volume.name)  ·  \(volume.format.displayName)  ·  \(model.signState(for: volume).title)") {
                    ForEach(model.actions(for: volume).filter { $0.enabled }, id: \.action) { item in
                        Button(item.action.title) { model.perform(item.action, on: volume) }
                    }
                }
            }
        }
        if model.extensionState != .enabled && !model.isFixtureMode {
            Divider()
            Button("Turn On the File System Extension…") { FileSystemExtension.openSettings() }
        }
        Divider()
        Button("Show Disks") {
            openWindow(id: CrossmountApp.disksWindowID)
            NSApp.activate()
        }
        .keyboardShortcut("0")
        SettingsLink { Text("Settings…") }
            .keyboardShortcut(",")
        Divider()
        Button("Quit Crossmount") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

/// The menu bar icon: an interchange mark (two lines crossing at a station ring), drawn as a
/// template image so macOS tints it for the menu bar.
enum MenuBarIcon {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            NSColor.black.setStroke()
            let a = NSBezierPath()
            a.lineWidth = 2
            a.lineCapStyle = .round
            a.move(to: NSPoint(x: 2.5, y: 4)); a.line(to: NSPoint(x: 15.5, y: 14))
            a.move(to: NSPoint(x: 2.5, y: 14)); a.line(to: NSPoint(x: 15.5, y: 4))
            a.stroke()
            let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 5.5, dy: 5.5))
            NSColor.black.setFill()
            ring.fill()
            NSGraphicsContext.current?.compositingOperation = .clear
            NSBezierPath(ovalIn: rect.insetBy(dx: 7.3, dy: 7.3)).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Crossmount"
        return image
    }()
}
