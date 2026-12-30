import Testing
import Foundation
@testable import FramePeek
@testable import FramePeekCore

// MARK: - ExtendedVideoInfo Tests

struct ExtendedVideoInfoTests {

    // Helper to create a minimal ExtendedVideoInfo for testing
    private func makeVideoInfo(
        frameRate: String = "23.976 fps",
        duration: String = "120.5",
        resolution: String = "1920x1080",
        hdrFormat: String? = nil,
        colorPrimaries: String? = nil
    ) -> ExtendedVideoInfo {
        ExtendedVideoInfo(
            fileName: "test.mp4",
            fileSize: "100 MB",
            fileSizeBytes: 100_000_000,
            overallBitrate: "10 Mb/s",
            duration: duration,
            durationFormatted: "2m 00s",
            containerFormat: "MP4",
            containerFormatProfile: nil,
            codecIdRaw: "avc1",
            resolution: resolution,
            displayAspectRatio: "16:9",
            frameRate: frameRate,
            codec: "H.264",
            codecProfile: "High@L4.0",
            codecIdInfo: nil,
            orientationDegrees: nil,
            trackBitrate: nil,
            maxBitrate: nil,
            minBitrate: nil,
            pixelAspectRatio: nil,
            cleanAperture: nil,
            scanType: nil,
            frameRateMode: "CFR",
            colorSpace: nil,
            chromaSubsampling: "4:2:0",
            bitsPerPixelFrame: nil,
            videoStreamSize: nil,
            colorPrimaries: colorPrimaries,
            transferFunction: nil,
            matrixCoefficients: nil,
            colorRange: nil,
            bitDepth: "8-bit",
            hdrFormat: hdrFormat,
            av1CSize: nil,
            av1Profile: nil,
            av1Level: nil,
            av1ChromaSubsampling: nil,
            av1FullRange: nil,
            creationDate: nil,
            metadataTitle: nil,
            metadataArtist: nil,
            metadataEncoder: nil,
            metadataDescription: nil,
            audioTracks: []
        )
    }

    @Test func nominalFrameRate_parsesStandardFormats() {
        #expect(makeVideoInfo(frameRate: "23.976 fps").nominalFrameRate == 24 / 1.001)
        #expect(makeVideoInfo(frameRate: "29.97 fps").nominalFrameRate == 30 / 1.001)
        #expect(makeVideoInfo(frameRate: "30 fps").nominalFrameRate == 30)
        #expect(makeVideoInfo(frameRate: "60 fps").nominalFrameRate == 60)
        #expect(makeVideoInfo(frameRate: "24 fps").nominalFrameRate == 24)
    }

    @Test func nominalFrameRate_handlesVariousFormats() {
        #expect(makeVideoInfo(frameRate: "25").nominalFrameRate == 25)
        #expect(makeVideoInfo(frameRate: "  30 fps  ").nominalFrameRate == 30)
    }

    @Test func nominalFrameRate_returnsNilForInvalid() {
        #expect(makeVideoInfo(frameRate: "").nominalFrameRate == nil)
        #expect(makeVideoInfo(frameRate: "fps").nominalFrameRate == nil)
        #expect(makeVideoInfo(frameRate: "variable").nominalFrameRate == nil)
    }

    @Test func durationSeconds_parsesValidDurations() {
        #expect(makeVideoInfo(duration: "120.5").durationSeconds == 120.5)
        #expect(makeVideoInfo(duration: "0").durationSeconds == 0)
        #expect(makeVideoInfo(duration: "3600").durationSeconds == 3600)
    }

    @Test func durationSeconds_returnsNilForInvalid() {
        #expect(makeVideoInfo(duration: "").durationSeconds == nil)
        #expect(makeVideoInfo(duration: "invalid").durationSeconds == nil)
    }





    /// macOS doesn't state the bitrate of an MPEG stream. Filling in the measured one crashed the app
    @MainActor @Test func aMissingBitrateIsFilledInFromTheFrames() {
        let viewModel = FramePeekViewModel()
        viewModel.extendedInfo = makeVideoInfo()
        viewModel.bitrateStats = BitrateStats(samples: [], average: 2_000_000)
        viewModel.showBitrateInInfo()
        #expect(viewModel.extendedInfo?.trackBitrate == "2000 kb/s")
    }

    @Test func isHDR_detectsHDRFormats() {
        #expect(makeVideoInfo(hdrFormat: "HDR10").isHDR == true)
        #expect(makeVideoInfo(hdrFormat: "Dolby Vision").isHDR == true)
        #expect(makeVideoInfo(hdrFormat: "HLG").isHDR == true)
    }

    @Test func isHDR_returnsFalseForSDR() {
        #expect(makeVideoInfo(hdrFormat: nil).isHDR == false)
        #expect(makeVideoInfo(hdrFormat: "").isHDR == false)
    }

    @Test func isWideGamut_detectsBT2020() {
        #expect(makeVideoInfo(colorPrimaries: "BT.2020").isWideGamut == true)
        #expect(makeVideoInfo(colorPrimaries: "bt2020").isWideGamut == true)
        #expect(makeVideoInfo(colorPrimaries: "ITU-R BT.2020").isWideGamut == true)
    }

    @Test func isWideGamut_detectsP3() {
        #expect(makeVideoInfo(colorPrimaries: "Display P3").isWideGamut == true)
        #expect(makeVideoInfo(colorPrimaries: "DCI-P3").isWideGamut == true)
    }

    @Test func isWideGamut_returnsFalseForStandardGamut() {
        #expect(makeVideoInfo(colorPrimaries: "BT.709").isWideGamut == false)
        #expect(makeVideoInfo(colorPrimaries: nil).isWideGamut == false)
    }
}

// MARK: - FormatUtils Tests

struct FormatUtilsTests {

    @Test func fourCCToString_convertsValidCodes() {
        #expect(fourCCToString(0x61766331) == "avc1")
        #expect(fourCCToString(0x68766331) == "hvc1")
        #expect(fourCCToString(0x61763031) == "av01")
    }

    @Test func formatDuration_formatsHours() {
        #expect(formatDuration(seconds: 3661.5) == "1h 01m 01s")
        #expect(formatDuration(seconds: 7200) == "2h 00m 00s")
    }

    @Test func formatDuration_formatsMinutes() {
        #expect(formatDuration(seconds: 125) == "2m 05s")
        #expect(formatDuration(seconds: 60) == "1m 00s")
    }

    @Test func formatDuration_formatsSeconds() {
        #expect(formatDuration(seconds: 5.5) == "5.50s")
        #expect(formatDuration(seconds: 0.25) == "0.25s")
    }

    @Test func formatDuration_handlesEdgeCases() {
        #expect(formatDuration(seconds: 0) == "0s")
        #expect(formatDuration(seconds: -1) == "N/A")
        #expect(formatDuration(seconds: Double.nan) == "N/A")
        #expect(formatDuration(seconds: Double.infinity) == "N/A")
    }

    @Test func channelLayoutDescription_returnsCorrectLayouts() {
        #expect(channelLayoutDescription(channels: 1) == "Mono")
        #expect(channelLayoutDescription(channels: 2) == "Stereo")
        #expect(channelLayoutDescription(channels: 6) == "5.1")
        #expect(channelLayoutDescription(channels: 8) == "7.1")
        #expect(channelLayoutDescription(channels: 12) == "12 channels")
    }

    @Test func audioCodecName_mapsKnownCodecs() {
        #expect(audioCodecName("aac ") == "AAC")
        #expect(audioCodecName("mp4a") == "AAC")
        #expect(audioCodecName("ac-3") == "Dolby Digital (AC-3)")
        #expect(audioCodecName("ec-3") == "Dolby Digital Plus (E-AC-3)")
        #expect(audioCodecName("alac") == "Apple Lossless")
    }

    @Test func audioCodecName_returnsUnknownCodecsTrimmed() {
        #expect(audioCodecName("unkn") == "unkn")
        #expect(audioCodecName("test ") == "test")
    }

    @Test func videoCodecName_mapsKnownCodecs() {
        #expect(videoCodecName("avc1") == "H.264")
        #expect(videoCodecName("hvc1") == "HEVC (H.265)")
        #expect(videoCodecName("av01") == "AV1")
        #expect(videoCodecName("vp09") == "VP9")
        #expect(videoCodecName("apch") == "ProRes 422 HQ")
    }

    @Test func videoCodecName_returnsUnknownAsIs() {
        #expect(videoCodecName("xxxx") == "xxxx")
    }
}

// MARK: - AspectRatioUtils Tests

struct AspectRatioUtilsTests {

    @Test func gcd_calculatesCorrectly() {
        #expect(gcd(16, 9) == 1)
        #expect(gcd(1920, 1080) == 120)
        #expect(gcd(100, 50) == 50)
        #expect(gcd(17, 13) == 1)
    }

    @Test func gcd_handlesEdgeCases() {
        #expect(gcd(0, 5) == 5)
        #expect(gcd(5, 0) == 5)
        #expect(gcd(1, 1) == 1)
    }

    @Test func calculateDisplayAspectRatio_detectsCommonRatios() {
        #expect(calculateDisplayAspectRatio(width: 1920, height: 1080) == "16:9")
        #expect(calculateDisplayAspectRatio(width: 1280, height: 720) == "16:9")
        #expect(calculateDisplayAspectRatio(width: 640, height: 480) == "4:3")
        #expect(calculateDisplayAspectRatio(width: 1080, height: 1080) == "1:1")
    }

    @Test func calculateDisplayAspectRatio_handlesVertical() {
        #expect(calculateDisplayAspectRatio(width: 1080, height: 1920) == "9:16 (Vertical)")
    }

    @Test func calculateDisplayAspectRatio_handlesPAR() {
        // Anamorphic 1920x1080 with 4:3 PAR should be wider
        let result = calculateDisplayAspectRatio(width: 1440, height: 1080, parH: 4, parV: 3)
        #expect(result == "16:9")
    }

    @Test func calculateDisplayAspectRatio_handlesInvalidInput() {
        #expect(calculateDisplayAspectRatio(width: 0, height: 1080) == "N/A")
        #expect(calculateDisplayAspectRatio(width: 1920, height: 0) == "N/A")
        #expect(calculateDisplayAspectRatio(width: -1, height: 1080) == "N/A")
    }
}

// MARK: - AV1Parser Tests

struct AV1ParserTests {

    @Test func parseAV1C_parsesMainProfile() {
        // Main profile (0), level 5.1, 8-bit, 4:2:0
        let data = Data([0x81, 0b0001_0011, 0b0000_1100, 0x00])
        let result = parseAV1C(data)

        #expect(result != nil)
        #expect(result?.profile == 0)
        #expect(result?.level == 19) // 5.1
        #expect(result?.bitDepth == 8)
        #expect(result?.chromaSubsampling == "4:2:0")
    }

    @Test func parseAV1C_parsesHighProfile10Bit() {
        // High profile (1), level 4.0, 10-bit, 4:4:4
        let data = Data([0x81, UInt8(0b0010_0000 | 0b0001_0000), 0b0100_0000, 0x00])
        let result = parseAV1C(data)

        #expect(result != nil)
        #expect(result?.profile == 1)
        #expect(result?.bitDepth == 10)
        #expect(result?.chromaSubsampling == "4:4:4")
    }

    @Test func parseAV1C_parsesProfessionalProfile12Bit() {
        // Professional profile (2), 12-bit (highBitDepth=1, twelveBit=1)
        let data = Data([0x81, 0b0100_0000, 0b0110_0000, 0x00])
        let result = parseAV1C(data)

        #expect(result != nil)
        #expect(result?.profile == 2)
        #expect(result?.bitDepth == 12)
    }

    @Test func parseAV1C_parsesMonochrome() {
        let data = Data([0x81, 0x00, 0b0001_0000, 0x00])
        let result = parseAV1C(data)

        #expect(result?.chromaSubsampling == "Monochrome")
    }

    @Test func parseAV1C_parses422Chroma() {
        // 4:2:2: subsamplingX=1, subsamplingY=0
        let data = Data([0x81, 0x00, 0b0000_1000, 0x00])
        let result = parseAV1C(data)

        #expect(result?.chromaSubsampling == "4:2:2")
    }

    @Test func parseAV1C_returnsNilForInvalidData() {
        #expect(parseAV1C(Data()) == nil)
        #expect(parseAV1C(Data([0x81, 0x00, 0x00])) == nil) // Too short
    }
}

// MARK: - Codec Profile Parsing Tests

struct CodecProfileParsingTests {

    @Test func parseHEVCProfile_parsesMainProfile() {
        // Main profile (1), Main tier, Level 4.0 (120)
        var data = Data(count: 13)
        data[1] = 0x01  // profile_idc = 1 (Main)
        data[12] = 120  // level_idc = 120 (Level 4.0)

        let result = parseHEVCProfile(data)
        #expect(result?.contains("Main") == true)
        #expect(result?.contains("L4.0") == true)
    }

    @Test func parseHEVCProfile_parsesMain10Profile() {
        var data = Data(count: 13)
        data[1] = 0x02  // profile_idc = 2 (Main 10)
        data[12] = 153  // level_idc = 153 (Level 5.1)

        let result = parseHEVCProfile(data)
        #expect(result?.contains("Main 10") == true)
        #expect(result?.contains("L5.1") == true)
    }

    @Test func parseHEVCProfile_returnsNilForShortData() {
        #expect(parseHEVCProfile(Data(count: 12)) == nil)
    }

    @Test func parseAVCProfile_parsesHighProfile() {
        var data = Data(count: 4)
        data[1] = 100  // High profile
        data[3] = 41   // Level 4.1

        let result = parseAVCProfile(data)
        #expect(result?.contains("High") == true)
        #expect(result?.contains("L4.1") == true)
    }

    @Test func parseAVCProfile_parsesBaselineProfile() {
        var data = Data(count: 4)
        data[1] = 66   // Baseline profile
        data[3] = 30   // Level 3.0

        let result = parseAVCProfile(data)
        #expect(result?.contains("Baseline") == true)
        #expect(result?.contains("L3.0") == true)
    }

    @Test func parseAVCProfile_returnsNilForShortData() {
        #expect(parseAVCProfile(Data(count: 3)) == nil)
    }

    @Test func parseVP9Profile_parsesProfile0() {
        var data = Data(count: 8)
        data[4] = 0  // Profile 0
        data[5] = 31 // Level 31

        let result = parseVP9Profile(data)
        #expect(result?.contains("Profile 0") == true)
        #expect(result?.contains("8-bit 4:2:0") == true)
    }

    @Test func parseVP9Profile_parsesProfile2() {
        var data = Data(count: 8)
        data[4] = 2  // Profile 2
        data[5] = 41 // Level 41

        let result = parseVP9Profile(data)
        #expect(result?.contains("Profile 2") == true)
        #expect(result?.contains("10/12-bit") == true)
    }

    @Test func parseVP9Profile_returnsNilForShortData() {
        #expect(parseVP9Profile(Data(count: 7)) == nil)
    }
}

// MARK: - TimeFormatting Tests

struct TimeFormattingTests {

    @Test func formatTimeForChart_formatsTimecodeCorrectly() {
        #expect(formatTimeForChart(0) == "00:00:00:00")
        #expect(formatTimeForChart(1, frameRate: 30) == "00:00:01:00")
        #expect(formatTimeForChart(60, frameRate: 30) == "00:01:00:00")
        #expect(formatTimeForChart(3600, frameRate: 30) == "01:00:00:00")
    }

    @Test func formatTimeForChart_handlesFrames() {
        // At 30fps, 0.5 seconds = 15 frames
        let result = formatTimeForChart(0.5, frameRate: 30)
        #expect(result == "00:00:00:15")
    }

    @Test func formatTimeForChart_uses30fpsDefault() {
        let result = formatTimeForChart(1.0)
        #expect(result == "00:00:01:00")
    }
}

// MARK: - HDR Utils Tests

struct HDRUtilsTests {
    
    @Test func pqToLinear_convertsZero() {
        #expect(pqToLinear(0) == 0)
    }
    
    @Test func pqToLinear_convertsMaximum() {
        #expect(pqToLinear(1) == 1)
    }
    
    @Test func pqToLinear_convertsMidRange() {
        // PQ 0.5 should be somewhere in the middle (but not 0.5 linear due to curve)
        let result = pqToLinear(0.5)
        #expect(result > 0 && result < 1)
        // PQ is heavily weighted toward shadows, so 0.5 PQ is actually quite low
        #expect(result < 0.1)
    }
    
    
    
    @Test func hlgOETFInverse_convertsZero() {
        #expect(hlgOETFInverse(0) == 0)
    }
    
    @Test func hlgOETFInverse_convertsMidRange() {
        // HLG has a split at 0.5
        let lowResult = hlgOETFInverse(0.25)
        let highResult = hlgOETFInverse(0.75)
        
        #expect(lowResult >= 0)
        #expect(highResult > lowResult)
    }
    
    @Test func hlgToNits_convertsToExpectedRange() {
        // At 0, should be 0 nits
        #expect(hlgToNits(0) == 0)
        
        // At 1, should be at or near peak luminance
        let peak = hlgToNits(1.0, peakLuminance: 1000)
        // HLG OOTF with gamma 1.2 may not give exactly 1000, so allow some tolerance
        #expect(peak >= 900 && peak <= 1100)
    }
    
    @Test func sdrToLinear_appliesGamma() {
        #expect(sdrToLinear(0) == 0)
        // SDR uses ~2.4 gamma, so 0.5 -> 0.5^2.4 ≈ 0.14
        let result = sdrToLinear(0.5)
        #expect(result > 0.1 && result < 0.2)
    }
    
    
    
    
    @Test func detectHDRContentType_detectsDolbyVision() {
        let result = detectHDRContentType(
            transferFunction: "ITU_R_2100_PQ",
            colorPrimaries: "ITU_R_2020",
            hasDolbyVision: true
        )
        #expect(result == .dolbyVision)
    }
    
    @Test func detectHDRContentType_detectsHDR10() {
        let result = detectHDRContentType(
            transferFunction: "ITU_R_2100_PQ",
            colorPrimaries: "ITU_R_2020",
            hasDolbyVision: false
        )
        #expect(result == .hdr10)
    }
    
    @Test func detectHDRContentType_detectsHLG() {
        let result = detectHDRContentType(
            transferFunction: "ITU_R_2100_HLG",
            colorPrimaries: nil,
            hasDolbyVision: false
        )
        #expect(result == .hlg)
    }
    
    @Test func detectHDRContentType_detectsSDR() {
        let result = detectHDRContentType(
            transferFunction: "ITU_R_709_2",
            colorPrimaries: "ITU_R_709_2",
            hasDolbyVision: false
        )
        #expect(result == .sdr)
    }
    
    @Test func detectHDRContentType_returnsSDRForNilTransfer() {
        let result = detectHDRContentType(
            transferFunction: nil,
            colorPrimaries: nil,
            hasDolbyVision: false
        )
        #expect(result == .sdr)
    }
}

// MARK: - CCT Calculator Tests

struct CCTCalculatorTests {
    
    @Test func chromaticityXY_calculatesCCT() {
        // D65 white point (x=0.31271, y=0.32902) should be ~6504K
        let d65 = ChromaticityXY(x: 0.31271, y: 0.32902)
        let result = d65.calculateCCT()
        
        #expect(result != nil)
        #expect(result!.cct > 6000 && result!.cct < 7000)
    }
    
    @Test func chromaticityXY_calculatesCCTForTungsten() {
        // Tungsten-like chromaticity (warmer) around x=0.45, y=0.41
        let warm = ChromaticityXY(x: 0.45, y: 0.41)
        let result = warm.calculateCCT()
        
        #expect(result != nil)
        #expect(result!.cct > 2000 && result!.cct < 4000)
    }
    
    @Test func chromaticityXY_hasConfidenceProperty() {
        // D65 white point should return a result with confidence
        let d65 = ChromaticityXY(x: 0.31271, y: 0.32902)
        let result = d65.calculateCCT()
        
        #expect(result != nil)
        // Just verify confidence is within valid range 0-1
        #expect(result!.confidence >= 0 && result!.confidence <= 1)
    }
    
    @Test func rgbToXYZ_convertsCorrectly() {
        // Pure red in BT.709 should have X >> Y, Z ≈ 0
        let redXYZ = rgbToXYZ(r: 1, g: 0, b: 0)
        #expect(redXYZ.x > redXYZ.y)
        #expect(redXYZ.z < 0.1)
        
        // Pure green should have Y as dominant
        let greenXYZ = rgbToXYZ(r: 0, g: 1, b: 0)
        #expect(greenXYZ.y > greenXYZ.x)
        #expect(greenXYZ.y > greenXYZ.z)
        
        // Pure blue should have Z as dominant
        let blueXYZ = rgbToXYZ(r: 0, g: 0, b: 1)
        #expect(blueXYZ.z > blueXYZ.x)
        #expect(blueXYZ.z > blueXYZ.y)
    }
    
    @Test func xyzToChromacity_convertsWhite() {
        // D65 white in XYZ (roughly)
        let result = xyzToChromacity(X: 0.95047, Y: 1.0, Z: 1.08883)
        
        #expect(result != nil)
        // D65 is approximately x=0.31271, y=0.32902
        #expect(abs(result!.x - 0.31) < 0.02)
        #expect(abs(result!.y - 0.33) < 0.02)
    }
    
    @Test func xyzToChromacity_returnsNilForZeroSum() {
        let result = xyzToChromacity(X: 0, Y: 0, Z: 0)
        #expect(result == nil)
    }
    
    @Test func calculateCCTFromRGB_returnsValueForNeutralGray() {
        let result = calculateCCTFromRGB(r: 0.5, g: 0.5, b: 0.5)
        
        #expect(result != nil)
        // Neutral gray should have moderate CCT around daylight
        #expect(result!.cct > 4000 && result!.cct < 8000)
    }
    
    @Test func calculateCCTFromRGB_warmerForRedTint() {
        let neutral = calculateCCTFromRGB(r: 0.5, g: 0.5, b: 0.5)
        let warm = calculateCCTFromRGB(r: 0.6, g: 0.45, b: 0.4)
        
        #expect(neutral != nil && warm != nil)
        #expect(warm!.cct < neutral!.cct)  // Warmer = lower CCT
    }
    
    @Test func calculateCCTFromRGB_coolerForBlueTint() {
        let neutral = calculateCCTFromRGB(r: 0.5, g: 0.5, b: 0.5)
        // Use moderately cool values that stay within valid CCT range (1800-20000K)
        // More subtle blue tint: slightly less red, slightly more blue
        let cool = calculateCCTFromRGB(r: 0.48, g: 0.50, b: 0.54)
        
        #expect(neutral != nil && cool != nil)
        #expect(cool!.cct > neutral!.cct)  // Cooler = higher CCT
    }
    
    @Test func colorSpace_fromColorPrimaries() {
        #expect(ColorSpace.from(colorPrimaries: "ITU_R_2020") == .bt2020)
        #expect(ColorSpace.from(colorPrimaries: "P3_D65") == .p3)
        #expect(ColorSpace.from(colorPrimaries: "ITU_R_709_2") == .bt709)
        #expect(ColorSpace.from(colorPrimaries: nil) == .bt709)
    }
}

// MARK: - Luminance Data Tests

struct LuminanceDataTests {
    
    @Test func luminanceData_contrastRatio_calculatesCorrectly() {
        let data = LuminanceData(
            min: 0.1,
            max: 1.0,
            average: 0.5,
            percentile98: 0.95,
            percentile02: 0.15
        )
        
        // Contrast ratio = max / min = 1.0 / 0.1 = 10:1
        #expect(data.contrastRatio == 10)
    }
    
    @Test func luminanceData_contrastRatio_avoidsZeroDivision() {
        let data = LuminanceData(
            min: 0.0,
            max: 1.0,
            average: 0.5,
            percentile98: 0.95,
            percentile02: 0.0
        )
        
        // Should use 0.001 minimum, so CR = 1.0 / 0.001 = 1000
        #expect(data.contrastRatio == 1000)
    }
}

// MARK: - HDR Content Type Tests

struct HDRContentTypeTests {
    
    @Test func hdrContentType_isHDR() {
        #expect(HDRContentType.sdr.isHDR == false)
        #expect(HDRContentType.hdr10.isHDR == true)
        #expect(HDRContentType.hlg.isHDR == true)
        #expect(HDRContentType.dolbyVision.isHDR == true)
    }
    
    
}

// MARK: - Dolby Vision Config Tests

struct DolbyVisionConfigTests {
    
    
    
    @Test func dolbyVisionConfig_codecString() {
        let config = DolbyVisionConfig(
            profile: 8,
            level: 9,
            blSignalCompatibility: 0,
            rpuPresent: true,
            elPresent: false,
            blPresent: true
        )
        
        #expect(config.codecString == "dvhe.08.09")
    }
    
    @Test func parseDolbyVisionConfig_parsesValidData() {
        // Simulate dvcC data: version=1, profile=8, level=6
        var data = Data(count: 24)
        data[0] = 1  // version
        data[1] = 0  // version major/minor
        data[2] = 0b0001_0000  // profile 8 (shifted)
        data[3] = 0b0011_0100  // level 6 + flags
        data[4] = 0  // bl_signal_compatibility_id
        
        let config = parseDolbyVisionConfig(data: data)
        #expect(config != nil)
    }
    
    @Test func parseDolbyVisionConfig_returnsNilForShortData() {
        let data = Data([0x01, 0x00, 0x00])
        let config = parseDolbyVisionConfig(data: data)
        #expect(config == nil)
    }
}

// MARK: - TabManager Tests

@MainActor
struct TabManagerTests {
    @Test func filesOpenedInARowEachKeepTheirTab() {
        let manager = TabManager()
        for name in ["a.mp4", "b.mp4", "c.mp4"] {
            manager.openInNewTab(URL(filePath: "/nowhere/\(name)"))
        }
        defer { manager.tabs.forEach { $0.viewModel.close() } }

        #expect(manager.tabs.map(\.displayName) == ["a.mp4", "b.mp4", "c.mp4"])
        #expect(manager.currentTab.displayName == "c.mp4")
    }
}
