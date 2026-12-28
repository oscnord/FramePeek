import SwiftUI

struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.lg) {
            Text(title)
                .font(.system(size: DesignSystem.Typography.headline, weight: .semibold))
                .foregroundStyle(DesignSystem.Colors.Semantic.primary)

            content
                .padding(.leading, DesignSystem.Padding.sm)
        }
    }
}

/// A number with arrows to change it
struct StepperRow<Value: Strideable>: View {
    let title: LocalizedStringKey
    @Binding var value: Value
    let range: ClosedRange<Value>
    let step: Value.Stride
    let text: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Stepper(value: $value, in: range, step: step) {
                Text(text)
                    .monospacedDigit()
            }
        }
    }
}
