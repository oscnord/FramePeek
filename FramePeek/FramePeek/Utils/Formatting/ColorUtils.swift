import Foundation

// MARK: - HDR Detection

/// Detects HDR format based on color metadata
public func detectHDRFormat(
    transferFunction: String?,
    colorPrimaries: String?,
    hasDolbyVisionConfig: Bool = false
) -> String? {
    // Check for Dolby Vision first (needs specific atom detection)
    if hasDolbyVisionConfig {
        return "Dolby Vision"
    }

    // Check transfer function for HDR indicators
    guard let tf = transferFunction else { return nil }

    switch tf {
    case "ITU_R_2100_HLG", "ARIB_STD_B67":
        return "HLG (Hybrid Log-Gamma)"
    case "ITU_R_2100_PQ", "SMPTE_ST_2084":
        // PQ transfer function - check primaries for HDR10
        if let primaries = colorPrimaries,
           primaries == "ITU_R_2020" || primaries == "P3_D65" {
            return "HDR10"
        }
        return "PQ (HDR)"
    case "Linear", "IEC_sRGB":
        return nil // SDR
    default:
        // Check for BT.2020 primaries which might indicate HDR
        if let primaries = colorPrimaries, primaries == "ITU_R_2020" {
            return "Wide Color Gamut (BT.2020)"
        }
        return nil
    }
}

// MARK: - Color Space Descriptions

