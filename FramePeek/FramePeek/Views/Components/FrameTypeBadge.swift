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
    let frameType: FrameType

    var body: some View {
        Text(frameType.rawValue)
            .font(.system(.caption2, design: .monospaced))
            .fontWeight(.semibold)
            .foregroundStyle(frameType.textColor)
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(frameType.textColor.opacity(0.2), in: Capsule())
    }
}
