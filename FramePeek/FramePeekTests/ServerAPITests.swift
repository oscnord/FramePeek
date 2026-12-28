import Foundation
import Testing
@testable import FramePeek
@testable import FramePeekCore

struct ServerAccessTests {
    @Test(arguments: ["127.0.0.1", "127.0.0.1:8080", "localhost", "localhost:8080", "[::1]:8080"])
    func localHostsAreLoopback(host: String) {
        #expect(isLoopbackHost(host))
    }

    @Test(arguments: [nil, "", "attacker.example:8080", "192.168.1.20:8080", "localhost.attacker.example"])
    func otherHostsAreNotLoopback(host: String?) {
        #expect(!isLoopbackHost(host))
    }

    @Test func onlyOwnPagesMaySendRequests() {
        #expect(isTrustedOrigin(nil, authority: "127.0.0.1:8080"))
        #expect(isTrustedOrigin("http://localhost:3000", authority: "127.0.0.1:8080"))
        #expect(isTrustedOrigin("http://192.168.1.20:8080", authority: "192.168.1.20:8080"))
        #expect(!isTrustedOrigin("https://attacker.example", authority: "127.0.0.1:8080"))
        #expect(!isTrustedOrigin("http://localhost.attacker.example", authority: "127.0.0.1:8080"))
        #expect(!isTrustedOrigin("null", authority: "127.0.0.1:8080"))
    }

    @Test func remoteAccessAlwaysNeedsTheKey() {
        #expect(ServerConfiguration(enableAuth: false, allowRemoteConnections: true).requiresAuth)
        #expect(!ServerConfiguration(enableAuth: false, allowRemoteConnections: false).requiresAuth)
    }
}

struct AnalyzeRequestTests {
    private func options(_ json: String) throws -> AnalysisOptions {
        let body = #"{"path": "/video.mp4", "options": \#(json)}"#
        return try #require(JSONDecoder().decode(AnalyzePathRequest.self, from: Data(body.utf8)).options).toAnalysisOptions()
    }

    @Test func noChoiceMeansMetadataOnly() throws {
        let options = try options("{}")
        #expect(options.includeMetadata)
        #expect(!options.includeBitrate)
        #expect(!options.includeGOP)
    }

    @Test func choicesReplaceTheDefault() throws {
        let options = try options(#"{"bitrate": true, "gop": true, "bitrateMode": "frame"}"#)
        #expect(!options.includeMetadata)
        #expect(options.includeBitrate)
        #expect(options.includeGOP)
        #expect(!options.includeWaveform)
        #expect(options.bitrateMode == .frame)
    }

    @Test func loudnessAloneLeavesOutMetadata() throws {
        let options = try options(#"{"loudness": true}"#)
        #expect(options.includeLoudness)
        #expect(!options.includeMetadata)
    }

    @Test func allTurnsOnEveryAnalysisButThumbnails() throws {
        let options = try options(#"{"all": true}"#)
        #expect(options.includeMetadata && options.includeBitrate && options.includeGOP && options.includeWaveform)
        #expect(options.includeSync && options.includeColor && options.includeKeyframes && options.includeLoudness)
        #expect(options.includeChannels && options.includeAtmos)
        #expect(!options.includeThumbnails)
    }

    @Test func sampleCountIsLimited() throws {
        #expect(try options(#"{"maxSamples": 5000}"#).maxSamples == 5000)
        #expect(try options(#"{"maxSamples": 0}"#).maxSamples == 1)
        #expect(try options(#"{"maxSamples": 9000000}"#).maxSamples == 20_000)
    }
}

@MainActor
struct JobQueueTests {
    private let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)

    @Test func refusesJobsWhenTooManyAreWaiting() {
        let queue = JobQueue(history: JobHistoryStore(directory: directory), maxPendingJobs: 1)
        let accepted = (0..<4).map { _ in
            queue.enqueue(AnalysisJob(fileURL: URL(filePath: "/missing.mp4"), options: .metadataOnly))
        }
        // Two run, one waits
        #expect(accepted == [true, true, true, false])
    }

    @Test(.timeLimit(.minutes(1))) func aJobWhoseResultCannotBeSavedFails() async throws {
        // A file where the folder should be
        try Data().write(to: directory)
        let source = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/golden-h264.mp4")
        try #require(FileManager.default.fileExists(atPath: source.path))

        let queue = JobQueue(history: JobHistoryStore(directory: directory))
        #expect(queue.enqueue(AnalysisJob(fileURL: source, options: .metadataOnly)))
        while queue.completedJobs.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        #expect(queue.completedJobs.map(\.status) == [.failed])
    }

    @Test func resultsFromOlderVersionsMoveOutOfTheIndex() async throws {
        let result = #"{"metadata":null}"#
        let index = """
        [{"id": "a", "fileName": "a.mp4", "filePath": "/a.mp4", "source": "api", "status": "complete", "duration": 1,
          "createdAt": "2026-01-01T10:00:00Z", "completedAt": "2026-01-01T10:00:01Z", "resultJSON": "\(Data(result.utf8).base64EncodedString())"}]
        """
        let indexURL = directory.appending(path: "job_history.json")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(index.utf8).write(to: indexURL)

        let store = JobHistoryStore(directory: directory)
        #expect(await store.load().map(\.id) == ["a"])
        #expect(try String(contentsOf: directory.appending(path: "job_results/a.json"), encoding: .utf8) == result)
        #expect(try !String(contentsOf: indexURL, encoding: .utf8).contains("resultJSON"))
        #expect(await store.load().map(\.id) == ["a"])
    }

    @Test func onlyTemporaryWebhookFailuresAreRetried() {
        #expect([500, 503, 408, 429].allSatisfy(isTemporaryFailure))
        #expect(![301, 400, 401, 404, 410].contains(where: isTemporaryFailure))
    }

    @Test func requestLogKeepsTheLatest() {
        let logger = RequestLogger(maxEntries: 2)
        for path in ["/1", "/2", "/3"] { logger.log(method: "GET", path: path, statusCode: 200, duration: 0) }
        #expect(logger.entries.map(\.path) == ["/3", "/2"])
    }
}
