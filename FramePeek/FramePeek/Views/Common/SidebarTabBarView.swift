import SwiftUI
import FramePeekCore

struct SidebarTabBarView: View {
    let tabManager: TabManager

    @State private var serverManager = ServerManager.shared

    private var selection: Binding<SidebarSelection?> {
        Binding {
            tabManager.selection
        } set: { selection in
            guard let selection else { return }
            // Deferred, since the list sets it while it is being updated
            Task { @MainActor in tabManager.selection = selection }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            List(selection: selection) {
                ForEach(tabManager.tabs) { tab in
                    SidebarTabRow(tab: tab, tabManager: tabManager)
                        .tag(SidebarSelection.tab(tab.id))
                }
            }
            .listStyle(.sidebar)

            Divider()

            VStack(spacing: DesignSystem.Padding.sm) {
                SidebarPageButton(title: "Streaming", icon: "dot.radiowaves.left.and.right", page: .streaming, tabManager: tabManager)

                SidebarPageButton(
                    title: "Server",
                    icon: "server.rack",
                    page: .server,
                    tabManager: tabManager,
                    status: serverManager.isRunning ? .green : .secondary.opacity(0.5),
                    count: serverManager.jobQueue.activeJobs.count
                )
            }
            .padding(DesignSystem.Padding.sm)
        }
    }
}

/// A page that is always there, below the open files
private struct SidebarPageButton: View {
    let title: LocalizedStringKey
    let icon: String
    let page: SidebarSelection
    let tabManager: TabManager
    var status: Color?
    var count = 0

    @State private var isHovered = false

    private var highlight: Color {
        if tabManager.selection == page { return .accentColor.opacity(0.2) }
        return isHovered ? .primary.opacity(0.05) : .clear
    }

    var body: some View {
        Button {
            tabManager.selection = page
        } label: {
            HStack(spacing: DesignSystem.Spacing.sm) {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .overlay(alignment: .topTrailing) {
                        if let status {
                            ColorDot(color: status, size: 6).offset(x: 2, y: -2)
                        }
                    }

                Text(title)

                Spacer()

                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor, in: .capsule)
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .background(highlight, in: .rect(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.1)) { isHovered = hovering }
        }
    }
}

private struct SidebarTabRow: View {
    let tab: TabItem
    let tabManager: TabManager

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.sm) {
            Text(tab.displayName)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: DesignSystem.Spacing.sm)

            if tab.viewModel.videoProblem != nil {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .accessibilityLabel(String(localized: "File is damaged"))
            }

            if tab.viewModel.isAnalyzing {
                ProgressView()
                    .controlSize(.small)
            }

            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .contextMenu {
            Button("Close", systemImage: "xmark", role: .destructive, action: close)

            Divider()

            if tabManager.tabs.count > 1 {
                Button("Close Other Tabs", systemImage: "xmark.circle", role: .destructive) {
                    Task { @MainActor in tabManager.closeOtherTabs(keeping: tab.id) }
                }
            }
            if tabManager.hasTabsToTheRight(of: tab.id) {
                Button("Close Tabs to the Right", systemImage: "arrow.right.circle", role: .destructive) {
                    Task { @MainActor in tabManager.closeTabsToTheRight(of: tab.id) }
                }
            }
        }
    }

    /// Deferred, since closing removes the row that is handling the click
    private func close() {
        Task { @MainActor in tabManager.closeTab(tab.id) }
    }
}

#Preview {
    SidebarTabBarView(tabManager: TabManager())
        .frame(height: 600)
}
