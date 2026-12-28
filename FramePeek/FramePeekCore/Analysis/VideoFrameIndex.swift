import AVFoundation
import CoreMedia

/// Timing, size and location of one video frame
public struct IndexedFrame: Sendable {
    /// Seconds on the asset's timeline, the clock AVPlayer uses
    public let pts: Double
    public let size: Int64
    public let isKeyframe: Bool
    /// Where the frame starts in the asset's own file, when the container says so
    var fileOffset: Int64?
    /// Known up front only when indexing had to read the media data
    var type: FrameType?
}

private let cancellationCheckInterval = 4096

/// Lists every presented frame of the first video track in decode order.
///
/// Sample cursors answer from the container's own index without reading media
/// data. MPEG-TS has no such index, so its video track is read once.
public func loadVideoFrameIndex(of asset: AVAsset) async -> [IndexedFrame] {
    guard let track = await AVAssetLoader.firstTrack(of: asset, mediaType: .video) else { return [] }

    if let cursor = track.makeSampleCursorAtFirstSampleInDecodeOrder(),
       cursor.currentSampleStorageRange.length > 0 {
        return indexFrames(from: cursor, assetURL: (asset as? AVURLAsset)?.url, edits: await loadEdits(of: track))
    }
    let parser = await AVAssetLoader.firstFormatDescription(of: track).flatMap(FrameTypeParser.init)
    return indexFramesByReading(track, of: asset, typeParser: parser)
}

/// Maps media time to timeline time. MP4 edit lists shift a track, delay it or trim it.
func loadEdits(of track: AVAssetTrack) async -> [CMTimeMapping] {
    let segments = (try? await track.load(.segments)) ?? []
    return segments.filter { !$0.isEmpty }.map(\.timeMapping)
}

private func timelineSeconds(of mediaTime: CMTime, edits: [CMTimeMapping]) -> Double? {
    guard !edits.isEmpty else { return mediaTime.seconds }
    guard let edit = edits.first(where: { $0.source.containsTime(mediaTime) }) else { return nil }
    return CMTimeMapTimeFromRangeToRange(mediaTime, fromRange: edit.source, toRange: edit.target).seconds
}

private func indexFrames(from cursor: AVSampleCursor, assetURL: URL?, edits: [CMTimeMapping]) -> [IndexedFrame] {
    let isInAssetFile = cursor.currentChunkStorageURL.map { isSameFile($0, assetURL) } ?? true
    var frames: [IndexedFrame] = []
    var steps = 0
    repeat {
        steps += 1
        if steps.isMultiple(of: cancellationCheckInterval), Task.isCancelled { return [] }

        guard let pts = timelineSeconds(of: cursor.presentationTimeStamp, edits: edits), pts.isFinite else { continue }
        let storage = cursor.currentSampleStorageRange
        frames.append(IndexedFrame(
            pts: pts,
            size: storage.length,
            isKeyframe: cursor.currentSampleSyncInfo.sampleIsFullSync.boolValue,
            fileOffset: isInAssetFile ? storage.offset : nil
        ))
    } while cursor.stepInDecodeOrder(byCount: 1) == 1
    return frames
}

private func isSameFile(_ lhs: URL, _ rhs: URL?) -> Bool {
    lhs.resolvingSymlinksInPath().path == rhs?.resolvingSymlinksInPath().path
}

private func indexFramesByReading(
    _ track: AVAssetTrack,
    of asset: AVAsset,
    typeParser: FrameTypeParser?
) -> [IndexedFrame] {
    guard let reader = try? AVAssetReader(asset: asset) else { return [] }
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
    output.alwaysCopiesSampleData = false
    guard reader.canAdd(output) else { return [] }
    reader.add(output)
    guard reader.startReading() else { return [] }

    var frames: [IndexedFrame] = []
    while !Task.isCancelled, let sample = output.copyNextSampleBuffer() {
        let pts = sample.outputPresentationTimeStamp.seconds
        guard sample.numSamples > 0, pts.isFinite, pts >= 0 else { continue }
        frames.append(IndexedFrame(
            pts: pts,
            size: Int64(sample.totalSampleSize),
            isKeyframe: isSyncSample(sample),
            type: typeParser.flatMap { frameType(of: sample, parser: $0) }
        ))
    }

    if reader.status == .failed {
        Log.analysis.error("Reading stopped after \(frames.count) frames: \(reader.error?.localizedDescription ?? "unknown error")")
    }
    reader.cancelReading()
    return Task.isCancelled ? [] : frames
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

/// A sample without the NotSync attachment is a sync sample
func isSyncSample(_ sample: CMSampleBuffer) -> Bool {
    guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]],
          let notSync = attachments.first?[kCMSampleAttachmentKey_NotSync] as? Bool else { return true }
    return !notSync
}

// MARK: - Frame intervals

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
