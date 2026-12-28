import SwiftUI
import FramePeekCore

extension SyncStatus {
    var color: Color {
        switch self {
        case .inSync: .green
        case .minorOffset: .yellow
        case .significantOffset: .orange
        case .durationMismatch, .analysisError: .red
        case .noAudio, .noVideo: .secondary
        }
    }
}

/// A status indicator showing A/V sync status with offset display
struct SyncStatusIndicator: View {
    let status: SyncStatus
    let offsetMs: Double?
    let showLabel: Bool

    init(status: SyncStatus, offsetMs: Double? = nil, showLabel: Bool = true) {
        self.status = status
        self.offsetMs = offsetMs
        self.showLabel = showLabel
    }

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.sm) {
            // Status dot
            ColorDot(color: status.color)

            // Offset or status text
            if showLabel {
                if let offset = offsetMs {
                    Text(formatOffset(offset))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(status == .inSync ? .primary : status.color)
                } else {
                    Text(status.displayName)
                        .font(.caption)
                        .foregroundStyle(status == .inSync ? .primary : status.color)
                }
            }
        }
    }

    private func formatOffset(_ ms: Double) -> String {
        let sign = ms >= 0 ? "+" : ""
        return "\(sign)\(ms.formatted(.number.precision(.fractionLength(0))))ms"
    }
}

