import SwiftUI
import FramePeekCore

/// Level of every channel, and how alike left and right are
struct ChannelsCard: View {
    let viewModel: FramePeekViewModel

    private var scope: AudioScope? { viewModel.measurement?.scope }
    private var channelCount: Int {
        scope?.channels.count ?? viewModel.extendedInfo?.audioTracks.first { $0.index == viewModel.measuredTrack }?.channels ?? 2
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
            AudioCardHeader(title: "Channels", viewModel: viewModel)
            Grid(alignment: .leading, horizontalSpacing: DesignSystem.Spacing.lg, verticalSpacing: DesignSystem.Spacing.sm) {
                GridRow {
                    Text("Channel")
                    Color.clear.frame(height: 1)
                    Text("Average").gridColumnAlignment(.trailing)
                    Text("Peak").gridColumnAlignment(.trailing)
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                ForEach(0..<channelCount, id: \.self, content: row)
            }
            if channelCount == 2 { correlation }
        }
        .padding(DesignSystem.Padding.lg)
        .card()
        .padding(.horizontal, DesignSystem.Padding.lg)
    }

    private func row(_ channel: Int) -> some View {
        let level = scope?.channels[channel]
        return GridRow {
            Text(audioChannelName(channel, of: channelCount)).fixedSize()
            LevelBar(level: level)
            if level == nil, !viewModel.isMeasuringAudio {
                Text(verbatim: "—")
                Text(verbatim: "—")
            } else if level?.isSilent == true {
                Text("Silent")
                Text(verbatim: "—")
            } else {
                Text(verbatim: String(format: "%.1f dB", level?.averageDB ?? -20)).placeholder(level == nil)
                Text(verbatim: String(format: "%.1f dB", level?.peakDB ?? -20)).placeholder(level == nil)
            }
        }
        .font(.caption)
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }

    private var correlation: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            Text("Stereo correlation")
                .font(.caption)
                .foregroundStyle(.secondary)
                .help("Below zero, left and right cancel each other out in mono")
            AudioPlot(viewModel: viewModel, height: 60, marks: [.init(label: "+1", position: 1), .init(label: "0", position: 0.5), .init(label: "-1", position: 0)], hasGrid: !hasNoCorrelation) {
                Canvas { context, size in drawCorrelation(in: context, size: size) }
                    .chartMessage(hasNoCorrelation ? "No measurable stereo correlation" : nil)
            }
        }
        .padding(.top, DesignSystem.Padding.sm)
    }

    private var hasNoCorrelation: Bool {
        !viewModel.isMeasuringAudio && scope?.correlation.contains(where: \.isFinite) != true
    }

    private func drawCorrelation(in context: GraphicsContext, size: CGSize) {
        guard let scope else { return }
        let domain = viewModel.audioTimeDomain
        let widthOfSecond = size.width / (domain.upperBound - domain.lowerBound)
        let columnSeconds = viewModel.durationSeconds / Double(scope.columns)
        let middle = size.height / 2
        var alike = Path(), opposite = Path()
        for (column, value) in scope.correlation.enumerated() where value.isFinite {
            let height = middle * CGFloat(abs(value))
            let bar = CGRect(
                x: (Double(column) * columnSeconds - domain.lowerBound) * widthOfSecond, y: value < 0 ? middle : middle - height,
                width: columnSeconds * widthOfSecond + 0.5, height: max(height, 1)
            )
            if value < 0 { opposite.addRect(bar) } else { alike.addRect(bar) }
        }
        context.fill(alike, with: .color(DesignSystem.Colors.Chart.primary.opacity(0.7)))
        context.fill(opposite, with: .color(.orange))
    }
}

/// From -60 dB to full scale: filled to the average, with a line at the peak
private struct LevelBar: View {
    let level: AudioScope.ChannelLevel?

    var body: some View {
        GeometryReader { geometry in
            Capsule().fill(.quaternary)
            if let level, !level.isSilent {
                Capsule()
                    .fill(DesignSystem.Colors.Chart.primary)
                    .frame(width: geometry.size.width * levelHeight(level.averageDB))
                Rectangle()
                    .fill(.primary)
                    .frame(width: 2, height: 10)
                    .offset(x: (geometry.size.width - 2) * levelHeight(level.peakDB), y: -2)
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

private func audioChannelName(_ channel: Int, of count: Int) -> String {
    switch count {
    case 1: String(localized: "Mono")
    case 2: [String(localized: "Left"), String(localized: "Right")][channel]
    case 6: [
        String(localized: "Left"), String(localized: "Right"), String(localized: "Center"), "LFE",
        String(localized: "Left surround"), String(localized: "Right surround")
    ][channel]
    default: String(localized: "Channel \(channel + 1)")
    }
}
