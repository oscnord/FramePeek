import SwiftUI

struct RequestLogSection: View {
    var viewModel: ServerViewModel

    var body: some View {
        ServerSection(title: "Request Log") {
            if viewModel.requestLog.isEmpty {
                EmptyState(
                    icon: "list.bullet.rectangle",
                    title: "No requests yet",
                    hint: viewModel.isRunning ? "Incoming API requests will appear here" : nil
                )
                .padding(.vertical, DesignSystem.Padding.md)
            } else {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        Text("Time")
                            .frame(width: 70, alignment: .leading)
                        Text("Method")
                            .frame(width: 60, alignment: .leading)
                        Text("Path")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("Status")
                            .frame(width: 50, alignment: .center)
                        Text("Duration")
                            .frame(width: 70, alignment: .trailing)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, DesignSystem.Padding.md)
                    .padding(.vertical, DesignSystem.Padding.sm2)

                    Divider()

                    ForEach(viewModel.requestLog) { entry in
                        RequestLogRow(entry: entry)

                        if entry.id != viewModel.requestLog.last?.id {
                            Divider()
                        }
                    }
                }
            }
        } accessory: {
            if !viewModel.requestLog.isEmpty {
                ClearButton(action: viewModel.clearRequestLog)
            }
        }
    }
}
