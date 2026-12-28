import SwiftUI

/// Icon and text in place of content that isn't there yet
struct EmptyState: View {
    let icon: String
    let title: LocalizedStringKey
    var hint: LocalizedStringKey?

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.md) {
            Image(systemName: icon)
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(title)
                .foregroundStyle(.secondary)
            if let hint {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
