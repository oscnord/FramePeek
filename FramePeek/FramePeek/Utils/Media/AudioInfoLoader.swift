import Foundation
import AVFoundation
import CoreMedia

// MARK: - Audio Info Loading

/// Loads audio track information from an AVAsset
/// - Parameter asset: The AVAsset to analyze
/// - Returns: Array of AudioTrackInfo for each audio track
public func loadAudioInfo(asset: AVAsset) async -> [AudioTrackInfo] {
    var result: [AudioTrackInfo] = []

    let tracks = await AVAssetLoader.tracks(of: asset, mediaType: .audio)

    for (idx, track) in tracks.enumerated() {
        let index = idx + 1

        var codec = "Unknown"
        var hasAtmosObjects = false
        var channels = 0
        var sampleRateHz: Double = 0

        // One batched property load per track instead of three sequential awaits
        let loaded = try? await track.load(.formatDescriptions, .estimatedDataRate, .languageCode)

        if let formatDesc = loaded?.0.first {
            let codecFourCC = CMFormatDescriptionGetMediaSubType(formatDesc)
            codec = fourCCToString(codecFourCC)
            hasAtmosObjects = formatDesc.hasAtmosObjects

            // Check if it's an audio format description by trying to get the stream basic description
            if let asbdPtr = CMAudioFormatDescriptionGetStreamBasicDescription(formatDesc as CMAudioFormatDescription) {
                let asbd = asbdPtr.pointee
                channels = Int(asbd.mChannelsPerFrame)
                sampleRateHz = asbd.mSampleRate
            }
        }

        let bitrateBps = (loaded?.1 ?? 0) * (await AVAssetLoader.rateScale(of: track))
        let isGuess = codec.hasPrefix("aac") && isMPEGStream(asset)
        let bitrateKbps: Float? = bitrateBps > 0 && !isGuess ? bitrateBps / 1000.0 : nil
        let languageCode = loaded?.2 ?? nil

        result.append(
            AudioTrackInfo(
                index: index,
                codec: codec,
                codecDisplayName: hasAtmosObjects ? atmosCodecName : audioCodecName(codec),
                channels: channels,
                channelLayout: channelLayoutDescription(channels: channels),
                sampleRateHz: sampleRateHz,
                bitrateKbps: bitrateKbps,
                languageCode: languageCode
            )
        )
    }

    return result
}
