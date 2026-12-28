import Foundation
import AVFoundation
import CoreMedia
import SwiftUI
import FramePeekCore
import UniformTypeIdentifiers


@MainActor
@Observable
final class FramePeekViewModel {
    var samples: [BitrateSample] = []
    /// Covers the whole file, unlike `samples`, which is thinned for display
    var bitrateStats: BitrateStats?
    var extendedInfo: ExtendedVideoInfo?
    var effectiveFPS: Double?
    var measuredFrameRate: Double?
    /// Rate that timecodes count frames at, the same as in the player
    var timecodeRate: Double? { extendedInfo?.nominalFrameRate.flatMap { $0 > 0 ? $0 : nil } ?? effectiveFPS }
    var minInterval: Double?
    var maxInterval: Double?
    var hoveredSample: BitrateSample?
    var hoveredTimestamp: Double?  // Shared hover state for cross-chart sync
    var isAnalyzing: Bool = false
    var durationSeconds: Double { extendedInfo?.durationSeconds ?? 0 }
    var keyframeThumbs: [KeyframeThumbnail] = []
    var hoveredKeyframeTime: Double?  // Shared hover state for syncing thumbnails and chart
    var visibleTimeRange: ClosedRange<Double>? // Zoom state
    var isGeneratingThumbnails: Bool = false

    // GOP analysis
    var gopAnalysis: GOPAnalysisResult?
    var isAnalyzingGOP: Bool = false
    var selectedGOPIndex: Int? // Selected GOP for details view

    // GOP frame detail extraction (on-demand loading)
    var selectedGOPFrameDetails: [FrameInfo]?
    var isLoadingGOPFrameDetails: Bool = false
    @ObservationIgnored var gopFrameDetailsCache = LRUCache<UUID, [FrameInfo]>(capacity: 50)
    var codecSupportsFrameTypes: Bool = true
    @ObservationIgnored var frameDetailPreloadTask: Task<Void, Never>?

    // Settings loaded from AppStorage (read when a file is loaded)
    var maxPointsTarget: Int = 2000

    // Thumbnails settings
    var autoGenerateThumbnails: Bool = true
    var maxThumbnails: Int = 200
    var thumbnailSize: ThumbnailSize = .medium

    // Chart Display settings
    var chartMaxDisplayPoints: Int = 1_000
    var chartMaxDisplayPointsZoomed: Int = 2_000

    // Waveform settings
    var waveformData: [Int: [WaveformSample]] = [:] // Dictionary keyed by track index
    var isExtractingWaveforms: Bool = false
    var expandedWaveformTracks: Set<Int> = [] // Tracks that are expanded/visible
    var waveformLoadedFromCache: Bool = false  // Cache status indicator

    // Sync analysis
    var syncAnalysisResult: SyncAnalysisResult?
    var frameTiming: FrameTiming?
    /// Set when the file is damaged or cut short
    var videoProblem: VideoIndexProblem?
    /// Where the frames that could be read end
    var readableSeconds = 0.0
    var keyframeTimes: [Double] = []
    var isAnalyzingSync: Bool = false

    // Loudness, spectrogram and channel levels by track
    var measurements: [Int: AudioMeasurement] = [:]
    /// The track that loudness, spectrogram and channels are shown for, counted from 1
    var measuredTrack = 1

    // Color analysis (legacy) — computed from colorAnalysis with caching
    @ObservationIgnored var legacySamplesCache: [ColorSample]?
    @ObservationIgnored var legacySamplesCacheCount: Int = 0
    var colorSamples: [ColorSample] {
        if legacySamplesCacheCount == colorAnalysis.count,
           let cached = legacySamplesCache {
            return cached
        }
        let converted = convertToLegacyColorSamples(colorAnalysis)
        legacySamplesCache = converted
        legacySamplesCacheCount = colorAnalysis.count
        return converted
    }
    var isAnalyzingColor: Bool = false

    // Color analysis
    var colorAnalysis: [FrameColorAnalysis] = []
    var colorAnalysisProgress: Double = 0
    var currentFrameAnalysis: FrameColorAnalysis?  // For real-time overlay
    var hdrContentType: HDRContentType = .sdr
    var dolbyVisionConfig: DolbyVisionConfig?

    // Container analysis
    var containerAnalysis: ContainerAnalysisResult?
    var isAnalyzingContainer: Bool = false

    /// Goes by the name of the file until it has been read, so that the right cards are there from the start
    var isAudioOnly: Bool {
        guard let info = extendedInfo else { return currentVideoURL.map(isNamedAsAudio) ?? false }
        return info.isAudioOnly && durationSeconds > 0 && durationSeconds.isFinite
    }

    private func isNamedAsAudio(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "cmfa" || UTType(filenameExtension: url.pathExtension)?.conforms(to: .audio) == true
    }

    /// Returns true if a file is loaded but cannot be analyzed for bitrate/frame data
    var isFileUnanalyzable: Bool {
        guard let info = extendedInfo, !isAudioOnly else { return false }
        // File is loaded, analysis is complete, but no samples were extracted
        let hasNoSamples = samples.isEmpty && !isAnalyzing
        // Check if there's no video track (resolution is N/A or codec is Unknown)
        let hasNoVideoTrack = info.resolution == "N/A" || info.codec == "Unknown"
        // Check if duration is invalid
        let hasInvalidDuration = durationSeconds <= 0 || !durationSeconds.isFinite

        return hasNoSamples && (hasNoVideoTrack || hasInvalidDuration)
    }

    // MARK: - GOP Frame Details LRU Cache

    func cacheGOPFrameDetails(_ details: [FrameInfo], for id: UUID) {
        gopFrameDetailsCache.set(id, details)
    }

    func getCachedGOPFrameDetails(for id: UUID) -> [FrameInfo]? {
        gopFrameDetailsCache.get(id)
    }

    /// Loads settings from UserDefaults (AppStorage)
    func loadSettingsFromUserDefaults() {
        let defaults = UserDefaults.standard

        if defaults.object(forKey: "maxPointsTarget") != nil {
            maxPointsTarget = defaults.integer(forKey: "maxPointsTarget")
        }

        // Load Thumbnails settings
        if defaults.object(forKey: "autoGenerateThumbnails") != nil {
            autoGenerateThumbnails = defaults.bool(forKey: "autoGenerateThumbnails")
        }
        if defaults.object(forKey: "maxThumbnails") != nil {
            maxThumbnails = defaults.integer(forKey: "maxThumbnails")
        }
        if let sizeString = defaults.string(forKey: "thumbnailSize"),
           let size = ThumbnailSize(rawValue: sizeString) {
            thumbnailSize = size
        }

        // Load Chart Display settings
        if defaults.object(forKey: "chartMaxDisplayPoints") != nil {
            chartMaxDisplayPoints = defaults.integer(forKey: "chartMaxDisplayPoints")
        }
        if defaults.object(forKey: "chartMaxDisplayPointsZoomed") != nil {
            chartMaxDisplayPointsZoomed = defaults.integer(forKey: "chartMaxDisplayPointsZoomed")
        }
    }

    var currentVideoURL: URL?  // Current video URL for player window
    @ObservationIgnored var fileAccess: FileAccess?
    /// Shared by the bitrate, GOP and sync analyses so the file is indexed once
    @ObservationIgnored var frameIndexTask: Task<VideoFrameIndex, Never>?
    @ObservationIgnored var infoTask: Task<Void, Never>?
    @ObservationIgnored var thumbnailTask: Task<Void, Never>?
    @ObservationIgnored var framesTask: Task<Void, Never>?
    @ObservationIgnored var gopTask: Task<Void, Never>?
    @ObservationIgnored var waveformTasks: [Int: Task<Void, Never>] = [:] // Dictionary of extraction tasks per track
    @ObservationIgnored var syncTask: Task<Void, Never>?
    @ObservationIgnored var measurementTasks: [Int: Task<Void, Never>] = [:]
    @ObservationIgnored var colorAnalysisTask: Task<Void, Never>?
    @ObservationIgnored var containerTask: Task<Void, Never>?
}
