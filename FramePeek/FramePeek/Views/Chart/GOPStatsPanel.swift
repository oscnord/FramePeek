import SwiftUI
import FramePeekCore

struct GOPStatsPanel: View {
    let stats: GOPAnalysisStats
    let frameTypeStats: (iCount: Int, pCount: Int, bCount: Int, unknownCount: Int, total: Int)?

    private var patternInfo: (label: String, color: Color)? {
        // Need at least 3 GOPs to reliably determine pattern
        guard stats.gopCount >= 3,
              let min = stats.minDuration,
              let max = stats.maxDuration,
              let avg = stats.avgDuration,
              avg > 0 else {
            return nil
        }

        let variance = (max - min) / avg
        if variance < 0.1 {
            return ("Fixed", .green)
        } else if variance < 0.5 {
            return ("Variable", .orange)
        } else {
            return ("Irregular", .red)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
            // Summary cards
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: frameTypeStats == nil ? 3 : 4), spacing: DesignSystem.Spacing.md) {
                MetricTile(
                    title: "Total GOPs",
                    value: "\(stats.gopCount)",
                    icon: "rectangle.split.3x1",
                    iconColor: .blue,
                    size: .large
                )

                if let pattern = patternInfo {
                    MetricTile(
                        title: "Pattern",
                        value: pattern.label,
                        icon: "waveform.path",
                        iconColor: pattern.color,
                        size: .large
                    )
                }

                if let avg = stats.avgDuration {
                    MetricTile(
                        title: "Avg Duration",
                        value: String(format: "%.2fs", avg),
                        icon: "clock",
                        iconColor: .orange,
                        size: .large
                    )
                }

                if let frameStats = frameTypeStats, frameStats.total > 0 {
                    MetricTile(
                        title: "Frames",
                        value: "\(frameStats.total)",
                        icon: "photo.stack",
                        iconColor: .purple,
                        size: .large
                    )
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            // Frame distribution (if available)
            if let frameStats = frameTypeStats, frameStats.total > 0 {
                frameDistributionView(stats: frameStats)
                    .padding(.top, DesignSystem.Padding.xs)
            }
        }
    }

    @ViewBuilder
    private func frameDistributionView(stats: (iCount: Int, pCount: Int, bCount: Int, unknownCount: Int, total: Int)) -> some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            Text("Frame Distribution")
                .font(.subheadline)
                .fontWeight(.semibold)

            // Visual bar
            GeometryReader { geo in
                HStack(spacing: 1) {
                    if stats.iCount > 0 {
                        Rectangle()
                            .fill(DesignSystem.Colors.FrameType.i.opacity(0.8))
                            .frame(width: geo.size.width * CGFloat(stats.iCount) / CGFloat(stats.total))
                    }
                    if stats.pCount > 0 {
                        Rectangle()
                            .fill(DesignSystem.Colors.FrameType.p.opacity(0.8))
                            .frame(width: geo.size.width * CGFloat(stats.pCount) / CGFloat(stats.total))
                    }
                    if stats.bCount > 0 {
                        Rectangle()
                            .fill(DesignSystem.Colors.FrameType.b.opacity(0.8))
                            .frame(width: geo.size.width * CGFloat(stats.bCount) / CGFloat(stats.total))
                    }
                    if stats.unknownCount > 0 {
                        Rectangle()
                            .fill(Color.gray.opacity(0.8))
                            .frame(width: geo.size.width * CGFloat(stats.unknownCount) / CGFloat(stats.total))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .frame(height: 16)

            // Legend
            HStack(spacing: DesignSystem.Spacing.lg) {
                frameTypeLegend(type: .i, count: stats.iCount, total: stats.total)
                frameTypeLegend(type: .p, count: stats.pCount, total: stats.total)
                frameTypeLegend(type: .b, count: stats.bCount, total: stats.total)
                if stats.unknownCount > 0 {
                    frameTypeLegend(type: .unknown, count: stats.unknownCount, total: stats.total)
                }
                Spacer()
            }
        }
        .padding(DesignSystem.Padding.md)
        .tile()
    }

    private func frameTypeLegend(type: FrameType, count: Int, total: Int) -> some View {
        HStack(spacing: 4) {
            ColorDot(color: type.color)
            Text(type.rawValue)
                .font(.caption)
                .fontWeight(.medium)
            Text("\(count)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("(\(String(format: "%.0f%%", Double(count) / Double(total) * 100)))")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }
}
