import SwiftUI

/// Copies a text and shows a checkmark for a moment
struct CopyButton: View {
    let title: LocalizedStringKey
    let text: String

    @State private var copies = 0
    @State private var isCopied = false

    var body: some View {
        Button(title, systemImage: isCopied ? "checkmark" : "doc.on.doc") {
            NSPasteboard.general.copy(text)
            copies += 1
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .foregroundStyle(isCopied ? .green : .secondary)
        .help(title)
        .task(id: copies) {
            guard copies > 0 else { return }
            isCopied = true
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { isCopied = false }
        }
    }
}

extension NSPasteboard {
    func copy(_ text: String) {
        clearContents()
        setString(text, forType: .string)
    }
}
