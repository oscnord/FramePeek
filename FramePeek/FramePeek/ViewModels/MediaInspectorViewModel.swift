import Foundation
import AVFoundation
import CoreMedia
import SwiftUI
import FramePeekCore

@MainActor
@Observable
final class FramePeekViewModel {
    var samples: [BitrateSample] = []
    /// Covers the whole file, unlike `samples`, which is thinned for display
    var bitrateStats: BitrateStats?
    var extendedInfo: ExtendedVideoInfo?
    var effectiveFPS: Double?
    var minInterval: Double?
    var maxInterval: Double?
    var hoveredSample: BitrateSample?
    var hoveredTimestamp: Double?  // Shared hover state for cross-chart sync
    var isAnalyzing: Bool = false
    var durationSeconds: Double = 0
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

    // UI
    var showAboutView: Bool = false
    var showSettingsView: Bool = false

    // Tab choice dialog
    var showTabChoiceDialog: Bool = false
    var pendingURLForTabChoice: URL?

    // Signal to open file in new tab (set by view model, handled by FramePeek.swift)
    var shouldOpenInNewTab: URL?

    // Settings loaded from AppStorage (synced on init and when needed)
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
    var waveformHeight: WaveformHeight = .normal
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

    // Loudness (EBU R128)
    var loudnessResult: LoudnessResult?
    var shortTermLoudness: [LoudnessSample] = []
    var isAnalyzingLoudness: Bool = false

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

    /// Returns true if a file is loaded but cannot be analyzed for bitrate/frame data
    var isFileUnanalyzable: Bool {
        guard let info = extendedInfo else { return false }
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

    init() {
        loadSettingsFromUserDefaults()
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

    var pendingURL: URL?
    @ObservationIgnored private var currentURL: URL?  // Store current URL for re-analysis
    var currentVideoURL: URL?  // Current video URL for player window
    /// Shared by the bitrate, GOP and sync analyses so the file is indexed once
    @ObservationIgnored var frameIndexTask: Task<VideoFrameIndex, Never>?
    @ObservationIgnored var infoTask: Task<Void, Never>?
    @ObservationIgnored var thumbnailTask: Task<Void, Never>?
    @ObservationIgnored var framesTask: Task<Void, Never>?
    @ObservationIgnored var gopTask: Task<Void, Never>?
    @ObservationIgnored var waveformTasks: [Int: Task<Void, Never>] = [:] // Dictionary of extraction tasks per track
    @ObservationIgnored var syncTask: Task<Void, Never>?
    @ObservationIgnored var loudnessTask: Task<Void, Never>?
    @ObservationIgnored var colorAnalysisTask: Task<Void, Never>?
    @ObservationIgnored var containerTask: Task<Void, Never>?
}
