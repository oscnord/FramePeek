import SwiftUI
import FramePeekCore

struct GOPStatsPanel: View {
    let stats: GOPAnalysisStats

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
            // Summary cards
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: DesignSystem.Spacing.md) {
                MetricTile(
                    title: "Total GOPs",
                    value: "\(stats.gopCount)",
                    icon: "rectangle.split.3x1",
                    iconColor: .blue,
                    size: .large
                )

                if let pattern = stats.pattern {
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
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
    }
}

extension GOPAnalysisStats {
    var pattern: (label: String, color: Color)? {
        // Need at least 3 GOPs to reliably determine pattern
        guard gopCount >= 3,
              let shortest = minDuration,
              let longest = maxDuration,
              let average = avgDuration,
              average > 0 else {
            return nil
        }

        let variance = (longest - shortest) / average
        if variance < 0.1 {
            return ("Fixed", .green)
        } else if variance < 0.5 {
            return ("Variable", .orange)
        } else {
            return ("Irregular", .red)
        }
    }
}
