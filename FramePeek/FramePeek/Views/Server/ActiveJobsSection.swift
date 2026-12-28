import SwiftUI

struct ActiveJobsSection: View {
    var viewModel: ServerViewModel

    var body: some View {
        ServerSection(title: "Active Jobs") {
            if viewModel.activeJobs.isEmpty {
                EmptyState(
                    icon: "tray",
                    title: "No active jobs",
                    hint: viewModel.isRunning ? nil : "Start the server to accept analysis requests"
                )
                .padding(.vertical, DesignSystem.Padding.md)
            } else {
                VStack(spacing: DesignSystem.Spacing.lg) {
                    ForEach(viewModel.activeJobs) { job in
                        ActiveJobCard(job: job, onCancel: { viewModel.cancelJob(job.id) })
                    }
                }
            }
        } accessory: {
            if !viewModel.activeJobs.isEmpty {
                Text("(\(viewModel.activeJobs.count))")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
