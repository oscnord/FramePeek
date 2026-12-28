import AVFoundation
import CoreMedia

/// MP4 files that AVFoundation refuses because of their extension alone
public let cmafExtensions: Set<String> = ["cmfa", "cmfv", "m4s"]
let mp4Extensions = cmafExtensions.union(["mp4", "m4v", "mov", "m4a"])

/// AVFoundation makes up the bitrate of the video and of AAC audio in these, by tens of times too much or too little
func isMPEGStream(_ asset: AVAsset) -> Bool {
    guard let url = (asset as? AVURLAsset)?.url else { return false }
    return ["ts", "mts", "m2ts", "mpg", "mpeg", "vob"].contains(url.pathExtension.lowercased())
}

public enum AVAssetLoader {
    public static func asset(at url: URL) -> AVURLAsset {
        guard cmafExtensions.contains(url.pathExtension.lowercased()) else { return AVURLAsset(url: url) }
        return AVURLAsset(url: url, options: [AVURLAssetOverrideMIMETypeKey: "video/mp4"])
    }

    public static func durationSeconds(of asset: AVAsset) async -> Double {
        guard let (duration, tracks) = try? await asset.load(.duration, .tracks), duration.seconds.isFinite else { return 0 }
        var ends: [Double] = []
        var isOverstated = false
        for track in tracks where track.mediaType == .video || track.mediaType == .audio {
            let surplus = await surplusSeconds(of: track)
            isOverstated = isOverstated || surplus > 0
            ends.append(((try? await track.load(.timeRange).end.seconds) ?? 0) - surplus)
        }
        return isOverstated ? ends.max() ?? duration.seconds : duration.seconds
    }

    /// How much longer AVFoundation says a track is than its samples last, normally 0.
    ///
    /// Some fragmented files also state the full length in the track header, and
    /// AVFoundation adds the two up.
    static func surplusSeconds(of track: AVAssetTrack) async -> Double {
        guard let url = (track.asset as? AVURLAsset)?.url, mp4Extensions.contains(url.pathExtension.lowercased()) else { return 0 }
        let edits = await loadEdits(of: track)
        guard edits.count == 1, let edit = edits.first, let end = lastSampleEnd(of: track) else { return 0 }
        let reported = edit.source.duration.seconds
        let played = (end - edit.source.start).seconds
        return played > 0 && reported > played * 1.5 ? reported - played : 0
    }

    /// Corrects a bitrate or frame rate that AVFoundation spread over the surplus as well
    static func rateScale(of track: AVAssetTrack) async -> Float {
        let surplus = await surplusSeconds(of: track)
        guard surplus > 0, let last = track.makeSampleCursorAtLastSampleInDecodeOrder() else { return 1 }
        let sampled = (last.decodeTimeStamp + last.currentSampleDuration).seconds
        return sampled > 0 ? Float((sampled + surplus) / sampled) : 1
    }

    /// The last sample in the file is not always the last one shown, but at most 16 frames are reordered
    private static func lastSampleEnd(of track: AVAssetTrack) -> CMTime? {
        guard let cursor = track.makeSampleCursorAtLastSampleInDecodeOrder() else { return nil }
        var end = cursor.presentationTimeStamp + cursor.currentSampleDuration
        for _ in 0..<16 where cursor.stepInDecodeOrder(byCount: -1) == -1 {
            end = max(end, cursor.presentationTimeStamp + cursor.currentSampleDuration)
        }
        return end
    }

    public static func tracks(of asset: AVAsset, mediaType: AVMediaType) async -> [AVAssetTrack] {
        (try? await asset.loadTracks(withMediaType: mediaType)) ?? []
    }

    public static func firstTrack(of asset: AVAsset, mediaType: AVMediaType) async -> AVAssetTrack? {
        await tracks(of: asset, mediaType: mediaType).first
    }

    public static func nominalFrameRate(of track: AVAssetTrack, defaultValue: Float = 30.0) async -> Float {
        let rate = (try? await track.load(.nominalFrameRate)) ?? 0
        return rate > 0 ? rate : defaultValue
    }

    public static func formatDescriptions(of track: AVAssetTrack) async -> [CMFormatDescription] {
        (try? await track.load(.formatDescriptions)) ?? []
    }

    public static func firstFormatDescription(of track: AVAssetTrack) async -> CMFormatDescription? {
        await formatDescriptions(of: track).first
    }
}
