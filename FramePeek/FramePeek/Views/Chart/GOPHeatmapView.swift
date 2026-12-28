import SwiftUI
import FramePeekCore

struct GOPHeatmapView: View {
    let segments: [GOPSegment]
    let domainSeconds: Double
    let visibleTimeRange: ClosedRange<Double>?
    var viewModel: FramePeekViewModel
    let onGOPSelect: (Int) -> Void

    // Held, not read, by this view's body: moving the pointer must not rebuild it
    @State private var hover = GOPHover()
    @State private var containerSize: CGSize = .zero

    // Cached so that body evaluations don't scan all segments
    @State private var blocks: [DisplayGOP] = []
    @State private var averageDuration: Double = 1.0

    private var effectiveDomain: ClosedRange<Double> {
        visibleTimeRange ?? 0...domainSeconds
    }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {
            if visibleTimeRange != nil {
                GOPMiniMapView(segments: segments, domainSeconds: domainSeconds, visibleTimeRange: visibleTimeRange, averageDuration: averageDuration)
                    .equatable()
                    .frame(height: GOPHeatmapConfig.miniMapHeight)
                    .padding(.horizontal, DesignSystem.Padding.md)
                    .padding(.bottom, DesignSystem.Spacing.sm)
            }

            mainHeatmapView
                .frame(height: GOPHeatmapConfig.rowHeight)
                .padding(.horizontal, DesignSystem.Padding.md)

            GOPTimeAxisView(domainStart: effectiveDomain.lowerBound, domainEnd: effectiveDomain.upperBound)
                .equatable()
                .frame(height: 24)
                .padding(.horizontal, DesignSystem.Padding.md)
                .padding(.top, DesignSystem.Spacing.xs)
        }
        .overlay(alignment: .topLeading) {
            GOPHeatmapTooltip(hover: hover, containerSize: containerSize)
        }
        .background(
            GeometryReader { geo in
                Color.clear.onAppear { containerSize = geo.size }
                    .onChange(of: geo.size) { _, newSize in containerSize = newSize }
            }
        )
        .gesture(zoomGesture)
        .gesture(panGesture)
        .onChange(of: segments, initial: true) {
            averageDuration = averageGOPDuration(of: segments)
            updateBlocks()
        }
        .onChange(of: visibleTimeRange) { updateBlocks() }
    }

    private func updateBlocks() {
        blocks = displayGOPs(
            of: segments,
            in: effectiveDomain,
            maxCount: GOPHeatmapConfig.maxDisplayGOPs,
            averageDuration: averageDuration
        )
        viewModel.preloadFrameDetailsForVisibleGOPs(indices: blocks.flatMap(\.originalIndices))
    }

    // MARK: - Main Heatmap View

    private var mainHeatmapView: some View {
        let layout = GOPBlockLayout(
            gops: blocks,
            domain: effectiveDomain,
            maxFrames: max(1, blocks.map(\.frameCount).max() ?? 1),
            selectedIndex: viewModel.selectedGOPIndex
        )

        return GeometryReader { geo in
            let width = geo.size.width

            ZStack(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    GOPBlocksCanvas(layout: layout)
                        .equatable()
                    GOPHoverHighlight(layout: layout, hover: hover, width: width)
                }
                .frame(height: GOPHeatmapConfig.rowHeight)
                .compositingGroup()

                interactionLayer(width: width)

                if let selectedIndex = viewModel.selectedGOPIndex,
                   let gop = blocks.first(where: { $0.originalIndices.contains(selectedIndex) }) {
                    selectionIndicator(for: gop, width: width)
                }

                GOPSyncLine(viewModel: viewModel, domain: effectiveDomain, size: geo.size)
            }
        }
    }

    private func interactionLayer(width: CGFloat) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .pointerStyle(.link)
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    handleHover(at: location, width: width)
                case .ended:
                    hover.gop = nil
                }
            }
            .onTapGesture {
                if let gop = hover.gop {
                    onGOPSelect(gop.originalIndices.lowerBound)
                }
            }
            .accessibilityAddTraits(.isButton)
    }

    /// Accent bar and stem above the selected block
    private func selectionIndicator(for gop: DisplayGOP, width: CGFloat) -> some View {
        let domain = effectiveDomain
        let domainDuration = max(0.001, domain.upperBound - domain.lowerBound)
        let startRatio = max(0, (gop.startTime - domain.lowerBound) / domainDuration)
        let endRatio = min(1, (gop.endTime - domain.lowerBound) / domainDuration)
        let x = CGFloat(startRatio) * width
        let w = max(GOPHeatmapConfig.minGOPWidth, CGFloat(endRatio - startRatio) * width)

        return VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.accentColor)
                .frame(width: w, height: 4)

            Rectangle()
                .fill(Color.accentColor.opacity(0.3))
                .frame(width: 2, height: GOPHeatmapConfig.labelHeight - 4)
        }
        .offset(x: x, y: 0)
        .allowsHitTesting(false)
    }

    // MARK: - Interactions

    private func handleHover(at location: CGPoint, width: CGFloat) {
        // The tooltip is placed in the container, which has a margin around the blocks
        hover.location = CGPoint(x: location.x + DesignSystem.Padding.md, y: location.y)
        let domain = effectiveDomain
        let domainDuration = max(0.001, domain.upperBound - domain.lowerBound)
        let time = domain.lowerBound + Double(location.x / width) * domainDuration
        let gop = blocks.blockIndex(at: time).map { blocks[$0] }

        // An unchanged write would still rebuild the highlight
        if hover.gop != gop {
            hover.gop = gop
        }
    }

    private var zoomGesture: some Gesture {
        MagnifyGesture()
            .onEnded { value in
                zoom(by: value.magnification)
            }
    }

    private func zoom(by magnification: CGFloat) {
        let fullDuration = domainSeconds
        let range = viewModel.visibleTimeRange ?? 0...fullDuration
        let center = (range.lowerBound + range.upperBound) / 2
        let minWidth = fullDuration * 0.01
        let newWidth = (range.upperBound - range.lowerBound) / magnification
        let clampedWidth = max(minWidth, min(fullDuration, newWidth))
        let newStart = max(0, center - clampedWidth / 2)
        let newEnd = min(fullDuration, center + clampedWidth / 2)
        guard newEnd - newStart >= minWidth else { return }
        show(newStart...newEnd)
    }

    private var panGesture: some Gesture {
        DragGesture(minimumDistance: 20)
            .onEnded { value in
                pan(by: value.translation.width)
            }
    }

    private func pan(by translation: CGFloat) {
        guard let range = viewModel.visibleTimeRange else { return }

        let domain = effectiveDomain
        let domainDuration = max(0.001, domain.upperBound - domain.lowerBound)
        let timeDelta = Double(translation / containerSize.width) * domainDuration

        let newStart = max(0, range.lowerBound - timeDelta)
        let newEnd = min(domainSeconds, range.upperBound - timeDelta)

        // A pan that would run past either end does nothing
        let rangeWidth = range.upperBound - range.lowerBound
        guard abs((newEnd - newStart) - rangeWidth) < 0.001 else { return }
        show(newStart...newEnd)
    }

    private func show(_ range: ClosedRange<Double>) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
            viewModel.visibleTimeRange = range
        }
    }
}
