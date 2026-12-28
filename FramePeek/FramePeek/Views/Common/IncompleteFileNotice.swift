import SwiftUI
import FramePeekCore

/// Says that the charts below cover only a part of the file
struct IncompleteFileNotice: View {
    let problem: VideoIndexProblem
    let readableSeconds: Double
    let durationSeconds: Double

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DesignSystem.Spacing.md) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(DesignSystem.Colors.Status.warning)

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: DesignSystem.Spacing.md) { text }
                    .fixedSize()
                VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs) { text }
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.system(size: DesignSystem.Typography.footnote))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignSystem.Padding.md)
        .background(DesignSystem.Colors.Status.warning.opacity(0.12), in: shape)
        .background(DesignSystem.Materials.regular, in: shape)
        .overlay(shape.strokeBorder(DesignSystem.Colors.Status.warning.opacity(0.4), lineWidth: DesignSystem.Borders.thin))
        .padding(.horizontal, DesignSystem.Padding.xl)
        .padding(.bottom, DesignSystem.Padding.sm2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Warning: \(title). \(detail)")
    }

    @ViewBuilder private var text: some View {
        Text(title).fontWeight(.semibold)
        Text(detail)
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.large, style: .continuous)
    }

    private var title: String {
        if problem == .clockJumps { return String(localized: "The stream's clock jumps") }
        let end = clock(readableSeconds)
        guard durationSeconds > readableSeconds else {
            switch problem {
            case .cutShort: return String(localized: "File cut short: the video ends at \(end)")
            case .unreadable, .clockJumps: return String(localized: "Video unreadable after \(end)")
            }
        }
        let total = clock(durationSeconds)
        switch problem {
        case .cutShort: return String(localized: "File cut short: the video ends at \(end) of \(total)")
        case .unreadable, .clockJumps: return String(localized: "Video unreadable after \(end) of \(total)")
        }
    }

    private var detail: String {
        switch problem {
        case .cutShort(let missing, let total): String(localized: "\(missing) of \(total) video frames are missing")
        case .clockJumps: String(localized: "Frames may be missing and times may be wrong")
        case .unreadable(let count): String(localized: "Only the first \(count) frames could be read")
        }
    }

    private func clock(_ seconds: Double) -> String {
        Duration.seconds(seconds.rounded(.down)).formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }
}
