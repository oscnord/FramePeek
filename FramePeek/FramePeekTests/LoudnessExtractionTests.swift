import Testing
import Foundation
import AVFoundation
@testable import FramePeekCore

/// End-to-end loudness extraction against the golden fixture
/// (5 s, AAC 440 Hz sine audio track)
struct LoudnessExtractionTests {

    @Test func analysisEngine_includesLoudnessInResult() async throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/golden-h264.mp4")

        let engine = AnalysisEngine()
        let result = try await engine.analyze(url: url, options: AnalysisOptions(includeLoudness: true))

        let loudness = try #require(result.loudness)
        #expect(loudness.integratedLUFS?.isFinite == true)
    }

    @Test func goldenFixture_producesFiniteLoudness() async throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/golden-h264.mp4")

        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)

        var result: LoudnessResult?
        var shortTermCount = 0
        for await update in analyzeLoudness(asset: asset, audioTrack: track) {
            shortTermCount += update.appendedShortTermSamples.count
            if let final = update.result {
                result = final
            }
        }

        let final = try #require(result)
        let integrated = try #require(final.integratedLUFS)
        #expect(integrated.isFinite)
        #expect(integrated > -70 && integrated < 0)
        let peak = try #require(final.truePeakDBTP)
        #expect(peak.isFinite && peak < 0)
        #expect(shortTermCount > 0)
    }

    /// Blocked readers once took every thread of the concurrency pool and hung the process
    @Test func moreReadersThanCoresAllFinish() async throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/golden-h264.mp4")
        let readerCount = ProcessInfo.processInfo.activeProcessorCount * 4

        let finished = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<readerCount {
                group.addTask {
                    let asset = AVURLAsset(url: url)
                    guard let track = await AVAssetLoader.firstTrack(of: asset, mediaType: .audio) else { return false }
                    return await analyzeLoudness(asset: asset, audioTrack: track).contains { $0.result != nil }
                }
            }
            return await group.reduce(0) { $0 + ($1 ? 1 : 0) }
        }
        #expect(finished == readerCount)
    }

    @Test func waveformShowsOutOfPhaseStereoInTheRightWindow() {
        // One second of silence, then half a second of opposite channels
        let silence = [Float](repeating: 0, count: 200)
        let tone = [Float](repeating: 0, count: 50).flatMap { _ in [0.5, -0.5] as [Float] }
        var peaks = WaveformPeaks(windowSeconds: 0.5, windowCount: 4)
        (silence + tone).withUnsafeBufferPointer {
            peaks.add($0, channels: 2, sampleRate: 100, startingAt: 0)
        }
        #expect(peaks.takeRemainingWindows().map(\.amplitude) == [0, 0, 0.5])
    }
}
