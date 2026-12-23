import CrossmountCore
import SwiftUI

/// The read-only health check's plain report for one disk, as a native sheet.
struct HealthReportSheet: View {
    let volume: DiskVolume
    let report: HealthReport?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "stethoscope")
                    .font(.title)
                    .foregroundStyle(.secondary)
                    .frame(width: 32)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Health Check").font(.subheadline).foregroundStyle(.secondary)
                    Text(volume.name).font(.title3.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                }
            }
            if let report {
                verdict(report)
                figures(report)
                if !report.findings.isEmpty { findings(report) }
            } else {
                Text("No check has run for this disk yet.").foregroundStyle(.secondary)
            }
            Text("The check only reads the disk. Crossmount never repairs a disk; fix problems on the computer it came from.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
    }

    private func verdict(_ report: HealthReport) -> some View {
        let (symbol, tint): (String, Color) = switch report.verdict {
        case .healthy: ("checkmark.circle.fill", Roles.go)
        case .warnings: ("info.circle.fill", Roles.caution)
        case .problems: ("exclamationmark.octagon.fill", Roles.stop)
        case .incomplete: ("exclamationmark.triangle.fill", Roles.stop)
        }
        return Label {
            Text(report.headline).font(.title3.weight(.semibold))
        } icon: {
            Image(systemName: symbol).foregroundStyle(tint)
        }
        .accessibilityElement(children: .combine)
    }

    private func figures(_ report: HealthReport) -> some View {
        HStack(spacing: 28) {
            figure(report.directories.formatted(), "folders")
            figure(report.files.formatted(), "files")
            figure(ByteCountFormatter.string(fromByteCount: Int64(clamping: report.bytes), countStyle: .file), "in files")
        }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.headline).monospacedDigit()
            Text(label).font(.subheadline).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func findings(_ report: HealthReport) -> some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 8) {
            ForEach(report.findings) { finding in
                Divider().gridCellColumns(2)
                GridRow {
                    Text(word(finding.severity))
                        .font(.headline)
                        .foregroundStyle(finding.severity == .problem ? Roles.stop : .primary)
                        .fixedSize()
                    Text(finding.message)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func word(_ severity: HealthReport.Severity) -> String {
        switch severity {
        case .info: "Note"
        case .warning: "Look at"
        case .problem: "Problem"
        }
    }
}
