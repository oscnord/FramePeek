import SwiftUI
import FramePeekCore

/// Details of the hovered block, next to the pointer and kept inside the container
struct GOPHeatmapTooltip: View {
    let hover: GOPHover
    let containerSize: CGSize

    // Approximate height, for positioning
    private let tooltipWidth: CGFloat = 180
    private let tooltipHeight: CGFloat = 180

    var body: some View {
        if let gop = hover.gop {
            content(for: gop)
                .offset(x: xOffset, y: yOffset)
        }
    }

    /// Right of the pointer, or left of it at the right edge
    private var xOffset: CGFloat {
        let cursorX = hover.location.x
        let padding: CGFloat = 12
        let right = cursorX + padding
        let x = right + tooltipWidth > containerSize.width ? cursorX - tooltipWidth - padding : right
        return max(0, x)
    }

    /// Above the pointer, or below it at the top edge
    private var yOffset: CGFloat {
        let cursorY = hover.location.y
        let padding: CGFloat = 8
        let above = cursorY - tooltipHeight - padding
        let y = above < 0 ? cursorY + padding : above
        guard y + tooltipHeight > containerSize.height else { return y }
        return max(0, containerSize.height - tooltipHeight)
    }

    private func content(for gop: DisplayGOP) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            // Header: GOP number
            HStack {
                if gop.isAggregated {
                    Text("GOPs \(gop.originalIndices.lowerBound + 1)-\(gop.originalIndices.upperBound + 1)")
                        .font(.caption.bold())
                } else {
                    Text("GOP #\(gop.originalIndices.lowerBound + 1)")
                        .font(.caption.bold())
                }
                
                Spacer()
                
                // Duration variance badge
                durationVarianceBadge(variance: gop.durationVariance)
            }
            
            Divider()
                .opacity(0.5)
            
            // Time range
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                    Text("\(formatPreciseClock(gop.startTime)) → \(formatPreciseClock(gop.endTime))")
                        .font(.system(size: 10, design: .monospaced))
                }
                .foregroundStyle(.secondary)
            }
            
            // Stats row
            HStack(spacing: 12) {
                // Frame count
                VStack(alignment: .leading, spacing: 1) {
                    Text(String(localized: "Frames"))
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                    Text("\(gop.frameCount)")
                        .font(.caption.monospacedDigit().bold())
                }
                
                // Duration
                VStack(alignment: .leading, spacing: 1) {
                    Text(String(localized: "Duration"))
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                    Text(String(format: "%.3fs", gop.duration))
                        .font(.caption.monospacedDigit().bold())
                }
                
                // Avg frame duration
                if gop.frameCount > 0 {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(String(localized: "Frame Avg"))
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                        Text(String(format: "%.1fms", (gop.duration / Double(gop.frameCount)) * 1000))
                            .font(.caption.monospacedDigit().bold())
                    }
                }
            }

            // Click hint
            Text(String(localized: "Click to inspect"))
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 2)
        }
        .padding(10)
        .frame(width: tooltipWidth)
        .fixedSize(horizontal: false, vertical: true)
        .liquidGlassBackground(in: .rect(cornerRadius: DesignSystem.CornerRadius.large))
        .transition(.opacity.combined(with: .scale(scale: 0.95)))
    }
    
    private func durationVarianceBadge(variance: Double) -> some View {
        let category = GOPDurationCategory.from(variance: variance)
        let text = category == .consistent
            ? String(localized: "Consistent")
            : String(format: variance > 0 ? "+%d%%" : "%d%%", Int(variance * 100))

        return Text(text)
            .font(.system(size: 9, weight: .medium))
            .foregroundStyle(category.color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill(category.color.opacity(0.15))
            )
    }
}
