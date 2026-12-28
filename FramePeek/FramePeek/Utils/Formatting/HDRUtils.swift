import Foundation

// MARK: - PQ (ST.2084) EOTF

/// PQ (Perceptual Quantizer) constants from SMPTE ST.2084
private enum PQConstants {
    static let m1: Double = 2610.0 / 16384.0  // 0.1593017578125
    static let m2: Double = 2523.0 / 4096.0 * 128.0  // 78.84375
    static let c1: Double = 3424.0 / 4096.0  // 0.8359375
    static let c2: Double = 2413.0 / 4096.0 * 32.0  // 18.8515625
    static let c3: Double = 2392.0 / 4096.0 * 32.0  // 18.6875
    static let peakLuminance: Double = 10000.0  // nits
}

/// Converts PQ code value (0.0-1.0) to linear light (0.0-1.0 normalized to 10000 nits)
/// - Parameter pq: PQ-encoded value in range 0.0 to 1.0
/// - Returns: Linear light value normalized to 0.0-1.0 (where 1.0 = 10000 nits)
public func pqToLinear(_ pq: Double) -> Double {
    guard pq > 0 else { return 0 }
    guard pq < 1 else { return 1 }
    
    let pqPowM2 = pow(pq, 1.0 / PQConstants.m2)
    let numerator = Swift.max(pqPowM2 - PQConstants.c1, 0.0)
    let denominator = PQConstants.c2 - PQConstants.c3 * pqPowM2
    
    guard denominator > 0 else { return 0 }
    
    let linear = pow(numerator / denominator, 1.0 / PQConstants.m1)
    return linear
}

// MARK: - HLG (Hybrid Log-Gamma) EOTF

/// HLG constants from ITU-R BT.2100
private enum HLGConstants {
    static let a: Double = 0.17883277
    static let b: Double = 0.28466892  // 1 - 4*a
    static let c: Double = 0.55991073  // 0.5 - a * ln(4*a)
}

/// Converts HLG signal value (0.0-1.0) to relative scene light (OETF^-1)
/// - Parameter hlg: HLG-encoded value in range 0.0 to 1.0
/// - Returns: Relative scene light value
public func hlgOETFInverse(_ hlg: Double) -> Double {
    guard hlg > 0 else { return 0 }
    
    if hlg <= 0.5 {
        return (hlg * hlg) / 3.0
    } else {
        return (exp((hlg - HLGConstants.c) / HLGConstants.a) + HLGConstants.b) / 12.0
    }
}

/// Converts HLG signal to display light (full EOTF including OOTF)
/// - Parameters:
///   - hlg: HLG-encoded value in range 0.0 to 1.0
///   - peakLuminance: Display peak luminance in nits (default 1000)
///   - gamma: System gamma for OOTF (default 1.2)
/// - Returns: Display luminance in nits
public func hlgToNits(_ hlg: Double, peakLuminance: Double = 1000.0, gamma: Double = 1.2) -> Double {
    let sceneLight = hlgOETFInverse(hlg)
    // Apply OOTF (Opto-Optical Transfer Function)
    let displayLight = pow(sceneLight, gamma)
    return displayLight * peakLuminance
}

/// Converts HLG to normalized linear (0-1 range for given peak luminance)
/// - Parameters:
///   - hlg: HLG-encoded value
///   - peakLuminance: Reference peak luminance in nits
/// - Returns: Normalized linear value 0.0-1.0
public func hlgToLinear(_ hlg: Double, peakLuminance: Double = 1000.0) -> Double {
    return hlgToNits(hlg, peakLuminance: peakLuminance) / peakLuminance
}

// MARK: - SDR Gamma

/// Standard gamma value for SDR content (BT.1886)
private let sdrGamma: Double = 2.4

/// Converts gamma-encoded SDR value to linear light
/// - Parameter sdr: Gamma-encoded value in range 0.0 to 1.0
/// - Returns: Linear light value
public func sdrToLinear(_ sdr: Double) -> Double {
    guard sdr > 0 else { return 0 }
    return pow(sdr, sdrGamma)
}

// MARK: - Nits Conversion Utilities

/// Converts signal value to linear based on content type's transfer function
/// - Parameters:
///   - signal: Encoded signal value (0.0-1.0)
///   - contentType: Type of HDR content
/// - Returns: Linear light value (0.0-1.0 normalized to content type's peak)
public func signalToLinear(_ signal: Double, contentType: HDRContentType) -> Double {
    switch contentType {
    case .sdr:
        return sdrToLinear(signal)
    case .hdr10, .pq, .dolbyVision:
        return pqToLinear(signal)
    case .hlg:
        return hlgToLinear(signal)
    }
}

// MARK: - HDR Content Type Detection

/// Determines HDR content type from video metadata
/// - Parameters:
///   - transferFunction: Transfer function string from AVFoundation
///   - colorPrimaries: Color primaries string
///   - hasDolbyVision: Whether Dolby Vision configuration was detected
/// - Returns: Detected HDR content type
public func detectHDRContentType(
    transferFunction: String?,
    colorPrimaries: String?,
    hasDolbyVision: Bool
) -> HDRContentType {
    // Dolby Vision takes precedence
    if hasDolbyVision {
        return .dolbyVision
    }
    
    guard let tf = transferFunction else { return .sdr }
    
    switch tf {
    case "ITU_R_2100_HLG", "ARIB_STD_B67":
        return .hlg
    case "ITU_R_2100_PQ", "SMPTE_ST_2084":
        // Check primaries to distinguish HDR10
        if let primaries = colorPrimaries,
           primaries == "ITU_R_2020" || primaries == "P3_D65" {
            return .hdr10
        }
        return .pq
    default:
        return .sdr
    }
}
