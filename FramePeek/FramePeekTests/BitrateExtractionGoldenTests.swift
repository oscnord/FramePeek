import Testing
import Foundation
import AVFoundation
@testable import FramePeekCore

/// Fixtures are generated with ffmpeg: testsrc2 320x180@30, 5 s of H.264 with a
/// keyframe every second, muxed three ways. `trimmed.mov` is a lossless trim of
/// the MP4, whose edit list hides the frames before the first presented one.
struct BitrateExtractionGoldenTests {

    private func fixtureURL(_ name: String) -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
            .appendingPathComponent(name)
    }

    @Test(arguments: ["golden-h264.mp4", "golden-fmp4.mp4", "golden.ts"])
    func frameIndexMatchesFFprobe(name: String) async {
        let frames = await loadVideoFrameIndex(of: AVURLAsset(url: fixtureURL(name)))
        let bitrate = Double(frames.reduce(0) { $0 + $1.size }) * 8 / 5

        #expect(frames.count == 150)
        #expect(frames.filter(\.isKeyframe).count == 5)
        // MPEG-TS adds an access unit delimiter to every frame
        #expect(abs(bitrate - 288_876) / 288_876 < 0.01)
    }

    @Test func framesHiddenByAnEditListAreLeftOut() async throws {
        let frames = await loadVideoFrameIndex(of: AVURLAsset(url: fixtureURL("trimmed.mov")))
        let firstTime = try #require(frames.map(\.pts).min())

        #expect(frames.count == 51)
        #expect((0..<0.034).contains(firstTime))
    }

    @Test func steadyBitrateStaysFlatThroughAPartialLastSecond() {
        let frames = (0..<54).map { IndexedFrame(pts: Double($0) / 25, size: 1000, isKeyframe: $0 % 25 == 0) }

        for mode in BitrateVisualizationMode.allCases {
            let samples = aggregateBitrate(of: frames, mode: mode, averageFPS: 25)
            #expect(samples.allSatisfy { abs($0.bitrate - 200_000) < 8_001 }, "\(mode)")
        }
    }

    // MARK: - AnalysisEngine output

    private func engineBitrate(mode: BitrateVisualizationMode = .second, maxSamples: Int = 2000) async throws -> BitrateAnalysisOutput {
        let options = AnalysisOptions(
            includeMetadata: false,
            includeBitrate: true,
            bitrateMode: mode,
            maxSamples: maxSamples
        )
        let result = try await AnalysisEngine().analyze(url: fixtureURL("golden-h264.mp4"), options: options)
        return try #require(result.bitrate)
    }

    @Test func engine_maxSamplesThinsTheSeriesWithoutCuttingTheFileShort() async throws {
        let full = try await engineBitrate()
        let thinned = try await engineBitrate(maxSamples: 3)

        #expect(full.samples.count == 5)
        #expect(thinned.samples.count == 3)
        #expect(thinned.samples.last?.time == full.samples.last?.time)
        #expect(thinned.stats.average == full.stats.average)
        #expect(thinned.stats.max == full.stats.max)
    }

    @Test func engine_frameModeReturnsOneSamplePerFrame() async throws {
        let output = try await engineBitrate(mode: .frame)
        #expect(output.samples.count == 150)
    }

    @Test func downsampling_neverExceedsTheTargetAndKeepsTheHighestPeak() {
        let samples = (0..<1000).map { index in
            BitrateSample(time: Double(index), bitrate: index == 501 ? 900 : (index.isMultiple(of: 2) ? 1 : 100))
        }
        let result = downsampleWithPeakPreservation(samples: samples, targetCount: 50)

        #expect(result.count == 50)
        #expect(result.contains { $0.bitrate == 900 })
    }
}
