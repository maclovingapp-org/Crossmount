import CrossmountCore
import SwiftUI

/// One disk: its icon, name and facts, its state, the space used, any offer or safety advice,
/// its actions and what Crossmount does next time it is plugged in.
struct DiskRow: View {
    static let iconColumn: CGFloat = 32

    let volume: DiskVolume
    @Environment(AppModel.self) private var model

    private var state: DiskSignState { model.signState(for: volume) }
    private var actions: [ActionAvailability] { model.actions(for: volume) }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: volume.format.isEncrypted ? "lock.fill" : "externaldrive.fill")
                .font(.title)
                .foregroundStyle(.secondary)
                .frame(width: Self.iconColumn)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
                header
                if let free = volume.freeBytes, volume.sizeBytes > 0 {
                    CapacityBar(used: Double(volume.sizeBytes - min(free, volume.sizeBytes)) / Double(volume.sizeBytes),
                                free: free)
                }
                if model.offers.contains(volume.bsdName) && state == .readOnlyByMacOS {
                    Callout(symbol: "lock.fill", tint: .secondary, title: "macOS opened this disk read-only",
                            text: "Mount Read-Write unmounts it and mounts it again through Crossmount's file system extension, so you can change files on it. Close any files open from it first.") {
                        Button("Not Now") { model.dismissOffer(volume) }
                            .buttonStyle(.borderless)
                    }
                }
                if case let .readOnlyForSafety(issues) = state {
                    AdviceCallouts(advice: SafetyAdvice.advice(for: issues, format: volume.format))
                } else if volume.format.isEncrypted {
                    AdviceCallouts(advice: SafetyAdvice.advice(for: .encrypted, format: volume.format))
                }
                actionArea
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(volume.name), \(volume.format.displayName), \(state.title)")
        .contextMenu { contextMenu }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(volume.name)
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(volume.name)
                Text(facts)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(facts)
            }
            Spacer(minLength: 8)
            StateBadge(state: state)
        }
    }

    private var facts: String {
        var parts = [volume.format.displayName, ByteCountFormatter.string(fromByteCount: Int64(volume.sizeBytes), countStyle: .file)]
        if let device = volume.deviceName, !device.isEmpty { parts.append(device) }
        parts.append(volume.bsdName)
        return parts.joined(separator: " · ")
    }

    private var shown: [ActionAvailability] {
        actions.filter { $0.enabled || !($0.reason ?? "").hasPrefix("Already") }
    }

    private var primary: DiskAction? {
        if let rw = shown.first(where: { $0.action == .mountReadWrite }), rw.enabled { return .mountReadWrite }
        if !volume.state.isMounted, let ro = shown.first(where: { $0.action == .mountReadOnly }), ro.enabled { return .mountReadOnly }
        return nil
    }

    @ViewBuilder private var actionArea: some View {
        let reason = shown.first { !$0.enabled && ($0.action == .mountReadWrite || $0.action == .check) }?.reason
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    FlowLayout(spacing: 8, rowSpacing: 8) { buttons }
                    Spacer(minLength: 0)
                    choicePicker
                }
                VStack(alignment: .leading, spacing: 8) {
                    FlowLayout(spacing: 8, rowSpacing: 8) { buttons }
                    choicePicker
                }
            }
            if let reason, model.busy[volume.bsdName] == nil {
                Label(reason, systemImage: "info.circle")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        ForEach(shown, id: \.action) { item in
            let button = Button {
                model.perform(item.action, on: volume)
            } label: {
                Label(item.action.title, systemImage: DiskActionSymbol.name(for: item.action))
            }
            .fixedSize()
            .disabled(!item.enabled)
            .reason(item.reason)
            if item.action == primary {
                button.buttonStyle(.borderedProminent)
            } else {
                button.buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder private var choicePicker: some View {
        if !volume.format.isEncrypted {
            HStack(spacing: 8) {
                Text("Next time").font(.subheadline).foregroundStyle(.secondary)
                Picker("When \(volume.name) is plugged in",
                       selection: Binding(get: { model.choice(for: volume) }, set: { model.setChoice($0, for: volume) })) {
                    Text("Ask").tag(DiskChoice.ask)
                    Text("Read-write").tag(DiskChoice.readWrite)
                    Text("Read-only").tag(DiskChoice.readOnly)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help("What Crossmount does the next time \(volume.name) is plugged in")
            }
            .fixedSize()
        }
    }

    @ViewBuilder private var contextMenu: some View {
        ForEach(actions, id: \.action) { item in
            Button {
                model.perform(item.action, on: volume)
            } label: {
                Label(item.action.title, systemImage: DiskActionSymbol.name(for: item.action))
            }
            .disabled(!item.enabled)
        }
    }
}

/// The same symbol for the same action everywhere (row, context menu, Disks menu).
enum DiskActionSymbol {
    static func name(for action: DiskAction) -> String {
        switch action {
        case .mountReadWrite: "pencil"
        case .mountReadOnly: "lock"
        case .eject: "eject"
        case .check: "stethoscope"
        case .showInFinder: "folder"
        }
    }
}

/// The state in a word and a symbol, so it never depends on colour alone.
struct StateBadge: View {
    let state: DiskSignState

    var body: some View {
        HStack(spacing: 5) {
            if case .working = state {
                ProgressView().controlSize(.mini)
            } else {
                Image(systemName: symbol)
            }
            Text(state.title).lineLimit(1)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(tint.opacity(0.12), in: Capsule())
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("State: \(state.title)")
    }

    private var symbol: String {
        switch state {
        case .readWrite: "pencil.circle.fill"
        case .readOnlyForSafety: "exclamationmark.octagon.fill"
        case .encrypted: "lock.fill"
        case .readOnlyByMacOS, .readOnlyByChoice: "lock.circle.fill"
        case .notMounted, .working: "circle.dashed"
        }
    }

    private var tint: Color {
        switch state {
        case .readWrite: Roles.go
        case .readOnlyForSafety: Roles.stop
        case .readOnlyByMacOS, .readOnlyByChoice: .accentColor
        case .encrypted, .notMounted, .working: .secondary
        }
    }
}

/// Space used as a native progress bar, with the free space beside it.
struct CapacityBar: View {
    let used: Double
    let free: UInt64

    var body: some View {
        HStack(spacing: 10) {
            ProgressView(value: used)
                .progressViewStyle(.linear)
                .tint(used > 0.9 ? Roles.caution : .accentColor)
                .accessibilityLabel("Space used")
                .accessibilityValue("\(Int((used * 100).rounded())) percent")
            Text("\(ByteCountFormatter.string(fromByteCount: Int64(clamping: free), countStyle: .file)) free")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .fixedSize()
        }
    }
}

/// Why a disk stays read-only, and what to do on the computer it came from.
struct AdviceCallouts: View {
    let advice: [SafetyAdvice]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(advice) { item in
                Callout(symbol: item.blocksWriting ? "exclamationmark.octagon.fill" : "info.circle",
                        tint: item.blocksWriting ? Roles.stop : .secondary,
                        title: item.title, text: item.explanation) {
                    if !item.steps.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(Array(item.steps.enumerated()), id: \.offset) { index, step in
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text("\(index + 1).").monospacedDigit().foregroundStyle(.secondary)
                                        .frame(minWidth: 16, alignment: .trailing)
                                    Text(step).fixedSize(horizontal: false, vertical: true)
                                }
                                .font(.body)
                            }
                        }
                        .padding(.top, 4)
                    }
                } trailing: {
                    EmptyView()
                }
            }
        }
    }
}
