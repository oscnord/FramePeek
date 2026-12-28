import Foundation
import FramePeekCore

// MARK: - Webhook Configuration

/// Configuration for webhook callbacks
struct WebhookConfig: Codable, Sendable {
    let url: String
    var headers: [String: String]?
}

// MARK: - Webhook Payload

/// Payload sent to webhook endpoints
struct WebhookPayload: Codable, Sendable {
    let event: String              // "job.completed" or "job.failed"
    let jobId: String
    let status: JobStatus
    let duration: TimeInterval
    let result: TruncatedAnalysisResult?
    let truncated: [String]?       // Fields that were truncated
    let resultUrl: String          // Full result endpoint
    let error: String?
}

// MARK: - Truncated Analysis Result

/// Analysis result with potentially truncated large arrays
struct TruncatedAnalysisResult: Codable, Sendable {
    let metadata: ExtendedVideoInfo?
    let bitrate: TruncatedBitrateResult?
    let gop: GOPAnalysisOutput?
    let waveforms: [String: [WaveformSampleOutput]]?
    let sync: SyncAnalysisOutput?
    let keyframes: [KeyframeOutput]?
    let color: ColorAnalysisSummary?
    let loudness: LoudnessResult?
    let channels: ChannelsOutput?
    let atmos: AtmosOutput?
    let warnings: [String]?
}

/// Bitrate result with potentially truncated samples
struct TruncatedBitrateResult: Codable, Sendable {
    let mode: String
    let samples: [BitrateSampleOutput]?  // nil if truncated
    let sampleCount: Int
    let statistics: BitrateStatistics?
}

/// Basic bitrate statistics
struct BitrateStatistics: Codable, Sendable {
    let average: Double
    let max: Double
    let min: Double
}

// MARK: - Delivery Result

/// Result of a webhook delivery attempt
struct WebhookDeliveryResult: Sendable {
    let success: Bool
    let attempts: Int
    let statusCode: Int?
    let error: String?
}

// MARK: - Webhook Service

/// Actor handling webhook delivery with retry logic
actor WebhookService {
    
    // MARK: - Singleton
    
    static let shared = WebhookService()
    
    // MARK: - Configuration
    
    let maxRetries = 3
    let timeout: TimeInterval = 30
    let initialDelay: TimeInterval = 1.0
    let backoffFactor: Double = 2.0
    let maxPayloadSize = 1_048_576  // 1MB
    
    // Truncation thresholds
    let maxBitrateSamples = 1000
    let maxWaveformSamples = 1000
    let maxKeyframes = 500
    let maxGOPFrames = 5000
    
    // MARK: - Initialization
    
    private init() {}
    
    // MARK: - Public Methods
    
    /// Send a webhook with retry logic
    func send(config: WebhookConfig, payload: WebhookPayload) async -> WebhookDeliveryResult {
        guard let url = URL(string: config.url),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return WebhookDeliveryResult(
                success: false,
                attempts: 0,
                statusCode: nil,
                error: "Invalid webhook URL: \(config.url)"
            )
        }
        
        // Encode payload
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        
        guard let payloadData = try? encoder.encode(payload) else {
            return WebhookDeliveryResult(
                success: false,
                attempts: 0,
                statusCode: nil,
                error: "Failed to encode webhook payload"
            )
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = payloadData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("FramePeek/1.0", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = timeout
        config.headers?.forEach { request.setValue($1, forHTTPHeaderField: $0) }

        var failure = WebhookDeliveryResult(success: false, attempts: 0, statusCode: nil, error: nil)
        for attempt in 1...(maxRetries + 1) {
            if attempt > 1 {
                try? await Task.sleep(for: .seconds(initialDelay * pow(backoffFactor, Double(attempt - 2))))
            }

            do {
                let (_, response) = try await URLSession.shared.data(for: request)
                let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
                if (200..<300).contains(statusCode) {
                    return WebhookDeliveryResult(success: true, attempts: attempt, statusCode: statusCode, error: nil)
                }
                failure = WebhookDeliveryResult(success: false, attempts: attempt, statusCode: statusCode, error: "HTTP \(statusCode)")
                guard isTemporaryFailure(statusCode: statusCode) else { return failure }
            } catch {
                failure = WebhookDeliveryResult(success: false, attempts: attempt, statusCode: failure.statusCode, error: error.localizedDescription)
            }
        }
        return failure
    }
    
    /// Prepare a truncated payload from an analysis result
    func preparePayload(
        from job: AnalysisJob,
        result: AnalysisResult?
    ) -> WebhookPayload {
        var truncatedFields: [String] = []
        var truncatedResult: TruncatedAnalysisResult? = nil
        
        if let result = result {
            // Truncate bitrate samples if needed
            var truncatedBitrate: TruncatedBitrateResult? = nil
            if let bitrate = result.bitrate {
                let samples = bitrate.samples
                let sampleCount = samples.count
                
                var truncatedSamples: [BitrateSampleOutput]? = samples
                if sampleCount > maxBitrateSamples {
                    truncatedSamples = nil
                    truncatedFields.append("bitrate.samples")
                }
                
                truncatedBitrate = TruncatedBitrateResult(
                    mode: bitrate.mode,
                    samples: truncatedSamples,
                    sampleCount: sampleCount,
                    statistics: BitrateStatistics(
                        average: bitrate.stats.average,
                        max: bitrate.stats.max,
                        min: bitrate.stats.min
                    )
                )
            }
            
            // Truncate waveforms if needed
            var truncatedWaveforms: [String: [WaveformSampleOutput]]? = result.waveforms
            if let waveforms = result.waveforms {
                for (trackId, samples) in waveforms {
                    if samples.count > maxWaveformSamples {
                        truncatedWaveforms = nil
                        truncatedFields.append("waveforms.\(trackId)")
                        break
                    }
                }
            }
            
            // Truncate keyframes if needed
            var truncatedKeyframes: [KeyframeOutput]? = result.keyframes
            if let keyframes = result.keyframes, keyframes.count > maxKeyframes {
                truncatedKeyframes = nil
                truncatedFields.append("keyframes")
            }
            
            var truncatedGOP = result.gop
            let gopFrames = result.gop?.segments?.reduce(0) { $0 + ($1.frameCount ?? 0) } ?? 0
            if gopFrames > maxGOPFrames {
                truncatedGOP?.segments = nil
                truncatedFields.append("gop.segments")
            }

            truncatedResult = TruncatedAnalysisResult(
                metadata: result.metadata,
                bitrate: truncatedBitrate,
                gop: truncatedGOP,
                waveforms: truncatedWaveforms,
                sync: result.sync,
                keyframes: truncatedKeyframes,
                color: result.color,
                loudness: result.loudness,
                channels: result.channels,
                atmos: result.atmos,
                warnings: result.warnings
            )
            
            // Check total size and truncate further if needed
            let encoder = JSONEncoder()
            if let data = try? encoder.encode(truncatedResult), data.count > maxPayloadSize {
                // Payload still too large, remove result entirely
                truncatedResult = nil
                truncatedFields = ["result"]
            }
        }
        
        let event = job.status == .complete ? "job.completed" : "job.failed"
        
        return WebhookPayload(
            event: event,
            jobId: job.id,
            status: job.status,
            duration: job.duration ?? 0,
            result: truncatedResult,
            truncated: truncatedFields.isEmpty ? nil : truncatedFields,
            resultUrl: "/jobs/\(job.id)",
            error: job.error
        )
    }
}

/// Whether the receiver may accept the same request later. Other refusals are final.
func isTemporaryFailure(statusCode: Int) -> Bool {
    statusCode >= 500 || statusCode == 408 || statusCode == 429
}
