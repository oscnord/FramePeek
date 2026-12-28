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
        let frames = await loadVideoFrameIndex(of: AVURLAsset(url: fixtureURL(name))).frames
        let bitrate = Double(frames.reduce(0) { $0 + $1.size }) * 8 / 5

        #expect(frames.count == 150)
        #expect(frames.filter(\.isKeyframe).count == 5)
        // MPEG-TS adds an access unit delimiter to every frame
        #expect(abs(bitrate - 288_876) / 288_876 < 0.01)
    }

    @Test func keyframesOfOpenGroupsAreFound() async {
        let frames = await loadVideoFrameIndex(of: AVURLAsset(url: fixtureURL("open-gop.ts"))).frames
        #expect(gopRanges(in: frames).map(\.count) == [30, 30, 30])
    }

    /// AVFoundation silently stops at the join
    @Test func joinedTransportStreamsAreReported() async throws {
        let stream = try Data(contentsOf: fixtureURL("golden.ts"))
        let joined = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).ts")
        try (stream + stream).write(to: joined)
        defer { try? FileManager.default.removeItem(at: joined) }

        #expect(await loadVideoFrameIndex(of: AVURLAsset(url: joined)).problem != nil)
        #expect(await loadVideoFrameIndex(of: AVURLAsset(url: fixtureURL("golden.ts"))).problem == nil)
    }

    @Test func aLinkedFileIsNotCutShort() async throws {
        let link = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: fixtureURL("golden-h264.mp4"))
        defer { try? FileManager.default.removeItem(at: link) }
        let index = await loadVideoFrameIndex(of: AVURLAsset(url: link))
        #expect(index.problem == nil)
        #expect(!index.frames.isEmpty)
    }

    @Test func framesHiddenByAnEditListAreLeftOut() async throws {
        let frames = await loadVideoFrameIndex(of: AVURLAsset(url: fixtureURL("trimmed.mov"))).frames
        let firstTime = try #require(frames.map(\.pts).min())

        #expect(frames.count == 51)
        #expect((0..<0.034).contains(firstTime))
    }

    /// Starting off zero makes one-second boundaries land a rounding error early
    @Test(arguments: [0.0, 0.0667, 1.4])
    func largeKeyframesStayInTheirOwnSecond(start: Double) {
        let frames = (0..<1500).map { index in
            let isKeyframe = index.isMultiple(of: 25)
            return IndexedFrame(pts: start + Double(index) / 25, size: isKeyframe ? 20_000 : 1000, isKeyframe: isKeyframe)
        }
        for mode in [BitrateVisualizationMode.second, .gop] {
            let samples = aggregateBitrate(of: frames, mode: mode)
            #expect(samples.count == 60)
            #expect(samples.allSatisfy { abs($0.bitrate - 352_000) < 1 }, "\(mode)")
        }
    }

    @Test func aPartialLastSecondIsNotADip() throws {
        let frames = (0..<54).map { IndexedFrame(pts: Double($0) / 25, size: 1000, isKeyframe: $0 == 0) }
        let last = try #require(aggregateBitrate(of: frames, mode: .second).last)
        #expect(abs(last.bitrate - 200_000) < 1)
    }

    @Test func secondsWithoutFramesCountTowardsTheAverage() {
        let slides = (0..<12).map { IndexedFrame(pts: Double($0) * 5, duration: 5, size: 10_000, isKeyframe: true) }
        let samples = aggregateBitrate(of: slides, mode: .second)

        #expect(samples.count == 60)
        #expect(samples.filter { $0.bitrate == 0 }.count == 48)
        #expect(averageBitrate(of: slides) == 16_000)
    }

    @Test func keyframesSharingATimestampKeepBitratesFinite() {
        let frames = [0, 0, 1, 1].map { IndexedFrame(pts: $0, size: 1000, isKeyframe: true) }
        let samples = aggregateBitrate(of: frames, mode: .gop)
        #expect(samples.map(\.bitrate) == [16_000, 16_000])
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
