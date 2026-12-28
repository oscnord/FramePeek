import SwiftUI

struct Endpoint: Identifiable {
    let method: String
    let path: String
    let description: String
    var example: String?

    var id: String { method + path }
}

struct EndpointRow: View {
    let endpoint: Endpoint
    let baseURL: String

    @State private var showExample = false

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
            HStack(spacing: DesignSystem.Spacing.lg) {
                Text(endpoint.method)
                    .font(.caption)
                    .bold()
                    .foregroundStyle(.white)
                    .frame(width: 54)
                    .padding(.vertical, DesignSystem.Padding.xs)
                    .background(Color.httpMethod(endpoint.method))
                    .clipShape(.rect(cornerRadius: DesignSystem.CornerRadius.small))

                Text(endpoint.path)
                    .font(.system(.callout, design: .monospaced))

                Spacer()

                HStack(spacing: DesignSystem.Spacing.md) {
                    CopyButton(title: "Copy full URL", text: baseURL + endpoint.path)

                    Button("Toggle example", systemImage: showExample ? "chevron.up" : "chevron.down") {
                        withAnimation { showExample.toggle() }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help(String(localized: "Show example"))
                    .opacity(endpoint.example == nil ? 0 : 1)
                    .disabled(endpoint.example == nil)
                }
                .frame(width: 50, alignment: .trailing)
            }

            Text(endpoint.description)
                .font(.caption)
                .foregroundStyle(.secondary)

            if showExample, let example = endpoint.example {
                Text(example)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(DesignSystem.Padding.md2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .textBackgroundColor))
                    .clipShape(.rect(cornerRadius: DesignSystem.CornerRadius.small))
            }
        }
    }
}
