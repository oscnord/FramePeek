import SwiftUI

struct ServerStatusSection: View {
    var viewModel: ServerViewModel

    @State private var uptimeRefreshTrigger = false
    let uptimeTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ServerSection(title: "Server Status") {
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.lg) {
                HStack {
                    ColorDot(color: viewModel.isRunning ? Color.green : Color.secondary.opacity(0.5), size: 12)

                    Text(viewModel.isRunning ? "Server Running" : "Server Offline")
                        .font(.headline)

                    Spacer()

                    Button(viewModel.isRunning ? "Stop Server" : "Start Server") {
                        Task {
                            await viewModel.toggleServer()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(viewModel.isRunning ? .red : .accentColor)
                }

                Divider()

                HStack(spacing: DesignSystem.Spacing.xl2) {
                    if viewModel.isRunning {
                        HStack(spacing: DesignSystem.Spacing.sm) {
                            Text("URL:")
                                .foregroundStyle(.secondary)
                            Text(viewModel.serverURL)
                                .font(.system(.body, design: .monospaced))
                            CopyButton(title: "Copy URL", text: viewModel.serverURL)
                        }

                        HStack(spacing: DesignSystem.Spacing.sm) {
                            Text("Uptime:")
                                .foregroundStyle(.secondary)
                            let _ = uptimeRefreshTrigger
                            Text(viewModel.uptime)
                                .monospacedDigit()
                        }
                    } else {
                        HStack(spacing: DesignSystem.Spacing.sm) {
                            Text("Port:")
                                .foregroundStyle(.secondary)
                            Text("\(viewModel.configuration.port)")
                        }

                        HStack(spacing: DesignSystem.Spacing.sm) {
                            Text("Auth:")
                                .foregroundStyle(.secondary)
                            Text(viewModel.configuration.requiresAuth ? "Enabled" : "Disabled")
                        }

                        HStack(spacing: DesignSystem.Spacing.sm) {
                            Text("Remote:")
                                .foregroundStyle(.secondary)
                            Text(viewModel.configuration.allowRemoteConnections ? "Enabled" : "Disabled")
                        }
                    }

                    Spacer()

                    Button("Settings", systemImage: "gear") {
                        viewModel.showSettings = true
                    }
                }
                .font(.callout)

                if viewModel.configuration.requiresAuth {
                    Divider()

                    HStack(spacing: DesignSystem.Spacing.sm) {
                        Text("API Key:")
                            .foregroundStyle(.secondary)
                        Text(String(repeating: "*", count: 8))
                            .font(.system(.body, design: .monospaced))
                        CopyButton(title: "Copy API Key", text: viewModel.apiKey)
                    }
                    .font(.callout)
                }
            }
        }
        .onReceive(uptimeTimer) { _ in
            if viewModel.isRunning {
                uptimeRefreshTrigger.toggle()
            }
        }
    }
}
