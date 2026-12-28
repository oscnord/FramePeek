import Foundation
import AVFoundation
import CoreMedia

// MARK: - Dolby Vision Configuration

/// Dolby Vision configuration extracted from dvcC/dvvC atoms
public struct DolbyVisionConfig {
    public let profile: Int           // 0-9
    public let level: Int             // 0-13
    public let blSignalCompatibility: Int  // Base layer signal compatibility
    public let rpuPresent: Bool       // RPU (Reference Processing Unit) data present
    public let elPresent: Bool        // Enhancement layer present
    public let blPresent: Bool        // Base layer present
    
    
    
    
    
    
    /// Short codec string (e.g., "dvhe.07.06")
    public var codecString: String {
        let profileHex = String(format: "%02d", profile)
        let levelHex = String(format: "%02d", level)
        
        let prefix: String
        switch profile {
        case 0, 1, 9:
            prefix = "dvav"
        default:
            prefix = "dvhe"
        }
        
        return "\(prefix).\(profileHex).\(levelHex)"
    }
}

// MARK: - Native dvcC/dvvC Parsing

/// Parses Dolby Vision configuration from dvcC or dvvC atom data
/// - Parameter data: Raw atom data
/// - Returns: Parsed configuration or nil if invalid
func parseDolbyVisionConfig(data: Data) -> DolbyVisionConfig? {
    // dvcC/dvvC structure (ETSI TS 103 572):
    // - 1 byte: version (should be 1)
    // - 2 bits: dv_version_major
    // - 6 bits: dv_version_minor  
    // - 7 bits: dv_profile
    // - 6 bits: dv_level
    // - 1 bit: rpu_present_flag
    // - 1 bit: el_present_flag
    // - 1 bit: bl_present_flag
    // - 4 bits: dv_bl_signal_compatibility_id
    // - Remaining bits reserved
    
    guard data.count >= 4 else { return nil }
    
    let bytes = [UInt8](data)
    
    // Version check
    let version = bytes[0]
    guard version == 1 || version == 0 else { return nil }
    
    // Parse fields
    let byte2 = bytes[2]
    let byte3 = bytes[3]
    
    // dv_profile: bit 7 of byte1 (MSB) + bits 7-2 of byte2 = 7 bits total
    // Actually: profile is bits 0-6 starting from byte 1 bit 0 across bytes
    // Let's use the standard interpretation:
    // byte1[7:6] = dv_version_major (2 bits)
    // byte1[5:0] = dv_version_minor (6 bits)
    // byte2[7:1] = dv_profile (7 bits)
    // byte2[0] + byte3[7:3] = dv_level (6 bits)
    // byte3[2] = rpu_present_flag
    // byte3[1] = el_present_flag
    // byte3[0] = bl_present_flag
    
    let profile = Int((byte2 >> 1) & 0x7F)
    let level = Int(((byte2 & 0x01) << 5) | ((byte3 >> 3) & 0x1F))
    let rpuPresent = ((byte3 >> 2) & 0x01) == 1
    let elPresent = ((byte3 >> 1) & 0x01) == 1
    let blPresent = (byte3 & 0x01) == 1
    
    // bl_signal_compatibility_id is in the next byte if present
    var blSignalCompatibility = 0
    if data.count >= 5 {
        blSignalCompatibility = Int((bytes[4] >> 4) & 0x0F)
    }
    
    return DolbyVisionConfig(
        profile: profile,
        level: level,
        blSignalCompatibility: blSignalCompatibility,
        rpuPresent: rpuPresent,
        elPresent: elPresent,
        blPresent: blPresent
    )
}

/// Extracts Dolby Vision configuration from a video track
/// - Parameter track: AVAssetTrack to analyze
/// - Returns: Dolby Vision configuration if present
public func extractDolbyVisionConfig(from track: AVAssetTrack) async -> DolbyVisionConfig? {
    do {
        let formatDescriptions = try await track.load(.formatDescriptions)
        guard let formatDesc = formatDescriptions.first,
              let extDict = CMFormatDescriptionGetExtensions(formatDesc) as? [CFString: Any],
              let atoms = extDict[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms] as? [CFString: Any] else {
            return nil
        }
        
        // Try dvcC first (more common), then dvvC
        if let dvcCData = atoms["dvcC" as CFString] as? Data {
            return parseDolbyVisionConfig(data: dvcCData)
        }
        
        if let dvvCData = atoms["dvvC" as CFString] as? Data {
            return parseDolbyVisionConfig(data: dvvCData)
        }
        
        return nil
    } catch {
        return nil
    }
}
