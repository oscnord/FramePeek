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
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let description = try #require(try await track.load(.formatDescriptions).first)
        let codec = CMFormatDescriptionGetMediaSubType(description)

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(output)
        reader.startReading()

        var frames: [(pts: Double, type: String)] = []
        while let sample = output.copyNextSampleBuffer() {
            guard CMSampleBufferGetNumSamples(sample) > 0 else { continue }
            let type = detectFrameType(sampleBuffer: sample, codecType: codec)
            frames.append((sample.presentationTimeStamp.seconds, type.rawValue))
        }
        return frames.sorted { $0.pts < $1.pts }.map(\.type).joined().uppercased()
    }

    @Test func h264_smallFrames() async throws {
        let expected = "IBBBPBBBPBBBPPBBPBBBPBBBPBBBPPIBBBPBBBPBBBPBBBPBBBPBBBPBBBPPIBBBPBBBPBBBPBBBPBBBPBBBPBBBPPIBBBPBBBPBBBPBBBPBBBPBBBPPBPPPIPBBBPBBBPBBBPBBBPBPBBBPBBBPBP"
        #expect(try await detectedTypes("golden-h264.mp4") == expected)
    }

    @Test func hevc_multipleSlicesPerPicture() async throws {
        let expected = "IBBPBPBBPBBPBPBBPBBPBBPBBPBPBBPBBPBPBBPBBPBBPBPBPBPBBPBBPBPP"
        #expect(try await detectedTypes("hevc-multislice.mp4") == expected)
    }
}
