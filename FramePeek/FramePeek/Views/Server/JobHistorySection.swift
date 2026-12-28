import SwiftUI

struct JobHistorySection: View {
    var viewModel: ServerViewModel

    var body: some View {
        ServerSection(title: "Job History") {
            if viewModel.completedJobs.isEmpty {
                EmptyState(icon: "clock.arrow.circlepath", title: "No job history")
                    .padding(.vertical, DesignSystem.Padding.md)
            } else {
                VStack(spacing: 0) {
                    ForEach(viewModel.completedJobs) { job in
                        JobHistoryRow(job: job, viewModel: viewModel)

                        if job.id != viewModel.completedJobs.last?.id {
                            Divider()
                        }
                    }
                }
            }
        } accessory: {
            if !viewModel.completedJobs.isEmpty {
                ClearButton(action: viewModel.clearHistory)
            }
        }
    }
}
