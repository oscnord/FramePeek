import SwiftUI
import FramePeekCore

extension View {
    /// Shows grey bars in place of the values that are still being worked out
    func placeholder(_ isLoading: Bool) -> some View {
        redacted(reason: isLoading ? .placeholder : []).allowsHitTesting(!isLoading)
    }
}

extension GOPAnalysisResult {
    static let placeholder = GOPAnalysisResult(
        segments: (0..<30).map { GOPSegment(startTime: Double($0) * 2, endTime: Double($0) * 2 + 2, frameRange: ($0 * 50)..<($0 * 50 + 50)) },
        isPreview: false, scannedUntilSeconds: 60, isFinished: false
    )
}

extension SyncAnalysisResult {
    static func placeholder(audioTracks: Int) -> SyncAnalysisResult {
        SyncAnalysisResult(
            videoFirstPTS: 0, videoDuration: 60, videoFrameCount: 1500, averageVideoFrameInterval: 0.04, frameIntervalVariance: 0, hasTimestampGaps: false,
            audioTracks: (0..<audioTracks).map { AudioTrackSyncInfo(trackIndex: $0, audioFirstPTS: 0, audioDuration: 60, syncOffsetMs: 0, durationDifferenceMs: 0, syncStatus: .inSync) }
        )
    }
}

/// An empty chart in the size of the real one
struct ChartPlaceholder: View {
    var height: CGFloat?
    var message: String?

    var body: some View {
        Canvas { context, size in
            var lines = Path()
            for step in 1..<5 {
                let y = size.height * CGFloat(step) / 5
                lines.move(to: CGPoint(x: 0, y: y)); lines.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(lines, with: .color(DesignSystem.Colors.Chart.gridY), lineWidth: 1)
        }
        .background(DesignSystem.Colors.Chart.background)
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.large, style: .continuous))
        .overlay {
            if let message {
                HStack(spacing: DesignSystem.Spacing.md) {
                    ProgressView().controlSize(.small)
                    Text(message).font(.callout).foregroundStyle(.secondary)
                }
                .unredacted()
            }
        }
        .frame(height: height)
    }
}
