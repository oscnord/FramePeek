import SwiftUI
import FramePeekCore

/// Quietest level in the audio charts
private let quietestDB = -60.0

/// Height of a level in the audio charts: 0 at -60 dB and below, 1 at full scale
func levelHeight(_ level: Double) -> Double {
    min(max(1 - level / quietestDB, 0), 1)
}

/// Peak level over time. The scale is the same for every track, so that a quiet one looks quiet
struct AudioWaveformView: View {
    let track: AudioTrackInfo
    let viewModel: FramePeekViewModel
    let height: CGFloat

    @State private var displaySamples: [WaveformSample] = []

    private let maxDisplayPoints = 1_000
    private var samples: [WaveformSample]? { viewModel.waveformData[track.index] }
    private var marks: [AudioPlotMark] {
        [0, -20, -40, quietestDB].map { AudioPlotMark(label: $0 == 0 ? "0 dB" : String(format: "%.0f", $0), position: levelHeight($0)) }
    }

    var body: some View {
        AudioPlot(viewModel: viewModel, height: height, marks: marks) {
            Canvas { context, size in
                context.fill(waveform(in: size), with: .linearGradient(
                    Gradient(colors: [DesignSystem.Colors.Chart.primary.opacity(0.5), DesignSystem.Colors.Chart.primary.opacity(0.9)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
                ))
            }
            .chartMessage(!viewModel.isExtractingWaveforms && samples?.isEmpty == true ? "The audio could not be decoded" : nil)
        }
        .accessibilityElement()
        .accessibilityLabel("Waveform, track \(track.index)")
        .onChange(of: samples?.count, initial: true) { updateDisplaySamples() }
        .onChange(of: viewModel.visibleTimeRange) { updateDisplaySamples() }
    }

    private func updateDisplaySamples() {
        let domain = viewModel.audioTimeDomain
        displaySamples = downsampleLTTB(
            (samples ?? []).filter { domain.contains($0.time) },
            targetCount: maxDisplayPoints,
            x: { $0.time },
            y: { $0.peakLevel }
        )
    }

    private func waveform(in size: CGSize) -> Path {
        guard let first = displaySamples.first, let last = displaySamples.last else { return Path() }
        let domain = viewModel.audioTimeDomain
        let widthOfSecond = size.width / (domain.upperBound - domain.lowerBound)
        func x(_ sample: WaveformSample) -> CGFloat { (sample.time - domain.lowerBound) * widthOfSecond }

        var path = Path()
        path.move(to: CGPoint(x: x(first), y: size.height))
        for sample in displaySamples {
            // Silence is a thin line, which sets it apart from what hasn't been read
            path.addLine(to: CGPoint(x: x(sample), y: size.height - max(levelHeight(sample.peakLevel) * size.height, 1)))
        }
        path.addLine(to: CGPoint(x: x(last), y: size.height))
        path.closeSubpath()
        return path
    }
}

private extension WaveformSample {
    var peakLevel: Double { 20 * log10(max(amplitude, maxAmplitude, 1e-6)) }
}
