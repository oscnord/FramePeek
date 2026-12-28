import SwiftUI
import Charts
import FramePeekCore

struct BitrateChartView: View {
    var viewModel: FramePeekViewModel

    // MARK: - Cached Display Samples

    @State private var cachedDisplaySamples: [BitrateSample] = []
    @State private var lastDisplaySamplesInputHash: Int = 0

    // MARK: - Cached Statistics

    @State private var cachedStatistics: BitrateChartStatistics?
    @State private var lastStatisticsInputHash: Int = 0

    // MARK: - Display Settings

    /// Maximum points to render in chart for performance (LTTB downsampling)
    /// Increased when zoomed for better accuracy
    private var maxDisplayPoints: Int {
        if viewModel.visibleTimeRange != nil {
            return viewModel.chartMaxDisplayPointsZoomed
        }
        return viewModel.chartMaxDisplayPoints
    }

    // MARK: - Statistics

    private var statistics: BitrateChartStatistics {
        guard let cachedStatistics, !cachedStatistics.samples.isEmpty else {
            return BitrateChartStatistics(samples: viewModel.samples, stats: viewModel.bitrateStats)
        }
        return cachedStatistics
    }

    private func recomputeStatistics() {
        let inputHash = combineHashValues(viewModel.samples.count, viewModel.samples.first?.id.hashValue ?? 0)
        guard inputHash != lastStatisticsInputHash else { return }
        lastStatisticsInputHash = inputHash
        cachedStatistics = BitrateChartStatistics(samples: viewModel.samples, stats: viewModel.bitrateStats)
    }

    /// Recomputes downsampled display samples only when inputs change
    private func recomputeDisplaySamples() {
        let inputHash = combineHashValues(viewModel.samples.first?.id.hashValue ?? 0, viewModel.visibleTimeRange?.hashValue ?? 0)
        guard inputHash != lastDisplaySamplesInputHash else { return }
        lastDisplaySamplesInputHash = inputHash

        let filteredSamples: [BitrateSample]
        if let range = viewModel.visibleTimeRange {
            filteredSamples = viewModel.samples.filter { range.contains($0.time) }
        } else {
            filteredSamples = viewModel.samples
        }
        cachedDisplaySamples = downsampleLTTB(filteredSamples, targetCount: maxDisplayPoints, x: { $0.time }, y: { $0.bitrate })
    }

    private func combineHashValues(_ a: Int, _ b: Int) -> Int {
        var hasher = Hasher()
        hasher.combine(a)
        hasher.combine(b)
        return hasher.finalize()
    }

    /// Binary search for the nearest sample to a given time. O(log n) vs O(n) linear scan.
    private func nearestSample(to time: Double, in samples: [BitrateSample]) -> BitrateSample? {
        guard !samples.isEmpty else { return nil }

        var lo = 0
        var hi = samples.count - 1
        while lo < hi {
            let mid = (lo + hi) / 2
            if samples[mid].time < time {
                lo = mid + 1
            } else {
                hi = mid
            }
        }

        // lo is now the first index where samples[lo].time >= time
        // Compare with the previous element to find the true nearest
        if lo == 0 { return samples[0] }
        if lo >= samples.count { return samples[samples.count - 1] }

        let before = samples[lo - 1]
        let after = samples[lo]
        return abs(before.time - time) <= abs(after.time - time) ? before : after
    }

    private var yTickStep: Double {
        statistics.niceStep(forMax: statistics.maxBitrateKbps, targetTicks: 7)
    }

    private var xAxisDuration: Double { xAxisDomain.upperBound - xAxisDomain.lowerBound }

    /// X-axis domain with padding for better visibility of start/end points
    private var xAxisDomain: ClosedRange<Double> {
        if let range = viewModel.visibleTimeRange {
            let padding = (range.upperBound - range.lowerBound) * 0.02
            let start = max(0, range.lowerBound - padding)
            return start...(range.upperBound + padding)
        } else {
            let duration = viewModel.videoProblem == nil ? statistics.maxTime : max(statistics.maxTime, viewModel.durationSeconds)
            let padding = min(duration * 0.02, 5.0)
            let start = max(0, -padding)
            return start...(duration + padding)
        }
    }

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.md2) {
            header

            Group {
                if viewModel.samples.isEmpty {
                    emptyState
                } else {
                    chartCard
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(DesignSystem.Padding.lg)
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Spacer(minLength: 0)

            if !viewModel.samples.isEmpty || viewModel.isAnalyzing {
                ViewThatFits(in: .horizontal) {
                    pills(spacing: DesignSystem.Spacing.lg2)
                    pills(spacing: DesignSystem.Spacing.sm)
                    pills(spacing: DesignSystem.Spacing.sm, showsPoints: false)
                }
                .transaction { $0.animation = nil }
            }
        }
        .padding(.horizontal, DesignSystem.Padding.sm)
    }

    private func pills(spacing: CGFloat, showsPoints: Bool = true) -> some View {
        HStack(spacing: spacing) {
            let isLoading = viewModel.samples.isEmpty
            if showsPoints {
                StatPill(title: "Points", value: isLoading ? nil : "\(viewModel.samples.count)", widest: "0000")
            }
            StatPill(title: "Avg", value: isLoading ? nil : statistics.headerAvgText, widest: "00 000 kb/s")
            StatPill(title: "Peak", value: isLoading ? nil : statistics.headerPeakText, widest: "00 000 kb/s")
            StatPill(title: "σ", value: isLoading ? nil : statistics.headerStdDevText, widest: "±0 000")
            StatPill(title: "Span", value: isLoading ? nil : statistics.headerDurationText, widest: "0 000 s")
        }
    }

    // MARK: - Empty

    private var emptyState: some View {
        ZStack {
            RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.xlarge, style: .continuous)
                .fill(DesignSystem.Materials.thin)
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.xlarge, style: .continuous)
                        .strokeBorder(.separator.opacity(0.35), lineWidth: DesignSystem.Borders.thin)
                )

            if viewModel.isAnalyzing {
                VStack(spacing: DesignSystem.Spacing.md2) {
                    SafeProgressView(controlSize: .regular)
                        .frame(width: 32, height: 32)
                    Text("Analyzing frames…")
                        .font(.headline)
                    Text("For long files, choose a larger interval to limit memory usage.")
                        .font(.callout)
                        .foregroundStyle(DesignSystem.Colors.Semantic.secondary)
                }
                .padding()
            } else {
                // Check if file is loaded but can't be analyzed
                if viewModel.extendedInfo != nil {
                    ContentUnavailableView(
                        "Unable to Analyze",
                        systemImage: "exclamationmark.triangle",
                        description: Text("This file was loaded but FramePeek cannot extract bitrate data. The file may be missing video information or use an unsupported format.")
                    )
                    .padding()
                } else {
                    ContentUnavailableView(
                        "No file loaded",
                        systemImage: "waveform.path.ecg",
                        description: Text("Open or drop a video file to inspect bitrate.")
                    )
                    .padding()
                }
            }
        }
    }

    // MARK: - Chart Card

    @ViewBuilder
    private var chartCard: some View {
        @Bindable var viewModel = viewModel
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.xlarge, style: .continuous)
                .fill(DesignSystem.Materials.thin)
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.xlarge, style: .continuous)
                        .strokeBorder(.separator.opacity(0.35), lineWidth: DesignSystem.Borders.thin)
                )

            VStack(spacing: DesignSystem.Spacing.md2) {
                ChartHeaderRow(
                    viewModel: viewModel,
                    visibleTimeRange: $viewModel.visibleTimeRange
                )
                .padding(.horizontal, DesignSystem.Padding.lg)
                .padding(.top, DesignSystem.Padding.lg)

                chart
                    .padding(.horizontal, DesignSystem.Padding.lg)
                    .padding(.bottom, DesignSystem.Padding.md)

                if viewModel.isGeneratingThumbnails {
                    KeyframeLoadingView(
                        message: "Generating thumbnails...",
                        isExtracting: false,
                        onCancel: {
                            viewModel.cancelThumbnailGeneration()
                        }
                    )
                    .padding(.horizontal, DesignSystem.Padding.lg)
                    .padding(.bottom, DesignSystem.Padding.lg)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if !viewModel.keyframeThumbs.isEmpty {
                    KeyframeThumbnailStrip(
                        thumbs: viewModel.keyframeThumbs,
                        totalKeyframes: viewModel.keyframeThumbs.count,
                        hoveredKeyframeTime: $viewModel.hoveredKeyframeTime,
                        visibleTimeRange: viewModel.visibleTimeRange,
                        frameRate: viewModel.effectiveFPS
                    )
                    .padding(.horizontal, DesignSystem.Padding.sm)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }

            if viewModel.isAnalyzing {
                loadingBadge
                    .padding(DesignSystem.Padding.lg)
                    .allowsHitTesting(false)
            }
        }
    }

    private var chart: some View {
        Chart {
            ForEach(cachedDisplaySamples) { sample in
                AreaMark(
                    x: .value("Time (s)", sample.time),
                    y: .value("Bitrate (kbps)", sample.bitrate / 1000.0)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: viewModel.isAnalyzing ? [
                            DesignSystem.Colors.Chart.primaryAreaTopAnalyzing,
                            DesignSystem.Colors.Chart.primaryAreaBottomAnalyzing
                        ] : [
                            DesignSystem.Colors.Chart.primaryAreaTop,
                            DesignSystem.Colors.Chart.primaryAreaBottom
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.linear)

                LineMark(
                    x: .value("Time (s)", sample.time),
                    y: .value("Bitrate (kbps)", sample.bitrate / 1000.0)
                )
                .foregroundStyle(viewModel.isAnalyzing ? DesignSystem.Colors.Chart.primaryAnalyzing : DesignSystem.Colors.Chart.primary)
                .interpolationMethod(.linear)
                .lineStyle(StrokeStyle(lineWidth: DesignSystem.Borders.medium))
            }

            if !viewModel.samples.isEmpty {
                RuleMark(xStart: .value("Start", xAxisDomain.lowerBound), xEnd: .value("End", statistics.maxTime), y: .value("Avg", statistics.avgBitrateKbps))
                    .foregroundStyle(DesignSystem.Colors.Chart.averageOpacity)
                    .lineStyle(StrokeStyle(lineWidth: DesignSystem.Borders.thin, dash: [6, 4]))
                    .annotation(position: .trailing, alignment: .leading) {
                        Text("avg")
                            .font(.caption2)
                            .foregroundStyle(DesignSystem.Colors.Chart.average)
                            .padding(.horizontal, DesignSystem.Padding.sm)
                            .background(DesignSystem.Materials.ultraThin)
                            .clipShape(RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.small, style: .continuous))
                    }
            }
        }
        .chartYScale(domain: 0...(statistics.maxBitrateKbps * 1.1))
        .chartXScale(domain: xAxisDomain)
        .chartXAxis { timeAxisMarks(duration: xAxisDuration) }
        .chartYAxis {
            AxisMarks(position: .leading, values: .stride(by: yTickStep)) { value in
                AxisGridLine().foregroundStyle(DesignSystem.Colors.Chart.gridY)
                AxisTick().foregroundStyle(DesignSystem.Colors.Chart.axisTick)
                AxisValueLabel {
                    if let b = value.as(Double.self) {
                        Text("\(b, specifier: "%.0f")")
                            .foregroundStyle(DesignSystem.Colors.Chart.axisLabel)
                    }
                }
            }
        }
        .chartPlotStyle { plot in
            plot
                .background(DesignSystem.Colors.Chart.background)
                .clipShape(RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.large, style: .continuous))
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                if let plot = proxy.plotFrame.map({ geo[$0] }) {
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .onContinuousHover { phase in
                            switch phase {
                            case .active(let location): hover(at: time(at: location, in: plot, proxy: proxy))
                            case .ended: hover(at: nil)
                            }
                        }
                        .onTapGesture { location in
                            guard let time = time(at: location, in: plot, proxy: proxy) else { return }
                            PlayerViewModelManager.shared.seekToTime(time)
                        }
                        .accessibilityAddTraits(.isButton)

                    ChartHoverLines(viewModel: viewModel, proxy: proxy, plot: plot)
                    ChartPlayhead(proxy: proxy, plot: plot)
                }
            }
        }
        .frame(minHeight: 400)
        .onAppear { recomputeDisplaySamples(); recomputeStatistics() }
        .onChange(of: viewModel.samples.first?.id) { _, _ in recomputeDisplaySamples(); recomputeStatistics() }
        .onChange(of: viewModel.visibleTimeRange) { _, _ in recomputeDisplaySamples() }
    }

    // MARK: - Overlay

    private func time(at location: CGPoint, in plot: CGRect, proxy: ChartProxy) -> Double? {
        guard (plot.minX...plot.maxX).contains(location.x) else { return nil }
        return proxy.value(atX: location.x - plot.minX)
    }

    private func hover(at time: Double?) {
        viewModel.hoveredSample = time.flatMap { nearestSample(to: $0, in: cachedDisplaySamples) }
        viewModel.hoveredTimestamp = time
    }

    private var loadingBadge: some View {
        HStack(spacing: DesignSystem.Spacing.md) {
            SafeProgressView(controlSize: .small)
                .frame(width: 16, height: 16)

            Text("Analyzing…")
                .font(.caption)
                .fontWeight(.semibold)

            Text("\(viewModel.samples.count) pts")
                .font(.caption2)
                .foregroundStyle(DesignSystem.Colors.Semantic.secondary)
        }
        .padding(.vertical, DesignSystem.Padding.sm2)
        .padding(.horizontal, DesignSystem.Padding.md3)
        .background(DesignSystem.Materials.regular)
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.panel, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.panel, style: .continuous)
                .strokeBorder(.separator.opacity(0.35), lineWidth: DesignSystem.Borders.thin)
        )
        .shadow(radius: 4)
    }
}

/// Drawn above the chart, so that hovering does not rebuild it
private struct ChartHoverLines: View {
    let viewModel: FramePeekViewModel
    let proxy: ChartProxy
    let plot: CGRect

    var body: some View {
        ZStack {
            line(at: viewModel.hoveredTimestamp)
                .stroke(DesignSystem.Colors.Chart.hoveredLine, style: StrokeStyle(lineWidth: DesignSystem.Borders.medium, dash: [4, 4]))
            line(at: viewModel.hoveredKeyframeTime)
                .stroke(DesignSystem.Colors.Chart.keyframeOpacity, lineWidth: DesignSystem.Borders.thick)
        }
        .allowsHitTesting(false)
    }

    private func line(at time: Double?) -> Path {
        Path { path in
            guard let time, let x = proxy.position(forX: time), (0...plot.width).contains(x) else { return }
            path.move(to: CGPoint(x: plot.minX + x, y: plot.minY))
            path.addLine(to: CGPoint(x: plot.minX + x, y: plot.maxY))
        }
    }
}

/// Marks the player's position without rebuilding the chart below it
private struct ChartPlayhead: View {
    let proxy: ChartProxy
    let plot: CGRect

    var body: some View {
        if let time = PlayerViewModelManager.shared.currentPlaybackTime,
           let x = proxy.position(forX: time), (0...plot.width).contains(x) {
            Rectangle()
                .fill(.blue.opacity(0.8))
                .frame(width: DesignSystem.Borders.thick, height: plot.height)
                .position(x: plot.minX + x, y: plot.midY)
                .allowsHitTesting(false)
        }
    }
}

#Preview {
    BitrateChartView(viewModel: FramePeekViewModel())
}
