import SwiftUI
import Charts
import FramePeekCore

/// EBU R128 loudness readout: integrated LUFS, true peak, loudness range,
/// with a short-term loudness chart
struct LoudnessCard: View {
    var viewModel: FramePeekViewModel

    @State private var cachedDisplaySamples: [LoudnessSample] = []

    private let maxDisplayPoints = 500
    /// What EBU R128 leaves out of the loudness. Lower values would only flatten the curve
    private let silenceLUFS = -70.0
    private var shortTermLoudness: [LoudnessSample] { viewModel.measurement?.shortTermLoudness ?? [] }

    private var emptyMessage: LocalizedStringKey? {
        if viewModel.isMeasuringAudio { return nil }
        return viewModel.measurement?.isUnreadable == true ? "The audio could not be decoded" : "Too quiet or too short to measure"
    }

    private func recomputeDisplaySamples() {
        let domain = viewModel.audioTimeDomain
        cachedDisplaySamples = downsampleLTTB(
            shortTermLoudness.filter { domain.contains($0.time) && $0.lufs.isFinite },
            targetCount: maxDisplayPoints,
            x: { $0.time },
            y: { max($0.lufs, silenceLUFS) }
        ).map { LoudnessSample(id: $0.id, time: $0.time, lufs: max($0.lufs, silenceLUFS)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
            AudioCardHeader(title: "Loudness (EBU R128)", viewModel: viewModel)

            ViewThatFits(in: .horizontal) {
                metrics(spacing: DesignSystem.Spacing.xl)
                metrics(spacing: DesignSystem.Spacing.md)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            if !cachedDisplaySamples.isEmpty {
                chart
            } else {
                plot {
                    ChartPlaceholder(height: 100)
                        .chartMessage(emptyMessage)
                }
            }
        }
        .padding(DesignSystem.Padding.lg)
        .card()
        .padding(.horizontal, DesignSystem.Padding.lg)
        .onAppear { recomputeDisplaySamples() }
        .onChange(of: viewModel.measuredTrack) { recomputeDisplaySamples() }
        .onChange(of: shortTermLoudness.count) { recomputeDisplaySamples() }
        .onChange(of: viewModel.visibleTimeRange) { recomputeDisplaySamples() }
    }

    @ViewBuilder
    private func metric(title: String, value: Double?, unit: String, hasLimit: Bool = false, compliant: Bool? = nil) -> some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: DesignSystem.Spacing.xs) {
                Text(value.map { String(format: "%.1f", $0) } ?? (viewModel.isMeasuringAudio ? "-00.0" : "—"))
                    .font(.title3)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .placeholder(value == nil && viewModel.isMeasuringAudio)
                Text(unit)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if hasLimit {
                    let compliant = compliant ?? true
                    Image(systemName: compliant ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(compliant ? .green : .orange)
                        .help(compliant
                              ? String(localized: "Within EBU R128 limits")
                              : String(localized: "Outside EBU R128 limits"))
                        .opacity(value == nil ? 0 : 1)
                        .accessibilityHidden(value == nil)
                }
            }
        }
    }

    private func metrics(spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            metric(
                title: String(localized: "Integrated"),
                value: viewModel.measurement?.loudness?.integratedLUFS,
                unit: "LUFS",
                hasLimit: true,
                compliant: viewModel.measurement?.loudness?.isR128Compliant
            )
            metric(
                title: String(localized: "True Peak"),
                value: viewModel.measurement?.loudness?.truePeakDBTP,
                unit: "dBTP",
                hasLimit: true,
                compliant: viewModel.measurement?.loudness?.isTruePeakCompliant
            )
            metric(
                title: String(localized: "Range"),
                value: viewModel.measurement?.loudness?.loudnessRangeLU,
                unit: "LU"
            )
            metric(
                title: String(localized: "Max Short-term"),
                value: viewModel.measurement?.loudness?.maxShortTermLUFS,
                unit: "LUFS"
            )
            Spacer()
        }
    }

    private var chart: some View {
        plot {
                Chart {
                    ForEach(cachedDisplaySamples) { sample in
                        LineMark(x: .value("Time (s)", sample.time), y: .value("LUFS", sample.lufs))
                            .foregroundStyle(DesignSystem.Colors.Chart.primary)
                            .lineStyle(StrokeStyle(lineWidth: 1.5))
                    }
                    RuleMark(y: .value("Target", -23.0))
                        .foregroundStyle(.green.opacity(0.4))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
                .chartXScale(domain: viewModel.audioTimeDomain)
                .chartYScale(domain: chartDomain)
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
        }
    }

    private func plot(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            Text("Short-term LUFS").font(.caption).foregroundStyle(.secondary)
            AudioPlot(viewModel: viewModel, height: 100, marks: cachedDisplaySamples.isEmpty ? [] : marks, content: content)
        }
    }

    private var marks: [AudioPlotMark] {
        let range = chartDomain, height = range.upperBound - range.lowerBound
        let step: Double = height > 30 ? 20 : 5
        return stride(from: (range.lowerBound / step).rounded(.up) * step, through: range.upperBound, by: step).map {
            AudioPlotMark(label: String(format: "%.0f", $0), position: ($0 - range.lowerBound) / height)
        }
    }

    private var chartDomain: ClosedRange<Double> {
        let values = cachedDisplaySamples.map(\.lufs)
        guard let min = values.min(), let max = values.max() else { return -40...0 }
        return (Swift.min(min, -25) - 3)...(Swift.max(max, -20) + 3)
    }
}
