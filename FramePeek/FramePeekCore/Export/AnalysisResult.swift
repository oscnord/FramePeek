import Foundation

// MARK: - Unified Analysis Result

/// Complete result of all analysis operations on a media file
public struct AnalysisResult: Codable, Sendable {
    /// Schema version for backward compatibility
    public static let schemaVersion = "1.0"
    
    /// Version of the output schema
    public let version: String
    
    /// When the analysis was performed
    public let analyzedAt: Date
    
    /// Information about the analyzed file
    public let file: FileInfo
    
    /// Video/audio metadata (always populated)
    public let metadata: ExtendedVideoInfo?
    
    /// Bitrate analysis results
    public let bitrate: BitrateAnalysisOutput?
    
    /// GOP structure analysis results
    public let gop: GOPAnalysisOutput?
    
    /// Audio waveform data by track index
    public let waveforms: [String: [WaveformSampleOutput]]?
    
    /// A/V sync analysis results
    public let sync: SyncAnalysisOutput?
    
    /// Color analysis results
    public let color: ColorAnalysisSummary?
    
    /// Keyframe timestamps
    public let keyframes: [KeyframeOutput]?

    /// Generated thumbnail paths
    public let thumbnails: [ThumbnailOutput]?

    /// EBU R128 loudness measurement of the chosen audio track, normally the first
    public let loudness: LoudnessResult?

    /// Level of every channel of the chosen audio track
    public let channels: ChannelsOutput?

    /// Where the objects of the chosen audio track are. `nil` unless it is Dolby Atmos
    public let atmos: AtmosOutput?

    /// Reasons why some results are incomplete, such as a damaged file
    public let warnings: [String]?

    public init(
        analyzedAt: Date = Date(),
        file: FileInfo,
        metadata: ExtendedVideoInfo? = nil,
        bitrate: BitrateAnalysisOutput? = nil,
        gop: GOPAnalysisOutput? = nil,
        waveforms: [String: [WaveformSampleOutput]]? = nil,
        sync: SyncAnalysisOutput? = nil,
        color: ColorAnalysisSummary? = nil,
        keyframes: [KeyframeOutput]? = nil,
        thumbnails: [ThumbnailOutput]? = nil,
        loudness: LoudnessResult? = nil,
        channels: ChannelsOutput? = nil,
        atmos: AtmosOutput? = nil,
        warnings: [String]? = nil
    ) {
        self.version = Self.schemaVersion
        self.analyzedAt = analyzedAt
        self.file = file
        self.metadata = metadata
        self.bitrate = bitrate
        self.gop = gop
        self.waveforms = waveforms
        self.sync = sync
        self.color = color
        self.keyframes = keyframes
        self.thumbnails = thumbnails
        self.loudness = loudness
        self.channels = channels
        self.atmos = atmos
        self.warnings = warnings
    }
}

// MARK: - File Info

/// Basic file information
public struct FileInfo: Codable, Sendable {
    public let path: String
    public let name: String
    public let size: UInt64
    public let sizeFormatted: String
    
    public init(path: String, name: String, size: UInt64, sizeFormatted: String) {
        self.path = path
        self.name = name
        self.size = size
        self.sizeFormatted = sizeFormatted
    }
    
    public init(url: URL) {
        self.path = url.path
        self.name = url.lastPathComponent
        
        let fileSize = getFileSizeBytes(for: url) ?? 0
        self.size = fileSize
        
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        self.sizeFormatted = formatter.string(fromByteCount: Int64(fileSize))
    }
}

// MARK: - Bitrate Analysis Output

/// Bitrate analysis output for JSON export
public struct BitrateAnalysisOutput: Codable, Sendable {
    public let mode: String
    public let stats: BitrateStats
    public let samples: [BitrateSampleOutput]
    
    public init(mode: BitrateVisualizationMode, stats: BitrateStats, samples: [BitrateSampleOutput]) {
        self.mode = mode.rawValue
        self.stats = stats
        self.samples = samples
    }
}

/// Bitrate statistics
public struct BitrateStats: Codable, Sendable {
    public let min: Double
    public let max: Double
    public let average: Double
    public let stdDev: Double?
    
    public init(min: Double, max: Double, average: Double, stdDev: Double? = nil) {
        self.min = min
        self.max = max
        self.average = average
        self.stdDev = stdDev
    }
    
    /// - Parameter average: of the whole file, since samples can overlap
    public init(samples: [BitrateSample], average: Double) {
        let bitrates = samples.map(\.bitrate)
        let squares = bitrates.reduce(0) { $0 + ($1 - average) * ($1 - average) }
        self.init(
            min: bitrates.min() ?? 0,
            max: bitrates.max() ?? 0,
            average: average,
            stdDev: bitrates.count > 1 ? sqrt(squares / Double(bitrates.count)) : nil
        )
    }
}

/// Single bitrate sample for JSON export
public struct BitrateSampleOutput: Codable, Sendable {
    public let time: Double
    public let bitrate: Double
    public let duration: Double
    
    public init(time: Double, bitrate: Double, duration: Double) {
        self.time = time
        self.bitrate = bitrate
        self.duration = duration
    }
    
    public init(sample: BitrateSample) {
        self.time = sample.time
        self.bitrate = sample.bitrate
        self.duration = sample.duration
    }
}

// MARK: - GOP Analysis Output

/// GOP analysis output for JSON export
public struct GOPAnalysisOutput: Codable, Sendable {
    public let structureType: String
    public let fixedFrameCount: Int?
    public let stats: GOPStatsOutput
    public var segments: [GOPSegmentOutput]?
    
    public init(result: GOPAnalysisResult, segments: [GOPSegment]?) {
        switch result.structureType {
        case .unknown:
            self.structureType = "unknown"
            self.fixedFrameCount = nil
        case .fixed(let count):
            self.structureType = "fixed"
            self.fixedFrameCount = count
        case .variable:
            self.structureType = "variable"
            self.fixedFrameCount = nil
        }
        
        self.stats = GOPStatsOutput(stats: result.stats)
        self.segments = segments?.map { GOPSegmentOutput(segment: $0) }
    }
}

/// GOP statistics for JSON export
public struct GOPStatsOutput: Codable, Sendable {
    public let count: Int
    public let minDuration: Double?
    public let avgDuration: Double?
    public let maxDuration: Double?
    public let minFrameCount: Int?
    public let avgFrameCount: Double?
    public let maxFrameCount: Int?
    
    public init(stats: GOPAnalysisStats) {
        self.count = stats.gopCount
        self.minDuration = stats.minDuration
        self.avgDuration = stats.avgDuration
        self.maxDuration = stats.maxDuration
        self.minFrameCount = stats.minFrameCount
        self.avgFrameCount = stats.avgFrameCount
        self.maxFrameCount = stats.maxFrameCount
    }
}

/// Single GOP segment for JSON export
public struct GOPSegmentOutput: Codable, Sendable {
    public let startTime: Double
    public let endTime: Double
    public let duration: Double
    public let frameCount: Int?
    public let frames: [FrameInfoOutput]?
    
    public init(segment: GOPSegment) {
        self.startTime = segment.startTime
        self.endTime = segment.endTime
        self.duration = segment.duration
        self.frameCount = segment.frameCount
        self.frames = segment.frames?.map { FrameInfoOutput(frame: $0) }
    }
}

/// Single frame info for JSON export
public struct FrameInfoOutput: Codable, Sendable {
    public let time: Double
    public let type: String
    public let size: Int64?
    
    public init(frame: FrameInfo) {
        self.time = frame.time
        self.type = frame.type.rawValue
        self.size = frame.size
    }
}

// MARK: - Waveform Output

/// Single waveform sample for JSON export
public struct WaveformSampleOutput: Codable, Sendable {
    public let time: Double
    public let amplitude: Double
    public let min: Double
    public let max: Double
    
    public init(sample: WaveformSample) {
        self.time = sample.time
        self.amplitude = sample.amplitude
        self.min = sample.minAmplitude
        self.max = sample.maxAmplitude
    }
}

// MARK: - Sync Analysis Output

/// A/V sync analysis output for JSON export
public struct SyncAnalysisOutput: Codable, Sendable {
    public let overallStatus: String
    public let video: VideoSyncOutput
    public let audio: [AudioSyncOutput]
    
    public init(result: SyncAnalysisResult) {
        self.overallStatus = result.overallSyncStatus.rawValue
        self.video = VideoSyncOutput(result: result)
        self.audio = result.audioTracks.map { AudioSyncOutput(info: $0) }
    }
}

/// Video sync details for JSON export
public struct VideoSyncOutput: Codable, Sendable {
    public let firstPTS: Double
    public let duration: Double
    public let frameCount: Int
    public let averageFrameInterval: Double?
    public let isVariableFrameRate: Bool
    
    public init(result: SyncAnalysisResult) {
        self.firstPTS = result.videoFirstPTS
        self.duration = result.videoDuration
        self.frameCount = result.videoFrameCount
        self.averageFrameInterval = result.averageVideoFrameInterval
        self.isVariableFrameRate = result.isVariableFrameRate
    }
}

/// Audio track sync details for JSON export
public struct AudioSyncOutput: Codable, Sendable {
    public let trackIndex: Int
    public let firstPTS: Double
    public let duration: Double
    public let syncOffsetMs: Double
    public let durationDifferenceMs: Double
    public let status: String
    
    public init(info: AudioTrackSyncInfo) {
        self.trackIndex = info.trackIndex
        self.firstPTS = info.audioFirstPTS
        self.duration = info.audioDuration
        self.syncOffsetMs = info.syncOffsetMs
        self.durationDifferenceMs = info.durationDifferenceMs
        self.status = info.syncStatus.rawValue
    }
}

// MARK: - Channels

/// Channel levels of one audio track for JSON export
public struct ChannelsOutput: Codable, Sendable {
    public struct Channel: Codable, Sendable {
        /// `nil` when the order of the channels isn't known
        public let name: String?
        public let averageDB: Double?
        public let peakDB: Double?
        public let isSilent: Bool
    }

    /// Counted from 1, like `AudioTrackInfo.index`
    public let track: Int
    public let channels: [Channel]
    /// From -1, left and right are opposite, to 1, they are the same. Only for two channels that aren't silent
    public let stereoCorrelation: Double?
    public let lowestStereoCorrelation: Double?

    init(track: Int, scope: AudioScope) {
        let names = channelNames(count: scope.channels.count)
        self.track = track
        channels = scope.channels.enumerated().map { index, level in
            Channel(name: names?[index], averageDB: level.averageDB.ifFinite, peakDB: level.peakDB.ifFinite, isSilent: level.isSilent)
        }
        stereoCorrelation = scope.overallCorrelation
        lowestStereoCorrelation = scope.correlation.filter(\.isFinite).min().map(Double.init)
    }
}

/// In the order that `loudnessSettings` asks the decoder for
private func channelNames(count: Int) -> [String]? {
    switch count {
    case 1: ["Mono"]
    case 2: ["Left", "Right"]
    case 6: ["Left", "Right", "Center", "LFE", "Left surround", "Right surround"]
    default: nil
    }
}

extension Double {
    /// JSON has no infinity
    var ifFinite: Double? { isFinite ? self : nil }
}

// MARK: - Dolby Atmos

/// Object positions of one Dolby Atmos track for JSON export
public struct AtmosOutput: Codable, Sendable {
    /// `x` from 0 at the left to 1 at the right, `y` from 0 at the front to 1 at the back,
    /// `z` from -1 at the floor over 0 at ear level to 1 at the ceiling
    public struct Position: Codable, Sendable {
        public let x: Float
        public let y: Float
        public let z: Float
    }

    public struct Object: Codable, Sendable {
        /// Counted from 1
        public let index: Int
        /// At `time`, `nil` when the object is off
        public let position: Position?
        public let secondsAbove: Double
        /// Without the time at the front left, which is both the left channel and where unused objects rest
        public let secondsAround: Double
        public let moveCount: Int
    }

    /// Counted from 1, like `AudioTrackInfo.index`
    public let track: Int
    /// The moment asked for, or else the one with the most objects above the listener
    public let time: Double
    public let objectsAbove: Int
    public let objects: [Object]

    init(track: Int, atmos: AtmosObjects, duration: Double, time: Double?) {
        let time = time?.ifFinite ?? atmos.busiestMoment
        self.track = track
        self.time = time
        objects = atmos.moves.indices.map { object in
            let stays = atmos.stays(of: object, until: duration)
            return Object(
                index: object + 1,
                position: atmos.position(of: object, at: time).map { Position(x: $0.x, y: $0.y, z: $0.z) },
                secondsAbove: stays.filter(\.isAbove).reduce(0) { $0 + $1.end - $1.start },
                secondsAround: stays.filter { !$0.isAbove }.reduce(0) { $0 + $1.end - $1.start },
                moveCount: max(atmos.moves[object].count - 1, 0)
            )
        }
        objectsAbove = atmos.moves.indices.count { atmos.position(of: $0, at: time)?.isAbove == true }
    }
}

// MARK: - Color Analysis Summary

/// Color analysis summary for JSON export
public struct ColorAnalysisSummary: Codable, Sendable {
    public let hdrContentType: String?
    public let stats: AggregatedColorStats?
    public let sampleCount: Int
    
    public init(hdrType: HDRContentType?, stats: AggregatedColorStats?, sampleCount: Int) {
        self.hdrContentType = hdrType?.rawValue
        self.stats = stats
        self.sampleCount = sampleCount
    }
}

// MARK: - Keyframe Output

/// Keyframe info for JSON export
public struct KeyframeOutput: Codable, Sendable {
    public let time: Double
    public let index: Int
    
    public init(time: Double, index: Int) {
        self.time = time
        self.index = index
    }
}

// MARK: - Thumbnail Output

/// Thumbnail info for JSON export
public struct ThumbnailOutput: Codable, Sendable {
    public let time: Double
    public let index: Int
    public let path: String
    
    public init(time: Double, index: Int, path: String) {
        self.time = time
        self.index = index
        self.path = path
    }
}
