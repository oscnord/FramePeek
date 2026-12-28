import SwiftUI

/// Titled box of the server pages
struct ServerSection<Content: View, Accessory: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content
    @ViewBuilder let accessory: Accessory

    var body: some View {
        GroupBox {
            content
                .padding(.horizontal, DesignSystem.Padding.lg)
                .padding(.vertical, DesignSystem.Padding.lg3)
        } label: {
            HStack {
                Text(title)
                    .font(.headline)
                accessory
            }
            .padding(.bottom, DesignSystem.Padding.xs)
        }
    }
}

extension ServerSection where Accessory == EmptyView {
    init(title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.init(title: title, content: content, accessory: EmptyView.init)
    }
}

/// Clears the list of a section
struct ClearButton: View {
    let action: () -> Void

    var body: some View {
        Spacer()
        Button("Clear", action: action)
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
    }
}

extension Color {
    static func httpMethod(_ method: String) -> Color {
        switch method {
        case "GET": .blue
        case "POST": .green
        case "DELETE": .red
        case "PUT", "PATCH": .orange
        default: .secondary
        }
    }
}
