import CryptoKit
import Foundation
import FramePeekCore
import HTTPTypes
import Hummingbird

/// Serves the API until the task is cancelled
func runServer(_ configuration: ServerConfiguration, jobQueue: JobQueue, requestLogger: RequestLogger) async throws {
    let router = Router()
    router.add(middleware: RequestGate(allowsRemote: configuration.allowRemoteConnections, requestLogger: requestLogger))
    addStatusRoutes(to: router, jobQueue: jobQueue)
    addJobRoutes(to: router, jobQueue: jobQueue)
    addMCPRoutes(to: router)

    let app = Application(
        router: router,
        configuration: .init(address: .hostname(configuration.bindAddress, port: configuration.port))
    )
    try await app.runService()
}

private func addStatusRoutes(to router: Router<BasicRequestContext>, jobQueue: JobQueue) {
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"

    router.get("/health") { _, _ in
        HealthResponse(status: "healthy", version: version, uptime: await ServerManager.shared.uptime)
    }

    router.get("/info") { _, _ in
        await ServerInfoResponse(
            name: "FramePeek",
            version: version,
            capabilities: ["metadata", "bitrate", "gop", "waveform", "sync", "color", "keyframes", "thumbnails", "loudness", "channels", "atmos", "mcp"],
            activeJobs: jobQueue.activeJobs.count,
            queuedJobs: jobQueue.pendingCount
        )
    }
}

private func addJobRoutes(to router: Router<BasicRequestContext>, jobQueue: JobQueue) {
    router.post("/analyze/path") { request, context -> JobCreatedResponse in
        let body = try await request.decode(as: AnalyzePathRequest.self, context: context)
        guard FileManager.default.fileExists(atPath: body.path) else {
            throw HTTPError(.notFound, message: "File not found: \(body.path)")
        }

        let job = AnalysisJob(
            fileURL: URL(fileURLWithPath: body.path),
            options: body.options?.toAnalysisOptions() ?? .metadataOnly,
            webhook: body.webhook
        )
        guard await jobQueue.enqueue(job) else {
            throw HTTPError(.tooManyRequests, message: "The queue is full. Try again when a job has finished.")
        }
        return JobCreatedResponse(job: job)
    }

    router.get("/jobs") { _, _ in
        await jobQueue.list()
    }

    router.get("/jobs/{id}") { _, context -> JobStatusResponse in
        let id = try context.parameters.require("id")
        guard let status = await jobQueue.status(ofJob: id) else {
            throw HTTPError(.notFound, message: "Job not found: \(id)")
        }
        return status
    }

    router.delete("/jobs/{id}") { _, context -> CancelResponse in
        let id = try context.parameters.require("id")
        guard await jobQueue.cancel(jobId: id) else {
            throw HTTPError(.notFound, message: "Job not found or already completed: \(id)")
        }
        return CancelResponse(id: id, cancelled: true)
    }
}

/// MCP over the Streamable HTTP transport
private func addMCPRoutes(to router: Router<BasicRequestContext>) {
    let mcpServer = MCPServer()

    router.post("/mcp") { request, _ -> Response in
        let buffer = try await request.body.collect(upTo: 4 * 1024 * 1024)
        let reply = await mcpServer.handleHTTP(String(buffer: buffer))
        guard let body = reply.body else { return Response(status: .accepted) }
        return Response(status: .ok, headers: [.contentType: "application/json"], body: .init(byteBuffer: ByteBuffer(string: body)))
    }

    // No server-initiated messages, so no SSE stream to offer
    router.get("/mcp") { _, _ in
        Response(status: .methodNotAllowed)
    }
}

// MARK: - Access

/// Turns away requests that may not use the API, and logs every request
private struct RequestGate<Context: RequestContext>: RouterMiddleware {
    let allowsRemote: Bool
    let requestLogger: RequestLogger

    func handle(
        _ request: Request,
        context: Context,
        next: (Request, Context) async throws -> Response
    ) async throws -> Response {
        let start = Date.now
        do {
            if request.uri.path != "/health" { try await authorize(request) }
            let response = try await next(request, context)
            await log(request, status: response.status, since: start)
            return response
        } catch {
            await log(request, status: (error as? any HTTPResponseError)?.status ?? .internalServerError, since: start)
            throw error
        }
    }

    private func authorize(_ request: Request) async throws {
        let authority = request.head.authority
        // Without these two, a web page could use the API through the visitor's browser
        guard allowsRemote || isLoopbackHost(authority), isTrustedOrigin(request.headers[.origin], authority: authority) else {
            throw HTTPError(.forbidden, message: "Forbidden")
        }

        // Read for every request, so that a new key replaces the old one at once
        let configuration = await ServerManager.shared.configuration
        let needsKey = allowsRemote || configuration.requiresAuth
        guard !needsKey || isAuthorized(request.headers, apiKey: configuration.apiKey) else {
            throw HTTPError(.unauthorized, message: "Unauthorized")
        }
    }

    private func log(_ request: Request, status: HTTPResponse.Status, since start: Date) async {
        await requestLogger.log(
            method: request.method.rawValue,
            path: request.uri.path,
            statusCode: status.code,
            duration: Date.now.timeIntervalSince(start)
        )
    }
}

/// Accepts the key as a bearer token, as the whole Authorization header or as X-API-Key
private func isAuthorized(_ headers: HTTPFields, apiKey: String) -> Bool {
    let expected = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !expected.isEmpty else { return false }

    let authorization = headers[.authorization]?.trimmingCharacters(in: .whitespacesAndNewlines)
    let isBearer = authorization?.lowercased().hasPrefix("bearer ") == true
    let candidates = [
        isBearer ? authorization.map { String($0.dropFirst("Bearer ".count)) } : authorization,
        HTTPField.Name("x-api-key").flatMap { headers[$0] },
    ]
    return candidates.compactMap(\.self).contains {
        matchesAPIKey($0.trimmingCharacters(in: .whitespacesAndNewlines), expected)
    }
}

/// Compares two secrets in constant time via their SHA-256 digests
private func matchesAPIKey(_ candidate: String, _ expected: String) -> Bool {
    SHA256.hash(data: Data(candidate.utf8)) == SHA256.hash(data: Data(expected.utf8))
}

// MARK: - Responses

private struct HealthResponse: ResponseCodable {
    let status: String
    let version: String
    let uptime: TimeInterval
}

private struct ServerInfoResponse: ResponseCodable {
    let name: String
    let version: String
    let capabilities: [String]
    let activeJobs: Int
    let queuedJobs: Int
}

private struct CancelResponse: ResponseCodable {
    let id: String
    let cancelled: Bool
}

extension JobCreatedResponse: ResponseCodable {}
extension JobListResponse: ResponseCodable {}
extension JobStatusResponse: ResponseCodable {}
