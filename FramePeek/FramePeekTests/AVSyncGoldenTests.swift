import AVFoundation
import Foundation
import Testing
@testable import FramePeekCore

/// `late-audio.mp4` is `golden-h264.mp4` with its audio track moved 0.25 s later.
/// `cut-mid-frame.mov` is a trim whose first cut falls 2 ms into a 24 fps frame.
struct AVSyncGoldenTests {

    private func analyze(_ name: String) async throws -> SyncAnalysisOutput {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
            .appendingPathComponent(name)
        let result = try await AnalysisEngine().analyze(url: url, options: AnalysisOptions(includeMetadata: false, includeSync: true))
        return try #require(result.sync)
    }

    @Test(arguments: [("golden-h264.mp4", 0.0), ("golden-fmp4.mp4", -67.0), ("golden.ts", -23.0), ("late-audio.mp4", 227.0), ("cut-mid-frame.mov", 0.0)])
    func audioOffsetMatchesFFprobe(name: String, offsetMs: Double) async throws {
        let sync = try await analyze(name)
        let audio = try #require(sync.audio.first)
        #expect(abs(audio.syncOffsetMs - offsetMs) < 1)
    }

    @Test func aDelayedTrackIsNotALongerTrack() async throws {
        let onTime = try #require(try await analyze("golden-h264.mp4").audio.first)
        let late = try #require(try await analyze("late-audio.mp4").audio.first)
        #expect(abs(late.duration - onTime.duration) < 0.03)
    }

    @Test func wholeMillisecondTimestampsAreAConstantFrameRate() throws {
        let intervals = try #require(FrameIntervals(sortedTimes: (0..<600).map { (Double($0) * 1000 / 120).rounded() / 1000 }))
        let result = SyncAnalysisResult(
            videoFirstPTS: 0, videoDuration: 5, videoFrameCount: 600,
            averageVideoFrameInterval: intervals.average, frameIntervalVariance: intervals.variance,
            hasTimestampGaps: false, audioTracks: []
        )
        #expect(!result.isVariableFrameRate)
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

    @Test func aFreezeIsFoundButASlideshowIsNotFrozen() throws {
        func frames(at times: [Double]) -> [IndexedFrame] { times.map { IndexedFrame(pts: $0, size: 1000, isKeyframe: false) } }
        let playing = (0..<100).map { Double($0) * 0.04 }

        let frozen = try #require(frameTiming(of: frames(at: playing + playing.map { $0 + 9 }), maxSamples: 50))
        #expect(frozen.freezes == [FrameFreeze(start: playing[99], end: 9)])
        #expect(frozen.samples.allSatisfy { $0.intervalMs < 41 })

        let slides = try #require(frameTiming(of: frames(at: (0..<12).map { Double($0) * 5 }), maxSamples: 50))
        #expect(slides.freezes.isEmpty)
    }
}
