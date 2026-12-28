import Foundation
import FramePeekCore

/// Keeps finished jobs on disk: one small index, and a file of its own for each result
actor JobHistoryStore {
    private let indexURL: URL
    private let resultsURL: URL

    init(directory: URL = .framePeekSupportDirectory) {
        indexURL = directory.appending(path: "job_history.json")
        resultsURL = directory.appending(path: "job_results", directoryHint: .isDirectory)
    }

    func load() -> [CompletedJob] {
        guard let data = try? Data(contentsOf: indexURL) else { return [] }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let jobs = try decoder.decode([CompletedJob].self, from: data)
            moveEmbeddedResults(from: data, jobs)
            return jobs
        } catch {
            Log.server.error("Failed to load job history: \(error.localizedDescription)")
            return []
        }
    }

    func save(_ jobs: [CompletedJob]) {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            try write(encoder.encode(jobs), to: indexURL)
        } catch {
            Log.server.error("Failed to save job history: \(error.localizedDescription)")
        }
    }

    func save(_ result: AnalysisResult, ofJob id: String) {
        do {
            try write(JSONEncoder().encode(result), to: resultURL(id))
        } catch {
            Log.server.error("Failed to save the result of a job: \(error.localizedDescription)")
        }
    }

    func result(ofJob id: String) -> AnalysisResult? {
        guard let data = try? Data(contentsOf: resultURL(id)) else { return nil }
        return try? JSONDecoder().decode(AnalysisResult.self, from: data)
    }

    func removeResults(ofJobs ids: [String]) {
        for id in ids { try? FileManager.default.removeItem(at: resultURL(id)) }
    }

    func clear() {
        try? FileManager.default.removeItem(at: indexURL)
        try? FileManager.default.removeItem(at: resultsURL)
    }

    /// Up to version 1.5 the index held every result
    private func moveEmbeddedResults(from data: Data, _ jobs: [CompletedJob]) {
        struct OldJob: Decodable {
            let id: String
            let resultJSON: Data?
        }
        let old = ((try? JSONDecoder().decode([OldJob].self, from: data)) ?? []).filter { $0.resultJSON != nil }
        guard !old.isEmpty else { return }

        do {
            for job in old { try job.resultJSON.map { try write($0, to: resultURL(job.id)) } }
            save(jobs)
        } catch {
            Log.server.error("Failed to move old job results: \(error.localizedDescription)")
        }
    }

    private func resultURL(_ id: String) -> URL {
        resultsURL.appending(path: "\(id).json")
    }

    private func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
