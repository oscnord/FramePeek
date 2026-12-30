import Foundation

// MARK: - FourCC Conversion

/// Converts a FourCC code to a string representation
public func fourCCToString(_ code: OSType) -> String {
    let bytes: [CChar] = [
        CChar((code >> 24) & 0xFF),
        CChar((code >> 16) & 0xFF),
        CChar((code >> 8) & 0xFF),
        CChar(code & 0xFF),
        0
    ]
    return String(cString: bytes)
}

// MARK: - Duration Formatting

/// Formats duration in a human-readable way (e.g., "1h 23m 45s" or "2m 30s")
public func formatDuration(seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "N/A" }

    let totalSeconds = Int(seconds)
    let hours = totalSeconds / 3600
    let minutes = (totalSeconds % 3600) / 60
    let secs = totalSeconds % 60
    let ms = Int((seconds - Double(totalSeconds)) * 1000)

    if hours > 0 {
        return String(format: "%dh %02dm %02ds", hours, minutes, secs)
    } else if minutes > 0 {
        return String(format: "%dm %02ds", minutes, secs)
    } else if secs > 0 || ms > 0 {
        return String(format: "%.2fs", seconds)
    } else {
        return "0s"
    }
}

/// Formats time for chart/thumbnail display in timecode format HH:MM:SS:FF
/// - Parameters:
///   - seconds: Time in seconds
///   - frameRate: Optional frame rate (FPS). If nil, defaults to 30 fps
public func formatTimeForChart(_ seconds: Double, frameRate: Double? = nil) -> String {
    let fps = max(1, frameRate ?? 30)
    return formatTimecode(frame: frameNumber(at: seconds, fps: fps), fps: fps)
}

/// Timecode HH:MM:SS:FF of a frame counted from zero
public func formatTimecode(frame: Int, fps: Double) -> String {
    let fps = max(1, Int(fps.rounded()))
    let seconds = frame / fps
    return String(format: "%02d:%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60, frame % fps)
}

/// Position on a clock, in whole seconds that have passed: 0:10 or 1:00:10
public func formatClock(_ seconds: Double) -> String {
    guard seconds.isFinite else { return "0:00" }
    let whole = Int(seconds)
    return whole >= 3600
        ? String(format: "%d:%02d:%02d", whole / 3600, whole / 60 % 60, whole % 60)
        : String(format: "%d:%02d", whole / 60, whole % 60)
}

/// Position on a clock with milliseconds: 0:10.040
public func formatPreciseClock(_ seconds: Double) -> String {
    guard seconds.isFinite else { return "0:00.000" }
    let milliseconds = Int((seconds * 1000).rounded())
    return formatClock(Double(milliseconds / 1000)) + String(format: ".%03d", milliseconds % 1000)
}

/// Formats a time for a chart axis: 0:10, 1:00:10, or 0:10.5 between whole seconds
public func formatAxisTime(_ seconds: Double) -> String {
    let tenths = Int((seconds * 10).rounded())
    let clock = formatClock(Double(tenths / 10))
    return tenths % 10 == 0 ? clock : clock + ".\(tenths % 10)"
}

/// Seconds between the labels of a time axis: about seven of them, on whole minutes or hours where possible
public func timeAxisStep(for duration: Double) -> Double {
    let step = duration / 7
    return [0.1, 0.5, 1, 5, 10, 30, 60, 300, 600, 1800, 3600].first { step < $0 } ?? 3600 * ceil(step / 3600)
}

/// 850 kb/s or 12.5 Mb/s
public func formatBitrate(_ bitsPerSecond: Double, decimals: Int = 1) -> String {
    bitsPerSecond >= 1_000_000
        ? String(format: "%.\(decimals)f Mb/s", bitsPerSecond / 1_000_000)
        : String(format: "%.0f kb/s", bitsPerSecond / 1000)
}

/// 2.5 MB, with a decimal point in every region, like all other numbers in the app
public func formatFileSize(_ bytes: Int64, style: ByteCountFormatStyle.Style = .file) -> String {
    bytes.formatted(.byteCount(style: style).locale(Locale(identifier: "en_US_POSIX")))
}

/// Number of the frame shown at `seconds`, counted from zero. The start of a frame can land just
/// below its whole number, so a twentieth of a frame is added before rounding down.
public func frameNumber(at seconds: Double, fps: Double) -> Int {
    Int(seconds * fps + 0.05)
}

// MARK: - Audio Channel Layout

/// Converts channel count to a descriptive layout string
public func channelLayoutDescription(channels: Int) -> String {
    switch channels {
    case 1: return "Mono"
    case 2: return "Stereo"
    case 3: return "2.1"
    case 4: return "Quad"
    case 5: return "5.0"
    case 6: return "5.1"
    case 7: return "6.1"
    case 8: return "7.1"
    default: return "\(channels) channels"
    }
}

// MARK: - Codec Names

/// Converts audio codec FourCC to a human-readable name
public func audioCodecName(_ fourCC: String) -> String {
    let mappings: [String: String] = [
        "aac ": "AAC",
        "mp4a": "AAC",
        "ac-3": "Dolby Digital (AC-3)",
        "ec-3": "Dolby Digital Plus (E-AC-3)",
        "alac": "Apple Lossless",
        "lpcm": "LPCM",
        "mp3 ": "MP3",
        ".mp3": "MP3",
        "opus": "Opus",
        "fLaC": "FLAC",
        "dtsc": "DTS",
        "dtse": "DTS Express",
        "dtsh": "DTS-HD",
        "dtsl": "DTS-HD Lossless"
    ]
    return mappings[fourCC] ?? fourCC.trimmingCharacters(in: .whitespaces)
}

/// Video codec FourCC to human-readable name mappings
public let videoCodecMappings: [String: String] = [
    "avc1": "H.264",
    "avc2": "H.264",
    "avc3": "H.264",
    "avc4": "H.264",
    "hvc1": "HEVC (H.265)",
    "hev1": "HEVC (H.265)",
    "vp09": "VP9",
    "vp08": "VP8",
    "av01": "AV1",
    "mp4v": "MPEG-4 Part 2",
    "apch": "ProRes 422 HQ",
    "apcn": "ProRes 422",
    "apcs": "ProRes 422 LT",
    "apco": "ProRes 422 Proxy",
    "ap4h": "ProRes 4444",
    "ap4x": "ProRes 4444 XQ"
]

/// Converts video codec FourCC to a human-readable name
public func videoCodecName(_ fourCC: String) -> String {
    videoCodecMappings[fourCC] ?? fourCC
}

/// Video codec FourCC to descriptive info (Format/Info in MediaInfo)
public let videoCodecInfoMappings: [String: String] = [
    "avc1": "Advanced Video Coding",
    "avc2": "Advanced Video Coding",
    "avc3": "Advanced Video Coding",
    "avc4": "Advanced Video Coding",
    "hvc1": "High Efficiency Video Coding",
    "hev1": "High Efficiency Video Coding",
    "vp09": "VP9 Video",
    "vp08": "VP8 Video",
    "av01": "AV1 Video",
    "mp4v": "MPEG-4 Visual",
    "apch": "Apple ProRes 422 High Quality",
    "apcn": "Apple ProRes 422",
    "apcs": "Apple ProRes 422 LT",
    "apco": "Apple ProRes 422 Proxy",
    "ap4h": "Apple ProRes 4444",
    "ap4x": "Apple ProRes 4444 XQ"
]

/// Returns descriptive codec info
public func videoCodecInfo(_ fourCC: String) -> String? {
    videoCodecInfoMappings[fourCC]
}

// MARK: - Container Format Detection

/// Detects container format from file URL
/// For MP4 files, optionally checks for CMAF branding or fragmented structure
public func detectContainerFormat(url: URL, checkDetailed: Bool = false) -> String? {
    let ext = url.pathExtension.lowercased()
    switch ext {
    case _ where cmafExtensions.contains(ext):
        return "CMAF"
    case "mp4", "m4v":
        // If detailed check is requested, check for CMAF or fragmented MP4
        if checkDetailed {
            if let profile = parseContainerFormatProfile(url: url) {
                let profileLower = profile.lowercased()
                if profileLower.contains("cmf2") || profileLower.contains("cmaf") {
                    return "CMAF"
                }
            }
            // Note: Fragmented MP4 detection requires file structure analysis
            // which is handled by FormatDetector.swift
        }
        return "MPEG-4"
    case "mov":
        return "QuickTime"
    case "mkv":
        return "Matroska"
    case "webm":
        return "WebM"
    case "avi":
        return "AVI"
    case "wmv":
        return "Windows Media Video"
    case "flv":
        return "Flash Video"
    case "ts", "mts", "m2ts":
        return "MPEG-TS"
    case "mpg", "mpeg":
        return "MPEG-PS"
    case "3gp":
        return "3GPP"
    case "mxf":
        return "MXF"
    default:
        return nil
    }
}

// MARK: - Codec Profile Parsing

/// Parses HEVC (H.265) profile from hvcC box data
public func parseHEVCProfile(_ data: Data) -> String? {
    guard data.count >= 13 else { return nil }

    let bytes = [UInt8](data)
    // Byte 1: general_profile_space (2 bits), general_tier_flag (1 bit), general_profile_idc (5 bits)
    let profileIdc = bytes[1] & 0x1F
    let tierFlag = (bytes[1] >> 5) & 0x01

    // Byte 12: general_level_idc
    let levelIdc = bytes[12]
    let level = Double(levelIdc) / 30.0

    let profileName: String
    switch profileIdc {
    case 1: profileName = "Main"
    case 2: profileName = "Main 10"
    case 3: profileName = "Main Still Picture"
    case 4: profileName = "Range Extensions"
    case 5: profileName = "High Throughput"
    default: profileName = "Profile \(profileIdc)"
    }

    let tierName = tierFlag == 1 ? "High" : "Main"
    return "\(profileName)@L\(String(format: "%.1f", level))@\(tierName)"
}

/// Parses AVC (H.264) profile from avcC box data
public func parseAVCProfile(_ data: Data) -> String? {
    guard data.count >= 4 else { return nil }

    let bytes = [UInt8](data)
    // Byte 1: AVCProfileIndication
    // Byte 2: profile_compatibility
    // Byte 3: AVCLevelIndication
    let profileIdc = bytes[1]
    let levelIdc = bytes[3]
    let level = Double(levelIdc) / 10.0

    let profileName: String
    switch profileIdc {
    case 66: profileName = "Baseline"
    case 77: profileName = "Main"
    case 88: profileName = "Extended"
    case 100: profileName = "High"
    case 110: profileName = "High 10"
    case 122: profileName = "High 4:2:2"
    case 244: profileName = "High 4:4:4 Predictive"
    default: profileName = "Profile \(profileIdc)"
    }

    return "\(profileName)@L\(String(format: "%.1f", level))"
}

/// Parses VP9 profile from vpcC box data
public func parseVP9Profile(_ data: Data) -> String? {
    guard data.count >= 8 else { return nil }

    let bytes = [UInt8](data)
    // Byte 4: profile
    // Byte 5: level
    let profile = bytes[4]
    let level = bytes[5]

    let profileName: String
    switch profile {
    case 0: profileName = "Profile 0 (8-bit 4:2:0)"
    case 1: profileName = "Profile 1 (8-bit 4:2:2/4:4:4)"
    case 2: profileName = "Profile 2 (10/12-bit 4:2:0)"
    case 3: profileName = "Profile 3 (10/12-bit 4:2:2/4:4:4)"
    default: profileName = "Profile \(profile)"
    }

    return "\(profileName) Level \(level)"
}

// MARK: - Container Format Profile Parsing

/// Parses container format profile from file structure
/// For MP4/MOV, this reads the ftyp atom to get brand and compatible brands
/// Detects CMAF branding (cmf2, cmaf) in compatible brands
public func parseContainerFormatProfile(url: URL) -> String? {
    guard let fileHandle = FileHandle(forReadingAtPath: url.path) else { return nil }
    defer { fileHandle.closeFile() }

    // Try reading from offset 0 first (standard MP4)
    if let profile = parseFtypAtom(fileHandle: fileHandle, offset: 0) {
        return profile
    }

    // Try offset 4 for QuickTime files
    if let profile = parseFtypAtom(fileHandle: fileHandle, offset: 4) {
        return profile
    }

    return nil
}

/// Helper to parse ftyp atom at a specific offset
private func parseFtypAtom(fileHandle: FileHandle, offset: UInt64) -> String? {
    do {
        try fileHandle.seek(toOffset: offset)
        guard let headerData = try? fileHandle.read(upToCount: 8) else { return nil }
        guard headerData.count == 8 else { return nil }

        let bytes = [UInt8](headerData)
        let size = (UInt32(bytes[0]) << 24) | (UInt32(bytes[1]) << 16) | (UInt32(bytes[2]) << 8) | UInt32(bytes[3])
        let type = String(bytes: [bytes[4], bytes[5], bytes[6], bytes[7]], encoding: .ascii) ?? ""

        // Check if this is an ftyp atom
        guard type == "ftyp" else { return nil }

        // Read ftyp atom content
        let atomSize = Int(size)
        guard atomSize >= 16, atomSize <= 1024 else { return nil } // Reasonable size limit

        guard let ftypData = try? fileHandle.read(upToCount: atomSize - 8) else { return nil }
        guard ftypData.count >= 8 else { return nil }

        let ftypBytes = [UInt8](ftypData)
        let majorBrand = String(bytes: [ftypBytes[0], ftypBytes[1], ftypBytes[2], ftypBytes[3]], encoding: .ascii) ?? ""

        var compatibleBrands: [String] = []
        var brandOffset = 8
        while brandOffset + 4 <= ftypData.count {
            let brand = String(bytes: [ftypBytes[brandOffset], ftypBytes[brandOffset + 1], ftypBytes[brandOffset + 2], ftypBytes[brandOffset + 3]], encoding: .ascii) ?? ""
            if !brand.isEmpty && brand.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == " " || $0 == "-") }) {
                compatibleBrands.append(brand)
            }
            brandOffset += 4
        }

        // Format as "MajorBrand (CompatibleBrand1, CompatibleBrand2, ...)"
        if !compatibleBrands.isEmpty {
            return "\(majorBrand) (\(compatibleBrands.joined(separator: ", ")))"
        } else if !majorBrand.isEmpty {
            return majorBrand
        }
    } catch {
        Log.parsing.error("FormatUtils: Failed to parse ftyp atom at offset \(offset) - \(error.localizedDescription)")
        return nil
    }

    return nil
}
