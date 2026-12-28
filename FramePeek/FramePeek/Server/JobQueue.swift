import Foundation
import FramePeekCore
import Observation

/// Runs analysis jobs, a few at a time, and remembers the finished ones
@MainActor
@Observable
final class JobQueue {
    private(set) var activeJobs: [AnalysisJob] = []
    private(set) var completedJobs: [CompletedJob] = []

    private let maxConcurrentJobs = 2
    private let maxPendingJobs: Int
    private let maxHistoryCount = 100

    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private let history: JobHistoryStore

    var pendingCount: Int {
        activeJobs.count { $0.status == .pending }
    }

    init(history: JobHistoryStore = JobHistoryStore(), maxPendingJobs: Int = 100) {
        self.history = history
        self.maxPendingJobs = maxPendingJobs
        Task { completedJobs += await history.load() }
    }

    /// Returns false when too many jobs are waiting already
    func enqueue(_ job: AnalysisJob) -> Bool {
        guard pendingCount < maxPendingJobs else { return false }
        activeJobs.append(job)
        startNextJob()
        return true
    }

    func cancel(jobId: String) -> Bool {
        tasks[jobId]?.cancel()
        return finish(jobId, status: .cancelled) != nil
    }

    func clearHistory() {
        let ids = completedJobs.map(\.id)
        completedJobs.removeAll()
        Task {
            await history.save(completedJobs)
            await history.removeResults(ofJobs: ids)
        }
    }

    // MARK: - Lookups

    func list() -> JobListResponse {
        JobListResponse(
            activeJobs: activeJobs.map(JobListResponse.JobSummary.init),
            recentJobs: completedJobs.prefix(20).map(JobListResponse.JobSummary.init)
        )
    }

    func status(ofJob id: String) async -> JobStatusResponse? {
        if let job = activeJobs.first(where: { $0.id == id }) { return JobStatusResponse(from: job) }
        guard let job = completedJobs.first(where: { $0.id == id }) else { return nil }
        return JobStatusResponse(from: job, result: await result(ofJob: id))
    }

    func result(ofJob id: String) async -> AnalysisResult? {
        await history.result(ofJob: id)
    }

    // MARK: - Running

    private func startNextJob() {
        guard tasks.count < maxConcurrentJobs,
              let index = activeJobs.firstIndex(where: { $0.status == .pending }) else { return }

        activeJobs[index].status = .processing
        activeJobs[index].startedAt = .now
        let job = activeJobs[index]
        tasks[job.id] = Task { await run(job) }
    }

    private func run(_ job: AnalysisJob) async {
        var result: AnalysisResult?
        var failure: Error?
        do {
            result = try await AnalysisEngine().analyze(url: job.fileURL, options: job.options) { [weak self] event in
                Task { @MainActor [weak self] in self?.applyProgress(event, jobId: job.id) }
            }
            // Saved before the job counts as complete, since a client may ask for the result right away
            if let result { try await history.save(result, ofJob: job.id) }
        } catch {
            failure = error
        }

        // A cancelled job keeps its place until its work has really ended
        tasks[job.id] = nil
        guard !Task.isCancelled else {
            startNextJob()
            return await history.removeResults(ofJobs: [job.id])
        }

        let finished = finish(job.id, status: failure == nil ? .complete : .failed, error: failure?.localizedDescription)
        startNextJob()

        guard let finished, let webhook = job.webhook else { return }
        await sendWebhook(webhook, for: finished, result: result)
    }

    /// Moves a job from the active ones to the history
    @discardableResult
    private func finish(_ jobId: String, status: JobStatus, error: String? = nil) -> AnalysisJob? {
        guard let index = activeJobs.firstIndex(where: { $0.id == jobId }) else { return nil }

        var job = activeJobs.remove(at: index)
        job.status = status
        job.completedAt = .now
        job.error = error
        // The last progress events may still be on their way
        if status == .complete { job.phaseStatuses = job.phaseStatuses.mapValues { $0 == .skipped ? .skipped : .complete } }

        completedJobs.insert(CompletedJob(from: job), at: 0)
        let dropped = completedJobs.dropFirst(maxHistoryCount).map(\.id)
        completedJobs = Array(completedJobs.prefix(maxHistoryCount))
        Task {
            await history.save(completedJobs)
            await history.removeResults(ofJobs: dropped)
        }
        return job
    }

    private func sendWebhook(_ webhook: WebhookConfig, for job: AnalysisJob, result: AnalysisResult?) async {
        let payload = await WebhookService.shared.preparePayload(from: job, result: result)
        let delivery = await WebhookService.shared.send(config: webhook, payload: payload)
        ServerManager.shared.requestLogger.logWebhook(
            url: webhook.url,
            success: delivery.success,
            attempts: delivery.attempts,
            statusCode: delivery.statusCode,
            error: delivery.error
        )
    }

    private func applyProgress(_ event: AnalysisProgress, jobId: String) {
        guard let index = activeJobs.firstIndex(where: { $0.id == jobId }) else { return }

        switch event {
        case .started(let phase):
            activeJobs[index].currentPhase = phase
            activeJobs[index].phaseStatuses[phase] = .processing

        case .phaseComplete(let phase):
            activeJobs[index].phaseStatuses[phase] = .complete
            if activeJobs[index].currentPhase == phase {
                activeJobs[index].currentPhase = AnalysisPhase.allCases.first { activeJobs[index].phaseStatuses[$0] == .processing }
            }
            let statuses = activeJobs[index].phaseStatuses.values
            let enabled = statuses.count { $0 != .skipped }
            let done = statuses.count { $0 == .complete }
            // Events arrive in independent tasks, so an older one may come last
            activeJobs[index].progress = max(activeJobs[index].progress, Double(done) / Double(max(enabled, 1)))

        case .progress, .complete, .failed:
            break
        }
    }
}
