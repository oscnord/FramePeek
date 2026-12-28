import SwiftUI
import FramePeekCore

/// Overview of the whole timeline with the visible range marked
struct GOPMiniMapView: View, Equatable {
    let segments: [GOPSegment]
    let domainSeconds: Double
    let visibleTimeRange: ClosedRange<Double>?
    let averageDuration: Double

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height

            ZStack {
                // Full timeline background
                Canvas { context, size in
                    drawMiniMap(context: context, size: size, domain: (0, domainSeconds))
                }
                .clipShape(RoundedRectangle(cornerRadius: 4))

                // Visible range indicator
                if let range = visibleTimeRange {
                    let startRatio = range.lowerBound / domainSeconds
                    let endRatio = range.upperBound / domainSeconds
                    let x = CGFloat(startRatio) * width
                    let w = CGFloat(endRatio - startRatio) * width

                    RoundedRectangle(cornerRadius: 3)
                        .stroke(Color.accentColor, lineWidth: 2)
                        .background(
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.accentColor.opacity(0.15))
                        )
                        .frame(width: max(10, w), height: height)
                        .offset(x: x - (width - max(10, w)) / 2)
                }
            }
        }
    }

    private func drawMiniMap(context: GraphicsContext, size: CGSize, domain: (start: Double, end: Double)) {
        let width = size.width
        let height = size.height
        let domainDuration = max(0.001, domain.end - domain.start)

        // Background
        let bgPath = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 4)
        context.fill(bgPath, with: .color(Color.secondary.opacity(0.08)))

        // Draw GOPs as simple bars with duration-based coloring
        // For 10K+ segments, many are sub-pixel — skip those with zero pixel width
        let minPixelWidth: CGFloat = 0.5
        for segment in segments {
            let startRatio = (segment.startTime - domain.start) / domainDuration
            let endRatio = (segment.endTime - domain.start) / domainDuration

            // Skip segments entirely outside visible domain
            guard endRatio > 0 && startRatio < 1 else { continue }

            let x = CGFloat(max(0, startRatio)) * width
            let rawW = CGFloat(min(1, endRatio) - max(0, startRatio)) * width
            guard rawW >= minPixelWidth else { continue }
            let w = max(1, rawW - 0.5)

            let variance = averageDuration > 0 ? (segment.duration - averageDuration) / averageDuration : 0
            let category = GOPDurationCategory.from(variance: variance)

            let rect = CGRect(x: x, y: 2, width: w, height: height - 4)
            context.fill(Path(rect), with: .color(category.color.opacity(0.7)))
        }
    }
}
