import SwiftUI
import FramePeekCore

/// Pitch over time: a hum is a line, a dropout a gap, and earlier compression a sharp edge near the top
struct SpectrogramCard: View {
    let viewModel: FramePeekViewModel

    @State private var image: CGImage?

    private let height: CGFloat = 180
    private var scope: AudioScope? { viewModel.measurement?.scope }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
            HStack {
                AudioCardHeader(title: "Spectrogram", viewModel: viewModel)
                legend
            }
            AudioPlot(viewModel: viewModel, height: height, marks: marks, hasGrid: false) {
                if let image, let scope {
                    picture(image, columns: scope.columns)
                } else {
                    ChartPlaceholder(height: height)
                        .chartMessage(viewModel.measurement?.isUnreadable == true ? "The audio could not be decoded" : nil)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Spectrogram, track \(viewModel.measuredTrack)")
        }
        .padding(DesignSystem.Padding.lg)
        .card()
        .padding(.horizontal, DesignSystem.Padding.lg)
        .onChange(of: viewModel.measuredTrack) { updateImage() }
        .onChange(of: scope?.spectrogram.count, initial: true) { updateImage() }
    }

    private func updateImage() {
        image = scope.flatMap(spectrogramImage)
    }

    private func picture(_ image: CGImage, columns: Int) -> some View {
        Canvas { context, size in
            let domain = viewModel.audioTimeDomain
            let widthOfSecond = size.width / (domain.upperBound - domain.lowerBound)
            let secondsRead = viewModel.durationSeconds * Double(image.width) / Double(columns)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            context.draw(
                Image(decorative: image, scale: 1).interpolation(.medium),
                in: CGRect(x: -domain.lowerBound * widthOfSecond, y: 0, width: secondsRead * widthOfSecond, height: size.height)
            )
        }
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.medium, style: .continuous))
    }

    private var marks: [AudioPlotMark] {
        guard let scope else { return [] }
        let top = scope.maxFrequency / 1000
        return stride(from: 0, through: top, by: top > 30 ? 20 : 5).map { AudioPlotMark(label: $0 == 0 ? "0 kHz" : String(format: "%.0f", $0), position: $0 / top) }
    }

    private var legend: some View {
        HStack(spacing: DesignSystem.Spacing.xs) {
            Text(verbatim: "-120")
            LinearGradient(colors: stride(from: 0, through: 255, by: 15).map { Color(heatColors[$0]) }, startPoint: .leading, endPoint: .trailing)
                .frame(width: 60, height: 6)
                .clipShape(Capsule())
            Text(verbatim: "0 dB")
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }
}

/// From black through purple and orange to pale yellow, a little brighter with every step
private let heatColors: [SIMD3<UInt8>] = {
    let stops: [SIMD3<Double>] = [[0, 0, 4], [28, 16, 68], [79, 18, 123], [129, 37, 129], [181, 54, 122], [229, 80, 100], [251, 135, 97], [254, 194, 135], [252, 253, 191]]
    return (0...255).map { level in
        let position = Double(level) / 255 * Double(stops.count - 1)
        let index = min(Int(position), stops.count - 2)
        return SIMD3<UInt8>(stops[index] + (stops[index + 1] - stops[index]) * (position - Double(index)))
    }
}()

private extension Color {
    init(_ rgb: SIMD3<UInt8>) {
        self.init(red: Double(rgb.x) / 255, green: Double(rgb.y) / 255, blue: Double(rgb.z) / 255)
    }
}

private func spectrogramImage(_ scope: AudioScope) -> CGImage? {
    let rows = AudioScope.rows, columns = scope.spectrogram.count / rows
    guard columns > 0 else { return nil }
    var pixels = [UInt8](repeating: 255, count: columns * rows * 4)
    for column in 0..<columns {
        for row in 0..<rows {
            let color = heatColors[Int(scope.spectrogram[column * rows + row])]
            let pixel = ((rows - 1 - row) * columns + column) * 4
            pixels[pixel] = color.x
            pixels[pixel + 1] = color.y
            pixels[pixel + 2] = color.z
        }
    }
    guard let provider = CGDataProvider(data: Data(pixels) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    return CGImage(
        width: columns, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: columns * 4, space: space,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider,
        decode: nil, shouldInterpolate: true, intent: .defaultIntent
    )
}
