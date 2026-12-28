import AVFoundation
import Foundation
import Testing
@testable import FramePeekCore

/// `late-audio.mp4` is `golden-h264.mp4` with its audio track moved 0.25 s later.
struct AVSyncGoldenTests {

    private func analyze(_ name: String) async throws -> SyncAnalysisOutput {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
            .appendingPathComponent(name)
        let result = try await AnalysisEngine().analyze(url: url, options: AnalysisOptions(includeMetadata: false, includeSync: true))
        return try #require(result.sync)
    }

    @Test(arguments: [("golden-h264.mp4", 0.0), ("golden-fmp4.mp4", -67.0), ("golden.ts", -23.0), ("late-audio.mp4", 227.0)])
    func audioOffsetMatchesFFprobe(name: String, offsetMs: Double) async throws {
        let sync = try await analyze(name)
        let audio = try #require(sync.audio.first)
        #expect(abs(audio.syncOffsetMs - offsetMs) < 1)
    }

    @Test func bFramesDoNotLookLikeAVariableFrameRate() async throws {
        let video = try await analyze("golden-h264.mp4").video
        let interval = try #require(video.averageFrameInterval)
        #expect(abs(interval - 1.0 / 30) < 0.0001)
        #expect(!video.isVariableFrameRate)
    }

    @Test func alternatingFrameDurationsAreAVariableFrameRate() throws {
        let times = (0..<100).map { Double($0 / 2) * 0.05 + ($0.isMultiple(of: 2) ? 0 : 1.0 / 60) }
        let intervals = try #require(FrameIntervals(sortedTimes: times))
        let result = SyncAnalysisResult(
            videoFirstPTS: 0, videoDuration: 2.5, videoFrameCount: 100,
            averageVideoFrameInterval: intervals.average, frameIntervalVariance: intervals.variance,
            hasTimestampGaps: false, audioTracks: []
        )
        #expect(result.isVariableFrameRate)
    }
}
