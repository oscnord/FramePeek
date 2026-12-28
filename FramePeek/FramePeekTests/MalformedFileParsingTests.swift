import Testing
import Foundation
import AVFoundation
@testable import FramePeekCore

/// Regression tests for parser hardening against malformed/hostile media files.
/// Each case previously crashed (arithmetic overflow trap) or misbehaved.
struct MalformedFileParsingTests {

    private func temporaryFile(named name: String, contents: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent(name)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try contents.write(to: url)
        return url
    }

    /// (1 << 32) - 1 used to trap
    @Test func expGolombWith32LeadingZerosIsRejected() {
        var reader = BitReader([0, 0, 0, 0, 0x80, 0, 0, 0, 0])
        #expect(reader.readUE() == nil)
    }

    // MARK: - Chroma and bit depth

    /// Configuration records written by x264 and x265
    @Test func sampleFormatComesFromTheCodecConfiguration() {
        let high422 = Data([0x01, 0x7A, 0x00, 0x0C, 0xFF, 0xE1, 0x00, 0x1A, 0x67, 0x7A, 0x00, 0x0C, 0xB6, 0xCD, 0x94, 0x14, 0x19, 0xF8, 0xDC, 0x04] as [UInt8])
        let high444 = Data([0x01, 0xF4, 0x00, 0x0C, 0xFF, 0xE1, 0x00, 0x19, 0x67, 0xF4, 0x00, 0x0C, 0x91, 0x9B, 0x28, 0x28, 0x33, 0xF1, 0xB8, 0x08] as [UInt8])
        let hevc422 = Data([0x01, 0x04, 0x08, 0x00, 0x00, 0x00, 0x9D, 0x08, 0x00, 0x00, 0x00, 0x00, 0x3C, 0xF0, 0x00, 0xFC, 0xFE, 0xFA, 0xFA, 0x00, 0x00, 0x0F, 0x04] as [UInt8])
        #expect(avcSampleFormat(high422) == SampleFormat(chroma: "4:2:2", bitDepth: 10))
        #expect(avcSampleFormat(high444) == SampleFormat(chroma: "4:4:4", bitDepth: 8))
        #expect(hevcSampleFormat(hevc422) == SampleFormat(chroma: "4:2:2", bitDepth: 10))
    }

    // MARK: - av1C marker/version validation

    @Test func av1Parser_validMarkerAndVersion_parses() {
        // 0x81 marker+version, profile 0 / level 8 (4.0), 10-bit 4:2:0
        let av1C = Data([0x81, 0b0000_1000, 0b0100_1100, 0x00])
        let summary = parseAV1C(av1C)
        #expect(summary != nil)
        #expect(summary?.profile == 0)
        #expect(summary?.bitDepth == 10)
        #expect(summary?.chromaSubsampling == "4:2:0")
    }

    @Test func av1Parser_invalidMarker_returnsNil() {
        #expect(parseAV1C(Data([0x00, 0x08, 0x4C, 0x00])) == nil)
        #expect(parseAV1C(Data([0x82, 0x08, 0x4C, 0x00])) == nil)
    }
}
