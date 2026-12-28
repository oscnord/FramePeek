import SwiftUI

enum GOPHeatmapConfig {
    static let maxDisplayGOPs = 2000
    static let minGOPWidth: CGFloat = 3
    static let rowHeight: CGFloat = 80
    static let miniMapHeight: CGFloat = 28
    static let cornerRadius: CGFloat = 2
    static let gopSpacing: CGFloat = 1
    static let labelHeight: CGFloat = 16
}

/// Where the blocks go and how one is drawn, shared by the block row and the hover highlight
struct GOPBlockLayout: Equatable {
    let gops: [DisplayGOP]
    let domain: ClosedRange<Double>
    let maxFrames: Int
    let selectedIndex: Int?

    /// Nil for a block outside the visible range. Height follows the frame count, at least 40% so that
    /// every block can be seen.
    func rect(of gop: DisplayGOP, in size: CGSize) -> CGRect? {
        let domainDuration = max(0.001, domain.upperBound - domain.lowerBound)
        let startRatio = (gop.startTime - domain.lowerBound) / domainDuration
        let endRatio = (gop.endTime - domain.lowerBound) / domainDuration
        guard endRatio > 0 && startRatio < 1 else { return nil }

        let x = CGFloat(max(0, startRatio)) * size.width
        let w = max(GOPHeatmapConfig.minGOPWidth, CGFloat(min(1, endRatio) - max(0, startRatio)) * size.width - GOPHeatmapConfig.gopSpacing)
        // Room for the frame count labels
        let chartTop = GOPHeatmapConfig.labelHeight
        let chartHeight = size.height - chartTop
        let heightRatio = CGFloat(gop.frameCount) / CGFloat(maxFrames)
        let barHeight = max(chartHeight * 0.4, chartHeight * heightRatio)
        return CGRect(x: x, y: chartTop + (chartHeight - barHeight), width: w, height: barHeight)
    }

    func draw(_ gop: DisplayGOP, isHovered: Bool, context: GraphicsContext, size: CGSize) {
        guard let rect = rect(of: gop, in: size) else { return }
        let x = rect.minX, y = rect.minY, w = rect.width, barHeight = rect.height
        let baseColor = GOPDurationCategory.from(variance: gop.durationVariance).color
        let isSelected = selectedIndex.map { gop.originalIndices.contains($0) } ?? false
        let path = Path(roundedRect: rect, cornerRadius: GOPHeatmapConfig.cornerRadius)

        // Fill - use gradient for depth
        let topColor = isHovered ? baseColor.opacity(1.0) : baseColor.opacity(0.85)
        let bottomColor = isHovered ? baseColor.opacity(0.8) : baseColor.opacity(0.5)
        let gradient = Gradient(colors: [topColor, bottomColor])
        context.fill(path, with: .linearGradient(
            gradient,
            startPoint: CGPoint(x: x, y: y),
            endPoint: CGPoint(x: x, y: y + barHeight)
        ))

        // Border for selected/hovered
        if isSelected {
            context.stroke(path, with: .color(Color.accentColor), lineWidth: 2)
        } else if isHovered {
            context.stroke(path, with: .color(Color.white.opacity(0.8)), lineWidth: 1.5)
        } else {
            context.stroke(path, with: .color(baseColor.opacity(0.3)), lineWidth: 0.5)
        }

        // I-frame indicator line at start of GOP
        let iFrameLine = Path { p in
            p.move(to: CGPoint(x: x + 1, y: y))
            p.addLine(to: CGPoint(x: x + 1, y: y + barHeight))
        }
        context.stroke(iFrameLine, with: .color(DesignSystem.Colors.FrameType.i.opacity(0.9)), lineWidth: 2)

        // Frame count label (only if enough space)
        if w > 20 && !gop.isAggregated {
            let frameCountText = Text("\(gop.frameCount)")
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.9))
            context.draw(frameCountText, at: CGPoint(x: x + w / 2, y: y + 10))
        }

        // Aggregation indicator (diagonal lines pattern)
        if gop.isAggregated && w > 10 {
            var patternPath = Path()
            let spacing: CGFloat = 6
            var lineX = x + spacing
            while lineX < x + w {
                patternPath.move(to: CGPoint(x: lineX, y: y + barHeight - 4))
                patternPath.addLine(to: CGPoint(x: lineX + 4, y: y + barHeight))
                lineX += spacing
            }
            context.stroke(patternPath, with: .color(Color.white.opacity(0.2)), lineWidth: 1)
        }
    }
}

struct GOPBlocksCanvas: View, Equatable {
    let layout: GOPBlockLayout

    var body: some View {
        Canvas { context, size in
            for gop in layout.gops {
                layout.draw(gop, isHovered: false, context: context, size: size)
            }
        }
        .drawingGroup()
    }
}
