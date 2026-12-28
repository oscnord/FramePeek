import SwiftUI

struct APIDocumentationView: View {
    var viewModel: ServerViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.xl2) {
                if viewModel.isRunning {
                    HStack(alignment: .top, spacing: DesignSystem.Spacing.lg) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(.blue)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
                            Text("Server is running at \(viewModel.serverURL)")
                                .font(.callout)
                                .bold()
                            Text("Use the endpoints below to analyze files via the REST API.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                            Text("The app is sandboxed: path-based requests can only read files the app has access to, such as your Downloads folder or files previously opened in FramePeek. URL-based analysis (HLS ladders) is unrestricted. For unrestricted local file access, use the CLI: framepeek-cli mcp")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(DesignSystem.Padding.lg3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.blue.opacity(0.1))
                    .clipShape(.rect(cornerRadius: DesignSystem.CornerRadius.medium))
                }

                ServerSection(title: "Endpoints") {
                    VStack(alignment: .leading, spacing: DesignSystem.Spacing.lg) {
                        ForEach(endpoints) { endpoint in
                            if endpoint.id != endpoints.first?.id {
                                Divider()
                            }
                            EndpointRow(endpoint: endpoint, baseURL: viewModel.serverURL)
                        }
                    }
                }

                ServerSection(title: "Analysis Options") {
                    VStack(alignment: .leading, spacing: DesignSystem.Spacing.lg) {
                        Text("Include these in the request body's `options` object:")
                            .font(.callout)
                            .foregroundStyle(.secondary)

                        LazyVGrid(columns: [
                            GridItem(.flexible()),
                            GridItem(.flexible()),
                            GridItem(.flexible()),
                            GridItem(.flexible())
                        ], spacing: DesignSystem.Spacing.md2) {
                            OptionBadge(name: "info", description: "Metadata")
                            OptionBadge(name: "bitrate", description: "Bitrate graph")
                            OptionBadge(name: "gop", description: "GOP structure")
                            OptionBadge(name: "waveform", description: "Audio waveform")
                            OptionBadge(name: "sync", description: "A/V sync")
                            OptionBadge(name: "keyframes", description: "Keyframe list")
                            OptionBadge(name: "color", description: "Color analysis")
                            OptionBadge(name: "all", description: "All analyses")
                        }
                    }
                }
            }
            .padding(DesignSystem.Padding.lg3)
        }
    }

    private var endpoints: [Endpoint] {
        [
            Endpoint(
                method: "POST",
                path: "/mcp",
                description: "MCP endpoint for AI agents (Streamable HTTP): claude mcp add --transport http framepeek \(viewModel.serverURL)/mcp",
                example: """
                {
                  "jsonrpc": "2.0", "id": 1, "method": "tools/call",
                  "params": { "name": "media_summary", "arguments": { "path": "/path/to/video.mp4" } }
                }
                """
            ),
            Endpoint(
                method: "POST",
                path: "/analyze/path",
                description: "Analyze a video file by path (with optional webhook callback)",
                example: """
                {
                  "path": "/path/to/video.mp4",
                  "options": { "info": true, "bitrate": true },
                  "webhook": {
                    "url": "https://example.com/callback",
                    "headers": { "Authorization": "Bearer token" }
                  }
                }
                """
            ),
            Endpoint(
                method: "GET",
                path: "/jobs",
                description: "List all active and recent jobs"
            ),
            Endpoint(
                method: "GET",
                path: "/jobs/{id}",
                description: "Get job status and full analysis results"
            ),
            Endpoint(
                method: "DELETE",
                path: "/jobs/{id}",
                description: "Cancel a running job"
            ),
            Endpoint(
                method: "GET",
                path: "/health",
                description: "Health check endpoint"
            ),
            Endpoint(
                method: "GET",
                path: "/info",
                description: "Server capabilities and version info"
            )
        ]
    }
}
