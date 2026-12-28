import SwiftUI

/// What is under the pointer. Only the views that read it are rebuilt when the pointer moves.
@Observable
final class GOPHover {
    var gop: DisplayGOP?
    var location: CGPoint = .zero
}

/// Draws the hovered block again, lit, over the block canvas. The canvas is left alone: the area
/// around the block is cut out of it and everything in that area is redrawn here.
/// Needs a `compositingGroup` around it and the canvas.
struct GOPHoverHighlight: View {
    let layout: GOPBlockLayout
    let hover: GOPHover
    let width: CGFloat

    var body: some View {
        if let (index, area) = hoveredArea {
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(.black)
                    .frame(width: area.width, height: area.height)
                    .offset(x: area.minX, y: area.minY)
                    .blendMode(.destinationOut)

                Canvas { context, size in
                    var context = context
                    context.clip(to: Path(area))
                    for neighbour in indices(reaching: area, from: index, size: size) {
                        layout.draw(layout.gops[neighbour], isHovered: neighbour == index, context: context, size: size)
                    }
                }
                .drawingGroup()
            }
            .allowsHitTesting(false)
        }
    }

    private var hoveredArea: (Int, CGRect)? {
        guard let gop = hover.gop,
              let index = layout.gops.blockIndex(at: gop.startTime),
              layout.gops[index] == gop else { return nil }
        let size = CGSize(width: width, height: GOPHeatmapConfig.rowHeight)
        guard let rect = layout.rect(of: gop, in: size) else { return nil }
        // Whole points, so that the cut leaves no seam, with room for the border
        let area = rect.insetBy(dx: -1, dy: -1).integral.intersection(CGRect(origin: .zero, size: size))
        return (index, area)
    }

    /// Narrow blocks overlap, and hatching and borders reach a few points past a block
    private func indices(reaching area: CGRect, from index: Int, size: CGSize) -> ClosedRange<Int> {
        var first = index
        while first > 0, let rect = layout.rect(of: layout.gops[first - 1], in: size), rect.maxX + 4 > area.minX {
            first -= 1
        }
        var last = index
        while last < layout.gops.count - 1, let rect = layout.rect(of: layout.gops[last + 1], in: size), rect.minX - 1 < area.maxX {
            last += 1
        }
        return first...last
    }
}

/// Line at the time hovered in another chart
struct GOPSyncLine: View {
    var viewModel: FramePeekViewModel
    let domain: ClosedRange<Double>
    let size: CGSize

    var body: some View {
        if let time = viewModel.hoveredTimestamp, domain.contains(time) {
            let ratio = (time - domain.lowerBound) / max(0.001, domain.upperBound - domain.lowerBound)

            Rectangle()
                .fill(DesignSystem.Colors.Chart.hoveredLine)
                .frame(width: 2, height: size.height)
                .offset(x: CGFloat(ratio) * size.width - 1)
                .allowsHitTesting(false)
        }
    }
}
