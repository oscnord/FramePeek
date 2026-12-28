import Foundation
import SwiftUI
import FramePeekCore

/// ViewModel for the Server tab UI
@MainActor
@Observable
final class ServerViewModel {

    // MARK: - Properties

    /// Reference to the server manager
    let serverManager: ServerManager

    /// Whether the settings sheet is shown
    var showSettings: Bool = false

    /// Whether the JSON result sheet is shown
    var showResultSheet: Bool = false

    /// Selected job for viewing results
    var selectedJobId: String?

    /// Error alert message
    var errorMessage: String?
    var showError: Bool = false

    // MARK: - Computed Properties (pass-through via @Observable)

    var isRunning: Bool {
        serverManager.isRunning
    }

    var serverURL: String {
        serverManager.serverURL
    }

    var uptime: String {
        serverManager.uptimeFormatted
    }

    var configuration: ServerConfiguration {
        serverManager.configuration
    }

    var activeJobs: [AnalysisJob] {
        serverManager.jobQueue.activeJobs
    }

    var completedJobs: [CompletedJob] {
        serverManager.jobQueue.completedJobs
    }

    var activeJobCount: Int {
        serverManager.jobQueue.activeJobs.count
    }

    var apiKey: String {
        serverManager.configuration.apiKey
    }

    var requestLog: [RequestLogEntry] {
        serverManager.requestLogger.entries
    }

    // MARK: - Initialization

    init() {
        self.serverManager = ServerManager.shared
    }
    
    func clearRequestLog() {
        serverManager.requestLogger.clear()
    }

    // MARK: - Server Control

    func toggleServer() async {
        guard !isRunning else { return serverManager.stop() }
        do {
            try await serverManager.start()
        } catch {
            show(error.localizedDescription)
        }
    }

    func updateConfiguration(port: Int, enableAuth: Bool, allowRemote: Bool) {
        var configuration = serverManager.configuration
        configuration.port = port
        configuration.enableAuth = enableAuth || allowRemote
        configuration.allowRemoteConnections = allowRemote
        serverManager.updateConfiguration(configuration)
    }

    func regenerateAPIKey() {
        serverManager.regenerateAPIKey()
    }

    // MARK: - Jobs

    func cancelJob(_ jobId: String) {
        _ = serverManager.jobQueue.cancel(jobId: jobId)
    }

    func clearHistory() {
        serverManager.jobQueue.clearHistory()
    }

    func viewResult(jobId: String) {
        selectedJobId = jobId
        showResultSheet = true
    }

    func resultJSON(ofJob id: String) async -> String? {
        await serverManager.jobQueue.result(ofJob: id).flatMap(formattedJSON)
    }

    func show(_ message: String) {
        errorMessage = message
        showError = true
    }
}

private func formattedJSON(_ result: AnalysisResult) -> String? {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    return (try? encoder.encode(result)).map { String(decoding: $0, as: UTF8.self) }
}
