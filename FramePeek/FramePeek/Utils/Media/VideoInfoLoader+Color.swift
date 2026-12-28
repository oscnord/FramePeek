import Foundation
import AVFoundation
import CoreMedia

public struct ColorInfo {
    public let colorSpace: String?
    public let colorPrimaries: String?
    public let transferFunction: String?
    public let matrixCoefficients: String?
    public let colorRange: String?
    public let inferredBitDepthBpc: Int?
    public let hdrFormat: String?
    
    public init(colorSpace: String?, colorPrimaries: String?, transferFunction: String?, matrixCoefficients: String?, colorRange: String?, inferredBitDepthBpc: Int?, hdrFormat: String?) {
        self.colorSpace = colorSpace
        self.colorPrimaries = colorPrimaries
        self.transferFunction = transferFunction
        self.matrixCoefficients = matrixCoefficients
        self.colorRange = colorRange
        self.inferredBitDepthBpc = inferredBitDepthBpc
        self.hdrFormat = hdrFormat
    }
}

public func extractColorInfo(formatDescription: CMFormatDescription?, hasDolbyVision: Bool) -> ColorInfo? {
    guard let formatDesc = formatDescription,
          let extDict = CMFormatDescriptionGetExtensions(formatDesc) as? [CFString: Any] else {
        return nil
    }

    var colorSpace: String?
    var colorPrimaries: String?
    var transferFunction: String?
    var matrixCoefficients: String?
    var colorRange: String?
    var inferredBitDepthBpc: Int?

    // Color primaries & transfer function
    colorPrimaries = extDict[kCMFormatDescriptionExtension_ColorPrimaries] as? String
    transferFunction = extDict[kCMFormatDescriptionExtension_TransferFunction] as? String

    // Matrix coefficients (indicates YUV color space)
    if let matrix = extDict[kCMFormatDescriptionExtension_YCbCrMatrix] as? String {
        matrixCoefficients = matrix
        colorSpace = "YUV" // If matrix is present, it's YUV
    }

    // Color range
    if let fullRangeNumber = extDict[kCMFormatDescriptionExtension_FullRangeVideo] as? NSNumber {
        colorRange = fullRangeNumber.boolValue ? "Full" : "Limited"
    }

    // Bit depth
    if let bpc = extDict[kCMFormatDescriptionExtension_BitsPerComponent] as? NSNumber {
        inferredBitDepthBpc = bpc.intValue
    }

    // Detect HDR format
    let hdrFormat = detectHDRFormat(
        transferFunction: transferFunction,
        colorPrimaries: colorPrimaries,
        hasDolbyVisionConfig: hasDolbyVision
    )

    return ColorInfo(
        colorSpace: colorSpace,
        colorPrimaries: colorPrimaries,
        transferFunction: transferFunction,
        matrixCoefficients: matrixCoefficients,
        colorRange: colorRange,
        inferredBitDepthBpc: inferredBitDepthBpc,
        hdrFormat: hdrFormat
    )
}
