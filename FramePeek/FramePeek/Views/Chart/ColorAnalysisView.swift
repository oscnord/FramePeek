import SwiftUI
import AVFoundation
import FramePeekCore

struct ColorAnalysisView: View {
    var viewModel: FramePeekViewModel
    var playerManager = PlayerViewModelManager.shared

    @AppStorage("waveformScale") private var waveformScaleRaw: String = WaveformScale.percentage.rawValue
    @AppStorage("vectorscopeShowReferenceBoxes") private var showReferenceBoxes: Bool = true
    @AppStorage("generateWaveformData") private var generateWaveformData: Bool = true
    @AppStorage("generateVectorscopeData") private var generateVectorscopeData: Bool = true

    private var displaySamples: [ColorSample] {
        guard let range = viewModel.visibleTimeRange else { return viewModel.colorSamples }
        return viewModel.colorSamples.filter { range.contains($0.time) }
    }

    private var waveformScale: WaveformScale {
        WaveformScale(rawValue: waveformScaleRaw) ?? .percentage
    }

    // MARK: - HDR Detection

    private var isHDRContent: Bool {
        viewModel.hdrContentType.isHDR
    }

    private var isDolbyVision: Bool {
        viewModel.hdrContentType == .dolbyVision
    }

    // MARK: - Aggregated Statistics

    private var aggregatedStats: AggregatedColorStats? {
        viewModel.aggregatedColorStats
    }

    var body: some View {
        if viewModel.isFileUnanalyzable {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: 0) {
                headerSection

                if viewModel.isAnalyzingColor {
                    loadingSection
                } else if viewModel.colorSamples.isEmpty {
                    emptySection
                } else {
                    contentSection
                }
            }
            .card()
            .padding(DesignSystem.Padding.lg)
            .task {
                // Detect HDR type when view appears
                await viewModel.detectHDRType()
            }
        }
    }

    private var headerSection: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs) {
                HStack(spacing: DesignSystem.Spacing.sm) {
                    Text("Color Analysis")
                        .font(.headline)
                    
                    if isHDRContent {
                        hdrBadge
                    }
                }
                
                if !viewModel.colorSamples.isEmpty {
                    Text("Color metrics, scopes, and distribution")
                        .font(.caption2)
                        .foregroundStyle(DesignSystem.Colors.Semantic.secondary)
                }
            }
            Spacer()

            if !viewModel.isAnalyzingColor && viewModel.colorSamples.isEmpty {
                Button {
                    if let url = viewModel.currentVideoURL {
                        let asset = AVAssetLoader.asset(at: url)
                        viewModel.startColorAnalysis(asset: asset)
                    }
                } label: {
                    HStack {
                        Image(systemName: "play.circle")
                        Text("Analyze")
                    }
                }
            }
        }
        .padding(.horizontal, DesignSystem.Padding.lg)
        .padding(.top, DesignSystem.Padding.lg)
        .padding(.bottom, DesignSystem.Padding.md)
    }
    
    private var hdrBadge: some View {
        Text(viewModel.hdrContentType.displayName)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(isDolbyVision ? Color.purple : Color.orange)
            )
    }

    private var loadingSection: some View {
        HStack {
            Spacer()
            LoadingView(
                message: String(localized: "Analyzing..."),
                progress: viewModel.colorAnalysisProgress
            )
            Spacer()
        }
        .padding(.vertical, DesignSystem.Padding.lg)
    }

    private var emptySection: some View {
        EmptyState(
            icon: "waveform.and.magnifyingglass",
            title: "Click Analyze to start color analysis",
            hint: generateWaveformData || generateVectorscopeData ? "Includes waveform, vectorscope, and color metrics" : nil
        )
        .padding(.vertical, DesignSystem.Padding.xxl)
    }

    @ViewBuilder
    private var contentSection: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.lg2) {
            if isHDRContent {
                hdrWarningBanner
            }
            
            if let stats = aggregatedStats {
                colorMetricsSection(stats: stats)
            }
            
            // Scopes section (Waveform & Vectorscope)
            if generateWaveformData || generateVectorscopeData {
                ScopesSectionView(
                    viewModel: viewModel,
                    playerManager: playerManager,
                    waveformScale: waveformScale,
                    showReferenceBoxes: showReferenceBoxes,
                    generateWaveformData: generateWaveformData,
                    generateVectorscopeData: generateVectorscopeData,
                    isHDRContent: isHDRContent,
                    isDolbyVision: isDolbyVision
                )
            }

            chartsSection
        }
        .padding(.horizontal, DesignSystem.Padding.lg)
        .padding(.bottom, DesignSystem.Padding.lg)
    }
    
    // MARK: - Metrics Section
    
    @ViewBuilder
    private func colorMetricsSection(stats: AggregatedColorStats) -> some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            Text("Color Metrics")
                .font(.sectionTitle)
                .foregroundStyle(.primary)

            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible()),
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: DesignSystem.Spacing.md) {
                MetricTile(
                    title: String(localized: "Luminance"),
                    value: String(format: "%.1f%%", stats.luminanceAvg * 100),
                    detail: String(format: String(localized: "%.0f%% - %.0f%%"), stats.luminanceMin * 100, stats.luminanceMax * 100),
                    icon: "sun.max"
                )
                
                MetricTile(
                    title: String(localized: "Contrast"),
                    value: formatContrastRatio(stats.contrastRatio),
                    icon: "circle.lefthalf.filled"
                )
                
                MetricTile(
                    title: String(localized: "Saturation"),
                    value: String(format: "%.0f%%", stats.saturationAvg * 100),
                    icon: "paintpalette"
                )
                
                if let cctAvg = stats.cctAvg, !isHDRContent {
                    MetricTile(
                        title: String(localized: "CCT"),
                        value: String(format: "%.0f K", cctAvg),
                        detail: cctDescription(cctAvg),
                        icon: "thermometer"
                    )
                } else {
                    MetricTile(
                        title: String(localized: "CCT"),
                        value: isHDRContent ? "N/A" : "-",
                        detail: isHDRContent ? String(localized: "HDR") : nil,
                        icon: "thermometer"
                    )
                }
            }
        }
    }
    
    private func formatContrastRatio(_ ratio: Double) -> String {
        if ratio >= 1000 {
            return String(format: "%.1fK:1", ratio / 1000)
        } else if ratio >= 100 {
            return String(format: "%.0f:1", ratio)
        } else {
            return String(format: "%.1f:1", ratio)
        }
    }
    
    private func cctDescription(_ cct: Double) -> String? {
        if cct < 3500 {
            return String(localized: "Warm")
        } else if cct < 5000 {
            return String(localized: "Neutral")
        } else if cct < 6500 {
            return String(localized: "Daylight")
        } else {
            return String(localized: "Cool")
        }
    }

    private var chartsSection: some View {
        let samples = displaySamples
        let timeRange = (samples.first?.time ?? 0)...(samples.last?.time ?? 1)

        return VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            Text("Timeline")
                .font(.sectionTitle)

            VStack(spacing: DesignSystem.Spacing.md * 3) {
                ColorTimelineChart(
                    title: "Brightness",
                    points: samples.map { .init(time: $0.time, value: $0.brightness) },
                    timeRange: timeRange,
                    valueRange: 0...1,
                    color: .yellow,
                    label: { $0.formatted(.number.precision(.fractionLength(2))) }
                )
                .overlay(alignment: .topTrailing) {
                    if isHDRContent {
                        hdrChartWarning
                    }
                }

                if !isHDRContent {
                    temperatureChart(samples, timeRange: timeRange)
                }
            }
        }
    }

    @ViewBuilder
    private func temperatureChart(_ samples: [ColorSample], timeRange: ClosedRange<Double>) -> some View {
        let points = samples.compactMap { sample in
            sample.colorTemperature.map { ColorTimelineChart.Point(time: sample.time, value: $0) }
        }

        if points.isEmpty {
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
                Text("Color Temperature")
                    .font(.sectionTitle)
                Text("No color temperature data available")
                    .font(.caption)
                    .foregroundStyle(DesignSystem.Colors.Semantic.secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
            }
        } else {
            ColorTimelineChart(
                title: "Color Temperature",
                points: points,
                timeRange: timeRange,
                valueRange: temperatureRange(of: points),
                color: DesignSystem.Colors.Chart.primary,
                label: { "\(Int($0))K" }
            )
        }
    }

    /// Leaves out the extremes, unless there is nothing else
    private func temperatureRange(of points: [ColorTimelineChart.Point]) -> ClosedRange<Double> {
        let values = points.map(\.value)
        guard let lowest = values.min(), let highest = values.max() else { return 3000...8000 }
        let padding = max((highest - lowest) * 0.1, 50)
        let range = (lowest - padding)...(highest + padding)
        let usual = range.clamped(to: 2500...10000)
        return usual.lowerBound < usual.upperBound ? usual : range
    }

    // MARK: - Subviews

    private var hdrWarningBanner: some View {
        HStack(spacing: DesignSystem.Spacing.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(isDolbyVision ? String(localized: "Dolby Vision Content") : String(localized: "HDR Content"))
                    .font(.sectionTitle)
                Text(String(localized: "Some analysis features are limited. Color temperature is unavailable. Scopes show tone-mapped representation."))
                    .font(.caption)
                    .foregroundStyle(DesignSystem.Colors.Semantic.secondary)
                
                if let dvConfig = viewModel.dolbyVisionConfig {
                    Text("Profile \(dvConfig.profile) • Level \(dvConfig.level) • \(dvConfig.codecString)")
                        .font(.caption2)
                        .fontWeight(.medium)
                        .foregroundStyle(.purple)
                }
            }
            Spacer()
        }
        .padding(DesignSystem.Padding.md)
        .tinted(.orange, radius: DesignSystem.CornerRadius.large, border: 0.3)
    }

    private var hdrChartWarning: some View {
        Image(systemName: "info.circle.fill")
            .font(.caption)
            .foregroundStyle(.orange.opacity(0.7))
            .padding(DesignSystem.Padding.xs)
            .help(String(localized: "Data from tone-mapped representation"))
    }
}
