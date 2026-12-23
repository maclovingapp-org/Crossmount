import CrossmountCore
import SwiftUI

/// The Disks window: the Macloving window frame with one container holding the top bar and a
/// list of every Windows and Linux volume.
struct DisksWindow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        MainWindowFrame {
            DisksScreen()
        }
        .frame(minWidth: 560, minHeight: 420)
    }
}

/// The container's content. Separate from the frame so snapshots can render it on its own.
struct DisksScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            DisksTopBar()
            Divider()
            if model.volumes.isEmpty && model.notices.isEmpty && model.extensionState == .enabled {
                EmptyDisks()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if !model.notices.isEmpty || model.extensionState != .enabled {
                            VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
                                ForEach(model.notices) { NoticeCallout(notice: $0) }
                                if model.extensionState != .enabled {
                                    ExtensionCallout(state: model.extensionState)
                                }
                            }
                            .padding(.horizontal, Metrics.contentInset)
                            .padding(.top, Metrics.contentInset)
                        }
                        if model.volumes.isEmpty {
                            EmptyDisks().frame(minHeight: 260)
                        }
                        ForEach(Array(model.volumes.enumerated()), id: \.element.id) { index, volume in
                            DiskRow(volume: volume)
                                .padding(.horizontal, Metrics.contentInset)
                                .padding(.vertical, Metrics.contentInset)
                            if index < model.volumes.count - 1 {
                                Divider().padding(.leading, Metrics.contentInset + DiskRow.iconColumn + 12)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: model.volumes.map(\.bsdName))
                }
            }
        }
        .sheet(item: reportBinding) { item in
            if let volume = model.volumes.first(where: { $0.bsdName == item.id }) {
                HealthReportSheet(volume: volume, report: model.healthReports[item.id])
            }
        }
    }

    private var reportBinding: Binding<ReportID?> {
        Binding(get: { model.reportFor.map(ReportID.init) }, set: { model.reportFor = $0?.id })
    }
}

struct ReportID: Identifiable { let id: String }

/// Title and subtitle on the leading side; Eject All and Settings in one glass group.
struct DisksTopBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TopBar {
            VStack(alignment: .leading, spacing: 1) {
                Text("Disks").font(.headline).accessibilityAddTraits(.isHeader)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer(minLength: 8)
            BarGroup {
                Button { ejectAll() } label: {
                    Label("Eject All", systemImage: "eject")
                }
                .buttonStyle(BarButtonStyle())
                .disabled(!canEjectAll)
                .help("Eject all Windows and Linux disks (⌥⌘E)")
                SettingsLink {
                    Label("Settings", systemImage: "gearshape").labelStyle(.iconOnly)
                }
                .buttonStyle(BarButtonStyle())
                .help("Settings (⌘,)")
                .accessibilityLabel("Settings")
            }
            .fixedSize()
        }
    }

    private var subtitle: String {
        let count = model.volumes.count
        let attention = model.volumes.filter { needsAttention($0) }.count
        let disks = count == 0 ? "No disks" : count == 1 ? "1 disk" : "\(count) disks"
        return attention == 0 ? disks : "\(disks) · \(attention) need\(attention == 1 ? "s" : "") attention"
    }

    private func needsAttention(_ volume: DiskVolume) -> Bool {
        if case .readOnlyForSafety = model.signState(for: volume) { return true }
        return model.offers.contains(volume.bsdName) && model.signState(for: volume) == .readOnlyByMacOS
    }

    private var canEjectAll: Bool {
        model.volumes.contains { volume in model.actions(for: volume).contains { $0.action == .eject && $0.enabled } }
    }

    private func ejectAll() {
        for volume in model.volumes where model.actions(for: volume).contains(where: { $0.action == .eject && $0.enabled }) {
            model.perform(.eject, on: volume)
        }
    }
}

struct EmptyDisks: View {
    var body: some View {
        ContentUnavailableView {
            Label("No Windows or Linux Disks", systemImage: "externaldrive")
        } description: {
            Text("Plug in a disk formatted for Windows (NTFS) or Linux (ext2, ext3 or ext4). It appears here as soon as macOS sees it.")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A quiet flat callout: a status symbol, a title, text, and optional trailing content.
struct Callout<Trailing: View, Extra: View>: View {
    let symbol: String
    let tint: Color
    let title: String
    let text: String?
    @ViewBuilder var extra: Extra
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.body)
                .foregroundStyle(tint)
                .frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                if let text {
                    Text(text).font(.body).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                extra
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(Metrics.calloutPadding)
        .background(Roles.calloutFill, in: RoundedRectangle(cornerRadius: Metrics.calloutRadius, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

extension Callout where Extra == EmptyView {
    init(symbol: String, tint: Color, title: String, text: String?, @ViewBuilder trailing: () -> Trailing) {
        self.init(symbol: symbol, tint: tint, title: title, text: text, extra: { EmptyView() }, trailing: trailing)
    }
}

/// Shown until the file system extension is on: why, the button, the live status.
struct ExtensionCallout: View {
    let state: ExtensionState
    @Environment(AppModel.self) private var model

    var body: some View {
        Callout(symbol: "puzzlepiece.extension", tint: Roles.caution, title: title, text: detail) {
            HStack(spacing: 10) {
                Button("Open System Settings") { FileSystemExtension.openSettings() }
                    .buttonStyle(.borderedProminent)
                Label(statusText, systemImage: state == .enabled ? "checkmark.circle.fill" : "circle.dashed")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Status: \(statusText)")
            }
            .padding(.top, 6)
        } trailing: {
            EmptyView()
        }
        .task(id: state) {
            // Live status while this callout shows: check again every two seconds.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                await model.refreshExtensionState()
            }
        }
    }

    private var title: String {
        state == .notInstalled ? "The file system extension is missing" : "Turn on the file system extension"
    }

    private var detail: String {
        if state == .notInstalled {
            return "Move Crossmount to the Applications folder and open it from there, so macOS finds its file system extension."
        }
        return "Crossmount reads and writes Windows and Linux disks through its own file system extension. Turn on Crossmount in System Settings › General › Login Items & Extensions › File System Extensions."
    }

    private var statusText: String {
        switch state {
        case .enabled: "On"
        case .disabled: "Not turned on yet"
        case .notInstalled: "Not found"
        case .unknown: "Checking…"
        }
    }
}

struct NoticeCallout: View {
    let notice: Notice
    @Environment(AppModel.self) private var model

    var body: some View {
        Callout(symbol: notice.kind == .problem ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
                tint: notice.kind == .problem ? Roles.stop : Roles.go,
                title: notice.title, text: notice.detail) {
            Button {
                model.notices.removeAll { $0.id == notice.id }
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.borderless)
            .help("Dismiss")
            .accessibilityLabel("Dismiss")
        }
    }
}
