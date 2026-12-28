import AppKit
import CryptoKit
import AVFoundation

// MARK: - Analysis Options

/// Configuration options for running analysis
public struct AnalysisOptions: Codable, Sendable {
    // What to analyze
    public var includeMetadata: Bool
    public var includeBitrate: Bool
    public var includeGOP: Bool
    public var includeWaveform: Bool
    public var includeSync: Bool
    public var includeColor: Bool
    public var includeKeyframes: Bool
    public var includeThumbnails: Bool
    public var includeLoudness: Bool
    
    // Bitrate options
    public var bitrateMode: BitrateVisualizationMode
    public var maxSamples: Int
    
    // GOP options
    public var gopDetectFrameTypes: Bool
    public var gopMaxScanSeconds: Double?
    public var gopStatsOnly: Bool
    
    // Thumbnail options
    public var thumbnailCount: Int
    public var thumbnailSize: ThumbnailSize
    public var thumbnailOutputDirectory: URL?
    
    public init(
        includeMetadata: Bool = true,
        includeBitrate: Bool = false,
        includeGOP: Bool = false,
        includeWaveform: Bool = false,
        includeSync: Bool = false,
        includeColor: Bool = false,
        includeKeyframes: Bool = false,
        includeThumbnails: Bool = false,
        includeLoudness: Bool = false,
        bitrateMode: BitrateVisualizationMode = .second,
        maxSamples: Int = 2000,
        gopDetectFrameTypes: Bool = true,
        gopMaxScanSeconds: Double? = nil,
        gopStatsOnly: Bool = false,
        thumbnailCount: Int = 10,
        thumbnailSize: ThumbnailSize = .medium,
        thumbnailOutputDirectory: URL? = nil
    ) {
        self.includeMetadata = includeMetadata
        self.includeBitrate = includeBitrate
        self.includeGOP = includeGOP
        self.includeWaveform = includeWaveform
        self.includeSync = includeSync
        self.includeColor = includeColor
        self.includeKeyframes = includeKeyframes
        self.includeThumbnails = includeThumbnails
        self.includeLoudness = includeLoudness
        self.bitrateMode = bitrateMode
        self.maxSamples = maxSamples
        self.gopDetectFrameTypes = gopDetectFrameTypes
        self.gopMaxScanSeconds = gopMaxScanSeconds
        self.gopStatsOnly = gopStatsOnly
        self.thumbnailCount = thumbnailCount
        self.thumbnailSize = thumbnailSize
        self.thumbnailOutputDirectory = thumbnailOutputDirectory
    }
    
    /// Convenience initializer for metadata-only analysis
    public static var metadataOnly: AnalysisOptions {
        AnalysisOptions(includeMetadata: true)
    }

    // Persisted job history predates includeLoudness; decode it as optional
    // so stored AnalysisOptions still round-trip
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        includeMetadata = try container.decode(Bool.self, forKey: .includeMetadata)
        includeBitrate = try container.decode(Bool.self, forKey: .includeBitrate)
        includeGOP = try container.decode(Bool.self, forKey: .includeGOP)
        includeWaveform = try container.decode(Bool.self, forKey: .includeWaveform)
        includeSync = try container.decode(Bool.self, forKey: .includeSync)
        includeColor = try container.decode(Bool.self, forKey: .includeColor)
        includeKeyframes = try container.decode(Bool.self, forKey: .includeKeyframes)
        includeThumbnails = try container.decode(Bool.self, forKey: .includeThumbnails)
        includeLoudness = try container.decodeIfPresent(Bool.self, forKey: .includeLoudness) ?? false
        bitrateMode = try container.decode(BitrateVisualizationMode.self, forKey: .bitrateMode)
        maxSamples = try container.decode(Int.self, forKey: .maxSamples)
        gopDetectFrameTypes = try container.decode(Bool.self, forKey: .gopDetectFrameTypes)
        gopMaxScanSeconds = try container.decodeIfPresent(Double.self, forKey: .gopMaxScanSeconds)
        gopStatsOnly = try container.decode(Bool.self, forKey: .gopStatsOnly)
        thumbnailCount = try container.decode(Int.self, forKey: .thumbnailCount)
        thumbnailSize = try container.decode(ThumbnailSize.self, forKey: .thumbnailSize)
        thumbnailOutputDirectory = try container.decodeIfPresent(URL.self, forKey: .thumbnailOutputDirectory)
    }
    
    /// Convenience initializer for full analysis
    public static var all: AnalysisOptions {
        AnalysisOptions(
            includeMetadata: true,
            includeBitrate: true,
            includeGOP: true,
            includeWaveform: true,
            includeSync: true,
            includeColor: false, // Color analysis is expensive, opt-in
            includeKeyframes: true,
            includeThumbnails: false
        )
    }
}

// MARK: - Analysis Progress

/// Represents the current state of analysis
public enum AnalysisPhase: String, Codable, CaseIterable, Sendable {
    case metadata
    case bitrate
    case gop
    case waveform
    case keyframes
    case sync
    case color
    case loudness
    case thumbnails

    public var displayName: String {
        switch self {
        case .metadata: return "Metadata"
        case .bitrate: return "Bitrate Analysis"
        case .gop: return "GOP Analysis"
        case .waveform: return "Waveform Extraction"
        case .keyframes: return "Keyframe Extraction"
        case .sync: return "A/V Sync Analysis"
        case .color: return "Color Analysis"
        case .loudness: return "Loudness Measurement"
        case .thumbnails: return "Thumbnail Generation"
        }
    }
}

/// Progress update during analysis
public enum AnalysisProgress: Sendable {
    case started(phase: AnalysisPhase)
    case progress(phase: AnalysisPhase, percent: Double, message: String?)
    case phaseComplete(phase: AnalysisPhase)
    case complete(result: AnalysisResult)
    case failed(phase: AnalysisPhase?, error: Error)
    
    public var isComplete: Bool {
        switch self {
        case .complete, .failed: return true
        default: return false
        }
    }
}

// MARK: - Analysis Error

/// Errors that can occur during analysis
public enum AnalysisError: Error, LocalizedError {
    case fileNotFound(URL)
    case invalidMediaFile(URL)
    case noVideoTrack
    case noAudioTrack
    case cancelled
    case analysisError(phase: AnalysisPhase, underlying: Error)
    
    public var errorDescription: String? {
        switch self {
        case .fileNotFound(let url):
            return "File not found: \(url.lastPathComponent)"
        case .invalidMediaFile(let url):
            return "Invalid media file: \(url.lastPathComponent)"
        case .noVideoTrack:
            return "No video track found in file"
        case .noAudioTrack:
            return "No audio track found in file"
        case .cancelled:
            return "Analysis was cancelled"
        case .analysisError(let phase, let error):
            return "\(phase.displayName) failed: \(error.localizedDescription)"
        }
    }
}

// MARK: - Analysis Engine

/// Main entry point for running media analysis.
///
/// Use this actor to analyze media files programmatically.
/// Provides both single-shot and streaming APIs.
///
/// The analyzer source files (`getExtendedInfo`, `analyzeGOPs`,
/// `extractWaveformFast`, `analyzeAudioVideoSync`) physically live under `FramePeek/Utils/` but compile
/// into the `FramePeekCore` framework target via `membershipExceptions` in
/// `project.pbxproj`. Both this engine and the CLI consume them via the
/// `FramePeekCore` framework.
///
/// Example usage:
/// ```swift
/// let engine = AnalysisEngine()
/// let options = AnalysisOptions(includeMetadata: true, includeBitrate: true)
/// let result = try await engine.analyze(url: fileURL, options: options)
/// ```
public actor AnalysisEngine {

    public init() {}

    /// Performs analysis and returns the complete result
    /// - Parameters:
    ///   - url: URL of the media file to analyze
    ///   - options: Analysis options specifying what to analyze
    ///   - onProgress: Optional callback receiving phase start/completion events
    /// - Returns: Complete analysis result
    /// - Throws: AnalysisError if analysis fails
    public func analyze(
        url: URL,
        options: AnalysisOptions,
        onProgress: (@Sendable (AnalysisProgress) -> Void)? = nil
    ) async throws -> AnalysisResult {
        // Verify file exists
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw AnalysisError.fileNotFound(url)
        }
        
        // Create asset
        let asset = AVURLAsset(url: url)
        
        // Verify it's a valid media file
        let isPlayable = try await asset.load(.isPlayable)
        guard isPlayable else {
            throw AnalysisError.invalidMediaFile(url)
        }
        
        let fileInfo = FileInfo(url: url)
        
        // Run analyses based on options
        var metadata: ExtendedVideoInfo?
        var bitrateOutput: BitrateAnalysisOutput?
        var gopOutput: GOPAnalysisOutput?
        var waveforms: [String: [WaveformSampleOutput]]?
        var syncOutput: SyncAnalysisOutput?
        var colorSummary: ColorAnalysisSummary?
        var keyframes: [KeyframeOutput]?
        var thumbnails: [ThumbnailOutput]?
        var warnings: [String] = []
        
        // Indexed once, by whichever analysis needs it first
        var frameIndex: [IndexedFrame]?
        func frames() async -> [IndexedFrame] {
            if let frameIndex { return frameIndex }
            let index = await loadVideoFrameIndex(of: asset)
            frameIndex = index.frames
            if let problem = index.problem { warnings.append(problem.description) }
            return index.frames
        }

        // Metadata (always fast, usually always wanted)
        if options.includeMetadata {
            onProgress?(.started(phase: .metadata))
            metadata = await extractMetadata(url: url, asset: asset)
            onProgress?(.phaseComplete(phase: .metadata))
        }

        // Bitrate analysis
        if options.includeBitrate {
            try Task.checkCancellation()
            onProgress?(.started(phase: .bitrate))
            bitrateOutput = extractBitrate(frames: await frames(), options: options)
            onProgress?(.phaseComplete(phase: .bitrate))
        }

        // GOP analysis
        if options.includeGOP {
            try Task.checkCancellation()
            onProgress?(.started(phase: .gop))
            gopOutput = await extractGOP(frames: await frames(), asset: asset, options: options)
            onProgress?(.phaseComplete(phase: .gop))
        }

        // Waveform extraction
        if options.includeWaveform {
            try Task.checkCancellation()
            onProgress?(.started(phase: .waveform))
            waveforms = await extractWaveforms(asset: asset, maxSamples: options.maxSamples, warnings: &warnings)
            onProgress?(.phaseComplete(phase: .waveform))
        }

        // Keyframe extraction
        if options.includeKeyframes {
            try Task.checkCancellation()
            onProgress?(.started(phase: .keyframes))
            keyframes = await frames().filter(\.isKeyframe).map(\.pts).enumerated().map {
                KeyframeOutput(time: $1, index: $0)
            }
            onProgress?(.phaseComplete(phase: .keyframes))
        }

        // Sync analysis
        if options.includeSync {
            try Task.checkCancellation()
            onProgress?(.started(phase: .sync))
            if let syncResult = await analyzeAudioVideoSync(asset: asset, frames: await frames()) {
                syncOutput = SyncAnalysisOutput(result: syncResult)
            }
            onProgress?(.phaseComplete(phase: .sync))
        }

        // Loudness measurement (first audio track)
        var loudnessResult: LoudnessResult?
        if options.includeLoudness {
            try Task.checkCancellation()
            onProgress?(.started(phase: .loudness))
            if let audioTrack = try? await asset.loadTracks(withMediaType: .audio).first {
                for await update in analyzeLoudness(asset: asset, audioTrack: audioTrack) {
                    if let result = update.result {
                        loudnessResult = result
                    }
                }
                if loudnessResult == nil { warnings.append("Loudness was not measured: the audio track could not be read to the end") }
            }
            onProgress?(.phaseComplete(phase: .loudness))
        }

        if options.includeColor {
            try Task.checkCancellation()
            onProgress?(.started(phase: .color))
            colorSummary = await summarizeColor(of: asset)
            onProgress?(.phaseComplete(phase: .color))
        }

        if options.includeThumbnails, options.thumbnailOutputDirectory == nil {
            warnings.append("No thumbnails were made: they need an output directory")
        }
        if options.includeThumbnails, let directory = options.thumbnailOutputDirectory {
            try Task.checkCancellation()
            onProgress?(.started(phase: .thumbnails))
            do {
                let times = await frames().filter(\.isKeyframe).map(\.pts)
                thumbnails = try await writeThumbnails(of: asset, at: times, to: directory, options: options)
            } catch {
                throw AnalysisError.analysisError(phase: .thumbnails, underlying: error)
            }
            onProgress?(.phaseComplete(phase: .thumbnails))
        }

        try Task.checkCancellation()

        return AnalysisResult(
            file: fileInfo,
            metadata: metadata,
            bitrate: bitrateOutput,
            gop: gopOutput,
            waveforms: waveforms,
            sync: syncOutput,
            color: colorSummary,
            keyframes: keyframes,
            thumbnails: thumbnails,
            loudness: loudnessResult,
            warnings: warnings.isEmpty ? nil : warnings
        )
    }
    
    /// Performs analysis with progress updates via AsyncStream
    /// - Parameters:
    ///   - url: URL of the media file to analyze
    ///   - options: Analysis options specifying what to analyze
    /// - Returns: AsyncStream of progress updates, ending with complete or failed
    public func analyzeWithProgress(url: URL, options: AnalysisOptions) -> AsyncStream<AnalysisProgress> {
        AsyncStream { continuation in
            let task = Task {
                do {
                    let result = try await analyze(url: url, options: options) { continuation.yield($0) }
                    continuation.yield(.complete(result: result))
                } catch {
                    if let analysisError = error as? AnalysisError {
                        continuation.yield(.failed(phase: nil, error: analysisError))
                    } else {
                        continuation.yield(.failed(phase: nil, error: error))
                    }
                }
                continuation.finish()
            }
            
            continuation.onTermination = { @Sendable _ in
                task.cancel()
            }
        }
    }
    
    // MARK: - Private Analysis Methods
    
    private func extractMetadata(url: URL, asset: AVAsset) async -> ExtendedVideoInfo? {
        // Call the actual getExtendedInfo function from VideoInfoLoader
        // This requires VideoInfoLoader.swift to be in FramePeekCore target
        return await getExtendedInfo(url: url, asset: asset)
    }
    
    /// Statistics cover every bucket; `maxSamples` only thins the returned series.
    private func extractBitrate(frames: [IndexedFrame], options: AnalysisOptions) -> BitrateAnalysisOutput {
        let samples = aggregateBitrate(of: frames, mode: options.bitrateMode)
        return BitrateAnalysisOutput(
            mode: options.bitrateMode,
            stats: BitrateStats(samples: samples, average: averageBitrate(of: frames)),
            samples: downsampleWithPeakPreservation(samples: samples, targetCount: max(options.maxSamples, 2))
                .map { BitrateSampleOutput(sample: $0) }
        )
    }

    private func extractGOP(frames: [IndexedFrame], asset: AVURLAsset, options: AnalysisOptions) async -> GOPAnalysisOutput {
        let range = options.gopMaxScanSeconds.map { 0...max($0, 0) }
        let result = analyzeGOPs(in: frames, overlapping: range)
        guard options.gopDetectFrameTypes, !options.gopStatsOnly,
              let detailed = await loadFrameDetails(of: result.segments, from: frames, in: asset) else {
            return GOPAnalysisOutput(result: result, segments: options.gopStatsOnly ? nil : result.segments)
        }
        return GOPAnalysisOutput(result: result, segments: detailed)
    }
    
    private func summarizeColor(of asset: AVAsset) async -> ColorAnalysisSummary? {
        guard let track = await AVAssetLoader.firstTrack(of: asset, mediaType: .video) else { return nil }
        let contentType = await loadHDRContentType(of: track)
        let config = ColorAnalysisConfig(
            hdrContentType: contentType,
            waveformScale: .percentage,
            generateWaveform: false,
            generateVectorscope: false,
            waveformResolution: 0,
            vectorscopeResolution: 0
        )

        var last: ColorAnalysisUpdate?
        for await update in analyzeColor(asset: asset, config: config) { last = update }
        return ColorAnalysisSummary(hdrType: contentType, stats: last?.aggregatedStats, sampleCount: last?.samples.count ?? 0)
    }

    private func writeThumbnails(
        of asset: AVURLAsset,
        at keyframeTimes: [Double],
        to directory: URL,
        options: AnalysisOptions
    ) async throws -> [ThumbnailOutput] {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let images = GenerateKeyframeThumbnailsStream(
            asset: asset,
            keyframeTimes: keyframeTimes,
            maxThumbnails: options.thumbnailCount,
            thumbnailSize: CGSize(width: options.thumbnailSize.dimension, height: options.thumbnailSize.dimension)
        )

        // Files from different folders can share a name and an output directory
        let pathHash = SHA256.hash(data: Data(asset.url.path.utf8)).prefix(4).map { String(format: "%02x", $0) }.joined()
        var outputs: [ThumbnailOutput] = []
        for await batch in images {
            for thumbnail in batch where outputs.count < options.thumbnailCount {
                guard let tiff = thumbnail.image.tiffRepresentation,
                      let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { continue }
                let index = outputs.count
                let file = directory.appendingPathComponent("\(asset.url.lastPathComponent)-\(pathHash)-\(index + 1).png")
                try png.write(to: file)
                outputs.append(ThumbnailOutput(time: thumbnail.time, index: index, path: file.path))
            }
        }
        return outputs
    }

    private func extractWaveforms(asset: AVAsset, maxSamples: Int, warnings: inout [String]) async -> [String: [WaveformSampleOutput]] {
        var waveforms: [String: [WaveformSampleOutput]] = [:]
        
        // Get audio tracks
        guard let audioTracks = try? await asset.loadTracks(withMediaType: .audio) else {
            return waveforms
        }
        
        // Get duration for waveform extraction
        let duration = (try? await asset.load(.duration).seconds) ?? 0
        guard duration > 0 else { return waveforms }
        
        // Extract waveform for each audio track
        for (index, audioTrack) in audioTracks.enumerated() {
            var samples: [WaveformSampleOutput] = []
            var isComplete = false
            let stream = extractWaveformFast(
                asset: asset,
                audioTrack: audioTrack,
                durationSeconds: duration,
                maxSamples: maxSamples
            )
            
            for await update in stream {
                let outputSamples = update.appendedSamples.map { WaveformSampleOutput(sample: $0) }
                samples.append(contentsOf: outputSamples)
                isComplete = update.isFinished
            }
            if !isComplete { warnings.append("The waveform of audio track \(index) is incomplete: the track could not be read to the end") }
            
            waveforms["\(index)"] = samples
        }
        
        return waveforms
    }
}
