import SwiftUI
import FramePeekCore

struct ColorDot: View {
    let color: Color
    var size: CGFloat = 8

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
    }
}

/// Explains the colours of a chart, on two rows where one is too wide
struct ColorLegend: View {
    struct Item: Identifiable {
        let label: String
        let color: Color
        var id: String { label }
    }

    let title: String
    let items: [Item]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(items[...], showsTitle: true)
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs) {
                row(items.prefix(2), showsTitle: true)
                row(items.dropFirst(2), showsTitle: false)
            }
        }
        .font(.caption2)
    }

    private func row(_ items: ArraySlice<Item>, showsTitle: Bool) -> some View {
        HStack(spacing: DesignSystem.Spacing.lg) {
            if showsTitle {
                Text(title + ":")
                    .foregroundStyle(.secondary)
            }

            ForEach(items) { item in
                HStack(spacing: DesignSystem.Spacing.sm) {
                    ColorDot(color: item.color)
                    Text(item.label)
                        .fontWeight(.medium)
                }
            }
        }
        .fixedSize()
    }
}

extension ColorLegend {
    static let gopDuration = ColorLegend(title: String(localized: "Duration"), items: [
        Item(label: String(localized: "Consistent"), color: GOPDurationCategory.consistent.color),
        Item(label: String(localized: "Slightly Long"), color: GOPDurationCategory.slightlyLong.color),
        Item(label: String(localized: "Slightly Short"), color: GOPDurationCategory.slightlyShort.color),
        Item(label: String(localized: "Long"), color: GOPDurationCategory.long.color),
        Item(label: String(localized: "Short"), color: GOPDurationCategory.short.color)
    ])

    static let frameTypes = ColorLegend(
        title: String(localized: "Frame Types"),
        items: [FrameType.i, .p, .b].map { Item(label: $0.rawValue, color: $0.color) }
    )
}
