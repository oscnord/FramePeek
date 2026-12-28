import AVFoundation
import CoreMedia
import Foundation

private enum SyncThresholds {
    static let durationMismatchMs = 1000.0
    static let significantOffsetMs = 100.0
    /// Offsets become perceptible around here
    static let minorOffsetMs = 40.0
    static let gapSeconds = 0.5
}

/// Audio encoders prepend up to this much silence, which an edit list then skips
private let maxAudioPrimingSeconds = 0.1

// MARK: - Sync analysis

/// Compares the start and length of every audio track with the video track, using
/// the timestamps stored in the file. Returns nil when the file has neither video
/// nor audio.
/// - Parameter frames: all frames of the first video track
public func analyzeAudioVideoSync(asset: AVAsset, frames: [IndexedFrame]) async -> SyncAnalysisResult? {
    let videoTrack = await AVAssetLoader.firstTrack(of: asset, mediaType: .video)
    let audioTracks = await AVAssetLoader.tracks(of: asset, mediaType: .audio)
    guard videoTrack != nil || !audioTracks.isEmpty else { return nil }

    let times = frames.map(\.pts)
    let intervals = FrameIntervals(sortedTimes: times)
    let video = await videoTiming(of: videoTrack, frames: frames)

    var tracks: [AudioTrackSyncInfo] = []
    for (index, track) in audioTracks.enumerated() {
        tracks.append(syncInfo(trackIndex: index, audio: await audioTiming(of: track), video: video))
    }

    return SyncAnalysisResult(
        videoFirstPTS: video?.start ?? 0,
        videoDuration: video?.duration ?? 0,
        videoFrameCount: frames.count,
        averageVideoFrameInterval: intervals?.average,
        frameIntervalVariance: intervals?.variance,
        hasTimestampGaps: (intervals?.max ?? 0) > SyncThresholds.gapSeconds,
        audioTracks: tracks
    )
}

private struct TrackTiming {
    let start: Double
    let duration: Double
}

private func videoTiming(of track: AVAssetTrack?, frames: [IndexedFrame]) async -> TrackTiming? {
    guard let track, let first = frames.first?.pts else { return nil }
    return TrackTiming(
        start: await startOfCutFrame(of: track) ?? first,
        // AVFoundation cannot time every transport stream
        duration: await presentedSeconds(of: track) ?? presentationEnd(of: frames) - first
    )
}

private func audioTiming(of track: AVAssetTrack) async -> TrackTiming? {
    guard let duration = await presentedSeconds(of: track) else { return nil }
    return TrackTiming(start: await audioStart(of: track), duration: duration)
}

/// Where the first edit starts on the timeline, if it cuts into a frame. That
/// frame is on screen from the cut, not from its own timestamp.
private func startOfCutFrame(of track: AVAssetTrack) async -> Double? {
    guard let edit = await loadEdits(of: track).first,
          let frame = track.makeSampleCursor(presentationTimeStamp: edit.source.start),
          frame.presentationTimeStamp <= edit.source.start else { return nil }
    return edit.target.start.seconds
}

/// Length without the empty edit that delays a track
private func presentedSeconds(of track: AVAssetTrack) async -> Double? {
    let edits = await loadEdits(of: track)
    guard edits.isEmpty else { return edits.reduce(0) { $0 + $1.target.duration.seconds } - (await AVAssetLoader.surplusSeconds(of: track)) }
    guard let seconds = try? await track.load(.timeRange).duration.seconds, seconds.isFinite else { return nil }
    return seconds
}

/// Start of the first audio packet, as ffprobe reports it. Decoders drop the
/// priming at its beginning, so the first audible sample can come slightly later.
private func audioStart(of track: AVAssetTrack) async -> Double {
    let firstSample = track.makeSampleCursorAtFirstSampleInDecodeOrder()?.presentationTimeStamp.seconds ?? 0
    guard let edit = await loadEdits(of: track).first else { return firstSample }

    let skipped = edit.source.start.seconds
    let trimmed = skipped > maxAudioPrimingSeconds ? skipped : 0
    return edit.target.start.seconds + max(0, firstSample - trimmed)
}

/// - Parameter audio: nil when AVFoundation cannot time the track
private func syncInfo(trackIndex: Int, audio: TrackTiming?, video: TrackTiming?) -> AudioTrackSyncInfo {
    guard let audio, let video else {
        return AudioTrackSyncInfo(
            trackIndex: trackIndex,
            audioFirstPTS: audio?.start ?? 0,
            audioDuration: audio?.duration ?? 0,
            syncOffsetMs: 0,
            durationDifferenceMs: 0,
            syncStatus: audio == nil ? .analysisError : .noVideo
        )
    }
    let offsetMs = (audio.start - video.start) * 1000
    let durationDifferenceMs = abs(audio.duration - video.duration) * 1000
    return AudioTrackSyncInfo(
        trackIndex: trackIndex,
        audioFirstPTS: audio.start,
        audioDuration: audio.duration,
        syncOffsetMs: offsetMs,
        durationDifferenceMs: durationDifferenceMs,
        syncStatus: syncStatus(offsetMs: offsetMs, durationDifferenceMs: durationDifferenceMs)
    )
}

private func syncStatus(offsetMs: Double, durationDifferenceMs: Double) -> SyncStatus {
    if durationDifferenceMs > SyncThresholds.durationMismatchMs { return .durationMismatch }
    if abs(offsetMs) > SyncThresholds.significantOffsetMs { return .significantOffset }
    if abs(offsetMs) > SyncThresholds.minorOffsetMs { return .minorOffset }
    return .inSync
}

// MARK: - Frame timing chart

/// A frame that stays on screen much longer than the others
public struct FrameFreeze: Sendable, Equatable {
    public let start: Double
    public let end: Double
    public var duration: Double { end - start }
}

public struct FrameTiming: Sendable {
    /// Time between frames, thinned for display, without the freezes. Each point is the longest
    /// interval of its stretch of the file, so a single dropped frame stays visible.
    public let samples: [FrameTimingSample]
    public let freezes: [FrameFreeze]
    /// Of every interval, freezes included
    public let intervals: FrameIntervals
    public let medianMs: Double
}

private let shortestFreezeSeconds = 1.0

public func frameTiming(of frames: [IndexedFrame], maxSamples: Int) -> FrameTiming? {
    let times = frames.map(\.pts)
    guard let intervals = FrameIntervals(sortedTimes: times) else { return nil }

    let steps = zip(times, times.dropFirst()).filter { $1 > $0 }
    let median = steps.map { $1 - $0 }.sorted()[steps.count / 2]
    let shortestFreeze = max(shortestFreezeSeconds, median * 10)
    let freezes = steps.filter { $1 - $0 >= shortestFreeze }.map { FrameFreeze(start: $0, end: $1) }
    let samples = steps.filter { $1 - $0 < shortestFreeze }
        .map { FrameTimingSample(time: $1, intervalMs: ($1 - $0) * 1000) }

    let stretch = max(1, Int((Double(samples.count) / Double(maxSamples)).rounded(.up)))
    let thinned = stride(from: 0, to: samples.count, by: stretch).compactMap { start in
        samples[start..<min(start + stretch, samples.count)].max { $0.intervalMs < $1.intervalMs }
    }
    return FrameTiming(samples: thinned, freezes: freezes, intervals: intervals, medianMs: median * 1000)
}
