import AVFoundation
import CoreMedia

/// Timing, size and location of one video frame
public struct IndexedFrame: Sendable {
    /// Seconds on the asset's timeline, the clock AVPlayer uses
    public let pts: Double
    /// Seconds on screen, or zero when the container does not say
    public var duration = 0.0
    public let size: Int64
    public let isKeyframe: Bool
    /// Where the frame starts in the asset's own file, when the container says so
    var fileOffset: Int64?
    /// Known up front only when indexing had to read the media data
    var type: FrameType?
}

/// Why frames are missing, for files that are damaged or cut short
public enum VideoIndexProblem: Equatable, Sendable, CustomStringConvertible {
    case cutShort(missing: Int, total: Int)
    case unreadable(afterFrames: Int)
    case clockJumps

    public var description: String {
        switch self {
        case .cutShort(let missing, let total):
            "The file is cut short: \(missing) of \(total) video frames are missing"
        case .unreadable(let count):
            "The video track could only be read up to frame \(count)"
        case .clockJumps:
            "The stream's clock jumps, so frames may be missing and times may be wrong"
        }
    }
}

public struct VideoFrameIndex: Sendable {
    /// In presentation order. Media that several edits play appears once for each of them.
    public var frames: [IndexedFrame] = []
    public var problem: VideoIndexProblem?
}

private let cancellationCheckInterval = 4096

/// Lists every presented frame of the first video track.
///
/// Sample cursors answer from the container's own index without reading media
/// data. MPEG-TS has no such index, so its video track is read once.
public func loadVideoFrameIndex(of asset: AVAsset) async -> VideoFrameIndex {
    guard let track = await AVAssetLoader.firstTrack(of: asset, mediaType: .video) else { return VideoFrameIndex() }

    if let cursor = track.makeSampleCursorAtFirstSampleInDecodeOrder(),
       cursor.currentSampleStorageRange.length > 0 {
        let edits = await loadEdits(of: track)
        return indexFrames(from: cursor, assetURL: (asset as? AVURLAsset)?.url, edits: edits)
    }
    let parser = await AVAssetLoader.firstFormatDescription(of: track).flatMap(FrameTypeParser.init)
    return await indexFramesByReading(track, of: asset, typeParser: parser)
}

/// Maps media time to timeline time. MP4 edit lists shift a track, delay it or trim it.
func loadEdits(of track: AVAssetTrack) async -> [CMTimeMapping] {
    let segments = (try? await track.load(.segments)) ?? []
    return segments.filter { !$0.isEmpty }.map(\.timeMapping)
}

/// When each edit presents a sample, in seconds on the timeline
private func presentations(of sample: CMTimeRange, edits: [CMTimeMapping]) -> [(start: Double, end: Double)] {
    guard !edits.isEmpty else { return [(sample.start.seconds, sample.end.seconds)] }
    return edits.filter { $0.source.containsTime(sample.start) }.map { edit in
        let end = CMTimeMinimum(sample.end, edit.source.end)
        return (
            CMTimeMapTimeFromRangeToRange(sample.start, fromRange: edit.source, toRange: edit.target).seconds,
            CMTimeMapTimeFromRangeToRange(end, fromRange: edit.source, toRange: edit.target).seconds
        )
    }
}

private func indexFrames(from cursor: AVSampleCursor, assetURL: URL?, edits: [CMTimeMapping]) -> VideoFrameIndex {
    let isInAssetFile = cursor.currentChunkStorageURL.map { isSameFile($0, assetURL) } ?? true
    let fileSize = isInAssetFile ? assetURL.flatMap(getFileSizeBytes(for:)).map(Int64.init) : nil
    var frames: [IndexedFrame] = []
    var missing = 0
    var steps = 0
    repeat {
        steps += 1
        if steps.isMultiple(of: cancellationCheckInterval), Task.isCancelled { return VideoFrameIndex() }

        let sample = CMTimeRange(start: cursor.presentationTimeStamp, duration: cursor.currentSampleDuration)
        let storage = cursor.currentSampleStorageRange
        if let fileSize, storage.offset + storage.length > fileSize {
            missing += 1
            continue
        }
        let sync = cursor.currentSampleSyncInfo
        for (start, end) in presentations(of: sample, edits: edits) where start.isFinite {
            frames.append(IndexedFrame(
                pts: start,
                duration: end > start ? end - start : 0,
                size: storage.length,
                // Partial sync marks the I frames of open groups of pictures
                isKeyframe: sync.sampleIsFullSync.boolValue || sync.sampleIsPartialSync.boolValue,
                fileOffset: isInAssetFile ? storage.offset : nil
            ))
        }
    } while cursor.stepInDecodeOrder(byCount: 1) == 1

    return VideoFrameIndex(
        frames: frames.sorted { $0.pts < $1.pts },
        problem: missing > 0 ? .cutShort(missing: missing, total: steps) : nil
    )
}

private func isSameFile(_ lhs: URL, _ rhs: URL?) -> Bool {
    lhs.resolvingSymlinksInPath().path == rhs?.resolvingSymlinksInPath().path
}

private func indexFramesByReading(
    _ track: AVAssetTrack,
    of asset: AVAsset,
    typeParser: FrameTypeParser?
) async -> VideoFrameIndex {
    var frames: [IndexedFrame] = []
    let isComplete = await readSamples(of: track, in: asset) { sample in
        let pts = sample.outputPresentationTimeStamp.seconds
        guard sample.numSamples > 0, pts.isFinite, pts >= 0 else { return }
        let duration = sample.outputDuration.seconds
        frames.append(IndexedFrame(
            pts: pts,
            duration: duration.isFinite ? duration : 0,
            size: Int64(sample.totalSampleSize),
            isKeyframe: isSyncSample(sample),
            type: typeParser.flatMap { frameType(of: sample, parser: $0) }
        ))
    }
    guard !Task.isCancelled else { return VideoFrameIndex() }
    frames.sort { $0.pts < $1.pts }
    guard isComplete else { return VideoFrameIndex(frames: frames, problem: .unreadable(afterFrames: frames.count)) }
    let clockJumps = await !canTime(track) && (asset as? AVURLAsset).map { transportStreamClockJumps(in: $0.url) } == true
    return VideoFrameIndex(frames: frames, problem: clockJumps ? .clockJumps : nil)
}

/// AVFoundation can never time a transport stream whose clock jumps, but also
/// fails on some intact ones
private func canTime(_ track: AVAssetTrack) async -> Bool {
    (try? await track.load(.timeRange)) != nil
}

private func frameType(of sample: CMSampleBuffer, parser: FrameTypeParser) -> FrameType? {
    guard let data = sample.dataBuffer else { return nil }
    return parser.frameType(frameSize: data.dataLength) { offset, buffer in
        let status = CMBlockBufferCopyDataBytes(
            data, atOffset: offset, dataLength: buffer.count, destination: buffer.baseAddress!
        )
        return status == noErr ? buffer.count : 0
    }
}

/// A sample without the NotSync attachment is a sync sample. Partial sync marks
/// the I frames of open groups of pictures.
func isSyncSample(_ sample: CMSampleBuffer) -> Bool {
    let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]]
    guard let first = attachments?.first, first[kCMSampleAttachmentKey_NotSync] as? Bool == true else { return true }
    return first[kCMSampleAttachmentKey_PartialSync] as? Bool == true
}

// MARK: - Frame intervals

/// From the usual time between two frames, so that gaps do not count
/// - Parameter frames: frames in presentation order
public func usualFrameRate(of frames: [IndexedFrame]) -> Double? {
    let intervals = zip(frames, frames.dropFirst()).map { $1.pts - $0.pts }.filter { $0 > 0 }.sorted()
    return intervals.isEmpty ? nil : 1 / intervals[intervals.count / 2]
}

/// Time between consecutive frames in presentation order
public struct FrameIntervals: Sendable {
    public let average: Double
    public let variance: Double
    public let min: Double
    public let max: Double

    /// - Parameter sortedTimes: presentation times in ascending order
    public init?(sortedTimes: [Double]) {
        var count = 0.0
        var mean = 0.0
        var squares = 0.0
        var shortest = Double.greatestFiniteMagnitude
        var longest = 0.0

        for (previous, next) in zip(sortedTimes, sortedTimes.dropFirst()) where next > previous {
            let interval = next - previous
            count += 1
            let delta = interval - mean
            mean += delta / count
            squares += delta * (interval - mean)
            shortest = Swift.min(shortest, interval)
            longest = Swift.max(longest, interval)
        }

        guard count > 0 else { return nil }
        average = mean
        variance = squares / count
        min = shortest
        max = longest
    }
}
