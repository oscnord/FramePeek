import SwiftUI

/// Small "i" next to a title that opens an explanation
struct InfoButton<Content: View>: View {
    var arrowEdge: Edge = .top
    @ViewBuilder let content: () -> Content

    @State private var showInfoPopover = false

    var body: some View {
        Button {
            showInfoPopover.toggle()
        } label: {
            Image(systemName: "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(DesignSystem.Padding.xs)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .unredacted()
        .popover(isPresented: $showInfoPopover, arrowEdge: arrowEdge, content: content)
    }
}

/// The text behind an `InfoButton`: a title and a list of topics
struct InfoText<Topics: View>: View {
    let title: LocalizedStringKey
    var width: CGFloat = 320
    @ViewBuilder let topics: Topics

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
            Text(title)
                .font(.headline)
                .fontWeight(.semibold)
            topics
        }
        .padding(DesignSystem.Padding.lg)
        .frame(width: width, alignment: .leading)
    }
}

struct InfoTopic<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(.primary)
            content
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension InfoTopic where Content == Text {
    init(_ title: LocalizedStringKey, _ text: LocalizedStringKey) {
        self.init(title: title) { Text(text) }
    }
}

/// One entry of a colour key: a dot, a name and what it stands for
struct InfoColor: View {
    let color: Color
    let name: LocalizedStringKey
    let text: LocalizedStringKey

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.sm3) {
            ColorDot(color: color)
            Text(name)
                .fontWeight(.medium)
                .foregroundStyle(.primary)
        }
        Text(text)
            .padding(.leading, 18)
    }
}
