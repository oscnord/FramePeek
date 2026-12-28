import SwiftUI
import FramePeekCore

extension FrameType {
    var color: Color {
        switch self {
        case .i: DesignSystem.Colors.FrameType.i
        case .p: DesignSystem.Colors.FrameType.p
        case .b: DesignSystem.Colors.FrameType.b
        case .unknown: DesignSystem.Colors.FrameType.unknown
        }
    }

    /// Unknown frames are grey, which is too faint for text
    fileprivate var textColor: Color { self == .unknown ? .secondary : color }
}

/// Letter of a frame type (I, P or B) in its colour
struct FrameTypeBadge: View {
    enum Style {
        /// For the player, where it stands on its own
        case outlined
        /// For running text
        case soft
        /// For lists
        case solid
    }

    let frameType: FrameType
    var style: Style = .outlined

    var body: some View {
        switch style {
        case .outlined: outlined
        case .soft: soft
        case .solid: solid
        }
    }

    private var outlined: some View {
        Text(frameType.rawValue)
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundStyle(frameType.textColor)
            .padding(.horizontal, DesignSystem.Spacing.sm)
            .padding(.vertical, DesignSystem.Spacing.xs)
            .background(frameType.color.opacity(0.2))
            .clipShape(RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.small))
            .overlay(
                RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.small)
                    .stroke(frameType.color.opacity(0.5), lineWidth: 1)
            )
    }

    private var soft: some View {
        Text(frameType.rawValue)
            .font(.caption2)
            .fontWeight(.semibold)
            .foregroundStyle(frameType.textColor)
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(frameType.textColor.opacity(0.2), in: Capsule())
    }

    private var solid: some View {
        Text(frameType.rawValue)
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(frameType.color, in: Capsule())
    }
}
