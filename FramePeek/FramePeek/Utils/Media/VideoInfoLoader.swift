import Foundation
import AVFoundation
import CoreMedia

// MARK: - Extended Video Info Loader

/// Loads comprehensive video information from a file URL and AVAsset
/// Uses parallel extraction for improved performance
/// - Parameters:
///   - url: File URL of the video
///   - asset: AVAsset instance for the video
/// - Returns: ExtendedVideoInfo containing all available metadata
public func getExtendedInfo(url: URL, asset: AVAsset) async -> ExtendedVideoInfo {
    // Synchronous operations
    let basicInfo = extractBasicInfo(url: url)

    // Parallel async operations - all run concurrently
    async let durationInfo = extractDurationInfo(asset: asset)
    async let overallBitrate = getOverallBitrateString(asset: asset, fileURL: url)
    async let metadataInfo = extractMetadataInfo(asset: asset)
    async let audioTracks = loadAudioInfo(asset: asset)

    // Load the video track and its format description once; codec, color,
    // and AV1 extraction are plain dictionary reads on the same description
    var videoInfo: VideoTrackInfo?
    var codecInfo: CodecInfo?
    var colorInfo: ColorInfo?
    var av1Info: AV1Info?

    if let videoTrack = await AVAssetLoader.firstTrack(of: asset, mediaType: .video) {
        let formatDescription = (try? await videoTrack.load(.formatDescriptions))?.first

        videoInfo = await extractVideoTrackInfo(videoTrack: videoTrack, formatDescription: formatDescription)
        codecInfo = extractCodecInfo(formatDescription: formatDescription)
        colorInfo = extractColorInfo(
            formatDescription: formatDescription,
            hasDolbyVision: codecInfo?.hasDolbyVision ?? false
        )
        av1Info = extractAV1Info(formatDescription: formatDescription)
    }

    // Wait for the remaining parallel operations
    let (duration, bitrate, metadata, audio) = await (
        durationInfo, overallBitrate, metadataInfo, audioTracks
    )

    // Combine all extracted information
    let chromaSubsampling = av1Info?.chromaSubsampling ?? codecInfo?.chromaSubsampling

    let inferredBitDepthBpc = av1Info?.inferredBitDepthBpc ?? codecInfo?.bitDepth ?? colorInfo?.inferredBitDepthBpc
    let bitDepthString: String? = inferredBitDepthBpc.map { "\($0)-bit" }

    var info = ExtendedVideoInfo(
        fileName: basicInfo.fileName,
        fileSize: basicInfo.fileSize,
        fileSizeBytes: basicInfo.fileSizeBytes,
        overallBitrate: bitrate,
        duration: duration.duration,
        durationFormatted: duration.durationFormatted,
        containerFormat: basicInfo.containerFormat,
        containerFormatProfile: basicInfo.containerFormatProfile,
        codecIdRaw: codecInfo?.codecIdRaw,
        resolution: videoInfo?.resolution ?? "N/A",
        displayAspectRatio: videoInfo?.displayAspectRatio,
        frameRate: videoInfo?.frameRate ?? "N/A",
        codec: codecInfo?.codec ?? "Unknown",
        codecProfile: codecInfo?.codecProfile ?? av1Info?.av1Profile,
        codecIdInfo: codecInfo?.codecIdInfo,
        orientationDegrees: videoInfo?.orientationDegrees,
        trackBitrate: nil,
        maxBitrate: nil,
        minBitrate: nil,
        pixelAspectRatio: videoInfo?.pixelAspectRatio,
        cleanAperture: videoInfo?.cleanAperture,
        scanType: videoInfo?.scanType,
        frameRateMode: videoInfo?.frameRateMode,
        colorSpace: colorInfo?.colorSpace,
        chromaSubsampling: chromaSubsampling,
        bitsPerPixelFrame: nil,
        videoStreamSize: nil,
        colorPrimaries: colorInfo?.colorPrimaries,
        transferFunction: colorInfo?.transferFunction,
        matrixCoefficients: colorInfo?.matrixCoefficients,
        colorRange: colorInfo?.colorRange,
        bitDepth: bitDepthString,
        hdrFormat: colorInfo?.hdrFormat,
        av1CSize: av1Info?.av1CSize,
        av1Profile: av1Info?.av1Profile,
        av1Level: av1Info?.av1Level,
        av1ChromaSubsampling: av1Info?.av1Chroma,
        av1FullRange: av1Info == nil ? nil : colorInfo?.colorRange,
        creationDate: metadata.creationDate,
        metadataTitle: metadata.title,
        metadataArtist: metadata.artist,
        metadataEncoder: metadata.encoder,
        metadataDescription: metadata.description,
        audioTracks: audio
    )
    // Unknown for an MPEG stream until its frames have been read
    if let videoInfo, !isMPEGStream(asset) {
        info.setVideoBitrate(Double(videoInfo.trackBitrateValue), seconds: duration.durationSec)
    }
    return info
}
