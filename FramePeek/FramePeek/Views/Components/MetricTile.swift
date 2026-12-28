import SwiftUI

/// A named number in a box
struct MetricTile: View {
    enum Size { case small, large }

    let title: String
    let value: String
    var detail: String?
    var icon: String?
    var iconColor: Color = .secondary
    var isWarning = false
    var size: Size = .small

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            HStack(spacing: DesignSystem.Spacing.xs) {
                if let icon {
                    Image(systemName: icon)
                        .font(.caption2)
                        .foregroundStyle(iconColor)
                }
                Text(title)
                    .font(size == .large ? .caption : .caption2)
                    .foregroundStyle(.secondary)
            }
            .unredacted()

            HStack(alignment: .firstTextBaseline, spacing: size == .large ? DesignSystem.Spacing.xs : DesignSystem.Spacing.sm) {
                Text(value)
                    .font(.system(size == .large ? .title3 : .body, design: .monospaced))
                    .fontWeight(size == .large ? .semibold : .medium)
                    .foregroundStyle(isWarning ? .orange : .primary)
                if let detail {
                    Text(detail)
                        .font(size == .large ? .caption : .caption2)
                        .foregroundStyle(isWarning ? .orange.opacity(0.8) : .secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(size == .large ? DesignSystem.Padding.md : DesignSystem.Padding.sm)
        .tile(border: isWarning && size == .large ? .orange.opacity(0.3) : .clear)
    }
}
