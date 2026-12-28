import Foundation
import FramePeekCore
import Observation

struct ServerConfiguration: Codable, Sendable {
    var port = 8080
    var enableAuth = true
    var apiKey = UUID().uuidString
    var allowRemoteConnections = false

    var bindAddress: String {
        allowRemoteConnections ? "0.0.0.0" : "127.0.0.1"
    }

    var requiresAuth: Bool {
        enableAuth || allowRemoteConnections
    }
}

/// Starts and stops the embedded HTTP server and keeps its settings
@MainActor
@Observable
final class ServerManager {
    static let shared = ServerManager()

    private(set) var isRunning = false
    private(set) var configuration = loadConfiguration()

    let jobQueue = JobQueue()
    let requestLogger = RequestLogger()

    private var startedAt: Date?
    /// Settings that the running server started with
    private var runningConfiguration: ServerConfiguration?

    @ObservationIgnored private var serverTask: Task<Void, Error>?
    @ObservationIgnored private var startFailure: Error?

    var uptime: TimeInterval {
        startedAt.map { Date.now.timeIntervalSince($0) } ?? 0
    }

    var uptimeFormatted: String {
        let seconds = Int(uptime)
        let hours = seconds / 3600
        let minutes = seconds % 3600 / 60

        if hours > 0 { return "\(hours)h \(minutes)m" }
        if minutes > 0 { return "\(minutes)m" }
        return "\(seconds)s"
    }

    var serverURL: String {
        let configuration = runningConfiguration ?? configuration
        return "http://\(configuration.bindAddress):\(configuration.port)"
    }

    private init() {}

    // MARK: - Lifecycle

    func start() async throws {
        guard serverTask == nil else { return }

        let configuration = configuration
        let task = Task.detached { [jobQueue, requestLogger] in
            try await runServer(configuration, jobQueue: jobQueue, requestLogger: requestLogger)
        }
        serverTask = task
        startFailure = nil
        watch(task)

        do {
            try await waitUntilReachable(port: configuration.port, task)
        } catch {
            stop(task)
            throw error
        }

        runningConfiguration = configuration
        startedAt = .now
        isRunning = true
        saveConfiguration()
    }

    func stop() {
        guard let serverTask else { return }
        stop(serverTask)
    }

    private func stop(_ task: Task<Void, Error>) {
        task.cancel()
        guard serverTask == task else { return }
        serverTask = nil
        runningConfiguration = nil
        startedAt = nil
        isRunning = false
    }

    /// Notices when the server ends by itself, for example because the port is taken
    private func watch(_ task: Task<Void, Error>) {
        Task {
            let result = await task.result
            guard serverTask == task else { return }
            if case .failure(let error) = result { startFailure = error }
            stop(task)
        }
    }

    private func waitUntilReachable(port: Int, _ task: Task<Void, Error>) async throws {
        guard let url = URL(string: "http://127.0.0.1:\(port)/health") else { throw ServerStartError(port: port) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 0.25

        for _ in 0..<30 {
            // First, so that another server on the same port is not mistaken for this one
            try await Task.sleep(for: .milliseconds(100))
            guard serverTask == task else { throw ServerStartError(port: port, reason: startFailure) }

            let response = try? await URLSession.shared.data(for: request).1
            if (response as? HTTPURLResponse)?.statusCode == 200 { return }
        }
        throw ServerStartError(port: port)
    }

    // MARK: - Settings

    func updateConfiguration(_ configuration: ServerConfiguration) {
        self.configuration = configuration
        saveConfiguration()
    }

    func regenerateAPIKey() {
        configuration.apiKey = UUID().uuidString
        saveConfiguration()
    }

    private static let configurationURL = URL.framePeekSupportDirectory.appending(path: "server_config.json")

    private static func loadConfiguration() -> ServerConfiguration {
        do {
            return try JSONDecoder().decode(ServerConfiguration.self, from: Data(contentsOf: configurationURL))
        } catch CocoaError.fileReadNoSuchFile {
            return ServerConfiguration()
        } catch {
            Log.server.error("Failed to load server configuration: \(error.localizedDescription)")
            return ServerConfiguration()
        }
    }

    private func saveConfiguration() {
        do {
            try FileManager.default.createDirectory(at: .framePeekSupportDirectory, withIntermediateDirectories: true)
            try JSONEncoder().encode(configuration).write(to: Self.configurationURL, options: .atomic)
        } catch {
            Log.server.error("Failed to save server configuration: \(error.localizedDescription)")
        }
    }
}

struct ServerStartError: LocalizedError {
    let port: Int
    var reason: Error?

    var errorDescription: String? {
        guard let reason else { return String(localized: "The server did not start on port \(String(port)).") }
        return String(localized: "The server could not start on port \(String(port)): \(String(describing: reason))")
    }
}

extension URL {
    static var framePeekSupportDirectory: URL {
        .applicationSupportDirectory.appending(path: "FramePeek", directoryHint: .isDirectory)
    }
}

/// True when the request's Host/authority targets the local machine.
func isLoopbackHost(_ authority: String?) -> Bool {
    guard let authority, !authority.isEmpty else { return false }
    let host = authority.hasPrefix("[")
        ? authority.prefix { $0 != "]" }.dropFirst()
        : authority.prefix { $0 != ":" }
    return ["127.0.0.1", "localhost", "::1"].contains(host)
}

/// Browsers name the page that sends a request. Only pages from this machine or from the server itself may.
func isTrustedOrigin(_ origin: String?, authority: String?) -> Bool {
    guard let origin else { return true }
    guard let scheme = origin.range(of: "://") else { return false }
    let originAuthority = String(origin[scheme.upperBound...])
    return isLoopbackHost(originAuthority) || originAuthority == authority
}
