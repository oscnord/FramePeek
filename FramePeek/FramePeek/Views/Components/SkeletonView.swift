import SwiftUI

struct SkeletonView: View {
    var width: CGFloat?
    var height: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.medium, style: .continuous)
            .fill(.quaternary)
            .frame(width: width, height: height)
    }
}
