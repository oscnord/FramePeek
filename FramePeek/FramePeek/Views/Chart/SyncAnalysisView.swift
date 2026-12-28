import SwiftUI
import Charts
import FramePeekCore

struct SyncAnalysisView: View {
    @Environment(\.openWindow) private var openWindow
    var viewModel: FramePeekViewModel
    @State private var showFrameIntervalInfoPopover = false

    private var timing: FrameTiming? { viewModel.frameTiming }

    private var chartTimeRange: ClosedRange<Double> {
        viewModel.visibleTimeRange ?? (0...max(viewModel.durationSeconds, 0.1))
    }

    private func intervalText(_ ms: Double) -> String {
        ms < 1000
            ? "\(ms.formatted(.number.precision(.fractionLength(1)))) ms"
            : "\((ms / 1000).formatted(.number.precision(.fractionLength(1)))) s"
    }

    private func clock(_ seconds: Double) -> String {
        Duration.seconds(seconds.rounded()).formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }

    private var frameRateInfo: String {
        if let metadataFrameRate = viewModel.extendedInfo?.frameRate,
           metadataFrameRate != "N/A",
           !metadataFrameRate.isEmpty {
            return metadataFrameRate
        }

        guard let result = viewModel.syncAnalysisResult,
              let avgInterval = result.averageVideoFrameInterval,
              avgInterval > 0 else { return "N/A" }
        let fps = 1.0 / avgInterval
        return String(format: "%.2f fps", fps)
    }

    private var frameRateMode: String {
        guard let result = viewModel.syncAnalysisResult else { return "N/A" }
        return result.isVariableFrameRate ? "VFR" : "CFR"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection

            if viewModel.isAnalyzingSync {
                contentSection(.placeholder(audioTracks: viewModel.extendedInfo?.audioTracks.count ?? 1)).placeholder(true)
            } else if let result = viewModel.syncAnalysisResult {
                contentSection(result)
            } else {
                emptySection
            }
        }
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.xlarge, style: .continuous)
                .fill(DesignSystem.Materials.thin)
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.xlarge, style: .continuous)
                        .strokeBorder(.separator.opacity(0.35), lineWidth: DesignSystem.Borders.thin)
                )
        )
        .padding(DesignSystem.Padding.lg)
    }

    private var headerSection: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs) {
                Text("Audio/Video Sync")
                    .font(.headline)
                if viewModel.syncAnalysisResult != nil || viewModel.isAnalyzingSync {
                    Text("Measures timing alignment between audio and video tracks")
                        .font(.caption2)
                        .foregroundStyle(DesignSystem.Colors.Semantic.secondary)
                }
            }
            Spacer()
            if viewModel.syncAnalysisResult != nil || viewModel.isAnalyzingSync {
                // Keeps its place while loading, so that the text beside it does not wrap later
                syncStatusBadge(viewModel.syncAnalysisResult?.overallSyncStatus ?? .inSync)
                    .opacity(viewModel.syncAnalysisResult == nil ? 0 : 1)
                    .accessibilityHidden(viewModel.syncAnalysisResult == nil)
            }
        }
        .padding(.horizontal, DesignSystem.Padding.lg)
        .padding(.top, DesignSystem.Padding.lg)
        .padding(.bottom, DesignSystem.Padding.md)
    }

    private var emptySection: some View {
        Text("No sync data available")
            .font(.subheadline)
            .foregroundStyle(DesignSystem.Colors.Semantic.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, DesignSystem.Padding.xxl)
    }

    @ViewBuilder
    private func contentSection(_ result: SyncAnalysisResult) -> some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.lg2) {
            primaryMetricsSection(result)

            secondaryMetricsSection(result)

            if timing != nil || viewModel.isAnalyzingSync {
                frameTimingChartSection
            }
        }
        .padding(.horizontal, DesignSystem.Padding.lg)
        .padding(.bottom, DesignSystem.Padding.lg)
    }

    @ViewBuilder
    private func syncStatusBadge(_ status: SyncStatus) -> some View {
        let (color, icon) = statusAppearance(status)
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption2)
            Text(status.displayName)
                .font(.caption)
                .fontWeight(.medium)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.15))
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .strokeBorder(color.opacity(0.4), lineWidth: DesignSystem.Borders.thin)
        )
    }

    private func statusAppearance(_ status: SyncStatus) -> (Color, String) {
        switch status {
        case .inSync:
            return (.green, "checkmark.circle.fill")
        case .minorOffset:
            return (.yellow, "exclamationmark.circle.fill")
        case .significantOffset:
            return (.orange, "exclamationmark.triangle.fill")
        case .durationMismatch:
            return (.red, "clock.badge.exclamationmark.fill")
        case .noAudio:
            return (.secondary, "speaker.slash.fill")
        case .noVideo:
            return (.secondary, "video.slash.fill")
        case .analysisError:
            return (.red, "xmark.circle.fill")
        }
    }

    @ViewBuilder
    private func primaryMetricsSection(_ result: SyncAnalysisResult) -> some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            Text("Sync Metrics")
                .unredacted()
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.primary)

            if result.audioTracks.isEmpty {
                Text("No audio tracks found")
                    .font(.caption)
                    .foregroundStyle(DesignSystem.Colors.Semantic.secondary)
                    .padding(.vertical, DesignSystem.Padding.sm)
            } else if result.audioTracks.count == 1, let track = result.audioTracks.first {
            HStack(spacing: DesignSystem.Spacing.md) {
                primaryMetricCard(
                    title: "A/V Sync Offset",
                        value: String(format: "%.1f ms", track.syncOffsetMs),
                        subtitle: track.syncOffsetMs > 0 ? "audio ahead" : (track.syncOffsetMs < 0 ? "video ahead" : "in sync"),
                        isHighlighted: abs(track.syncOffsetMs) > 40,
                        icon: abs(track.syncOffsetMs) > 40 ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
                )

                primaryMetricCard(
                    title: "Duration Δ",
                        value: String(format: "%.1f ms", track.durationDifferenceMs),
                        subtitle: abs(track.durationDifferenceMs) < 1 ? "identical" : nil,
                        isHighlighted: abs(track.durationDifferenceMs) > 100,
                        icon: abs(track.durationDifferenceMs) > 100 ? "clock.badge.exclamationmark.fill" : "checkmark.circle.fill"
                    )
                }
            } else {
                compactTracksView(result)
            }
        }
    }

    @ViewBuilder
    private func compactTracksView(_ result: SyncAnalysisResult) -> some View {
        VStack(spacing: DesignSystem.Spacing.xs) {
            ForEach(Array(result.audioTracks.enumerated()), id: \.element.trackIndex) { _, track in
                compactTrackRow(track: track, trackInfo: getAudioTrackInfo(for: track.trackIndex))
            }
        }
    }

    @ViewBuilder
    private func compactTrackRow(track: AudioTrackSyncInfo, trackInfo: AudioTrackInfo?) -> some View {
        HStack(spacing: DesignSystem.Spacing.sm) {
            HStack(spacing: DesignSystem.Spacing.xs) {
                Image(systemName: "waveform")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(trackInfo != nil ? "Track \(trackInfo!.index)" : "Track \(track.trackIndex + 1)")
                    .font(.subheadline)
                    .fontWeight(.medium)
                if let info = trackInfo {
                    Text("• \(info.codecDisplayName)")
                        .font(.caption)
                        .foregroundStyle(DesignSystem.Colors.Semantic.secondary)
                }
            }

            Spacer()

            HStack(spacing: DesignSystem.Spacing.md) {
                compactMetric(
                    label: "Offset",
                    value: String(format: "%.1f ms", track.syncOffsetMs),
                    subtitle: track.syncOffsetMs > 0 ? "audio ahead" : (track.syncOffsetMs < 0 ? "video ahead" : "in sync"),
                    isHighlighted: abs(track.syncOffsetMs) > 40
                )

                compactMetric(
                    label: "Duration Δ",
                    value: String(format: "%.1f ms", track.durationDifferenceMs),
                    isHighlighted: abs(track.durationDifferenceMs) > 100
                )
            }
        }
        .padding(.horizontal, DesignSystem.Padding.md)
        .padding(.vertical, DesignSystem.Padding.sm)
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.medium, style: .continuous)
                .fill(DesignSystem.Materials.ultraThin)
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.medium, style: .continuous)
                        .strokeBorder(.separator.opacity(0.2), lineWidth: DesignSystem.Borders.thin)
                )
        )
    }

    @ViewBuilder
    private func compactMetric(label: String, value: String, subtitle: String? = nil, isHighlighted: Bool = false) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(DesignSystem.Colors.Semantic.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(.caption, design: .monospaced))
                    .fontWeight(.medium)
                    .foregroundStyle(isHighlighted ? .orange : .primary)
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(isHighlighted ? .orange.opacity(0.8) : DesignSystem.Colors.Semantic.secondary)
                }
            }
        }
    }

    private func getAudioTrackInfo(for trackIndex: Int) -> AudioTrackInfo? {
        guard let audioTracks = viewModel.extendedInfo?.audioTracks,
              trackIndex < audioTracks.count else {
            return nil
        }
        return audioTracks[trackIndex]
    }

    @ViewBuilder
    private func secondaryMetricsSection(_ result: SyncAnalysisResult) -> some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            Text("Track Information")
                .unredacted()
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.primary)

            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: DesignSystem.Spacing.md) {
                metricCard(
                    title: "Frame Rate",
                    value: frameRateInfo,
                    subtitle: frameRateMode,
                    isHighlighted: viewModel.syncAnalysisResult?.isVariableFrameRate ?? false
                )

                metricCard(
                    title: "Video Duration",
                    value: formatDuration(result.videoDuration)
                )

                if result.audioTracks.count == 1, let track = result.audioTracks.first {
                metricCard(
                    title: "Audio Duration",
                        value: formatDuration(track.audioDuration)
                    )
                } else {
                    metricCard(
                        title: "Audio Tracks",
                        value: "\(result.audioTracks.count)"
                    )
                }

                metricCard(
                    title: "Frames Analyzed",
                    value: "\(result.videoFrameCount.formatted())"
                )
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
    }

    @ViewBuilder
    private func primaryMetricCard(title: String, value: String, subtitle: String? = nil, isHighlighted: Bool = false, icon: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            HStack(spacing: DesignSystem.Spacing.xs) {
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.caption2)
                        .foregroundStyle(viewModel.isAnalyzingSync ? Color.secondary : isHighlighted ? .orange : .green)
                }
                Text(title)
                    .unredacted()
                    .font(.caption)
                    .foregroundStyle(DesignSystem.Colors.Semantic.secondary)
            }

            HStack(alignment: .firstTextBaseline, spacing: DesignSystem.Spacing.xs) {
                Text(value)
                    .font(.system(.title3, design: .monospaced))
                    .fontWeight(.semibold)
                    .foregroundStyle(isHighlighted ? .orange : .primary)

                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(isHighlighted ? .orange.opacity(0.8) : DesignSystem.Colors.Semantic.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignSystem.Padding.md)
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.medium, style: .continuous)
                .fill(DesignSystem.Materials.ultraThin)
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.medium, style: .continuous)
                        .strokeBorder(isHighlighted ? .orange.opacity(0.3) : .clear, lineWidth: DesignSystem.Borders.thin)
                )
        )
    }

    @ViewBuilder
    private func metricCard(title: String, value: String, subtitle: String? = nil, isHighlighted: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .unredacted()
                .font(.caption2)
                .foregroundStyle(DesignSystem.Colors.Semantic.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(.body, design: .monospaced))
                    .fontWeight(.medium)
                    .foregroundStyle(isHighlighted ? .orange : .primary)
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(isHighlighted ? .orange.opacity(0.8) : DesignSystem.Colors.Semantic.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignSystem.Padding.sm)
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.medium, style: .continuous)
                .fill(DesignSystem.Materials.ultraThin)
        )
    }

    private var frameTimingChartSection: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    intervalsTitle
                    Spacer()
                    variableRateBadge
                    intervalPills
                }
                VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
                    intervalsTitle
                    HStack(spacing: DesignSystem.Spacing.md) {
                        intervalPills
                        variableRateBadge
                    }
                }
            }

            if let timing {
                freezeSummary(timing.freezes)
                intervalChart(timing)
            } else {
                freezeSummary([])
                ChartPlaceholder(height: 200)
            }
        }
    }

    // Runs of samples between freezes, so the line breaks at each freeze
    private func runs(_ timing: FrameTiming) -> [(run: Int, sample: FrameTimingSample)] {
        timing.samples.filter { chartTimeRange.contains($0.time) }.map { sample in
            (lowerBound(in: timing.freezes, targetTime: sample.time, timeKeyPath: \.end), sample)
        }
    }

    private var intervalsTitle: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs) {
            HStack(spacing: 4) {
                Text("Frame Intervals")
                    .unredacted()
                    .font(.subheadline)
                    .fontWeight(.semibold)

                Button {
                    showFrameIntervalInfoPopover.toggle()
                } label: {
                    Image(systemName: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(DesignSystem.Padding.xs)
                }
                .buttonStyle(.plain)
                .unredacted()
                .popover(isPresented: $showFrameIntervalInfoPopover, arrowEdge: .top) {
                    VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
                        Text("Frame Intervals")
                            .font(.headline)
                            .fontWeight(.semibold)

                        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
                            Text("X-Axis (Time)")
                                .font(.subheadline)
                                .fontWeight(.medium)
                            Text("Represents the timeline of the video in seconds.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)

                            Text("Y-Axis (Interval in ms)")
                                .font(.subheadline)
                                .fontWeight(.medium)
                                .padding(.top, DesignSystem.Padding.xs)
                            Text("Shows the time between consecutive video frames in milliseconds. Lower values indicate faster frame rates.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)

                            Text("Average Line")
                                .font(.subheadline)
                                .fontWeight(.medium)
                                .padding(.top, DesignSystem.Padding.xs)
                            Text("The dashed line shows the average frame interval. Consistent intervals indicate constant frame rate (CFR), while varying intervals indicate variable frame rate (VFR).")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)

                            Text("Statistics")
                                .font(.subheadline)
                                .fontWeight(.medium)
                                .padding(.top, DesignSystem.Padding.xs)
                            Text("Min, Avg, Max show the minimum, average, and maximum frame intervals. σ (sigma) represents the standard deviation, indicating frame rate variability.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(DesignSystem.Padding.lg)
                    .frame(width: 320, alignment: .leading)
                }
            }
            Text("Time between consecutive video frames")
                .unredacted()
                .font(.caption2)
                .foregroundStyle(DesignSystem.Colors.Semantic.secondary)
        }
    }

    private var intervalPills: some View {
        HStack(spacing: DesignSystem.Spacing.md) {
            let intervals = timing?.intervals
            StatPill(title: "Min", value: intervals.map { intervalText($0.min * 1000) }, widest: "00.0 ms")
            StatPill(title: "Avg", value: intervals.map { intervalText($0.average * 1000) }, widest: "00.0 ms")
            StatPill(title: "Max", value: intervals.map { intervalText($0.max * 1000) }, widest: "00.0 ms")
        }
    }

    @ViewBuilder private var variableRateBadge: some View {
        if viewModel.syncAnalysisResult?.isVariableFrameRate == true {
            HStack(spacing: DesignSystem.Spacing.xs) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption2)
                Text("VFR")
                    .font(.caption)
                    .fontWeight(.medium)
            }
            .foregroundStyle(.orange)
            .padding(.horizontal, DesignSystem.Padding.sm)
            .padding(.vertical, DesignSystem.Padding.xs)
            .background(.orange.opacity(0.15))
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(.orange.opacity(0.4), lineWidth: DesignSystem.Borders.thin)
            )
        }
    }

    @ViewBuilder private func freezeSummary(_ freezes: [FrameFreeze]) -> some View {
        if freezes.isEmpty {
            Text("No freezes").font(.caption).foregroundStyle(.secondary)
        } else {
            freezeList(freezes)
        }
    }

    private func freezeList(_ freezes: [FrameFreeze]) -> some View {
        HStack(spacing: DesignSystem.Spacing.sm) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(DesignSystem.Colors.Status.warning)
            Text(freezes.count == 1 ? "1 freeze:" : "\(freezes.count) freezes:")
            let longest = freezes.sorted { $0.duration > $1.duration }.prefix(3).sorted { $0.start < $1.start }
            ForEach(longest, id: \.start) { freeze in
                if freeze.start != longest.first?.start { Text("·").foregroundStyle(.secondary) }
                Button("\(intervalText(freeze.duration * 1000)) at \(clock(freeze.start))") { play(from: freeze.start - 1) }
                    .buttonStyle(.link)
                    .help(String(localized: "Play from just before the freeze"))
            }
            if freezes.count > 3 { Text("and \(freezes.count - 3) shorter").foregroundStyle(.secondary) }
        }
        .font(.caption)
        .lineLimit(1)
    }

    private func play(from time: Double) {
        let manager = PlayerViewModelManager.shared
        manager.startTime = max(0, time)
        manager.setActiveViewModel(viewModel)
        manager.seekToTime(max(0, time))
        openWindow(id: "videoPlayer")
    }

    private func intervalChart(_ timing: FrameTiming) -> some View {
        let top = max(timing.medianMs * 2, (timing.samples.map(\.intervalMs).max() ?? 0) * 1.1)
        return Chart {
            ForEach(timing.freezes, id: \.start) { freeze in
                RectangleMark(xStart: .value("Start", freeze.start), xEnd: .value("End", freeze.end))
                    .foregroundStyle(DesignSystem.Colors.Status.warning.opacity(0.25))
                RuleMark(x: .value("Start", freeze.start))
                    .foregroundStyle(DesignSystem.Colors.Status.warning.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 2))
            }
            intervalLine(timing)
        }
        .chartYScale(domain: 0...top)
        .modifier(IntervalChartStyle(timeRange: chartTimeRange))
    }

    private func intervalLine(_ timing: FrameTiming) -> some ChartContent {
        ForEach(runs(timing), id: \.sample.id) { run, sample in
            LineMark(
                x: .value("Time (s)", sample.time),
                y: .value("Interval (ms)", sample.intervalMs),
                series: .value("Run", run)
            )
            .foregroundStyle(DesignSystem.Colors.Chart.primary)
            .lineStyle(StrokeStyle(lineWidth: DesignSystem.Borders.medium))
        }
    }

    private func formatDuration(_ seconds: Double) -> String {
        let hours = Int(seconds) / 3600
        let minutes = (Int(seconds) % 3600) / 60
        let secs = Int(seconds) % 60
        let ms = Int((seconds.truncatingRemainder(dividingBy: 1)) * 1000)

        if hours > 0 {
            return String(format: "%d:%02d:%02d.%03d", hours, minutes, secs, ms)
        } else {
            return String(format: "%02d:%02d.%03d", minutes, secs, ms)
        }
    }
}

private struct IntervalChartStyle: ViewModifier {
    let timeRange: ClosedRange<Double>

    func body(content: Content) -> some View {
        content
            .chartXScale(domain: timeRange)
            .chartXAxis { timeAxisMarks(duration: timeRange.upperBound - timeRange.lowerBound) }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine().foregroundStyle(DesignSystem.Colors.Chart.gridY)
                    AxisValueLabel {
                        if let ms = value.as(Double.self) {
                            Text("\(ms.formatted(.number.precision(.fractionLength(0...1)))) ms")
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
            .frame(height: 200)
    }
}
