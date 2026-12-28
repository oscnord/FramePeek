import SwiftUI
import FramePeekCore

/// A label beside an audio chart and its distance from the bottom, 0 to 1
struct AudioPlotMark {
    let label: String
    let position: Double
}

extension View {
    /// Why a chart is empty
    func chartMessage(_ message: LocalizedStringKey?) -> some View {
        overlay { if let message { Text(message).font(.caption).foregroundStyle(.secondary) } }
    }
}

/// The frame that all audio charts share, so that the same moment is at the same place in each of them
struct AudioPlot<Content: View>: View {
    let viewModel: FramePeekViewModel
    let height: CGFloat
    let marks: [AudioPlotMark]
    var hasGrid = true
    @ViewBuilder let content: Content

    private let scaleWidth: CGFloat = 38
    private var domain: ClosedRange<Double> { viewModel.audioTimeDomain }
    private var length: Double { domain.upperBound - domain.lowerBound }

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.xs) {
            HStack(spacing: 0) {
                content
                    .frame(maxWidth: .infinity)
                    .frame(height: height)
                    .background { if hasGrid { grid } }
                    .overlay { AudioCursor(viewModel: viewModel, domain: domain) }
                scale.frame(width: scaleWidth, height: height)
            }
            timeAxis
                .frame(height: 14)
                .padding(.trailing, scaleWidth)
        }
    }

    private var grid: some View {
        Canvas { context, size in
            for mark in marks {
                let line = CGRect(x: 0, y: min(size.height * (1 - mark.position), size.height - 1), width: size.width, height: 1)
                context.fill(Path(line), with: .color(DesignSystem.Colors.Chart.grid))
            }
        }
    }

    private var scale: some View {
        Canvas { context, size in
            for mark in marks {
                let text = axisLabel(mark.label, in: context)
                let margin = text.measure(in: size).height / 2
                let y = min(max(size.height * (1 - mark.position), margin), size.height - margin)
                context.draw(text, at: CGPoint(x: 6, y: y), anchor: .leading)
            }
        }
    }

    private var timeAxis: some View {
        Canvas { context, size in
            let step = timeAxisStep(for: length)
            for time in stride(from: (domain.lowerBound / step).rounded(.up) * step, through: domain.upperBound, by: step) {
                let x = min(size.width * (time - domain.lowerBound) / length, size.width - 1)
                context.fill(Path(CGRect(x: x, y: 0, width: 1, height: size.height)), with: .color(DesignSystem.Colors.Chart.axisTick))
                let text = axisLabel(formatAxisTime(time), in: context)
                guard x + 4 + text.measure(in: size).width < size.width else { continue }
                context.draw(text, at: CGPoint(x: x + 4, y: size.height / 2), anchor: .leading)
            }
        }
        .opacity(viewModel.extendedInfo == nil ? 0 : 1)
        .accessibilityHidden(true)
    }

    private func axisLabel(_ label: String, in context: GraphicsContext) -> GraphicsContext.ResolvedText {
        context.resolve(Text(label).font(.caption2).foregroundStyle(DesignSystem.Colors.Chart.axisLabel))
    }
}

/// Marks the moment under the pointer, in all charts at once
private struct AudioCursor: View {
    let viewModel: FramePeekViewModel
    let domain: ClosedRange<Double>

    var body: some View {
        GeometryReader { geometry in
            let length = domain.upperBound - domain.lowerBound
            Color.clear
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    guard case .active(let point) = phase else { return viewModel.hoveredTimestamp = nil }
                    viewModel.hoveredTimestamp = domain.lowerBound + length * point.x / max(geometry.size.width, 1)
                }
            if let time = viewModel.hoveredTimestamp, domain.contains(time) {
                Rectangle()
                    .fill(DesignSystem.Colors.Chart.hoveredLine)
                    .frame(width: 1)
                    .offset(x: geometry.size.width * (time - domain.lowerBound) / length)
                    .allowsHitTesting(false)
            }
        }
    }
}

/// Title of a card that shows one track at a time, with a choice of track when there are several
struct AudioCardHeader<Info: View>: View {
    let title: LocalizedStringKey
    let viewModel: FramePeekViewModel
    @ViewBuilder let info: Info

    private var tracks: [AudioTrackInfo] { viewModel.extendedInfo?.audioTracks ?? [] }

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.md) {
            HStack(spacing: 4) {
                Text(title).font(.headline)
                info
            }
            if tracks.count > 1 { trackMenu }
            if viewModel.isMeasuringAudio { ProgressView().controlSize(.small) }
            if viewModel.measurement?.isCutShort == true {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .help("The track could only be read in part")
                    .accessibilityLabel("The track could only be read in part")
            }
            Spacer(minLength: 0)
        }
        .frame(height: 20)
    }

    private var trackMenu: some View {
        Menu {
            Picker("Track", selection: Binding(get: { viewModel.measuredTrack }, set: { viewModel.measure(track: $0) })) {
                ForEach(tracks, id: \.index) { Text($0.shortName).tag($0.index) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: DesignSystem.Spacing.xs) {
                Text(tracks.first { $0.index == viewModel.measuredTrack }?.shortName ?? "")
                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
            }
        }
        .menuStyle(.button)
        .buttonStyle(.accessoryBar)
        .controlSize(.small)
        .fixedSize()
    }
}

extension AudioCardHeader where Info == EmptyView {
    init(title: LocalizedStringKey, viewModel: FramePeekViewModel) {
        self.init(title: title, viewModel: viewModel) {}
    }
}
