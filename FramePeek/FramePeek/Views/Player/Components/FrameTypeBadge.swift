import SwiftUI
import FramePeekCore

/// A compact badge showing the current frame type (I, P, B)
struct FrameTypeBadge: View {
    let frameType: FrameType

    var body: some View {
        Text(frameType.rawValue)
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundStyle(textColor)
            .padding(.horizontal, DesignSystem.Spacing.sm)
            .padding(.vertical, DesignSystem.Spacing.xs)
            .background(backgroundColor.opacity(0.2))
            .clipShape(RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.small))
            .overlay(
                RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.small)
                    .stroke(backgroundColor.opacity(0.5), lineWidth: 1)
            )
    }

    private var backgroundColor: Color { frameType.color }
    private var textColor: Color { frameType == .unknown ? .secondary : frameType.color }
}
