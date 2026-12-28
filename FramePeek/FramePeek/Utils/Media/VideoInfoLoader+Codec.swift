import Foundation
import AVFoundation
import CoreMedia

public struct CodecInfo {
    public let codec: String
    public let codecIdRaw: String?
    public let codecProfile: String?
    public let codecIdInfo: String?
    public let chromaSubsampling: String?
    public let bitDepth: Int?
    public let hasDolbyVision: Bool
}

public func extractCodecInfo(formatDescription: CMFormatDescription?) -> CodecInfo? {
    guard let formatDescription else { return nil }
    let codecID = fourCCToString(CMFormatDescriptionGetMediaSubType(formatDescription))
    let extensions = CMFormatDescriptionGetExtensions(formatDescription) as? [CFString: Any]
    let atoms = extensions?[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms] as? [String: Any] ?? [:]
    let hvcC = atoms["hvcC"] as? Data
    let avcC = atoms["avcC"] as? Data
    let vpcC = atoms["vpcC"] as? Data
    let format = hvcC.flatMap(hevcSampleFormat) ?? avcC.flatMap(avcSampleFormat) ?? vpcC.flatMap(vp9SampleFormat)
        ?? proResSampleFormats[codecID]

    return CodecInfo(
        codec: videoCodecName(codecID),
        codecIdRaw: codecID.trimmingCharacters(in: .whitespaces),
        codecProfile: hvcC.flatMap(parseHEVCProfile) ?? avcC.flatMap(parseAVCProfile) ?? vpcC.flatMap(parseVP9Profile),
        codecIdInfo: videoCodecInfo(codecID),
        chromaSubsampling: format?.chroma,
        bitDepth: format?.bitDepth,
        hasDolbyVision: atoms["dvcC"] != nil || atoms["dvvC"] != nil
    )
}

// MARK: - Chroma and bit depth

struct SampleFormat: Equatable {
    let chroma: String
    let bitDepth: Int
}

/// `chroma_format_idc` of H.264 and HEVC
private let chromaFormats = ["Monochrome", "4:2:0", "4:2:2", "4:4:4"]

private let proResSampleFormats = [
    "apch": SampleFormat(chroma: "4:2:2", bitDepth: 10),
    "apcn": SampleFormat(chroma: "4:2:2", bitDepth: 10),
    "apcs": SampleFormat(chroma: "4:2:2", bitDepth: 10),
    "apco": SampleFormat(chroma: "4:2:2", bitDepth: 10),
    "ap4h": SampleFormat(chroma: "4:4:4", bitDepth: 12),
    "ap4x": SampleFormat(chroma: "4:4:4", bitDepth: 12)
]

/// H.264 profiles whose sequence parameter set states a chroma format. The others are 8-bit 4:2:0.
private let avcProfilesWithChromaFormat: Set<UInt8> = [100, 110, 122, 244, 44, 83, 86, 118, 128, 138, 139, 134, 135]

func hevcSampleFormat(_ hvcC: Data) -> SampleFormat? {
    let bytes = [UInt8](hvcC)
    guard bytes.count >= 23 else { return nil }
    return SampleFormat(chroma: chromaFormats[Int(bytes[16] & 0x03)], bitDepth: Int(bytes[17] & 0x07) + 8)
}

func avcSampleFormat(_ avcC: Data) -> SampleFormat? {
    let bytes = [UInt8](avcC)
    let sps = bytes.dropFirst(8)  // the first parameter set, after its count and length
    guard sps.count > 4, bytes[5] & 0x1F > 0 else { return nil }
    guard avcProfilesWithChromaFormat.contains(bytes[9]) else { return SampleFormat(chroma: "4:2:0", bitDepth: 8) }

    var reader = BitReader(Array(sps), byteOffset: 4)
    guard reader.readUE() != nil,  // seq_parameter_set_id
          let chroma = reader.readUE(), chroma < chromaFormats.count else { return nil }
    if chroma == 3 { reader.skipBits(1) }  // separate_colour_plane_flag
    guard let extraBits = reader.readUE(), extraBits <= 6 else { return nil }
    return SampleFormat(chroma: chromaFormats[Int(chroma)], bitDepth: Int(extraBits) + 8)
}

func vp9SampleFormat(_ vpcC: Data) -> SampleFormat? {
    let bytes = [UInt8](vpcC)
    guard bytes.count >= 8 else { return nil }
    let formats = ["4:2:0", "4:2:0", "4:2:2", "4:4:4"]
    let chroma = Int(bytes[6] >> 1 & 0x07)
    guard formats.indices.contains(chroma) else { return nil }
    return SampleFormat(chroma: formats[chroma], bitDepth: Int(bytes[6] >> 4))
}
