import AppKit
import SwiftUI

// Crossmount's native macOS look (Macloving main-window profile, owner decision 2026-11-21).
// The system font in four sizes (11 .subheadline, 13 .body/.headline, 15 .title3, 22 .title),
// system colours and the user's accent, SF Symbols, Liquid Glass only on top-bar controls.
// Views take every metric and colour role from here and never use literals.

// MARK: - Metrics

nonisolated enum Metrics {
    /// Margin around the opaque container on the right, bottom and left (the window has no sidebar).
    static let containerMargin: CGFloat = 12
    /// The strip above the container that holds the traffic lights and moves the window.
    static let titleStrip: CGFloat = 28
    static let containerRadius: CGFloat = 12
    static let barControlHeight: CGFloat = 36
    static let barSpacing: CGFloat = 10
    /// Inside the container: the top bar's and the content's leading/trailing inset.
    static let contentInset: CGFloat = 14
    /// Callouts inside a disk row (offers, advice, notices).
    static let calloutRadius: CGFloat = 10
    static let calloutPadding: CGFloat = 10
    static let rowSpacing: CGFloat = 10

    // Compact Macloving sidebar scale (Settings categories).
    static let sidebarRowHeight: CGFloat = 28
    static let sidebarIconColumn: CGFloat = 18
    static let sidebarIconGap: CGFloat = 8
    static let sidebarSelectionRadius: CGFloat = 8
    static let sidebarInset: CGFloat = 12
}

// MARK: - Colour roles

enum Roles {
    static let window = Color(nsColor: .windowBackgroundColor)
    static let container = Color(nsColor: .controlBackgroundColor)
    static let separator = Color(nsColor: .separatorColor)
    static let hoverFill = Color(nsColor: .quaternaryLabelColor)
    /// A quiet flat fill for callouts and side panels (never glass inside the container).
    static let calloutFill = Color(nsColor: .quaternaryLabelColor).opacity(0.6)
    static let go = Color(nsColor: .systemGreen)
    static let caution = Color(nsColor: .systemOrange)
    static let stop = Color(nsColor: .systemRed)
}

// MARK: - Window frame

/// The translucent surface behind the container and its margins.
struct WindowMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// The main-window frame without a sidebar: a strip for the traffic lights, then one opaque
/// rounded container holding the screen's top bar and content.
struct MainWindowFrame<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.containerRadius, style: .continuous)
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Roles.container, in: shape)
            .clipShape(shape)
            .shadow(color: .black.opacity(0.02), radius: 5, y: 1)
            .padding(.top, Metrics.titleStrip)
            .padding([.leading, .trailing, .bottom], Metrics.containerMargin)
            .ignoresSafeArea()
            .containerBackground(for: .window) { WindowMaterial() }
    }
}

// MARK: - Top bar

/// Drawn first inside each screen's container: leading title, flexible space, trailing groups.
struct TopBar<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        GlassEffectContainer(spacing: Metrics.barSpacing) {
            HStack(spacing: Metrics.barSpacing) { content }
        }
        .padding(.horizontal, Metrics.contentInset)
        .padding(.top, Metrics.contentInset)
        .padding(.bottom, Metrics.barSpacing)
        .frame(maxWidth: .infinity)
    }
}

/// Related bar buttons in one glass capsule.
struct BarGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 0) { content }
            .padding(.horizontal, 3)
            .frame(height: Metrics.barControlHeight)
            .glassEffect(.regular.interactive(), in: .capsule)
    }
}

/// A button inside a BarGroup: capsule hover fill, dimmed when disabled.
struct BarButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 10)
            .frame(minWidth: 32, minHeight: Metrics.barControlHeight - 6)
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.35)
            .background(isHovered && isEnabled ? Roles.hoverFill : .clear, in: Capsule())
            .contentShape(Capsule())
            .onHover { isHovered = $0 }
    }
}

// MARK: - Helpers

extension View {
    /// A tooltip that is also the accessibility hint (used to say why a control is disabled).
    func reason(_ text: String?) -> some View {
        help(text ?? "").accessibilityHint(text ?? "")
    }
}

/// Lays children out in rows, wrapping to the next row when the width runs out.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var rowSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let limit = proposal.width.map { $0.isFinite ? max($0, 1) : .infinity } ?? .infinity
        let rows = arrange(width: limit, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + rowSpacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: min(width, limit), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + rowSpacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if extra > width && !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}
