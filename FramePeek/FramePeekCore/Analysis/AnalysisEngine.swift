import AppKit
import CryptoKit
import AVFoundation

// MARK: - Analysis Options

/// Configuration options for running analysis
public struct AnalysisOptions: Sendable {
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
    public var includeChannels: Bool
    public var includeAtmos: Bool

    // Audio options
    /// The track to measure, counted from 1. Waveforms are always of all tracks
    public var audioTrack: Int
    /// When to give the Atmos positions for, in seconds
    public var atmosTime: Double?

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
        includeChannels: Bool = false,
        includeAtmos: Bool = false,
        audioTrack: Int = 1,
        atmosTime: Double? = nil,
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
        self.includeChannels = includeChannels
        self.includeAtmos = includeAtmos
        self.audioTrack = audioTrack
        self.atmosTime = atmosTime
        self.bitrateMode = bitrateMode
        self.maxSamples = maxSamples
        self.gopDetectFrameTypes = gopDetectFrameTypes
        self.gopMaxScanSeconds = gopMaxScanSeconds
        self.gopStatsOnly = gopStatsOnly
        self.thumbnailCount = thumbnailCount
        self.thumbnailSize = thumbnailSize
        self.thumbnailOutputDirectory = thumbnailOutputDirectory
    }
    
    var measuresOneAudioTrack: Bool { includeLoudness || includeChannels || includeAtmos }

    /// Convenience initializer for metadata-only analysis
    public static var metadataOnly: AnalysisOptions {
        AnalysisOptions(includeMetadata: true)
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
    case channels
    case atmos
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
        case .channels: return "Channel Levels"
        case .atmos: return "Dolby Atmos"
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
    case missingAudioTrack(Int, count: Int)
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
        case .missingAudioTrack(let track, let count):
            return "There is no audio track \(track): the file has \(count)"
        case .cancelled:
            return "Analysis was cancelled"
        case .analysisError(let phase, let error):
            return "\(phase.displayName) failed: \(error.localizedDescription)"
        }
    }
}

// MARK: - Analysis Engine

/// Runs the analyses that `AnalysisOptions` asks for on one file. The CLI, the server and MCP all use it.
///
/// ```swift
/// let options = AnalysisOptions(includeMetadata: true, includeBitrate: true)
/// let result = try await AnalysisEngine().analyze(url: fileURL, options: options)
/// ```
public struct AnalysisEngine: Sendable {
    public init() {}

    /// - Parameter onProgress: Called when a phase starts and completes. Several phases can run at once.
    @concurrent
    public func analyze(
        url: URL,
        options: AnalysisOptions,
        onProgress: (@Sendable (AnalysisProgress) -> Void)? = nil
    ) async throws -> AnalysisResult {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw AnalysisError.fileNotFound(url)
        }
        // macOS reads H.264 in AVI but cannot play it
        let (isPlayable, isReadable) = try await AVAssetLoader.asset(at: url).load(.isPlayable, .isReadable)
        guard isPlayable || isReadable else {
            throw AnalysisError.invalidMediaFile(url)
        }

        if options.measuresOneAudioTrack, options.audioTrack != 1 {
            let count = await AVAssetLoader.tracks(of: AVAssetLoader.asset(at: url), mediaType: .audio).count
            guard options.audioTrack >= 1, options.audioTrack <= count else {
                throw AnalysisError.missingAudioTrack(options.audioTrack, count: count)
            }
        }

        // They read different parts of the file, so none has to wait for another
        let run = AnalysisRun(url: url, options: options, onProgress: onProgress)
        async let metadata = run.metadata()
        async let video = run.video()
        async let audio = run.audio()
        async let color = run.color()
        async let atmos = run.atmos()

        let (frames, sound) = try await (video, audio)
        let objects = try await atmos
        let warnings = frames.warnings + sound.warnings + objects.warnings
        var info = try await metadata
        if info?.trackBitrate == nil, let average = frames.bitrate?.stats.average {
            let seconds = info?.durationSeconds ?? 0
            if let frameRate = frames.frameRate { info?.correctFrameRate(measured: frameRate) }
            info?.setVideoBitrate(average, seconds: seconds)
        }
        let result = try await AnalysisResult(
            file: FileInfo(url: url),
            metadata: info,
            bitrate: frames.bitrate,
            gop: frames.gop,
            waveforms: options.includeWaveform ? sound.waveforms : nil,
            sync: frames.sync,
            color: color,
            keyframes: frames.keyframes,
            thumbnails: frames.thumbnails,
            loudness: sound.loudness,
            channels: sound.channels,
            atmos: objects.atmos,
            warnings: warnings.isEmpty ? nil : warnings
        )
        try Task.checkCancellation()
        return result
    }
}

private struct VideoResults {
    var frameRate: Double?
    var bitrate: BitrateAnalysisOutput?
    var gop: GOPAnalysisOutput?
    var keyframes: [KeyframeOutput]?
    var sync: SyncAnalysisOutput?
    var thumbnails: [ThumbnailOutput]?
    var warnings: [String] = []
}

private struct AudioResults {
    var waveforms: [String: [WaveformSampleOutput]] = [:]
    var loudness: LoudnessResult?
    var channels: ChannelsOutput?
    var warnings: [String] = []

    mutating func add(_ track: AVAssetTrack, index: Int, of asset: AVAsset, duration: Double, options: AnalysisOptions) async {
        let wantsWaveform = options.includeWaveform && duration > 0
        let isMeasured = index + 1 == options.audioTrack
        let wantsLoudness = options.includeLoudness && isMeasured
        let wantsChannels = options.includeChannels && isMeasured
        let updates = analyzeAudio(
            asset: asset,
            track: track,
            waveform: wantsWaveform ? (duration, options.maxSamples) : nil,
            measuringLoudness: wantsLoudness,
            scopeDuration: wantsChannels ? duration : nil
        )

        var samples: [WaveformSampleOutput] = []
        var scope: AudioScope?
        var isFinished = false
        for await update in updates {
            samples += update.waveform.map { WaveformSampleOutput(sample: $0) }
            loudness = update.loudness ?? loudness
            scope = update.scope
            isFinished = update.isFinished
        }

        if wantsWaveform { waveforms["\(index)"] = samples }
        if wantsWaveform, !isFinished {
            warnings.append("The waveform of audio track \(index) is incomplete: the track could not be read to the end")
        }
        if wantsLoudness, loudness == nil {
            warnings.append("Loudness was not measured: the audio track could not be read to the end")
        }
        if wantsChannels, isFinished { channels = scope.map { ChannelsOutput(track: index + 1, scope: $0) } }
        if wantsChannels, !isFinished {
            warnings.append("The channel levels were not measured: the audio track could not be read to the end")
        }
    }
}

private struct AtmosResults {
    var atmos: AtmosOutput?
    var warnings: [String] = []
}

private struct AnalysisRun: Sendable {
    let url: URL
    let options: AnalysisOptions
    let onProgress: (@Sendable (AnalysisProgress) -> Void)?

    private func phase<T>(_ phase: AnalysisPhase, _ work: () async throws -> T) async throws -> T {
        try Task.checkCancellation()
        onProgress?(.started(phase: phase))
        let result = try await work()
        onProgress?(.phaseComplete(phase: phase))
        return result
    }

    func metadata() async throws -> ExtendedVideoInfo? {
        guard options.includeMetadata else { return nil }
        return try await phase(.metadata) { await getExtendedInfo(url: url, asset: AVAssetLoader.asset(at: url)) }
    }

    // MARK: - Video

    /// Everything that needs the list of frames, which is read once
    func video() async throws -> VideoResults {
        var results = VideoResults()
        let wantsThumbnails = options.includeThumbnails && options.thumbnailOutputDirectory != nil
        if options.includeThumbnails, !wantsThumbnails {
            results.warnings.append("No thumbnails were made: they need an output directory")
        }
        guard options.includeBitrate || options.includeGOP || options.includeKeyframes || options.includeSync || wantsThumbnails else {
            return results
        }

        let asset = AVAssetLoader.asset(at: url)
        var index: VideoFrameIndex?
        /// Read in the first phase that needs it, so that the wait belongs to a phase
        func frames() async -> [IndexedFrame] {
            let loaded = if let index { index } else { await loadVideoFrameIndex(of: asset) }
            index = loaded
            return loaded.frames
        }

        if options.includeBitrate {
            results.bitrate = try await phase(.bitrate) { bitrate(of: await frames()) }
            results.frameRate = usualFrameRate(of: await frames())
        }
        if options.includeGOP {
            results.gop = try await phase(.gop) { await gop(of: await frames(), in: asset) }
        }
        if options.includeKeyframes {
            results.keyframes = try await phase(.keyframes) {
                await frames().filter(\.isKeyframe).enumerated().map { KeyframeOutput(time: $1.pts, index: $0) }
            }
        }
        if options.includeSync {
            results.sync = try await phase(.sync) {
                await analyzeAudioVideoSync(asset: asset, frames: await frames()).map { SyncAnalysisOutput(result: $0) }
            }
        }
        if let directory = options.thumbnailOutputDirectory, wantsThumbnails {
            results.thumbnails = try await phase(.thumbnails) {
                do {
                    return try await writeThumbnails(of: asset, at: await frames().filter(\.isKeyframe).map(\.pts), to: directory)
                } catch {
                    throw AnalysisError.analysisError(phase: .thumbnails, underlying: error)
                }
            }
        }
        if let problem = index?.problem { results.warnings.append(problem.description) }
        return results
    }

    /// Statistics cover every bucket; `maxSamples` only thins the returned series.
    private func bitrate(of frames: [IndexedFrame]) -> BitrateAnalysisOutput {
        let samples = aggregateBitrate(of: frames, mode: options.bitrateMode)
        return BitrateAnalysisOutput(
            mode: options.bitrateMode,
            stats: BitrateStats(samples: samples, average: averageBitrate(of: frames)),
            samples: downsampleWithPeakPreservation(samples: samples, targetCount: max(options.maxSamples, 2))
                .map { BitrateSampleOutput(sample: $0) }
        )
    }

    private func gop(of frames: [IndexedFrame], in asset: AVURLAsset) async -> GOPAnalysisOutput {
        let range = options.gopMaxScanSeconds.map { 0...max($0, 0) }
        let result = analyzeGOPs(in: frames, overlapping: range)
        guard options.gopDetectFrameTypes, !options.gopStatsOnly,
              let detailed = await loadFrameDetails(of: result.segments, from: frames, in: asset) else {
            return GOPAnalysisOutput(result: result, segments: options.gopStatsOnly ? nil : result.segments)
        }
        return GOPAnalysisOutput(result: result, segments: detailed)
    }

    private func writeThumbnails(
        of asset: AVURLAsset,
        at keyframeTimes: [Double],
        to directory: URL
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

    // MARK: - Audio

    /// Every track is read once, for its waveform and for what is measured of the chosen one
    func audio() async throws -> AudioResults {
        var results = AudioResults()
        let measurements = [options.includeLoudness ? AnalysisPhase.loudness : nil, options.includeChannels ? .channels : nil].compactMap(\.self)
        guard options.includeWaveform || !measurements.isEmpty else { return results }
        if options.includeWaveform { onProgress?(.started(phase: .waveform)) }
        measurements.forEach { onProgress?(.started(phase: $0)) }

        let asset = AVAssetLoader.asset(at: url)
        let duration = await AVAssetLoader.durationSeconds(of: asset)
        let tracks = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
        for (index, track) in tracks.enumerated() where options.includeWaveform || index + 1 == options.audioTrack {
            try Task.checkCancellation()
            await results.add(track, index: index, of: asset, duration: duration, options: options)
            if index + 1 == options.audioTrack { measurements.forEach { onProgress?(.phaseComplete(phase: $0)) } }
        }

        if options.includeWaveform { onProgress?(.phaseComplete(phase: .waveform)) }
        if tracks.isEmpty { measurements.forEach { onProgress?(.phaseComplete(phase: $0)) } }
        return results
    }

    func atmos() async throws -> AtmosResults {
        guard options.includeAtmos else { return AtmosResults() }
        return try await phase(.atmos) {
            let asset = AVAssetLoader.asset(at: url)
            guard let track = await AVAssetLoader.tracks(of: asset, mediaType: .audio).dropFirst(options.audioTrack - 1).first,
                  await AVAssetLoader.firstFormatDescription(of: track)?.hasAtmosObjects == true else { return AtmosResults() }
            guard let objects = await readAtmosObjects(of: track, in: asset) else {
                return AtmosResults(warnings: ["The Dolby Atmos positions could not be read"])
            }
            let duration = await AVAssetLoader.durationSeconds(of: asset)
            return AtmosResults(atmos: AtmosOutput(track: options.audioTrack, atmos: objects, duration: duration, time: options.atmosTime))
        }
    }

    // MARK: - Color

    func color() async throws -> ColorAnalysisSummary? {
        guard options.includeColor else { return nil }
        return try await phase(.color) { await colorSummary() }
    }

    private func colorSummary() async -> ColorAnalysisSummary? {
        let asset = AVAssetLoader.asset(at: url)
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
}
