import Foundation
import FramePeekCore

// MARK: - Job Status

/// Status of an analysis job
enum JobStatus: String, Codable, Sendable {
    case pending
    case processing
    case complete
    case failed
    case cancelled
}

// MARK: - Job Phase Status

/// Status of individual analysis phases within a job
enum JobPhaseStatus: String, Codable, Sendable {
    case pending
    case processing
    case complete
    case skipped
    case failed
}

// MARK: - Analysis Job

/// Represents a single analysis job in the queue
struct AnalysisJob: Identifiable, Sendable {
    let id: String
    let fileURL: URL
    let fileName: String
    let options: AnalysisOptions
    let createdAt: Date
    let source: JobSource
    let webhook: WebhookConfig?
    
    var status: JobStatus
    var progress: Double
    var currentPhase: AnalysisPhase?
    var phaseStatuses: [AnalysisPhase: JobPhaseStatus]
    var startedAt: Date?
    var completedAt: Date?
    var error: String?
    
    init(
        id: String = UUID().uuidString,
        fileURL: URL,
        options: AnalysisOptions,
        source: JobSource = .api,
        webhook: WebhookConfig? = nil
    ) {
        self.id = id
        self.fileURL = fileURL
        self.fileName = fileURL.lastPathComponent
        self.options = options
        self.createdAt = Date.now
        self.source = source
        self.webhook = webhook
        self.status = .pending
        self.progress = 0
        self.currentPhase = nil
        self.phaseStatuses = Self.initialPhaseStatuses(for: options)
        self.startedAt = nil
        self.completedAt = nil
        self.error = nil
    }
    
    /// Creates initial phase statuses based on options
    private static func initialPhaseStatuses(for options: AnalysisOptions) -> [AnalysisPhase: JobPhaseStatus] {
        var statuses: [AnalysisPhase: JobPhaseStatus] = [:]
        
        statuses[.metadata] = options.includeMetadata ? .pending : .skipped
        statuses[.bitrate] = options.includeBitrate ? .pending : .skipped
        statuses[.gop] = options.includeGOP ? .pending : .skipped
        statuses[.waveform] = options.includeWaveform ? .pending : .skipped
        statuses[.keyframes] = options.includeKeyframes ? .pending : .skipped
        statuses[.sync] = options.includeSync ? .pending : .skipped
        statuses[.loudness] = options.includeLoudness ? .pending : .skipped
        statuses[.channels] = options.includeChannels ? .pending : .skipped
        statuses[.atmos] = options.includeAtmos ? .pending : .skipped
        statuses[.color] = options.includeColor ? .pending : .skipped
        statuses[.thumbnails] = options.includeThumbnails ? .pending : .skipped
        
        return statuses
    }
    
    var phaseNames: [String: String] {
        Dictionary(uniqueKeysWithValues: phaseStatuses.map { ($0.key.rawValue, $0.value.rawValue) })
    }

    /// Duration of the job (if completed or in progress)
    var duration: TimeInterval? {
        guard let started = startedAt else { return nil }
        let end = completedAt ?? Date.now
        return end.timeIntervalSince(started)
    }
    
    /// Formatted duration string
    var durationFormatted: String? {
        duration?.jobDurationFormatted
    }
}

extension TimeInterval {
    var jobDurationFormatted: String {
        if self < 1 {
            return String(format: "%.0fms", self * 1000)
        } else if self < 60 {
            return String(format: "%.1fs", self)
        } else {
            let minutes = Int(self) / 60
            let seconds = Int(self) % 60
            return "\(minutes)m \(seconds)s"
        }
    }
}

// MARK: - Job Source

/// Where the job originated from
enum JobSource: String, Codable, Sendable {
    case api           // REST API request
    case upload        // File upload via API
    case gui           // Started from GUI
}

// MARK: - Completed Job

/// A finished job in the history. Its result is in a file of its own, see `JobHistoryStore`.
struct CompletedJob: Identifiable, Codable, Sendable {
    let id: String
    let fileName: String
    let filePath: String
    let source: JobSource
    let createdAt: Date
    // Optional, since history from older versions lacks them
    let startedAt: Date?
    let phases: [String: String]?
    let completedAt: Date
    let duration: TimeInterval
    let status: JobStatus
    let error: String?

    init(from job: AnalysisJob) {
        id = job.id
        fileName = job.fileName
        filePath = job.fileURL.path
        source = job.source
        createdAt = job.createdAt
        startedAt = job.startedAt
        phases = job.phaseNames
        completedAt = job.completedAt ?? Date.now
        duration = job.duration ?? 0
        status = job.status
        error = job.error
    }

    /// Formatted duration string
    var durationFormatted: String {
        duration.jobDurationFormatted
    }
    
    /// Relative time string (e.g., "5 min ago")
    var relativeTimeString: String {
        Self.relativeFormatter.localizedString(for: completedAt, relativeTo: Date.now)
    }

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter
    }()
}

// MARK: - API Response Models

/// Response for job status endpoint
struct JobStatusResponse: Codable, Sendable {
    let id: String
    let status: JobStatus
    let progress: Double
    let currentPhase: String?
    let phases: [String: String]
    let createdAt: Date
    let startedAt: Date?
    let completedAt: Date?
    let error: String?
    let result: AnalysisResult?
    
    init(from job: AnalysisJob) {
        id = job.id
        status = job.status
        progress = job.progress
        currentPhase = job.currentPhase?.rawValue
        phases = job.phaseNames
        createdAt = job.createdAt
        startedAt = job.startedAt
        completedAt = nil
        error = nil
        result = nil
    }

    init(from job: CompletedJob, result: AnalysisResult?) {
        id = job.id
        status = job.status
        progress = 1
        currentPhase = nil
        phases = job.phases ?? [:]
        createdAt = job.createdAt
        startedAt = job.startedAt
        completedAt = job.completedAt
        error = job.error
        self.result = result
    }
}

/// Response for job list endpoint
struct JobListResponse: Codable, Sendable {
    let activeJobs: [JobSummary]
    let recentJobs: [JobSummary]
    
    struct JobSummary: Codable, Sendable {
        let id: String
        let fileName: String
        let status: JobStatus
        let progress: Double
        let createdAt: Date
        let completedAt: Date?
    }
}

extension JobListResponse.JobSummary {
    init(_ job: AnalysisJob) {
        self.init(id: job.id, fileName: job.fileName, status: job.status, progress: job.progress, createdAt: job.createdAt, completedAt: nil)
    }

    init(_ job: CompletedJob) {
        self.init(id: job.id, fileName: job.fileName, status: job.status, progress: 1, createdAt: job.createdAt, completedAt: job.completedAt)
    }
}

/// Request body for analyze/path endpoint
struct AnalyzePathRequest: Codable, Sendable {
    let path: String
    let options: AnalyzeOptions?
    let webhook: WebhookConfig?
    
    struct AnalyzeOptions: Codable, Sendable {
        var all: Bool?
        var info: Bool?
        var bitrate: Bool?
        var gop: Bool?
        var waveform: Bool?
        var sync: Bool?
        var color: Bool?
        var keyframes: Bool?
        var thumbnails: Bool?
        var bitrateMode: String?
        var maxSamples: Int?
        var gopFrameTypes: Bool?
        var gopMaxSeconds: Double?
        var loudness: Bool?
        var channels: Bool?
        var atmos: Bool?
        var audioTrack: Int?
        var atmosTime: Double?
        
        /// Convert to FramePeekCore AnalysisOptions
        func toAnalysisOptions() -> AnalysisOptions {
            let runAll = all ?? false
            let runInfo = info ?? (!runAll && bitrate != true && gop != true && waveform != true && sync != true && color != true && keyframes != true && thumbnails != true && loudness != true && channels != true && atmos != true)
            
            var mode: BitrateVisualizationMode = .second
            if let modeStr = bitrateMode {
                switch modeStr {
                case "frame": mode = .frame
                case "gop": mode = .gop
                default: mode = .second
                }
            }
            
            return AnalysisOptions(
                includeMetadata: runAll || runInfo,
                includeBitrate: runAll || (bitrate ?? false),
                includeGOP: runAll || (gop ?? false),
                includeWaveform: runAll || (waveform ?? false),
                includeSync: runAll || (sync ?? false),
                includeColor: runAll || (color ?? false),
                includeKeyframes: runAll || (keyframes ?? false),
                includeThumbnails: thumbnails ?? false,
                includeLoudness: runAll || (loudness ?? false),
                includeChannels: runAll || (channels ?? false),
                includeAtmos: runAll || (atmos ?? false),
                audioTrack: audioTrack ?? 1,
                atmosTime: atmosTime,
                bitrateMode: mode,
                maxSamples: min(max(maxSamples ?? 2000, 1), 20_000),
                gopDetectFrameTypes: gopFrameTypes ?? true,
                gopMaxScanSeconds: gopMaxSeconds
            )
        }
    }
}

/// Response when job is created
struct JobCreatedResponse: Codable, Sendable {
    let id: String
    let status: JobStatus
    let message: String
    
    init(job: AnalysisJob) {
        self.id = job.id
        self.status = job.status
        self.message = "Job created successfully"
    }
}
