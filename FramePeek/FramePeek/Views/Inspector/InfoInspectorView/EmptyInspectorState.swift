import SwiftUI

struct EmptyInspectorState: View {
    var body: some View {
        VStack(spacing: 12) {
            Spacer()

            Image(systemName: "film")
                .font(.system(size: 40))
                .foregroundStyle(.quaternary)

            Text("No File Loaded")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text("Drop a file or click Open")
                .font(.caption)
                .foregroundStyle(.tertiary)

            Spacer()
        }
    }
}

#Preview {
    EmptyInspectorState()
}
