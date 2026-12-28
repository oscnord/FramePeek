import Testing
import Foundation
import AVFoundation
@testable import FramePeekCore

/// Frame types compared with `ffprobe -show_entries frame=pict_type`
struct FrameTypeGoldenTests {

    private func detectedTypes(_ fixture: String) async throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
            .appendingPathComponent(fixture)
        let asset = AVURLAsset(url: url)
        let frames = await loadVideoFrameIndex(of: asset).frames
        let types = try #require(await loadFrameTypes(of: frames[...], in: asset))
        return types.map(\.rawValue).joined()
    }

    /// MPEG-TS takes a different route: its frames are typed while it is read
    @Test(arguments: ["golden-h264.mp4", "golden-fmp4.mp4", "golden.ts"])
    func h264_smallFrames(fixture: String) async throws {
        let expected = "IBBBPBBBPBBBPPBBPBBBPBBBPBBBPPIBBBPBBBPBBBPBBBPBBBPBBBPBBBPPIBBBPBBBPBBBPBBBPBBBPBBBPBBBPPIBBBPBBBPBBBPBBBPBBBPBBBPPBPPPIPBBBPBBBPBBBPBBBPBPBBBPBBBPBP"
        #expect(try await detectedTypes(fixture) == expected)
    }

    @Test func hevc_multipleSlicesPerPicture() async throws {
        let expected = "IBBPBPBBPBBPBPBBPBBPBBPBBPBPBBPBBPBPBBPBBPBBPBPBPBPBBPBBPBPP"
        #expect(try await detectedTypes("hevc-multislice.mp4") == expected)
    }
}
